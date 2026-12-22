package notes

import (
	"crypto/ed25519"
	"fmt"

	"github.com/xssnick/tonutils-go/address"
	"github.com/xssnick/tonutils-go/tvm/cell"
)

// BuildIssuePayload serializes Authority.IssueNote:
//
//	queryId:uint64 createdAt:uint64 timeout:uint32 amount:coins
//	jettonMaster:address walletCode:cell
func BuildIssuePayload(
	queryID uint64,
	createdAt int64,
	timeout uint32,
	amount uint64,
	jettonMaster *address.Address,
	jettonWalletCode *cell.Cell,
) (*cell.Cell, error) {
	if createdAt < 0 {
		return nil, fmt.Errorf("createdAt must not be negative")
	}
	if jettonMaster == nil || jettonWalletCode == nil {
		return nil, fmt.Errorf("jetton master and wallet code are required")
	}
	return cell.BeginCell().
		MustStoreUInt(queryID, 64).
		MustStoreUInt(uint64(createdAt), 64).
		MustStoreUInt(uint64(timeout), 32).
		MustStoreCoins(amount).
		MustStoreAddr(jettonMaster).
		MustStoreRef(jettonWalletCode).
		EndCell(), nil
}

// BuildIssueRequest signs the payload with the Authority Ed25519 key and wraps
// it into the internal message body accepted by Authority.tolk.
//
// The contract verifies Ed25519 over:
//
//	signedCell.hash(), where signedCell = domain ^ payload
//
// TVM CHKSIGNU verifies a signature over the supplied 32-byte hash directly,
// so ed25519.Sign receives the cell hash bytes without an extra prehash.
func BuildIssueRequest(payload, domain *cell.Cell, authorityPrivateKey ed25519.PrivateKey) (*cell.Cell, error) {
	if payload == nil || domain == nil {
		return nil, fmt.Errorf("payload and domain are required")
	}
	if len(authorityPrivateKey) != ed25519.PrivateKeySize {
		return nil, fmt.Errorf("invalid authority private key length")
	}
	signedCell := cell.BeginCell().
		MustStoreRef(domain).
		MustStoreRef(payload).
		EndCell()
	signature := ed25519.Sign(authorityPrivateKey, signedCell.Hash())
	return cell.BeginCell().
		MustStoreUInt(IssueNoteOp, 32).
		MustStoreSlice(signature, 512).
		MustStoreRef(payload).
		EndCell(), nil
}

func BuildInitialNote(noteAddress *address.Address) *cell.Cell {
	return cell.BeginCell().
		MustStoreUInt(NoteInitialPrefix, 32).
		MustStoreAddr(noteAddress).
		EndCell()
}

// CalcSignedNoteHash mirrors calcSignedNoteHash in contracts/types.tolk.
func CalcSignedNoteHash(data *cell.Cell, recipientPublicKey []byte) ([]byte, error) {
	if data == nil {
		return nil, fmt.Errorf("data cell is required")
	}
	if len(recipientPublicKey) != ed25519.PublicKeySize {
		return nil, ErrInvalidHolderKey
	}
	return cell.BeginCell().
		MustStoreUInt(NoteSignedPrefix, 32).
		MustStoreSlice(data.Hash(), 256).
		MustStoreSlice(recipientPublicKey, 256).
		EndCell().
		Hash(), nil
}

func BuildSignedNote(data *cell.Cell, recipientPublicKey []byte, signerPrivateKey ed25519.PrivateKey) (*cell.Cell, error) {
	if data == nil {
		return nil, fmt.Errorf("data cell is required")
	}
	if len(recipientPublicKey) != ed25519.PublicKeySize {
		return nil, ErrInvalidHolderKey
	}
	if len(signerPrivateKey) != ed25519.PrivateKeySize {
		return nil, fmt.Errorf("invalid signer private key length")
	}
	signingHash, err := CalcSignedNoteHash(data, recipientPublicKey)
	if err != nil {
		return nil, err
	}
	signature := ed25519.Sign(signerPrivateKey, signingHash)
	return cell.BeginCell().
		MustStoreUInt(NoteSignedPrefix, 32).
		MustStoreRef(data).
		MustStoreSlice(recipientPublicKey, 256).
		MustStoreSlice(signature, 512).
		EndCell(), nil
}

// BuildRootSignedNote creates the first SignedNote link: InitialNote(address)
// signed by the Authority key for the holder's Ed25519 public key.
func BuildRootSignedNote(noteAddress *address.Address, holderPublicKey []byte, authorityPrivateKey ed25519.PrivateKey) (*cell.Cell, error) {
	if noteAddress == nil {
		return nil, ErrInvalidNoteAddress
	}
	initial := BuildInitialNote(noteAddress)
	return BuildSignedNote(initial, holderPublicKey, authorityPrivateKey)
}
