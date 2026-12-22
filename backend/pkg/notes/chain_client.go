package notes

import (
	"context"
	"fmt"
	"math/big"
	"time"

	"github.com/xssnick/tonutils-go/address"
	"github.com/xssnick/tonutils-go/toncenter"
	"github.com/xssnick/tonutils-go/tvm/cell"
)

type ChainClient interface {
	GetNote(ctx context.Context, noteAddress *address.Address) (*NoteState, error)
}

type ToncenterClient struct {
	v3 *toncenter.V3
}

func NewToncenterClient(baseURL, apiKey string, timeout time.Duration) *ToncenterClient {
	if timeout <= 0 {
		timeout = 10 * time.Second
	}
	opts := []toncenter.Option{toncenter.WithTimeout(timeout)}
	if apiKey != "" {
		opts = append(opts, toncenter.WithAPIKey(apiKey))
	}
	client := toncenter.New(baseURL, opts...)
	return &ToncenterClient{v3: client.V3()}
}

func (c *ToncenterClient) GetNote(ctx context.Context, noteAddress *address.Address) (*NoteState, error) {
	info, err := c.v3.GetAddressInformation(ctx, noteAddress)
	if err != nil {
		return nil, fmt.Errorf("%w: %v", ErrChainUnavailable, err)
	}
	if info.Status != "active" || info.Code == nil || info.Data == nil {
		return nil, ErrNoteNotFound
	}
	state, err := ParseNoteStorage(info.Data)
	if err != nil {
		return nil, err
	}
	state.CodeHash = append([]byte(nil), info.Code.Hash()...)
	return state, nil
}

// ParseNoteStorage parses IssuedNote storage data:
//
//	issuer:address number:uint32 issuerPublicKey:uint256 amount:coins funded:coins
//	withdrawalPresent:1bit state:uint2
//	ref0: JettonInfo{ master:address, walletCode:cell }
//	ref1: optional WithdrawalInformation cell (present iff withdrawalPresent=1)
func ParseNoteStorage(data *cell.Cell) (*NoteState, error) {
	if data == nil {
		return nil, fmt.Errorf("%w: nil data cell", ErrInvalidNoteData)
	}
	slice, err := data.BeginParse()
	if err != nil {
		return nil, fmt.Errorf("%w: %v", ErrInvalidNoteData, err)
	}

	issuerAddr, err := slice.LoadAddr()
	if err != nil {
		return nil, fmt.Errorf("%w: issuer: %v", ErrInvalidNoteData, err)
	}
	number, err := slice.LoadUInt(32)
	if err != nil {
		return nil, fmt.Errorf("%w: number: %v", ErrInvalidNoteData, err)
	}
	issuerPublicKeyInt, err := slice.LoadBigUInt(256)
	if err != nil {
		return nil, fmt.Errorf("%w: issuer public key: %v", ErrInvalidNoteData, err)
	}
	issuerPublicKey := bigIntToFixedBytes(issuerPublicKeyInt, 32)
	amount, err := slice.LoadCoins()
	if err != nil {
		return nil, fmt.Errorf("%w: amount: %v", ErrInvalidNoteData, err)
	}
	funded, err := slice.LoadCoins()
	if err != nil {
		return nil, fmt.Errorf("%w: funded: %v", ErrInvalidNoteData, err)
	}
	hasWithdrawal, err := slice.LoadBoolBit()
	if err != nil {
		return nil, fmt.Errorf("%w: withdrawal flag: %v", ErrInvalidNoteData, err)
	}
	stateValue, err := slice.LoadUInt(2)
	if err != nil {
		return nil, fmt.Errorf("%w: state: %v", ErrInvalidNoteData, err)
	}
	if slice.BitsLeft() != 0 {
		return nil, fmt.Errorf("%w: unexpected trailing bits", ErrInvalidNoteData)
	}

	jettonCell, err := slice.LoadRefCell()
	if err != nil {
		return nil, fmt.Errorf("%w: jetton ref: %v", ErrInvalidNoteData, err)
	}
	if hasWithdrawal {
		if _, err := slice.LoadRefCell(); err != nil {
			return nil, fmt.Errorf("%w: withdrawal ref: %v", ErrInvalidNoteData, err)
		}
	}

	jettonSlice, err := jettonCell.BeginParse()
	if err != nil {
		return nil, fmt.Errorf("%w: jetton cell: %v", ErrInvalidNoteData, err)
	}
	jettonMaster, err := jettonSlice.LoadAddr()
	if err != nil {
		return nil, fmt.Errorf("%w: jetton master: %v", ErrInvalidNoteData, err)
	}
	walletCode, err := jettonSlice.LoadRefCell()
	if err != nil {
		return nil, fmt.Errorf("%w: jetton wallet code: %v", ErrInvalidNoteData, err)
	}

	return &NoteState{
		Issuer:               issuerAddr.StringRaw(),
		Number:               uint32(number),
		IssuerPublicKey:      issuerPublicKey,
		Amount:               amount,
		Funded:               funded,
		JettonMaster:         jettonMaster.StringRaw(),
		JettonWalletCodeHash: append([]byte(nil), walletCode.Hash()...),
		State:                stateValue,
	}, nil
}

func bigIntToFixedBytes(value *big.Int, size int) []byte {
	out := make([]byte, size)
	value.FillBytes(out)
	return out
}
