package shared

import (
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"fmt"
	"strings"
)

var (
	ErrInvalidBase64URL = errors.New("invalid base64url encoding")
	ErrInvalidLength    = errors.New("invalid length")
)

// EncodeBase64URL encodes bytes as unpadded base64url.
// All binary values in the HTTP API use this encoding.
func EncodeBase64URL(data []byte) string {
	return base64.RawURLEncoding.EncodeToString(data)
}

// DecodeBase64URL decodes strict unpadded base64url.
func DecodeBase64URL(value string) ([]byte, error) {
	if value == "" {
		return nil, fmt.Errorf("%w: empty value", ErrInvalidBase64URL)
	}
	if strings.ContainsAny(value, "= \t\r\n") {
		return nil, fmt.Errorf("%w: padding and whitespace are not allowed", ErrInvalidBase64URL)
	}
	data, err := base64.RawURLEncoding.DecodeString(value)
	if err != nil {
		return nil, fmt.Errorf("%w: %v", ErrInvalidBase64URL, err)
	}
	return data, nil
}

// DecodeBase64Flexible decodes standard or URL-safe base64, with or without
// padding. It is intended for configuration values and BOCs, not HTTP API input.
func DecodeBase64Flexible(value string) ([]byte, error) {
	value = strings.TrimSpace(value)
	if value == "" {
		return nil, fmt.Errorf("%w: empty value", ErrInvalidBase64URL)
	}
	encodings := []*base64.Encoding{
		base64.RawURLEncoding,
		base64.URLEncoding,
		base64.RawStdEncoding,
		base64.StdEncoding,
	}
	for _, encoding := range encodings {
		if data, err := encoding.DecodeString(value); err == nil {
			return data, nil
		}
	}
	return nil, ErrInvalidBase64URL
}

func DecodeHex(value string) ([]byte, error) {
	value = strings.TrimPrefix(strings.TrimSpace(value), "0x")
	data, err := hex.DecodeString(value)
	if err != nil {
		return nil, err
	}
	return data, nil
}

func SHA256Hex(data []byte) string {
	sum := sha256.Sum256(data)
	return hex.EncodeToString(sum[:])
}

// RandomToken returns n cryptographically random bytes encoded as unpadded base64url.
func RandomToken(n int) (string, error) {
	if n <= 0 {
		return "", ErrInvalidLength
	}
	buf := make([]byte, n)
	if _, err := rand.Read(buf); err != nil {
		return "", err
	}
	return EncodeBase64URL(buf), nil
}
