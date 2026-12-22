package auth

import (
	"context"
	"errors"
	"fmt"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"
)

const (
	usersCollection    = "users"
	sessionsCollection = "sessions"
	noncesCollection   = "auth_request_nonces"
)

type MongoRepository struct {
	users    *mongo.Collection
	sessions *mongo.Collection
	nonces   *mongo.Collection
}

func NewMongoRepository(db *mongo.Database) *MongoRepository {
	return &MongoRepository{
		users:    db.Collection(usersCollection),
		sessions: db.Collection(sessionsCollection),
		nonces:   db.Collection(noncesCollection),
	}
}

func (r *MongoRepository) EnsureIndexes(ctx context.Context) error {
	_, err := r.nonces.Indexes().CreateOne(ctx, mongo.IndexModel{
		Keys:    bson.D{{Key: "expiresAt", Value: 1}},
		Options: options.Index().SetExpireAfterSeconds(0).SetName("expiresAt_ttl"),
	})
	if err != nil {
		return fmt.Errorf("create nonce ttl index: %w", err)
	}
	_, err = r.sessions.Indexes().CreateOne(ctx, mongo.IndexModel{
		Keys:    bson.D{{Key: "userId", Value: 1}},
		Options: options.Index().SetName("userId_idx"),
	})
	if err != nil {
		return fmt.Errorf("create session user index: %w", err)
	}
	return nil
}

type userDocument struct {
	ID              string    `bson:"_id"`
	MasterPublicKey []byte    `bson:"masterPublicKey"`
	CreatedAt       time.Time `bson:"createdAt"`
	LastLoginAt     time.Time `bson:"lastLoginAt"`
}

func (r *MongoRepository) UpsertUser(ctx context.Context, user *User) error {
	_, err := r.users.UpdateOne(
		ctx,
		bson.M{"_id": user.ID},
		bson.M{
			"$set": bson.M{
				"masterPublicKey": user.MasterPublicKey,
				"lastLoginAt":     user.LastLoginAt,
			},
			"$setOnInsert": bson.M{
				"createdAt": user.CreatedAt,
			},
		},
		options.UpdateOne().SetUpsert(true),
	)
	if err != nil {
		return fmt.Errorf("upsert user: %w", err)
	}
	return nil
}

type sessionDocument struct {
	ID                 string     `bson:"_id"`
	UserID             string     `bson:"userId"`
	MasterPublicKey    []byte     `bson:"masterPublicKey"`
	EphemeralPublicKey []byte     `bson:"ephemeralPublicKey"`
	CreatedAt          time.Time  `bson:"createdAt"`
	ExpiresAt          time.Time  `bson:"expiresAt"`
	RevokedAt          *time.Time `bson:"revokedAt,omitempty"`
}

func (d *sessionDocument) toModel() *Session {
	return &Session{
		ID:                 d.ID,
		UserID:             d.UserID,
		MasterPublicKey:    d.MasterPublicKey,
		EphemeralPublicKey: d.EphemeralPublicKey,
		CreatedAt:          d.CreatedAt,
		ExpiresAt:          d.ExpiresAt,
		RevokedAt:          d.RevokedAt,
	}
}

func (r *MongoRepository) CreateSession(ctx context.Context, session *Session) error {
	_, err := r.sessions.InsertOne(ctx, sessionDocument{
		ID:                 session.ID,
		UserID:             session.UserID,
		MasterPublicKey:    session.MasterPublicKey,
		EphemeralPublicKey: session.EphemeralPublicKey,
		CreatedAt:          session.CreatedAt,
		ExpiresAt:          session.ExpiresAt,
		RevokedAt:          session.RevokedAt,
	})
	if err != nil {
		return fmt.Errorf("create session: %w", err)
	}
	return nil
}

func (r *MongoRepository) GetSession(ctx context.Context, id string) (*Session, error) {
	var doc sessionDocument
	err := r.sessions.FindOne(ctx, bson.M{"_id": id}).Decode(&doc)
	if err != nil {
		if errors.Is(err, mongo.ErrNoDocuments) {
			return nil, ErrSessionNotFound
		}
		return nil, fmt.Errorf("get session: %w", err)
	}
	return doc.toModel(), nil
}

func (r *MongoRepository) RevokeSession(ctx context.Context, id string, revokedAt time.Time) error {
	result, err := r.sessions.UpdateOne(
		ctx,
		bson.M{"_id": id},
		bson.M{"$set": bson.M{"revokedAt": revokedAt}},
	)
	if err != nil {
		return fmt.Errorf("revoke session: %w", err)
	}
	if result.MatchedCount == 0 {
		return ErrSessionNotFound
	}
	return nil
}

type nonceDocument struct {
	ID        string    `bson:"_id"`
	SessionID string    `bson:"sessionId"`
	Nonce     string    `bson:"nonce"`
	ExpiresAt time.Time `bson:"expiresAt"`
}

func (r *MongoRepository) ConsumeNonce(ctx context.Context, sessionID string, nonce string, expiresAt time.Time) (bool, error) {
	_, err := r.nonces.InsertOne(ctx, nonceDocument{
		ID:        sessionID + ":" + nonce,
		SessionID: sessionID,
		Nonce:     nonce,
		ExpiresAt: expiresAt,
	})
	if err != nil {
		if mongo.IsDuplicateKeyError(err) {
			return false, nil
		}
		return false, fmt.Errorf("consume nonce: %w", err)
	}
	return true, nil
}
