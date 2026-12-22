package notes

import "context"

type TicketRepository interface {
	CreateTicket(ctx context.Context, ticket *Ticket) error
	GetTicket(ctx context.Context, userID string, ticketID string) (*Ticket, error)
	// SetRootIfAbsent atomically stores root authorization only if none was stored.
	SetRootIfAbsent(ctx context.Context, userID string, ticketID string, root RootAuthorization) (bool, error)
}

type QueryIDAllocator interface {
	NextQueryID(ctx context.Context) (uint64, error)
}
