package auth

import (
	"bytes"
	"context"
	"errors"
	"testing"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"

	"offline/backend/shared/testsupport"
)

func newTestMongoRepository(t *testing.T) (*MongoRepository, *mongo.Database) {
	t.Helper()
	db := testsupport.NewTestDatabase(t)
	repo := NewMongoRepository(db)
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	if err := repo.EnsureIndexes(ctx); err != nil {
		t.Fatalf("EnsureIndexes: %v", err)
	}
	// EnsureIndexes must be idempotent at startup.
	if err := repo.EnsureIndexes(ctx); err != nil {
		t.Fatalf("second EnsureIndexes: %v", err)
	}
	return repo, db
}

func testCtx(t *testing.T) context.Context {
	t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	t.Cleanup(cancel)
	return ctx
}

func TestMongoRepositoryUpsertUserPreservesCreatedAt(t *testing.T) {
	repo, db := newTestMongoRepository(t)
	ctx := testCtx(t)

	createdAt := time.Date(2026, 1, 2, 3, 4, 5, 0, time.UTC)
	first := &User{
		ID:              "user-1",
		MasterPublicKey: []byte{1, 2, 3},
		CreatedAt:       createdAt,
		LastLoginAt:     createdAt,
	}
	if err := repo.UpsertUser(ctx, first); err != nil {
		t.Fatalf("UpsertUser first: %v", err)
	}

	secondLogin := createdAt.Add(24 * time.Hour)
	second := &User{
		ID:              "user-1",
		MasterPublicKey: []byte{4, 5, 6},
		CreatedAt:       createdAt.Add(72 * time.Hour),
		LastLoginAt:     secondLogin,
	}
	if err := repo.UpsertUser(ctx, second); err != nil {
		t.Fatalf("UpsertUser second: %v", err)
	}

	var doc userDocument
	if err := db.Collection(usersCollection).FindOne(ctx, bson.M{"_id": "user-1"}).Decode(&doc); err != nil {
		t.Fatalf("find user: %v", err)
	}
	if !doc.CreatedAt.Equal(createdAt) {
		t.Fatalf("createdAt = %v, want %v", doc.CreatedAt, createdAt)
	}
	if !doc.LastLoginAt.Equal(secondLogin) {
		t.Fatalf("lastLoginAt = %v, want %v", doc.LastLoginAt, secondLogin)
	}
	if !bytes.Equal(doc.MasterPublicKey, []byte{4, 5, 6}) {
		t.Fatalf("masterPublicKey = %v", doc.MasterPublicKey)
	}
}

func TestMongoRepositorySessionLifecycle(t *testing.T) {
	repo, _ := newTestMongoRepository(t)
	ctx := testCtx(t)

	created := time.Date(2026, 2, 3, 4, 5, 6, 0, time.UTC)
	session := &Session{
		ID:                 "session-1",
		UserID:             "user-1",
		MasterPublicKey:    []byte{1, 2},
		EphemeralPublicKey: []byte{3, 4},
		CreatedAt:          created,
		ExpiresAt:          created.Add(14 * 24 * time.Hour),
	}
	if err := repo.CreateSession(ctx, session); err != nil {
		t.Fatalf("CreateSession: %v", err)
	}

	got, err := repo.GetSession(ctx, "session-1")
	if err != nil {
		t.Fatalf("GetSession: %v", err)
	}
	if got.ID != session.ID || got.UserID != session.UserID ||
		!bytes.Equal(got.MasterPublicKey, session.MasterPublicKey) ||
		!bytes.Equal(got.EphemeralPublicKey, session.EphemeralPublicKey) ||
		!got.CreatedAt.Equal(session.CreatedAt) ||
		!got.ExpiresAt.Equal(session.ExpiresAt) || got.RevokedAt != nil {
		t.Fatalf("GetSession returned %+v", got)
	}

	if _, err := repo.GetSession(ctx, "missing"); !errors.Is(err, ErrSessionNotFound) {
		t.Fatalf("GetSession missing err = %v, want ErrSessionNotFound", err)
	}
	if err := repo.RevokeSession(ctx, "missing", created); !errors.Is(err, ErrSessionNotFound) {
		t.Fatalf("RevokeSession missing err = %v, want ErrSessionNotFound", err)
	}

	revokedAt := created.Add(time.Hour)
	if err := repo.RevokeSession(ctx, "session-1", revokedAt); err != nil {
		t.Fatalf("RevokeSession: %v", err)
	}
	got, err = repo.GetSession(ctx, "session-1")
	if err != nil {
		t.Fatalf("GetSession after revoke: %v", err)
	}
	if got.RevokedAt == nil || !got.RevokedAt.Equal(revokedAt) {
		t.Fatalf("revokedAt = %v, want %v", got.RevokedAt, revokedAt)
	}
}

func TestMongoRepositoryConsumeNonceIsAtomicPerSession(t *testing.T) {
	repo, db := newTestMongoRepository(t)
	ctx := testCtx(t)

	expiresAt := time.Date(2026, 3, 4, 5, 6, 7, 0, time.UTC)
	consumed, err := repo.ConsumeNonce(ctx, "session-1", "nonce-a", expiresAt)
	if err != nil || !consumed {
		t.Fatalf("first ConsumeNonce = %v, %v", consumed, err)
	}
	consumed, err = repo.ConsumeNonce(ctx, "session-1", "nonce-a", expiresAt.Add(time.Minute))
	if err != nil || consumed {
		t.Fatalf("duplicate ConsumeNonce = %v, %v", consumed, err)
	}
	consumed, err = repo.ConsumeNonce(ctx, "session-1", "nonce-b", expiresAt)
	if err != nil || !consumed {
		t.Fatalf("different nonce ConsumeNonce = %v, %v", consumed, err)
	}
	consumed, err = repo.ConsumeNonce(ctx, "session-2", "nonce-a", expiresAt)
	if err != nil || !consumed {
		t.Fatalf("other session ConsumeNonce = %v, %v", consumed, err)
	}

	var stored nonceDocument
	if err := db.Collection(noncesCollection).FindOne(ctx, bson.M{"_id": "session-1:nonce-a"}).Decode(&stored); err != nil {
		t.Fatalf("find nonce: %v", err)
	}
	if stored.SessionID != "session-1" || stored.Nonce != "nonce-a" || !stored.ExpiresAt.Equal(expiresAt) {
		t.Fatalf("stored nonce = %+v", stored)
	}
}
