package notes

import (
	"context"
	"errors"
	"log"
	"net/http"
	"time"

	"github.com/techpro-studio/gohttplib"

	"offline/backend/pkg/auth"
	"offline/backend/shared"
)

type UseCaseInterface interface {
	Issue(ctx context.Context, input IssueInput) (*Ticket, error)
	Root(ctx context.Context, input RootInput) (*Ticket, error)
}

type Transport struct {
	useCase       UseCaseInterface
	authorityAddr string
	maxBodyBytes  int64
}

func NewTransport(useCase UseCaseInterface, authorityAddress string, maxBodyBytes int64) *Transport {
	if maxBodyBytes <= 0 {
		maxBodyBytes = 1 << 20
	}
	return &Transport{
		useCase:       useCase,
		authorityAddr: authorityAddress,
		maxBodyBytes:  maxBodyBytes,
	}
}

type IssueRequestDTO struct {
	Amount       uint64 `json:"amount"`
	JettonMaster string `json:"jetton_master"`
}

type IssueResponseDTO struct {
	TicketID         string `json:"ticket_id"`
	QueryID          uint64 `json:"query_id"`
	AuthorityAddress string `json:"authority_address"`
	Amount           uint64 `json:"amount"`
	JettonMaster     string `json:"jetton_master"`
	CreatedAt        int64  `json:"created_at"`
	Timeout          uint32 `json:"timeout"`
	ExpiresAt        string `json:"expires_at"`
	MinValueNano     uint64 `json:"min_value_nano"`
	IssueRequestBOC  string `json:"issue_request_boc"`
}

type RootRequestDTO struct {
	NoteAddress     string `json:"note_address"`
	HolderPublicKey string `json:"holder_public_key"`
}

type RootResponseDTO struct {
	TicketID          string `json:"ticket_id"`
	NoteAddress       string `json:"note_address"`
	HolderPublicKey   string `json:"holder_public_key"`
	RootSignedNoteBOC string `json:"root_signed_note_boc"`
	SignedAt          string `json:"signed_at"`
}

func ParseIssueRequestDTO(r *http.Request, maxBodyBytes int64) (IssueInput, error) {
	var dto IssueRequestDTO
	if err := shared.DecodeJSONBody(r, maxBodyBytes, &dto); err != nil {
		return IssueInput{}, err
	}
	return IssueInput{
		Amount:       dto.Amount,
		JettonMaster: dto.JettonMaster,
	}, nil
}

func ParseRootRequestDTO(r *http.Request, maxBodyBytes int64) (RootInput, error) {
	var dto RootRequestDTO
	if err := shared.DecodeJSONBody(r, maxBodyBytes, &dto); err != nil {
		return RootInput{}, err
	}
	holderKey, err := shared.DecodeBase64URL(dto.HolderPublicKey)
	if err != nil {
		return RootInput{}, err
	}
	return RootInput{
		NoteAddress:     dto.NoteAddress,
		HolderPublicKey: holderKey,
	}, nil
}

func (t *Transport) Issue(w http.ResponseWriter, r *http.Request) {
	session, ok := auth.SessionFromContext(r.Context())
	if !ok {
		writeError(w, auth.ErrSessionNotFound)
		return
	}
	input, err := ParseIssueRequestDTO(r, t.maxBodyBytes)
	if err != nil {
		writeError(w, err)
		return
	}
	input.UserID = session.UserID
	ticket, err := t.useCase.Issue(r.Context(), input)
	if err != nil {
		writeError(w, err)
		return
	}
	gohttplib.WriteJson(w, IssueResponseDTO{
		TicketID:         ticket.ID,
		QueryID:          ticket.QueryID,
		AuthorityAddress: t.authorityAddr,
		Amount:           ticket.Amount,
		JettonMaster:     ticket.JettonMaster,
		CreatedAt:        ticket.CreatedAt,
		Timeout:          ticket.Timeout,
		ExpiresAt:        ticket.ExpiresAt.UTC().Format(time.RFC3339),
		MinValueNano:     MinIssueValueNano,
		IssueRequestBOC:  shared.EncodeBase64URL(ticket.IssueRequestBOC),
	}, http.StatusCreated)
}

func (t *Transport) Root(w http.ResponseWriter, r *http.Request) {
	session, ok := auth.SessionFromContext(r.Context())
	if !ok {
		writeError(w, auth.ErrSessionNotFound)
		return
	}
	ticketID := r.PathValue("id")
	if ticketID == "" {
		writeError(w, ErrTicketNotFound)
		return
	}
	input, err := ParseRootRequestDTO(r, t.maxBodyBytes)
	if err != nil {
		writeError(w, err)
		return
	}
	input.UserID = session.UserID
	input.TicketID = ticketID

	ticket, err := t.useCase.Root(r.Context(), input)
	if err != nil {
		writeError(w, err)
		return
	}
	if ticket.Root == nil {
		writeError(w, errors.New("root authorization missing from ticket"))
		return
	}
	gohttplib.WriteJson(w, RootResponseDTO{
		TicketID:          ticket.ID,
		NoteAddress:       ticket.Root.NoteAddress,
		HolderPublicKey:   shared.EncodeBase64URL(ticket.Root.HolderPublicKey),
		RootSignedNoteBOC: shared.EncodeBase64URL(ticket.Root.SignedNoteBOC),
		SignedAt:          ticket.Root.SignedAt.UTC().Format(time.RFC3339),
	}, http.StatusOK)
}

func writeError(w http.ResponseWriter, err error) {
	if errors.Is(err, auth.ErrSessionNotFound) {
		gohttplib.NewServerError(http.StatusUnauthorized, "UNAUTHORIZED.SESSION_NOT_FOUND", "session not found or missing credentials", "session_not_found", nil).Write(w)
		return
	}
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
	case errors.Is(err, ErrInvalidAmount):
		return gohttplib.NewServerError(http.StatusBadRequest, "NOTES.INVALID_AMOUNT", "amount must be greater than zero", "invalid_amount", nil)
	case errors.Is(err, ErrInvalidJetton):
		return gohttplib.NewServerError(http.StatusBadRequest, "NOTES.INVALID_JETTON", "invalid jetton master address", "invalid_jetton", nil)
	case errors.Is(err, ErrUnsupportedJetton):
		return gohttplib.NewServerError(http.StatusBadRequest, "NOTES.UNSUPPORTED_JETTON", "jetton is not supported", "unsupported_jetton", nil)
	case errors.Is(err, ErrQueryIDsExhausted):
		return gohttplib.NewServerError(http.StatusServiceUnavailable, "NOTES.QUERY_ID_EXHAUSTED", "query id space is exhausted", "query_id_exhausted", nil)
	case errors.Is(err, ErrTicketNotFound):
		return gohttplib.NewServerError(http.StatusNotFound, "NOTES.TICKET_NOT_FOUND", "ticket not found", "ticket_not_found", nil)
	case errors.Is(err, ErrRootAlreadySigned):
		return gohttplib.NewServerError(http.StatusConflict, "NOTES.ROOT_ALREADY_SIGNED", "root authorization was already signed for another holder or note", "root_already_signed", nil)
	case errors.Is(err, ErrInvalidHolderKey):
		return gohttplib.NewServerError(http.StatusBadRequest, "NOTES.INVALID_HOLDER_KEY", "holder public key must be 32 bytes", "invalid_holder_key", nil)
	case errors.Is(err, ErrInvalidNoteAddress):
		return gohttplib.NewServerError(http.StatusBadRequest, "NOTES.INVALID_NOTE_ADDRESS", "invalid note address", "invalid_note_address", nil)
	case errors.Is(err, ErrNoteNotIssued):
		return gohttplib.NewServerError(http.StatusConflict, "NOTES.NOTE_NOT_ISSUED", "note is not deployed yet", "note_not_issued", nil)
	case errors.Is(err, ErrNoteMismatch):
		return gohttplib.NewServerError(http.StatusConflict, "NOTES.NOTE_MISMATCH", "on-chain note does not match the ticket", "note_mismatch", nil)
	case errors.Is(err, ErrNoteNotActive):
		return gohttplib.NewServerError(http.StatusConflict, "NOTES.NOTE_NOT_ACTIVE", "note cannot accept a root authorization in its current state", "note_not_active", nil)
	case errors.Is(err, ErrChainUnavailable):
		return gohttplib.NewServerError(http.StatusBadGateway, "CHAIN.UNAVAILABLE", "TON chain is unavailable", "chain_unavailable", nil)
	default:
		log.Printf("notes: internal error: %v", err)
		return gohttplib.NewServerError(http.StatusInternalServerError, "INTERNAL", "internal server error", "internal", nil)
	}
}
