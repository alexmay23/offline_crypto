package main

import (
	"context"
	"errors"
	"log"
	"net/http"
	"time"

	"github.com/techpro-studio/gohttplib"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"
	"go.mongodb.org/mongo-driver/v2/mongo/readpref"

	"offline/backend/pkg/auth"
	"offline/backend/pkg/notes"
)

func main() {
	log.SetFlags(log.LstdFlags | log.LUTC)

	cfg, err := loadConfig()
	if err != nil {
		log.Fatalf("config: %v", err)
	}

	connectCtx, cancelConnect := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancelConnect()

	mongoClient, err := mongo.Connect(options.Client().ApplyURI(cfg.MongoURI).SetServerSelectionTimeout(10 * time.Second))
	if err != nil {
		log.Fatalf("mongo connect: %v", err)
	}
	defer func() {
		disconnectCtx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		defer cancel()
		_ = mongoClient.Disconnect(disconnectCtx)
	}()
	if err := mongoClient.Ping(connectCtx, readpref.Primary()); err != nil {
		log.Fatalf("mongo ping: %v", err)
	}

	db := mongoClient.Database(cfg.MongoDatabase)
	authRepo := auth.NewMongoRepository(db)
	notesRepo := notes.NewMongoRepository(db)

	indexCtx, cancelIndexes := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancelIndexes()
	if err := authRepo.EnsureIndexes(indexCtx); err != nil {
		log.Fatalf("auth indexes: %v", err)
	}
	if err := notesRepo.EnsureIndexes(indexCtx); err != nil {
		log.Fatalf("notes indexes: %v", err)
	}

	chainClient := notes.NewToncenterClient(cfg.ToncenterURL, cfg.ToncenterAPIKey, cfg.ToncenterTimeout)
	notesUseCase, err := notes.NewUseCase(
		notesRepo,
		notesRepo,
		chainClient,
		notes.Config{
			AuthorityAddress:    cfg.AuthorityAddress,
			AuthorityPrivateKey: cfg.AuthorityPrivateKey,
			Domain:              cfg.Domain,
			Timeout:             cfg.Timeout,
			NoteCodeHash:        cfg.NoteCodeHash,
			Jettons:             cfg.Jettons,
		},
		time.Now,
	)
	if err != nil {
		log.Fatalf("notes use case: %v", err)
	}
	authUseCase := auth.NewUseCase(authRepo, cfg.SessionTTL, cfg.ClockSkew, time.Now)

	authTransport := auth.NewTransport(authUseCase, cfg.MaxBodyBytes)
	notesTransport := notes.NewTransport(notesUseCase, cfg.AuthorityAddress.StringRaw(), cfg.MaxBodyBytes)

	mux := http.NewServeMux()
	mux.HandleFunc("GET /health", func(w http.ResponseWriter, r *http.Request) {
		gohttplib.WriteJson(w, map[string]bool{"ok": true}, http.StatusOK)
	})
	mux.HandleFunc("POST /v1/auth/login", authTransport.Login)
	mux.HandleFunc("POST /v1/auth/refresh", authTransport.Refresh)
	mux.Handle("POST /v1/auth/logout", authTransport.RequireAuth(http.HandlerFunc(authTransport.Logout)))
	mux.Handle("POST /v1/notes/issue", authTransport.RequireAuth(http.HandlerFunc(notesTransport.Issue)))
	mux.Handle("POST /v1/notes/{id}/root", authTransport.RequireAuth(http.HandlerFunc(notesTransport.Root)))

	server := &http.Server{
		Addr:              cfg.HTTPAddr,
		Handler:           mux,
		ReadHeaderTimeout: 5 * time.Second,
		ReadTimeout:       20 * time.Second,
		WriteTimeout:      20 * time.Second,
		IdleTimeout:       60 * time.Second,
	}

	log.Printf("authority API listening on %s (authority=%s, jettons=%d)", cfg.HTTPAddr, cfg.AuthorityAddress.StringRaw(), len(cfg.Jettons))
	if err := server.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
		log.Fatalf("http server: %v", err)
	}
}
