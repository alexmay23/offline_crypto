package auth

import (
	"context"
	"fmt"
	"time"

	"github.com/cloudflare/circl/sign/ed448"
	"github.com/cloudflare/circl/sign/mldsa/mldsa65"

	"offline/backend/shared"
)

type UseCase struct {
	repo       Repository
	sessionTTL time.Duration
	clockSkew  time.Duration
	now        func() time.Time
}

func NewUseCase(repo Repository, sessionTTL, clockSkew time.Duration, now func() time.Time) *UseCase {
	if sessionTTL <= 0 {
		sessionTTL = DefaultSessionTTL
	}
	if clockSkew <= 0 {
		clockSkew = DefaultClockSkew
	}
	if now == nil {
		now = time.Now
	}
	return &UseCase{
		repo:       repo,
		sessionTTL: sessionTTL,
		clockSkew:  clockSkew,
		now:        now,
	}
}

func (c *UseCase) Login(ctx context.Context, input LoginInput) (*Session, error) {
	if len(input.MasterPublicKey) != mldsa65.PublicKeySize {
		return nil, fmt.Errorf("%w: ML-DSA-65 public key must be %d bytes", ErrInvalidKey, mldsa65.PublicKeySize)
	}
	if len(input.EphemeralPublicKey) != ed448.PublicKeySize {
		return nil, fmt.Errorf("%w: Ed448 public key must be %d bytes", ErrInvalidKey, ed448.PublicKeySize)
	}
	if len(input.EphemeralCertificate) != mldsa65.SignatureSize {
		return nil, fmt.Errorf("%w: invalid ML-DSA-65 certificate size", ErrInvalidCertificate)
	}
	if len(input.OwnershipSignature) != ed448.SignatureSize {
		return nil, fmt.Errorf("%w: invalid Ed448 signature size", ErrInvalidProof)
	}
	if len(input.Nonce) < MinNonceBytes || len(input.Nonce) > MaxNonceBytes {
		return nil, fmt.Errorf("%w: nonce must be %d..%d bytes", ErrInvalidNonce, MinNonceBytes, MaxNonceBytes)
	}

	now := c.now().UTC()
	if !withinSkew(now, input.Timestamp, c.clockSkew) {
		return nil, ErrInvalidTimestamp
	}

	// 1. Verify that the master ML-DSA-65 key authorized this ephemeral Ed448 key.
	var masterKey mldsa65.PublicKey
	var masterKeyBytes [mldsa65.PublicKeySize]byte
	copy(masterKeyBytes[:], input.MasterPublicKey)
	masterKey.Unpack(&masterKeyBytes)

	certificateMessage := EphemeralCertificateMessage(input.MasterPublicKey, input.EphemeralPublicKey)
	if !mldsa65.Verify(&masterKey, certificateMessage, nil, input.EphemeralCertificate) {
		return nil, ErrInvalidCertificate
	}

	// 2. Verify that the caller possesses the ephemeral Ed448 private key.
	proofMessage := LoginProofMessage(input.MasterPublicKey, input.EphemeralPublicKey, input.Timestamp, input.Nonce)
	if !ed448.Verify(ed448.PublicKey(input.EphemeralPublicKey), proofMessage, input.OwnershipSignature, "") {
		return nil, ErrInvalidProof
	}

	userID := shared.EncodeBase64URL(input.MasterPublicKey)
	user := &User{
		ID:              userID,
		MasterPublicKey: cloneBytes(input.MasterPublicKey),
		CreatedAt:       now,
		LastLoginAt:     now,
	}
	if err := c.repo.UpsertUser(ctx, user); err != nil {
		return nil, err
	}

	sessionID, err := shared.RandomToken(32)
	if err != nil {
		return nil, fmt.Errorf("generate session id: %w", err)
	}
	session := &Session{
		ID:                 sessionID,
		UserID:             userID,
		MasterPublicKey:    cloneBytes(input.MasterPublicKey),
		EphemeralPublicKey: cloneBytes(input.EphemeralPublicKey),
		CreatedAt:          now,
		ExpiresAt:          now.Add(c.sessionTTL),
	}
	if err := c.repo.CreateSession(ctx, session); err != nil {
		return nil, err
	}
	return session, nil
}

func (c *UseCase) AuthenticateRequest(ctx context.Context, credentials RequestCredentials) (*Session, error) {
	if credentials.SessionID == "" {
		return nil, ErrSessionNotFound
	}
	session, err := c.repo.GetSession(ctx, credentials.SessionID)
	if err != nil {
		return nil, err
	}
	now := c.now().UTC()
	if session.RevokedAt != nil {
		return nil, ErrSessionRevoked
	}
	if !now.Before(session.ExpiresAt) {
		return nil, ErrSessionExpired
	}
	if !withinSkew(now, credentials.Timestamp, c.clockSkew) {
		return nil, ErrInvalidTimestamp
	}
	if len(credentials.Nonce) < MinNonceBytes || len(credentials.Nonce) > MaxNonceBytes {
		return nil, ErrInvalidNonce
	}
	if len(credentials.Signature) != ed448.SignatureSize {
		return nil, ErrInvalidSignature
	}

	message := RequestSignatureMessage(
		credentials.Method,
		credentials.Path,
		credentials.Query,
		credentials.BodyHash,
		credentials.Timestamp,
		credentials.NonceText,
		credentials.SessionID,
	)
	if !ed448.Verify(ed448.PublicKey(session.EphemeralPublicKey), message, credentials.Signature, "") {
		return nil, ErrInvalidSignature
	}

	nonceText := credentials.NonceText
	if nonceText == "" {
		nonceText = shared.EncodeBase64URL(credentials.Nonce)
	}
	nonceTTL := 2*c.clockSkew + time.Minute
	consumed, err := c.repo.ConsumeNonce(ctx, session.ID, nonceText, now.Add(nonceTTL))
	if err != nil {
		return nil, err
	}
	if !consumed {
		return nil, ErrNonceReplay
	}
	return session, nil
}

func (c *UseCase) Logout(ctx context.Context, sessionID string) error {
	if sessionID == "" {
		return ErrSessionNotFound
	}
	return c.repo.RevokeSession(ctx, sessionID, c.now().UTC())
}

func withinSkew(now time.Time, timestamp int64, skew time.Duration) bool {
	delta := now.Unix() - timestamp
	if delta < 0 {
		delta = -delta
	}
	return time.Duration(delta)*time.Second <= skew
}

func cloneBytes(data []byte) []byte {
	cp := make([]byte, len(data))
	copy(cp, data)
	return cp
}
