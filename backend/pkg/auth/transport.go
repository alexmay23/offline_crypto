package auth

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"io"
	"log"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/techpro-studio/gohttplib"

	"offline/backend/shared"
)

const (
	headerAuthorization = "Authorization"
	headerTimestamp     = "X-Timestamp"
	headerNonce         = "X-Nonce"
	headerSignature     = "X-Signature"
)

type AuthUseCase interface {
	Login(ctx context.Context, input LoginInput) (*Session, error)
	AuthenticateRequest(ctx context.Context, credentials RequestCredentials) (*Session, error)
	Logout(ctx context.Context, sessionID string) error
}

type Transport struct {
	useCase      AuthUseCase
	maxBodyBytes int64
}

func NewTransport(useCase AuthUseCase, maxBodyBytes int64) *Transport {
	if maxBodyBytes <= 0 {
		maxBodyBytes = 1 << 20
	}
	return &Transport{
		useCase:      useCase,
		maxBodyBytes: maxBodyBytes,
	}
}

type LoginDTO struct {
	MasterPublicKey      string `json:"master_public_key"`
	EphemeralPublicKey   string `json:"ephemeral_public_key"`
	EphemeralCertificate string `json:"ephemeral_certificate"`
	OwnershipSignature   string `json:"ownership_signature"`
	Timestamp            int64  `json:"timestamp"`
	Nonce                string `json:"nonce"`
}

type LoginResponseDTO struct {
	SessionID string `json:"session_id"`
	UserID    string `json:"user_id"`
	ExpiresAt string `json:"expires_at"`
}

type LogoutResponseDTO struct {
	OK bool `json:"ok"`
}

func ParseLoginDTO(r *http.Request, maxBodyBytes int64) (LoginInput, error) {
	var dto LoginDTO
	if err := shared.DecodeJSONBody(r, maxBodyBytes, &dto); err != nil {
		return LoginInput{}, err
	}

	masterPublicKey, err := shared.DecodeBase64URL(dto.MasterPublicKey)
	if err != nil {
		return LoginInput{}, err
	}
	ephemeralPublicKey, err := shared.DecodeBase64URL(dto.EphemeralPublicKey)
	if err != nil {
		return LoginInput{}, err
	}
	ephemeralCertificate, err := shared.DecodeBase64URL(dto.EphemeralCertificate)
	if err != nil {
		return LoginInput{}, err
	}
	ownershipSignature, err := shared.DecodeBase64URL(dto.OwnershipSignature)
	if err != nil {
		return LoginInput{}, err
	}
	nonce, err := shared.DecodeBase64URL(dto.Nonce)
	if err != nil {
		return LoginInput{}, err
	}

	return LoginInput{
		MasterPublicKey:      masterPublicKey,
		EphemeralPublicKey:   ephemeralPublicKey,
		EphemeralCertificate: ephemeralCertificate,
		OwnershipSignature:   ownershipSignature,
		Timestamp:            dto.Timestamp,
		Nonce:                nonce,
	}, nil
}

func (t *Transport) Login(w http.ResponseWriter, r *http.Request) {
	t.login(w, r)
}

// Refresh is intentionally the same operation as Login: the client re-signs
// its ephemeral key (or a new ephemeral key) with the long-term ML-DSA-65 key.
func (t *Transport) Refresh(w http.ResponseWriter, r *http.Request) {
	t.login(w, r)
}

func (t *Transport) login(w http.ResponseWriter, r *http.Request) {
	input, err := ParseLoginDTO(r, t.maxBodyBytes)
	if err != nil {
		writeError(w, err)
		return
	}
	session, err := t.useCase.Login(r.Context(), input)
	if err != nil {
		writeError(w, err)
		return
	}
	gohttplib.WriteJson(w, LoginResponseDTO{
		SessionID: session.ID,
		UserID:    session.UserID,
		ExpiresAt: session.ExpiresAt.UTC().Format(time.RFC3339),
	}, http.StatusOK)
}

func (t *Transport) Logout(w http.ResponseWriter, r *http.Request) {
	session, ok := SessionFromContext(r.Context())
	if !ok {
		writeError(w, ErrSessionNotFound)
		return
	}
	if err := t.useCase.Logout(r.Context(), session.ID); err != nil {
		writeError(w, err)
		return
	}
	gohttplib.WriteJson(w, LogoutResponseDTO{OK: true}, http.StatusOK)
}

// RequireAuth verifies the session, timestamp, nonce and Ed448 request signature.
// It reads and restores the request body so downstream handlers can decode it.
func (t *Transport) RequireAuth(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		body, err := shared.ReadLimitedBody(r, t.maxBodyBytes)
		if err != nil {
			writeError(w, err)
			return
		}
		r.Body = io.NopCloser(bytes.NewReader(body))

		credentials, err := parseRequestCredentials(r, body)
		if err != nil {
			writeError(w, err)
			return
		}
		session, err := t.useCase.AuthenticateRequest(r.Context(), credentials)
		if err != nil {
			writeError(w, err)
			return
		}
		next.ServeHTTP(w, r.WithContext(WithSession(r.Context(), session)))
	})
}

func parseRequestCredentials(r *http.Request, body []byte) (RequestCredentials, error) {
	sessionID, ok := parseBearerToken(r.Header.Get(headerAuthorization))
	if !ok {
		return RequestCredentials{}, ErrSessionNotFound
	}
	timestampText := strings.TrimSpace(r.Header.Get(headerTimestamp))
	if timestampText == "" {
		return RequestCredentials{}, ErrInvalidTimestamp
	}
	timestamp, err := strconv.ParseInt(timestampText, 10, 64)
	if err != nil {
		return RequestCredentials{}, ErrInvalidTimestamp
	}
	nonceText := r.Header.Get(headerNonce)
	nonce, err := shared.DecodeBase64URL(nonceText)
	if err != nil {
		return RequestCredentials{}, ErrInvalidNonce
	}
	signatureText := r.Header.Get(headerSignature)
	signature, err := shared.DecodeBase64URL(signatureText)
	if err != nil {
		return RequestCredentials{}, ErrInvalidSignature
	}
	bodySum := sha256.Sum256(body)
	bodyHash := hex.EncodeToString(bodySum[:])

	return RequestCredentials{
		SessionID: sessionID,
		Method:    r.Method,
		Path:      r.URL.Path,
		Query:     r.URL.RawQuery,
		BodyHash:  bodyHash,
		Timestamp: timestamp,
		Nonce:     nonce,
		NonceText: nonceText,
		Signature: signature,
	}, nil
}

func parseBearerToken(value string) (string, bool) {
	parts := strings.SplitN(strings.TrimSpace(value), " ", 2)
	if len(parts) != 2 || !strings.EqualFold(parts[0], "Bearer") {
		return "", false
	}
	token := strings.TrimSpace(parts[1])
	if token == "" {
		return "", false
	}
	return token, true
}

type sessionContextKey struct{}

func WithSession(ctx context.Context, session *Session) context.Context {
	return context.WithValue(ctx, sessionContextKey{}, session)
}

func SessionFromContext(ctx context.Context) (*Session, bool) {
	session, ok := ctx.Value(sessionContextKey{}).(*Session)
	return session, ok && session != nil
}

func writeError(w http.ResponseWriter, err error) {
	serverError := convertError(err)
	serverError.Write(w)
}

func convertError(err error) *gohttplib.ServerError {
	switch {
	case errors.Is(err, shared.ErrBodyTooLarge):
		return gohttplib.NewServerError(http.StatusRequestEntityTooLarge, "VALIDATION.BODY_TOO_LARGE", "request body is too large", "body_too_large", nil)
	case errors.Is(err, shared.ErrInvalidJSON):
		return gohttplib.NewServerError(http.StatusBadRequest, "VALIDATION.INVALID_BODY", "invalid JSON body", "invalid_body", nil)
	case errors.Is(err, shared.ErrInvalidBase64URL):
		return gohttplib.NewServerError(http.StatusBadRequest, "VALIDATION.INVALID_ENCODING", "invalid base64url encoding", "invalid_encoding", nil)
	case errors.Is(err, ErrInvalidKey):
		return gohttplib.NewServerError(http.StatusUnauthorized, "UNAUTHORIZED.INVALID_KEY", err.Error(), "invalid_key", nil)
	case errors.Is(err, ErrInvalidCertificate):
		return gohttplib.NewServerError(http.StatusUnauthorized, "UNAUTHORIZED.INVALID_CERTIFICATE", "invalid ephemeral key certificate", "invalid_certificate", nil)
	case errors.Is(err, ErrInvalidProof):
		return gohttplib.NewServerError(http.StatusUnauthorized, "UNAUTHORIZED.INVALID_PROOF", "invalid ownership proof", "invalid_proof", nil)
	case errors.Is(err, ErrInvalidTimestamp):
		return gohttplib.NewServerError(http.StatusUnauthorized, "UNAUTHORIZED.INVALID_TIMESTAMP", "timestamp is outside the allowed window", "invalid_timestamp", nil)
	case errors.Is(err, ErrInvalidNonce):
		return gohttplib.NewServerError(http.StatusUnauthorized, "UNAUTHORIZED.INVALID_NONCE", "invalid nonce", "invalid_nonce", nil)
	case errors.Is(err, ErrInvalidSignature):
		return gohttplib.NewServerError(http.StatusUnauthorized, "UNAUTHORIZED.INVALID_SIGNATURE", "invalid request signature", "invalid_signature", nil)
	case errors.Is(err, ErrSessionNotFound):
		return gohttplib.NewServerError(http.StatusUnauthorized, "UNAUTHORIZED.SESSION_NOT_FOUND", "session not found or missing credentials", "session_not_found", nil)
	case errors.Is(err, ErrSessionExpired):
		return gohttplib.NewServerError(http.StatusUnauthorized, "UNAUTHORIZED.SESSION_EXPIRED", "session has expired", "session_expired", nil)
	case errors.Is(err, ErrSessionRevoked):
		return gohttplib.NewServerError(http.StatusUnauthorized, "UNAUTHORIZED.SESSION_REVOKED", "session has been revoked", "session_revoked", nil)
	case errors.Is(err, ErrNonceReplay):
		return gohttplib.NewServerError(http.StatusUnauthorized, "UNAUTHORIZED.NONCE_REPLAY", "request nonce was already used", "nonce_replay", nil)
	default:
		log.Printf("auth: internal error: %v", err)
		return gohttplib.NewServerError(http.StatusInternalServerError, "INTERNAL", "internal server error", "internal", nil)
	}
}
