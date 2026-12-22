package notes

import (
	"context"
	"errors"
	"fmt"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"
)

const (
	ticketsCollection  = "note_tickets"
	countersCollection = "counters"
	queryIDCounterID   = "authority_query_id"
)

type MongoRepository struct {
	tickets  *mongo.Collection
	counters *mongo.Collection
}

func NewMongoRepository(db *mongo.Database) *MongoRepository {
	return &MongoRepository{
		tickets:  db.Collection(ticketsCollection),
		counters: db.Collection(countersCollection),
	}
}

func (r *MongoRepository) EnsureIndexes(ctx context.Context) error {
	_, err := r.tickets.Indexes().CreateOne(ctx, mongo.IndexModel{
		Keys:    bson.D{{Key: "userId", Value: 1}, {Key: "createdAt", Value: -1}},
		Options: options.Index().SetName("userId_createdAt_idx"),
	})
	if err != nil {
		return fmt.Errorf("create ticket user index: %w", err)
	}
	_, err = r.counters.UpdateOne(
		ctx,
		bson.M{"_id": queryIDCounterID},
		bson.M{"$setOnInsert": bson.M{"seq": int64(0)}},
		options.UpdateOne().SetUpsert(true),
	)
	if err != nil {
		return fmt.Errorf("initialize query id counter: %w", err)
	}
	return nil
}

type ticketDocument struct {
	ID                   string     `bson:"_id"`
	UserID               string     `bson:"userId"`
	QueryID              uint64     `bson:"queryId"`
	CreatedAtUnix        int64      `bson:"createdAtUnix"`
	Timeout              uint32     `bson:"timeout"`
	ExpiresAt            time.Time  `bson:"expiresAt"`
	Amount               uint64     `bson:"amount"`
	JettonMaster         string     `bson:"jettonMaster"`
	JettonWalletCodeHash []byte     `bson:"jettonWalletCodeHash"`
	IssueRequestBOC      []byte     `bson:"issueRequestBoc"`
	RootNoteAddress      string     `bson:"rootNoteAddress,omitempty"`
	RootHolderPublicKey  []byte     `bson:"rootHolderPublicKey,omitempty"`
	RootSignedNoteBOC    []byte     `bson:"rootSignedNoteBoc,omitempty"`
	RootSignedAt         *time.Time `bson:"rootSignedAt,omitempty"`
}

func (d *ticketDocument) toModel() *Ticket {
	ticket := &Ticket{
		ID:                   d.ID,
		UserID:               d.UserID,
		QueryID:              d.QueryID,
		CreatedAt:            d.CreatedAtUnix,
		Timeout:              d.Timeout,
		ExpiresAt:            d.ExpiresAt,
		Amount:               d.Amount,
		JettonMaster:         d.JettonMaster,
		JettonWalletCodeHash: d.JettonWalletCodeHash,
		IssueRequestBOC:      d.IssueRequestBOC,
	}
	if d.RootSignedAt != nil {
		ticket.Root = &RootAuthorization{
			NoteAddress:     d.RootNoteAddress,
			HolderPublicKey: d.RootHolderPublicKey,
			SignedNoteBOC:   d.RootSignedNoteBOC,
			SignedAt:        *d.RootSignedAt,
		}
	}
	return ticket
}

func (r *MongoRepository) CreateTicket(ctx context.Context, ticket *Ticket) error {
	_, err := r.tickets.InsertOne(ctx, ticketDocument{
		ID:                   ticket.ID,
		UserID:               ticket.UserID,
		QueryID:              ticket.QueryID,
		CreatedAtUnix:        ticket.CreatedAt,
		Timeout:              ticket.Timeout,
		ExpiresAt:            ticket.ExpiresAt,
		Amount:               ticket.Amount,
		JettonMaster:         ticket.JettonMaster,
		JettonWalletCodeHash: ticket.JettonWalletCodeHash,
		IssueRequestBOC:      ticket.IssueRequestBOC,
	})
	if err != nil {
		return fmt.Errorf("create ticket: %w", err)
	}
	return nil
}

func (r *MongoRepository) GetTicket(ctx context.Context, userID string, ticketID string) (*Ticket, error) {
	var doc ticketDocument
	err := r.tickets.FindOne(ctx, bson.M{"_id": ticketID, "userId": userID}).Decode(&doc)
	if err != nil {
		if errors.Is(err, mongo.ErrNoDocuments) {
			return nil, ErrTicketNotFound
		}
		return nil, fmt.Errorf("get ticket: %w", err)
	}
	return doc.toModel(), nil
}

func (r *MongoRepository) SetRootIfAbsent(ctx context.Context, userID string, ticketID string, root RootAuthorization) (bool, error) {
	result, err := r.tickets.UpdateOne(
		ctx,
		bson.M{
			"_id":          ticketID,
			"userId":       userID,
			"rootSignedAt": nil,
		},
		bson.M{"$set": bson.M{
			"rootNoteAddress":     root.NoteAddress,
			"rootHolderPublicKey": root.HolderPublicKey,
			"rootSignedNoteBoc":   root.SignedNoteBOC,
			"rootSignedAt":        root.SignedAt,
		}},
	)
	if err != nil {
		return false, fmt.Errorf("set ticket root: %w", err)
	}
	return result.MatchedCount > 0, nil
}

type counterDocument struct {
	ID  string `bson:"_id"`
	Seq int64  `bson:"seq"`
}

func (r *MongoRepository) NextQueryID(ctx context.Context) (uint64, error) {
	var doc counterDocument
	var err error
	for attempt := 0; attempt < 3; attempt++ {
		err = r.counters.FindOneAndUpdate(
			ctx,
			bson.M{"_id": queryIDCounterID},
			bson.M{"$inc": bson.M{"seq": int64(1)}},
			options.FindOneAndUpdate().
				SetUpsert(true).
				SetReturnDocument(options.After),
		).Decode(&doc)
		if err == nil {
			break
		}
		// Two concurrent first-time upserts can race on _id. Retrying finds the
		// document created by the other request.
		if !mongo.IsDuplicateKeyError(err) {
			return 0, fmt.Errorf("allocate query id: %w", err)
		}
	}
	if err != nil {
		return 0, fmt.Errorf("allocate query id: %w", err)
	}
	if doc.Seq <= 0 {
		return 0, fmt.Errorf("allocate query id: corrupted counter value %d", doc.Seq)
	}
	sequence := uint64(doc.Seq - 1)
	if sequence >= MaxQueryTickets {
		return 0, ErrQueryIDsExhausted
	}
	shift := sequence / QueryBitCount
	bit := sequence % QueryBitCount
	queryID := (shift << 10) | bit
	return queryID, nil
}
