package rules

//package shared
//
//import (
//	"context"
//	"fmt"
//	"github.com/go-redis/redis/v8"
//	"github.com/referendum-digital/lib/base"
//	"github.com/testcontainers/testcontainers-go"
//	"github.com/testcontainers/testcontainers-go/modules/mongodb"
//	redis_container "github.com/testcontainers/testcontainers-go/modules/redis"
//	"github.com/testcontainers/testcontainers-go/wait"
//	"go.mongodb.org/mongo-driver/v2/mongo"
//	"go.mongodb.org/mongo-driver/v2/mongo/options"
//	"go.mongodb.org/mongo-driver/v2/mongo/readpref"
//	"os"
//	"testing"
//	"time"
//)
//
//func GetTestMongoDB(t *testing.T, ctx context.Context) (*mongo.Database, func()) {
//	mongoContainer, err := mongodb.Run(ctx, "mongo:8")
//	if err != nil {
//		t.Error(err)
//	}
//	uri, err := mongoContainer.ConnectionString(ctx)
//	if err != nil {
//		t.Error(err)
//	}
//	mongoClient, err := mongo.Connect(options.Client().ApplyURI(uri))
//	if err != nil {
//		t.Errorf("Failed to connect, %v", err)
//	}
//	cleanUp := func() {
//		mongoClient.Disconnect(ctx)
//	}
//
//	return mongoClient.Database("test_blockchain"), cleanUp
//}
//
//func GetTestRedis(t *testing.T, ctx context.Context) (*redis.Client, func()) {
//	redisContainer, err := redis_container.Run(ctx, "redis:7.2", testcontainers.WithWaitStrategy(
//		wait.ForAll(
//			wait.ForLog("Ready to accept connections"),
//			wait.ForListeningPort("6379/tcp"),
//		).WithStartupTimeout(30*time.Second),
//	))
//	if err != nil {
//		t.Error(err)
//	}
//
//	port, err := redisContainer.MappedPort(ctx, "6379/tcp")
//	if err != nil {
//		t.Fatalf("Failed to get mapped port: %v", err)
//	}
//
//	uri := fmt.Sprintf("redis://localhost:%s", port.Port())
//
//	redisClient, err := base.SetupRedis(ctx, uri, 5)
//	if err != nil {
//		t.Errorf("Failed to connect, %v", err)
//	}
//	cleanUp := func() {
//		redisClient.Close()
//	}
//
//	return redisClient, cleanUp
//}
//
//func SetupTestCluster(t *testing.T) (*mongo.Client, func()) {
//	ctx := context.Background()
//	uri := os.Getenv("MONGO_TEST_URI")
//	if uri == "" {
//		t.Fatalf("MONGO_TEST_URI environment variable not set")
//	}
//	// Force direct connection to the container.
//	client, err := mongo.Connect(options.Client().ApplyURI(uri))
//
//	if err != nil {
//		t.Fatal(err)
//	}
//
//	err = client.Ping(ctx, readpref.Primary())
//
//	if err != nil {
//		t.Fatal(err)
//	}
//
//	cleanup := func() {
//		client.Disconnect(ctx)
//	}
//
//	return client, cleanup
//}
