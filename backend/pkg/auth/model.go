package auth

import (
	"errors"
	"time"
)

const (
	// DefaultSessionTTL is the lifetime of an ephemeral Ed448 session.
	DefaultSessionTTL = 14 * 24 * time.Hour
	// DefaultClockSkew bounds login and request timestamps.
	DefaultClockSkew = 5 * time.Minute

	MinNonceBytes = 16
	MaxNonceBytes = 64
)

var (
	ErrInvalidKey         = errors.New("invalid public key")
	ErrInvalidCertificate = errors.New("invalid ephemeral key certificate")
	ErrInvalidProof       = errors.New("invalid ownership proof")
	ErrInvalidTimestamp   = errors.New("timestamp is outside the allowed window")
	ErrInvalidNonce       = errors.New("invalid nonce")
	ErrInvalidSignature   = errors.New("invalid request signature")
	ErrSessionNotFound    = errors.New("session not found")
	ErrSessionExpired     = errors.New("session expired")
	ErrSessionRevoked     = errors.New("session revoked")
	ErrNonceReplay        = errors.New("nonce already used")
)

type User struct {
	ID              string
	MasterPublicKey []byte
	CreatedAt       time.Time
	LastLoginAt     time.Time
}

type Session struct {
	ID                 string
	UserID             string
	MasterPublicKey    []byte
	EphemeralPublicKey []byte
	CreatedAt          time.Time
	ExpiresAt          time.Time
	RevokedAt          *time.Time
}

type LoginInput struct {
	MasterPublicKey      []byte
	EphemeralPublicKey   []byte
	EphemeralCertificate []byte
	OwnershipSignature   []byte
	Timestamp            int64
	Nonce                []byte
}

// RequestCredentials contains the verified HTTP request components used for
// request-signature verification.
type RequestCredentials struct {
	SessionID string
	Method    string
	Path      string
	Query     string
	BodyHash  string
	Timestamp int64
	Nonce     []byte
	NonceText string
	Signature []byte
}
