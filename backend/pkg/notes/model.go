package notes

import (
	"crypto/ed25519"
	"errors"
	"time"

	"github.com/xssnick/tonutils-go/address"
	"github.com/xssnick/tonutils-go/tvm/cell"
)

const (
	IssueNoteOp          = 0x49737375
	NoteInitialPrefix    = 0x4e4f5445
	NoteSignedPrefix     = 0x5349474e
	NoteWithdrawalDomain = 0x57495448

	MinIssueValueNano uint64 = 150000000 // 0.15 TON, matches Authority.tolk

	MaxQueryShift   = 8191
	MaxQueryBit     = 1022
	QueryBitCount   = 1023 // valid bits per shift: 0..1022
	QueryShiftCount = 8192
	MaxQueryTickets = QueryShiftCount * QueryBitCount
)

var (
	ErrInvalidAmount      = errors.New("amount must be greater than zero")
	ErrInvalidJetton      = errors.New("invalid jetton master address")
	ErrUnsupportedJetton  = errors.New("jetton is not supported")
	ErrQueryIDsExhausted  = errors.New("query id space is exhausted")
	ErrTicketNotFound     = errors.New("ticket not found")
	ErrRootAlreadySigned  = errors.New("root authorization was already signed for another holder or note")
	ErrInvalidHolderKey   = errors.New("holder public key must be 32 bytes")
	ErrInvalidNoteAddress = errors.New("invalid note address")
	ErrNoteNotIssued      = errors.New("note is not deployed yet")
	ErrNoteMismatch       = errors.New("on-chain note does not match the ticket")
	ErrNoteNotActive      = errors.New("note cannot accept a root authorization in its current state")
	ErrNoteNotFound       = errors.New("note not found")
	ErrInvalidNoteData    = errors.New("invalid note storage data")
	ErrChainUnavailable   = errors.New("TON chain is unavailable")
)

type JettonConfig struct {
	Symbol         string
	MasterAddress  *address.Address
	MasterRaw      string
	WalletCode     *cell.Cell
	WalletCodeHash []byte
}

type Config struct {
	AuthorityAddress    *address.Address
	AuthorityPrivateKey ed25519.PrivateKey
	Domain              *cell.Cell
	Timeout             uint32
	NoteCodeHash        []byte
	Jettons             map[string]JettonConfig
}

type Ticket struct {
	ID                   string
	UserID               string
	QueryID              uint64
	CreatedAt            int64
	Timeout              uint32
	ExpiresAt            time.Time
	Amount               uint64
	JettonMaster         string
	JettonWalletCodeHash []byte
	IssueRequestBOC      []byte
	Root                 *RootAuthorization
}

type RootAuthorization struct {
	NoteAddress     string
	HolderPublicKey []byte
	SignedNoteBOC   []byte
	SignedAt        time.Time
}

type IssueInput struct {
	UserID       string
	Amount       uint64
	JettonMaster string
}

type RootInput struct {
	UserID          string
	TicketID        string
	NoteAddress     string
	HolderPublicKey []byte
}

type NoteState struct {
	CodeHash             []byte
	Issuer               string
	Number               uint32
	IssuerPublicKey      []byte
	Amount               uint64
	Funded               uint64
	JettonMaster         string
	JettonWalletCodeHash []byte
	State                uint64
}
