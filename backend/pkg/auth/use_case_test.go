package auth

import (
	"bytes"
	"context"
	"errors"
	"testing"
	"time"

	"github.com/cloudflare/circl/sign/ed448"
	"github.com/cloudflare/circl/sign/mldsa/mldsa65"

	"offline/backend/shared"
	"offline/backend/shared/testsupport"
)

type authFixture struct {
	uc         *UseCase
	repo       *MongoRepository
	now        time.Time
	sessionTTL time.Duration
	clockSkew  time.Duration
	masterPub  []byte
	masterPriv *mldsa65.PrivateKey
	ephPub     ed448.PublicKey
	ephPriv    ed448.PrivateKey
}

func newAuthFixture(t *testing.T) *authFixture {
	t.Helper()
	db := testsupport.NewTestDatabase(t)
	repo := NewMongoRepository(db)
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	if err := repo.EnsureIndexes(ctx); err != nil {
		t.Fatalf("EnsureIndexes: %v", err)
	}

	f := &authFixture{
		repo:       repo,
		now:        time.Date(2026, 5, 6, 7, 8, 9, 0, time.UTC),
		sessionTTL: 14 * 24 * time.Hour,
		clockSkew:  5 * time.Minute,
	}
	f.uc = NewUseCase(repo, f.sessionTTL, f.clockSkew, func() time.Time { return f.now })

	masterPub, masterPriv, err := mldsa65.GenerateKey(nil)
	if err != nil {
		t.Fatalf("generate ML-DSA-65 key: %v", err)
	}
	var packed [mldsa65.PublicKeySize]byte
	masterPub.Pack(&packed)
	f.masterPub = append([]byte(nil), packed[:]...)
	f.masterPriv = masterPriv

	ephPub, ephPriv, err := ed448.GenerateKey(nil)
	if err != nil {
		t.Fatalf("generate Ed448 key: %v", err)
	}
	f.ephPub = ephPub
	f.ephPriv = ephPriv
	return f
}

func signMLDSA65(t *testing.T, key *mldsa65.PrivateKey, message []byte) []byte {
	t.Helper()
	signature := make([]byte, mldsa65.SignatureSize)
	if err := mldsa65.SignTo(key, message, nil, false, signature); err != nil {
		t.Fatalf("sign ML-DSA-65: %v", err)
	}
	return signature
}

func (f *authFixture) loginInput(t *testing.T) LoginInput {
	t.Helper()
	nonce := bytes.Repeat([]byte{0x11}, 16)
	certificate := signMLDSA65(t, f.masterPriv, EphemeralCertificateMessage(f.masterPub, f.ephPub))
	proofMessage := LoginProofMessage(f.masterPub, f.ephPub, f.now.Unix(), nonce)
	proof := ed448.Sign(f.ephPriv, proofMessage, "")
	return LoginInput{
		MasterPublicKey:      append([]byte(nil), f.masterPub...),
		EphemeralPublicKey:   append([]byte(nil), f.ephPub...),
		EphemeralCertificate: certificate,
		OwnershipSignature:   proof,
		Timestamp:            f.now.Unix(),
		Nonce:                nonce,
	}
}

func (f *authFixture) login(t *testing.T) *Session {
	t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	session, err := f.uc.Login(ctx, f.loginInput(t))
	if err != nil {
		t.Fatalf("Login: %v", err)
	}
	return session
}

func signedCredentials(t *testing.T, ephPriv ed448.PrivateKey, sessionID, method, path, query string, body []byte, timestamp int64, nonce []byte) RequestCredentials {
	t.Helper()
	nonceText := shared.EncodeBase64URL(nonce)
	bodyHash := shared.SHA256Hex(body)
	message := RequestSignatureMessage(method, path, query, bodyHash, timestamp, nonceText, sessionID)
	signature := ed448.Sign(ephPriv, message, "")
	return RequestCredentials{
		SessionID: sessionID,
		Method:    method,
		Path:      path,
		Query:     query,
		BodyHash:  bodyHash,
		Timestamp: timestamp,
		Nonce:     nonce,
		NonceText: nonceText,
		Signature: signature,
	}
}

func (f *authFixture) credentials(t *testing.T, sessionID string, nonce byte) RequestCredentials {
	t.Helper()
	return signedCredentials(
		t,
		f.ephPriv,
		sessionID,
		"POST",
		"/v1/notes/issue",
		"x=1",
		[]byte(`{"amount":100}`),
		f.now.Unix(),
		bytes.Repeat([]byte{nonce}, 16),
	)
}

func TestAuthUseCaseLoginCreatesSessionAndValidatesInput(t *testing.T) {
	f := newAuthFixture(t)
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()

	session := f.login(t)
	if session.ID == "" {
		t.Fatalf("empty session id")
	}
	if session.UserID != shared.EncodeBase64URL(f.masterPub) {
		t.Fatalf("user id = %q", session.UserID)
	}
	if !session.CreatedAt.Equal(f.now) || !session.ExpiresAt.Equal(f.now.Add(f.sessionTTL)) {
		t.Fatalf("session times = %v .. %v", session.CreatedAt, session.ExpiresAt)
	}
	if !bytes.Equal(session.MasterPublicKey, f.masterPub) || !bytes.Equal(session.EphemeralPublicKey, f.ephPub) {
		t.Fatalf("session keys mismatch")
	}

	stored, err := f.repo.GetSession(ctx, session.ID)
	if err != nil {
		t.Fatalf("GetSession: %v", err)
	}
	if stored.UserID != session.UserID || !stored.ExpiresAt.Equal(session.ExpiresAt) {
		t.Fatalf("stored session = %+v", stored)
	}

	valid := f.loginInput(t)
	cases := []struct {
		name   string
		mutate func(*LoginInput)
		want   error
	}{
		{"bad master key size", func(in *LoginInput) { in.MasterPublicKey = in.MasterPublicKey[:10] }, ErrInvalidKey},
		{"bad ephemeral key size", func(in *LoginInput) { in.EphemeralPublicKey = in.EphemeralPublicKey[:10] }, ErrInvalidKey},
		{"bad certificate size", func(in *LoginInput) { in.EphemeralCertificate = in.EphemeralCertificate[:10] }, ErrInvalidCertificate},
		{"bad proof size", func(in *LoginInput) { in.OwnershipSignature = in.OwnershipSignature[:10] }, ErrInvalidProof},
		{"short nonce", func(in *LoginInput) { in.Nonce = in.Nonce[:MinNonceBytes-1] }, ErrInvalidNonce},
		{"long nonce", func(in *LoginInput) { in.Nonce = make([]byte, MaxNonceBytes+1) }, ErrInvalidNonce},
		{"old timestamp", func(in *LoginInput) { in.Timestamp = f.now.Add(-f.clockSkew - time.Second).Unix() }, ErrInvalidTimestamp},
		{"future timestamp", func(in *LoginInput) { in.Timestamp = f.now.Add(f.clockSkew + time.Second).Unix() }, ErrInvalidTimestamp},
		{"tampered certificate", func(in *LoginInput) {
			in.EphemeralCertificate = append([]byte(nil), in.EphemeralCertificate...)
			in.EphemeralCertificate[0] ^= 0x01
		}, ErrInvalidCertificate},
		{"certificate from another master", func(in *LoginInput) {
			otherPub, _, err := mldsa65.GenerateKey(nil)
			if err != nil {
				t.Fatalf("generate second master key: %v", err)
			}
			var packed [mldsa65.PublicKeySize]byte
			otherPub.Pack(&packed)
			in.EphemeralCertificate = signMLDSA65(t, f.masterPriv, EphemeralCertificateMessage(packed[:], in.EphemeralPublicKey))
		}, ErrInvalidCertificate},
		{"proof from another ephemeral key", func(in *LoginInput) {
			_, otherPriv, err := ed448.GenerateKey(nil)
			if err != nil {
				t.Fatalf("generate second ephemeral key: %v", err)
			}
			proofMessage := LoginProofMessage(in.MasterPublicKey, in.EphemeralPublicKey, in.Timestamp, in.Nonce)
			in.OwnershipSignature = ed448.Sign(otherPriv, proofMessage, "")
		}, ErrInvalidProof},
		{"proof with different nonce", func(in *LoginInput) {
			in.Nonce = append([]byte(nil), in.Nonce...)
			in.Nonce[0] ^= 0x02
		}, ErrInvalidProof},
		{"tampered proof", func(in *LoginInput) {
			in.OwnershipSignature = append([]byte(nil), in.OwnershipSignature...)
			in.OwnershipSignature[0] ^= 0x01
		}, ErrInvalidProof},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			input := cloneLoginInput(valid)
			tc.mutate(&input)
			if _, err := f.uc.Login(ctx, input); !errors.Is(err, tc.want) {
				t.Fatalf("Login err = %v, want %v", err, tc.want)
			}
		})
	}

	// Login timestamp exactly at the skew boundary is accepted.
	boundary := cloneLoginInput(valid)
	boundary.Timestamp = f.now.Add(f.clockSkew).Unix()
	proofMessage := LoginProofMessage(boundary.MasterPublicKey, boundary.EphemeralPublicKey, boundary.Timestamp, boundary.Nonce)
	boundary.OwnershipSignature = ed448.Sign(f.ephPriv, proofMessage, "")
	if _, err := f.uc.Login(ctx, boundary); err != nil {
		t.Fatalf("Login at skew boundary: %v", err)
	}
}

func cloneLoginInput(in LoginInput) LoginInput {
	out := in
	out.MasterPublicKey = append([]byte(nil), in.MasterPublicKey...)
	out.EphemeralPublicKey = append([]byte(nil), in.EphemeralPublicKey...)
	out.EphemeralCertificate = append([]byte(nil), in.EphemeralCertificate...)
	out.OwnershipSignature = append([]byte(nil), in.OwnershipSignature...)
	out.Nonce = append([]byte(nil), in.Nonce...)
	return out
}

func TestAuthUseCaseAuthenticateRequestVerifiesSignatureAndReplay(t *testing.T) {
	f := newAuthFixture(t)
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()

	session := f.login(t)
	creds := f.credentials(t, session.ID, 0x21)
	got, err := f.uc.AuthenticateRequest(ctx, creds)
	if err != nil {
		t.Fatalf("AuthenticateRequest: %v", err)
	}
	if got.ID != session.ID || got.UserID != session.UserID {
		t.Fatalf("returned session = %+v", got)
	}
	if _, err := f.uc.AuthenticateRequest(ctx, creds); !errors.Is(err, ErrNonceReplay) {
		t.Fatalf("replayed request err = %v, want ErrNonceReplay", err)
	}

	// A new nonce succeeds.
	fresh := f.credentials(t, session.ID, 0x22)
	if _, err := f.uc.AuthenticateRequest(ctx, fresh); err != nil {
		t.Fatalf("fresh AuthenticateRequest: %v", err)
	}

	// Each signed field is bound into the signature.
	mutations := []struct {
		name   string
		mutate func(*RequestCredentials)
		want   error
	}{
		{"session id", func(c *RequestCredentials) { c.SessionID = session.ID + "x" }, ErrSessionNotFound},
		{"method", func(c *RequestCredentials) { c.Method = "GET" }, ErrInvalidSignature},
		{"path", func(c *RequestCredentials) { c.Path = "/v1/notes/other" }, ErrInvalidSignature},
		{"query", func(c *RequestCredentials) { c.Query = "x=2" }, ErrInvalidSignature},
		{"body hash", func(c *RequestCredentials) { c.BodyHash = shared.SHA256Hex([]byte("other")) }, ErrInvalidSignature},
		{"timestamp", func(c *RequestCredentials) { c.Timestamp++ }, ErrInvalidSignature},
		{"nonce", func(c *RequestCredentials) {
			c.Nonce = bytes.Repeat([]byte{0x99}, 16)
			c.NonceText = shared.EncodeBase64URL(c.Nonce)
		}, ErrInvalidSignature},
		{"signature tampered", func(c *RequestCredentials) { c.Signature[0] ^= 0x01 }, ErrInvalidSignature},
	}
	for _, tc := range mutations {
		t.Run(tc.name, func(t *testing.T) {
			input := signedCredentials(
				t,
				f.ephPriv,
				session.ID,
				"POST",
				"/v1/notes/root/abc",
				"q=1",
				[]byte(`{"note_address":"x"}`),
				f.now.Unix(),
				bytes.Repeat([]byte{tcNonce(tc.name)}, 16),
			)
			tc.mutate(&input)
			if _, err := f.uc.AuthenticateRequest(ctx, input); !errors.Is(err, tc.want) {
				t.Fatalf("AuthenticateRequest err = %v, want %v", err, tc.want)
			}
		})
	}

	if _, err := f.uc.AuthenticateRequest(ctx, RequestCredentials{}); !errors.Is(err, ErrSessionNotFound) {
		t.Fatalf("empty session err = %v, want ErrSessionNotFound", err)
	}
	unknown := f.credentials(t, "missing-session", 0x31)
	if _, err := f.uc.AuthenticateRequest(ctx, unknown); !errors.Is(err, ErrSessionNotFound) {
		t.Fatalf("unknown session err = %v, want ErrSessionNotFound", err)
	}

	// Timestamp outside skew is rejected before replay state is recorded.
	outside := signedCredentials(
		t,
		f.ephPriv,
		session.ID,
		"POST",
		"/v1/notes/issue",
		"",
		nil,
		f.now.Add(-f.clockSkew-time.Second).Unix(),
		bytes.Repeat([]byte{0x41}, 16),
	)
	if _, err := f.uc.AuthenticateRequest(ctx, outside); !errors.Is(err, ErrInvalidTimestamp) {
		t.Fatalf("old timestamp err = %v, want ErrInvalidTimestamp", err)
	}

	// Nonce length is validated even when signature length is valid.
	shortNonce := f.credentials(t, session.ID, 0x42)
	shortNonce.Nonce = shortNonce.Nonce[:MinNonceBytes-1]
	shortNonce.NonceText = shared.EncodeBase64URL(shortNonce.Nonce)
	if _, err := f.uc.AuthenticateRequest(ctx, shortNonce); !errors.Is(err, ErrInvalidNonce) {
		t.Fatalf("short nonce err = %v, want ErrInvalidNonce", err)
	}

	badSigSize := f.credentials(t, session.ID, 0x43)
	badSigSize.Signature = badSigSize.Signature[:10]
	if _, err := f.uc.AuthenticateRequest(ctx, badSigSize); !errors.Is(err, ErrInvalidSignature) {
		t.Fatalf("bad signature size err = %v, want ErrInvalidSignature", err)
	}

	// An Ed448 signature from a different ephemeral key does not verify.
	_, otherPriv, err := ed448.GenerateKey(nil)
	if err != nil {
		t.Fatalf("generate other ephemeral key: %v", err)
	}
	otherKeyCreds := signedCredentials(
		t,
		otherPriv,
		session.ID,
		"POST",
		"/v1/notes/issue",
		"",
		nil,
		f.now.Unix(),
		bytes.Repeat([]byte{0x44}, 16),
	)
	if _, err := f.uc.AuthenticateRequest(ctx, otherKeyCreds); !errors.Is(err, ErrInvalidSignature) {
		t.Fatalf("other ephemeral key err = %v, want ErrInvalidSignature", err)
	}
}

func tcNonce(name string) byte {
	var sum byte
	for i := 0; i < len(name); i++ {
		sum += name[i]
	}
	return sum
}

func TestAuthUseCaseSessionExpiryAndLogout(t *testing.T) {
	f := newAuthFixture(t)
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()

	session := f.login(t)

	// Just before expiry the session works.
	f.now = session.ExpiresAt.Add(-time.Second)
	if _, err := f.uc.AuthenticateRequest(ctx, f.credentials(t, session.ID, 0x51)); err != nil {
		t.Fatalf("AuthenticateRequest before expiry: %v", err)
	}

	// At expiry it is rejected with the dedicated error used for refresh.
	f.now = session.ExpiresAt
	expired := f.credentials(t, session.ID, 0x52)
	if _, err := f.uc.AuthenticateRequest(ctx, expired); !errors.Is(err, ErrSessionExpired) {
		t.Fatalf("expired session err = %v, want ErrSessionExpired", err)
	}

	// A fresh login creates a new valid session.
	fresh := f.login(t)
	if _, err := f.uc.AuthenticateRequest(ctx, f.credentials(t, fresh.ID, 0x53)); err != nil {
		t.Fatalf("AuthenticateRequest fresh session: %v", err)
	}

	if err := f.uc.Logout(ctx, ""); !errors.Is(err, ErrSessionNotFound) {
		t.Fatalf("Logout empty err = %v, want ErrSessionNotFound", err)
	}
	if err := f.uc.Logout(ctx, "missing"); !errors.Is(err, ErrSessionNotFound) {
		t.Fatalf("Logout missing err = %v, want ErrSessionNotFound", err)
	}
	if err := f.uc.Logout(ctx, fresh.ID); err != nil {
		t.Fatalf("Logout: %v", err)
	}
	if _, err := f.uc.AuthenticateRequest(ctx, f.credentials(t, fresh.ID, 0x54)); !errors.Is(err, ErrSessionRevoked) {
		t.Fatalf("revoked session err = %v, want ErrSessionRevoked", err)
	}
}
