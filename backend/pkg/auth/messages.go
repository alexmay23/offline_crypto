package auth

import (
	"fmt"
	"strconv"

	"offline/backend/shared"
)

// Canonical messages are deliberately plain ASCII/UTF-8 so the Flutter client
// and firmware can construct exactly the same bytes.

// EphemeralCertificateMessage is signed with ML-DSA-65 by the long-term master key.
func EphemeralCertificateMessage(masterPublicKey, ephemeralPublicKey []byte) []byte {
	return []byte(fmt.Sprintf(
		"EPHEMERAL_CERT_V1|%s|%s",
		shared.EncodeBase64URL(masterPublicKey),
		shared.EncodeBase64URL(ephemeralPublicKey),
	))
}

// LoginProofMessage is signed with Ed448 by the ephemeral key to prove possession.
func LoginProofMessage(masterPublicKey, ephemeralPublicKey []byte, timestamp int64, nonce []byte) []byte {
	return []byte(fmt.Sprintf(
		"LOGIN_PROOF_V1|%s|%s|%d|%s",
		shared.EncodeBase64URL(masterPublicKey),
		shared.EncodeBase64URL(ephemeralPublicKey),
		timestamp,
		shared.EncodeBase64URL(nonce),
	))
}

// RequestSignatureMessage is signed with Ed448 for every authenticated request.
//
// Fields are newline-separated:
//
//	REQUEST_SIGNATURE_V1
//	<METHOD>
//	<PATH>
//	<RAW_QUERY>
//	<lowercase hex SHA-256 of raw body>
//	<unix timestamp>
//	<nonce, unpadded base64url>
//	<session id>
func RequestSignatureMessage(
	method string,
	path string,
	query string,
	bodyHashHex string,
	timestamp int64,
	nonce string,
	sessionID string,
) []byte {
	return []byte(
		"REQUEST_SIGNATURE_V1\n" +
			method + "\n" +
			path + "\n" +
			query + "\n" +
			bodyHashHex + "\n" +
			strconv.FormatInt(timestamp, 10) + "\n" +
			nonce + "\n" +
			sessionID,
	)
}
