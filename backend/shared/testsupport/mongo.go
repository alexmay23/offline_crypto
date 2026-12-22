package testsupport

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"fmt"
	"os"
	"testing"
	"time"

	"github.com/testcontainers/testcontainers-go/modules/mongodb"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"
	"go.mongodb.org/mongo-driver/v2/mongo/readpref"
)

// NewTestDatabase returns an isolated MongoDB database for one test.
//
// If MONGO_TEST_URI is set and reachable, it uses that Mongo server with a
// fresh database name that is dropped on cleanup. If it is unset or cannot be
// reached, it starts a disposable mongo:8 testcontainer.
func NewTestDatabase(t *testing.T) *mongo.Database {
	t.Helper()

	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Minute)
	defer cancel()

	var client *mongo.Client
	var container *mongodb.MongoDBContainer

	if externalURI := os.Getenv("MONGO_TEST_URI"); externalURI != "" {
		if candidate, err := connectAndPing(ctx, externalURI); err == nil {
			client = candidate
		}
	}

	if client == nil {
		var err error
		container, err = mongodb.Run(ctx, "mongo:8")
		if err != nil {
			t.Fatalf("start mongo testcontainer: %v", err)
		}
		uri, err := container.ConnectionString(ctx)
		if err != nil {
			_ = container.Terminate(context.Background())
			t.Fatalf("mongo testcontainer connection string: %v", err)
		}
		client, err = connectAndPing(ctx, uri)
		if err != nil {
			_ = container.Terminate(context.Background())
			t.Fatalf("connect mongo testcontainer: %v", err)
		}
	}

	db := client.Database(uniqueDatabaseName())

	t.Cleanup(func() {
		cleanupCtx, cleanupCancel := context.WithTimeout(context.Background(), 30*time.Second)
		defer cleanupCancel()
		_ = db.Drop(cleanupCtx)
		_ = client.Disconnect(cleanupCtx)
		if container != nil {
			_ = container.Terminate(cleanupCtx)
		}
	})

	return db
}

func connectAndPing(ctx context.Context, uri string) (*mongo.Client, error) {
	client, err := mongo.Connect(options.Client().
		ApplyURI(uri).
		SetServerSelectionTimeout(5 * time.Second))
	if err != nil {
		return nil, err
	}
	pingCtx, cancel := context.WithTimeout(ctx, 10*time.Second)
	defer cancel()
	if err := client.Ping(pingCtx, readpref.Primary()); err != nil {
		disconnectCtx, disconnectCancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer disconnectCancel()
		_ = client.Disconnect(disconnectCtx)
		return nil, err
	}
	return client, nil
}

func uniqueDatabaseName() string {
	var suffix [8]byte
	if _, err := rand.Read(suffix[:]); err != nil {
		return fmt.Sprintf("offline_test_%d", time.Now().UnixNano())
	}
	return "offline_test_" + hex.EncodeToString(suffix[:])
}
