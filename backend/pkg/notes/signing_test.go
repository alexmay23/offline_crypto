package notes

import (
	"bytes"
	"crypto/ed25519"
	"encoding/hex"
	"testing"

	"github.com/xssnick/tonutils-go/address"
	"github.com/xssnick/tonutils-go/tvm/cell"
)

func testAddress(t *testing.T, raw string) *address.Address {
	t.Helper()
	addr, err := address.ParseRawAddr(raw)
	if err != nil {
		t.Fatalf("parse address: %v", err)
	}
	return addr
}

func TestBuildIssuePayloadMatchesTolkLayout(t *testing.T) {
	master := testAddress(t, "0:1111111111111111111111111111111111111111111111111111111111111111")
	walletCode := cell.BeginCell().MustStoreUInt(0xdeadbeef, 32).EndCell()

	payload, err := BuildIssuePayload(1, 1700000000, 3600, 100000000, master, walletCode)
	if err != nil {
		t.Fatalf("BuildIssuePayload: %v", err)
	}
	const expectedHash = "60ad813ae669a7350989205ae6a5866cc5468c664090dd9022664a92e72431fa"
	if got := hex.EncodeToString(payload.Hash()); got != expectedHash {
		t.Fatalf("payload hash = %s, want %s", got, expectedHash)
	}
}

func TestBuildInitialNoteMatchesTolkLayout(t *testing.T) {
	addr := testAddress(t, "0:2222222222222222222222222222222222222222222222222222222222222222")
	initial := BuildInitialNote(addr)
	const expectedHash = "1a1511961221c7f7e69d71d4fb48b24cbb418353cebe82806893dcef82f372d2"
	if got := hex.EncodeToString(initial.Hash()); got != expectedHash {
		t.Fatalf("initial note hash = %s, want %s", got, expectedHash)
	}
}

func TestBuildIssueRequestSignsContractPayload(t *testing.T) {
	pub, priv, err := ed25519.GenerateKey(nil)
	if err != nil {
		t.Fatalf("generate key: %v", err)
	}
	master := testAddress(t, "0:1111111111111111111111111111111111111111111111111111111111111111")
	walletCode := cell.BeginCell().MustStoreUInt(0xdeadbeef, 32).EndCell()
	payload, err := BuildIssuePayload(42, 1700000000, 3600, 100000000, master, walletCode)
	if err != nil {
		t.Fatalf("BuildIssuePayload: %v", err)
	}
	domain := cell.BeginCell().MustStoreUInt(0x0ff11e, 32).EndCell()

	request, err := BuildIssueRequest(payload, domain, priv)
	if err != nil {
		t.Fatalf("BuildIssueRequest: %v", err)
	}

	// Make sure BOC round-trip preserves the exact request cell.
	parsed, err := cell.FromBOC(request.ToBOC())
	if err != nil {
		t.Fatalf("FromBOC: %v", err)
	}
	if !bytes.Equal(parsed.Hash(), request.Hash()) {
		t.Fatalf("request changed after BOC round-trip")
	}

	slice, err := parsed.BeginParse()
	if err != nil {
		t.Fatalf("BeginParse: %v", err)
	}
	op, err := slice.LoadUInt(32)
	if err != nil || op != IssueNoteOp {
		t.Fatalf("opcode = %#x, err = %v", op, err)
	}
	signature, err := slice.LoadSlice(512)
	if err != nil || len(signature) != 64 {
		t.Fatalf("signature length = %d, err = %v", len(signature), err)
	}
	payloadRef, err := slice.LoadRefCell()
	if err != nil {
		t.Fatalf("payload ref: %v", err)
	}
	if !bytes.Equal(payloadRef.Hash(), payload.Hash()) {
		t.Fatalf("payload ref does not match payload")
	}

	signedCell := cell.BeginCell().MustStoreRef(domain).MustStoreRef(payload).EndCell()
	if !ed25519.Verify(pub, signedCell.Hash(), signature) {
		t.Fatalf("signature does not verify over signedCell.hash()")
	}
}

func TestBuildRootSignedNoteSignsInitialNoteForHolder(t *testing.T) {
	_, authorityPriv, err := ed25519.GenerateKey(nil)
	if err != nil {
		t.Fatalf("generate authority key: %v", err)
	}
	holderPub, _, err := ed25519.GenerateKey(nil)
	if err != nil {
		t.Fatalf("generate holder key: %v", err)
	}
	noteAddr := testAddress(t, "0:2222222222222222222222222222222222222222222222222222222222222222")

	root, err := BuildRootSignedNote(noteAddr, holderPub, authorityPriv)
	if err != nil {
		t.Fatalf("BuildRootSignedNote: %v", err)
	}
	slice, err := root.BeginParse()
	if err != nil {
		t.Fatalf("BeginParse: %v", err)
	}
	prefix, err := slice.LoadUInt(32)
	if err != nil || prefix != NoteSignedPrefix {
		t.Fatalf("prefix = %#x, err = %v", prefix, err)
	}
	initial, err := slice.LoadRefCell()
	if err != nil {
		t.Fatalf("initial ref: %v", err)
	}
	recipient, err := slice.LoadSlice(256)
	if err != nil {
		t.Fatalf("recipient: %v", err)
	}
	signature, err := slice.LoadSlice(512)
	if err != nil {
		t.Fatalf("signature: %v", err)
	}
	if !bytes.Equal(initial.Hash(), BuildInitialNote(noteAddr).Hash()) {
		t.Fatalf("root does not wrap InitialNote")
	}
	if !bytes.Equal(recipient, holderPub) {
		t.Fatalf("recipient mismatch")
	}
	signingHash, err := CalcSignedNoteHash(initial, recipient)
	if err != nil {
		t.Fatalf("CalcSignedNoteHash: %v", err)
	}
	authorityPub := authorityPriv.Public().(ed25519.PublicKey)
	if !ed25519.Verify(authorityPub, signingHash, signature) {
		t.Fatalf("root signature does not verify")
	}
}
