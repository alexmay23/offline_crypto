package notes

import (
	"bytes"
	"context"
	"errors"
	"sync"
	"testing"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"

	"offline/backend/shared/testsupport"
)

func TestMongoRepositoryTicketLifecycle(t *testing.T) {
	db := testsupport.NewTestDatabase(t)
	repo := NewMongoRepository(db)
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	if err := repo.EnsureIndexes(ctx); err != nil {
		t.Fatalf("EnsureIndexes: %v", err)
	}
	if err := repo.EnsureIndexes(ctx); err != nil {
		t.Fatalf("second EnsureIndexes: %v", err)
	}

	created := time.Date(2026, 4, 5, 6, 7, 8, 0, time.UTC)
	ticket := &Ticket{
		ID:                   "ticket-1",
		UserID:               "user-1",
		QueryID:              42,
		CreatedAt:            1700000000,
		Timeout:              3600,
		ExpiresAt:            created.Add(time.Hour),
		Amount:               100000000,
		JettonMaster:         "0:1111",
		JettonWalletCodeHash: []byte{1, 2, 3, 4},
		IssueRequestBOC:      []byte{5, 6, 7, 8},
	}
	if err := repo.CreateTicket(ctx, ticket); err != nil {
		t.Fatalf("CreateTicket: %v", err)
	}

	got, err := repo.GetTicket(ctx, "user-1", "ticket-1")
	if err != nil {
		t.Fatalf("GetTicket: %v", err)
	}
	if got.ID != ticket.ID || got.UserID != ticket.UserID || got.QueryID != ticket.QueryID ||
		got.CreatedAt != ticket.CreatedAt || got.Timeout != ticket.Timeout ||
		!got.ExpiresAt.Equal(ticket.ExpiresAt) || got.Amount != ticket.Amount ||
		got.JettonMaster != ticket.JettonMaster ||
		!bytes.Equal(got.JettonWalletCodeHash, ticket.JettonWalletCodeHash) ||
		!bytes.Equal(got.IssueRequestBOC, ticket.IssueRequestBOC) || got.Root != nil {
		t.Fatalf("GetTicket = %+v", got)
	}

	if _, err := repo.GetTicket(ctx, "user-2", "ticket-1"); !errors.Is(err, ErrTicketNotFound) {
		t.Fatalf("GetTicket other user err = %v, want ErrTicketNotFound", err)
	}
	if _, err := repo.GetTicket(ctx, "user-1", "missing"); !errors.Is(err, ErrTicketNotFound) {
		t.Fatalf("GetTicket missing err = %v, want ErrTicketNotFound", err)
	}

	signedAt := created.Add(10 * time.Minute)
	root := RootAuthorization{
		NoteAddress:     "0:2222",
		HolderPublicKey: []byte{9, 8, 7},
		SignedNoteBOC:   []byte{6, 5, 4},
		SignedAt:        signedAt,
	}
	stored, err := repo.SetRootIfAbsent(ctx, "user-2", "ticket-1", root)
	if err != nil || stored {
		t.Fatalf("SetRootIfAbsent wrong user = %v, %v", stored, err)
	}
	stored, err = repo.SetRootIfAbsent(ctx, "user-1", "ticket-1", root)
	if err != nil || !stored {
		t.Fatalf("SetRootIfAbsent = %v, %v", stored, err)
	}

	got, err = repo.GetTicket(ctx, "user-1", "ticket-1")
	if err != nil {
		t.Fatalf("GetTicket after root: %v", err)
	}
	if got.Root == nil {
		t.Fatalf("Root is nil")
	}
	if got.Root.NoteAddress != root.NoteAddress ||
		!bytes.Equal(got.Root.HolderPublicKey, root.HolderPublicKey) ||
		!bytes.Equal(got.Root.SignedNoteBOC, root.SignedNoteBOC) ||
		!got.Root.SignedAt.Equal(root.SignedAt) {
		t.Fatalf("Root = %+v, want %+v", *got.Root, root)
	}

	otherRoot := root
	otherRoot.NoteAddress = "0:3333"
	otherRoot.HolderPublicKey = []byte{1, 1, 1}
	stored, err = repo.SetRootIfAbsent(ctx, "user-1", "ticket-1", otherRoot)
	if err != nil || stored {
		t.Fatalf("second SetRootIfAbsent = %v, %v", stored, err)
	}
	got, err = repo.GetTicket(ctx, "user-1", "ticket-1")
	if err != nil {
		t.Fatalf("GetTicket after second root: %v", err)
	}
	if got.Root == nil || got.Root.NoteAddress != root.NoteAddress || !bytes.Equal(got.Root.HolderPublicKey, root.HolderPublicKey) {
		t.Fatalf("root was overwritten: %+v", got.Root)
	}
}

func TestMongoRepositoryNextQueryIDMapsHighloadBitmap(t *testing.T) {
	db := testsupport.NewTestDatabase(t)
	repo := NewMongoRepository(db)
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	if err := repo.EnsureIndexes(ctx); err != nil {
		t.Fatalf("EnsureIndexes: %v", err)
	}

	assertNext := func(want uint64) {
		t.Helper()
		got, err := repo.NextQueryID(ctx)
		if err != nil {
			t.Fatalf("NextQueryID: %v", err)
		}
		if got != want {
			t.Fatalf("NextQueryID = %d, want %d", got, want)
		}
	}

	assertNext(0)
	assertNext(1)
	if _, err := repo.NextQueryID(ctx); err != nil {
		t.Fatalf("NextQueryID third: %v", err)
	}

	// sequence = 1022 -> last bit of shift 0.
	setCounterSeq(t, db, 1022)
	assertNext(1022)
	// sequence = 1023 -> first bit of shift 1.
	setCounterSeq(t, db, 1023)
	assertNext(1024)
	assertNext(1025)

	// Last valid ticket.
	setCounterSeq(t, db, MaxQueryTickets-1)
	last := uint64((MaxQueryShift << 10) | MaxQueryBit)
	assertNext(last)

	// The counter advanced past the space; the next allocation is exhausted.
	if _, err := repo.NextQueryID(ctx); !errors.Is(err, ErrQueryIDsExhausted) {
		t.Fatalf("NextQueryID exhausted err = %v, want ErrQueryIDsExhausted", err)
	}
}

func TestMongoRepositoryEnsureIndexesKeepsExistingCounter(t *testing.T) {
	db := testsupport.NewTestDatabase(t)
	repo := NewMongoRepository(db)
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	if err := repo.EnsureIndexes(ctx); err != nil {
		t.Fatalf("EnsureIndexes: %v", err)
	}
	if _, err := repo.NextQueryID(ctx); err != nil {
		t.Fatalf("NextQueryID: %v", err)
	}
	if err := repo.EnsureIndexes(ctx); err != nil {
		t.Fatalf("second EnsureIndexes: %v", err)
	}
	got, err := repo.NextQueryID(ctx)
	if err != nil || got != 1 {
		t.Fatalf("NextQueryID after EnsureIndexes = %d, %v; want 1", got, err)
	}
}

func TestMongoRepositoryNextQueryIDIsUniqueAcrossConcurrentCalls(t *testing.T) {
	db := testsupport.NewTestDatabase(t)
	repo := NewMongoRepository(db)
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	if err := repo.EnsureIndexes(ctx); err != nil {
		t.Fatalf("EnsureIndexes: %v", err)
	}

	const workers = 32
	ids := make(chan uint64, workers)
	errs := make(chan error, workers)
	var wg sync.WaitGroup
	for i := 0; i < workers; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			id, err := repo.NextQueryID(ctx)
			if err != nil {
				errs <- err
				return
			}
			ids <- id
		}()
	}
	wg.Wait()
	close(ids)
	close(errs)

	for err := range errs {
		t.Fatalf("concurrent NextQueryID: %v", err)
	}
	seen := make(map[uint64]bool, workers)
	for id := range ids {
		if seen[id] {
			t.Fatalf("duplicate query id %d", id)
		}
		seen[id] = true
	}
	if len(seen) != workers {
		t.Fatalf("got %d unique ids, want %d", len(seen), workers)
	}
}

func setCounterSeq(t *testing.T, db *mongo.Database, seq int64) {
	t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	_, err := db.Collection(countersCollection).UpdateOne(
		ctx,
		bson.M{"_id": queryIDCounterID},
		bson.M{"$set": bson.M{"seq": seq}},
		options.UpdateOne().SetUpsert(true),
	)
	if err != nil {
		t.Fatalf("set counter seq: %v", err)
	}
}
