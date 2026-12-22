package auth

import (
	"context"
	"time"
)

type Repository interface {
	UpsertUser(ctx context.Context, user *User) error
	CreateSession(ctx context.Context, session *Session) error
	GetSession(ctx context.Context, id string) (*Session, error)
	RevokeSession(ctx context.Context, id string, revokedAt time.Time) error
	// ConsumeNonce atomically records a request nonce. It returns false when the
	// same (sessionID, nonce) pair was already recorded.
	ConsumeNonce(ctx context.Context, sessionID string, nonce string, expiresAt time.Time) (bool, error)
}
