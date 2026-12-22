package notes

import (
	"bytes"
	"context"
	"crypto/ed25519"
	"errors"
	"fmt"
	"time"

	"offline/backend/shared"
)

type UseCase struct {
	tickets         TicketRepository
	queryIDs        QueryIDAllocator
	chain           ChainClient
	cfg             Config
	authorityPublic ed25519.PublicKey
	now             func() time.Time
}

func NewUseCase(
	tickets TicketRepository,
	queryIDs QueryIDAllocator,
	chain ChainClient,
	cfg Config,
	now func() time.Time,
) (*UseCase, error) {
	if cfg.AuthorityAddress == nil {
		return nil, fmt.Errorf("authority address is required")
	}
	if len(cfg.AuthorityPrivateKey) != ed25519.PrivateKeySize {
		return nil, fmt.Errorf("authority private key must be %d bytes", ed25519.PrivateKeySize)
	}
	if cfg.Domain == nil {
		return nil, fmt.Errorf("authority domain cell is required")
	}
	if cfg.Timeout == 0 {
		return nil, fmt.Errorf("authority timeout must be greater than zero")
	}
	if len(cfg.NoteCodeHash) != 32 {
		return nil, fmt.Errorf("note code hash must be 32 bytes")
	}

	jettons := make(map[string]JettonConfig, len(cfg.Jettons))
	for key, jetton := range cfg.Jettons {
		master := jetton.MasterAddress
		if master == nil {
			parsed, err := shared.ParseAddress(key)
			if err != nil {
				return nil, fmt.Errorf("jetton master %q: %w", key, err)
			}
			master = parsed
		}
		if jetton.WalletCode == nil {
			return nil, fmt.Errorf("jetton %q wallet code is required", key)
		}
		raw := master.StringRaw()
		jetton.MasterAddress = master
		jetton.MasterRaw = raw
		jetton.WalletCodeHash = append([]byte(nil), jetton.WalletCode.Hash()...)
		jettons[raw] = jetton
	}
	cfg.Jettons = jettons
	if now == nil {
		now = time.Now
	}
	authorityPublic := cfg.AuthorityPrivateKey.Public().(ed25519.PublicKey)

	return &UseCase{
		tickets:         tickets,
		queryIDs:        queryIDs,
		chain:           chain,
		cfg:             cfg,
		authorityPublic: append(ed25519.PublicKey(nil), authorityPublic...),
		now:             now,
	}, nil
}

func (c *UseCase) Issue(ctx context.Context, input IssueInput) (*Ticket, error) {
	if input.Amount == 0 {
		return nil, ErrInvalidAmount
	}
	masterAddr, err := shared.ParseAddress(input.JettonMaster)
	if err != nil {
		return nil, ErrInvalidJetton
	}
	jetton, ok := c.cfg.Jettons[masterAddr.StringRaw()]
	if !ok {
		return nil, ErrUnsupportedJetton
	}

	queryID, err := c.queryIDs.NextQueryID(ctx)
	if err != nil {
		if errors.Is(err, ErrQueryIDsExhausted) {
			return nil, err
		}
		return nil, fmt.Errorf("allocate query id: %w", err)
	}

	now := c.now().UTC()
	createdAt := now.Unix()
	payload, err := BuildIssuePayload(
		queryID,
		createdAt,
		c.cfg.Timeout,
		input.Amount,
		jetton.MasterAddress,
		jetton.WalletCode,
	)
	if err != nil {
		return nil, fmt.Errorf("build issue payload: %w", err)
	}
	requestCell, err := BuildIssueRequest(payload, c.cfg.Domain, c.cfg.AuthorityPrivateKey)
	if err != nil {
		return nil, fmt.Errorf("build issue request: %w", err)
	}
	ticketID, err := shared.RandomToken(16)
	if err != nil {
		return nil, fmt.Errorf("generate ticket id: %w", err)
	}

	ticket := &Ticket{
		ID:                   ticketID,
		UserID:               input.UserID,
		QueryID:              queryID,
		CreatedAt:            createdAt,
		Timeout:              c.cfg.Timeout,
		ExpiresAt:            now.Add(time.Duration(c.cfg.Timeout) * time.Second),
		Amount:               input.Amount,
		JettonMaster:         jetton.MasterRaw,
		JettonWalletCodeHash: append([]byte(nil), jetton.WalletCodeHash...),
		IssueRequestBOC:      requestCell.ToBOC(),
	}
	if err := c.tickets.CreateTicket(ctx, ticket); err != nil {
		return nil, err
	}
	return ticket, nil
}

func (c *UseCase) Root(ctx context.Context, input RootInput) (*Ticket, error) {
	if len(input.HolderPublicKey) != ed25519.PublicKeySize {
		return nil, ErrInvalidHolderKey
	}
	noteAddr, err := shared.ParseAddress(input.NoteAddress)
	if err != nil || noteAddr.Workchain() != 0 {
		return nil, ErrInvalidNoteAddress
	}
	noteRaw := noteAddr.StringRaw()

	ticket, err := c.tickets.GetTicket(ctx, input.UserID, input.TicketID)
	if err != nil {
		return nil, err
	}
	if ticket.Root != nil {
		if ticket.Root.NoteAddress == noteRaw && bytes.Equal(ticket.Root.HolderPublicKey, input.HolderPublicKey) {
			return ticket, nil
		}
		return nil, ErrRootAlreadySigned
	}

	note, err := c.chain.GetNote(ctx, noteAddr)
	if err != nil {
		switch {
		case errors.Is(err, ErrNoteNotFound):
			return nil, ErrNoteNotIssued
		case errors.Is(err, ErrInvalidNoteData):
			return nil, ErrNoteMismatch
		case errors.Is(err, ErrChainUnavailable):
			return nil, ErrChainUnavailable
		default:
			return nil, fmt.Errorf("get note: %w", err)
		}
	}

	if !c.noteMatchesTicket(note, ticket) {
		return nil, ErrNoteMismatch
	}
	if note.State > 1 { // Initialized or Funded only
		return nil, ErrNoteNotActive
	}

	rootCell, err := BuildRootSignedNote(noteAddr, input.HolderPublicKey, c.cfg.AuthorityPrivateKey)
	if err != nil {
		return nil, err
	}
	root := RootAuthorization{
		NoteAddress:     noteRaw,
		HolderPublicKey: append([]byte(nil), input.HolderPublicKey...),
		SignedNoteBOC:   rootCell.ToBOC(),
		SignedAt:        c.now().UTC(),
	}
	stored, err := c.tickets.SetRootIfAbsent(ctx, input.UserID, input.TicketID, root)
	if err != nil {
		return nil, err
	}
	if !stored {
		latest, err := c.tickets.GetTicket(ctx, input.UserID, input.TicketID)
		if err != nil {
			return nil, err
		}
		if latest.Root != nil &&
			latest.Root.NoteAddress == noteRaw &&
			bytes.Equal(latest.Root.HolderPublicKey, input.HolderPublicKey) {
			return latest, nil
		}
		return nil, ErrRootAlreadySigned
	}
	ticket.Root = &root
	return ticket, nil
}

func (c *UseCase) noteMatchesTicket(note *NoteState, ticket *Ticket) bool {
	if note == nil {
		return false
	}
	return bytes.Equal(note.CodeHash, c.cfg.NoteCodeHash) &&
		note.Issuer == c.cfg.AuthorityAddress.StringRaw() &&
		bytes.Equal(note.IssuerPublicKey, c.authorityPublic) &&
		note.Amount == ticket.Amount &&
		note.JettonMaster == ticket.JettonMaster &&
		bytes.Equal(note.JettonWalletCodeHash, ticket.JettonWalletCodeHash)
}
