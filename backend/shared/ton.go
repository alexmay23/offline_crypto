package shared

import (
	"errors"
	"fmt"
	"strings"

	"github.com/xssnick/tonutils-go/address"
	"github.com/xssnick/tonutils-go/tvm/cell"
)

var ErrInvalidAddress = errors.New("invalid TON address")

// ParseAddress accepts either a raw address (0:hex) or a user-friendly address.
func ParseAddress(value string) (*address.Address, error) {
	value = strings.TrimSpace(value)
	if value == "" {
		return nil, fmt.Errorf("%w: empty address", ErrInvalidAddress)
	}
	if strings.Contains(value, ":") {
		addr, err := address.ParseRawAddr(value)
		if err != nil {
			return nil, fmt.Errorf("%w: %v", ErrInvalidAddress, err)
		}
		return addr, nil
	}
	addr, err := address.ParseAddr(value)
	if err != nil {
		return nil, fmt.Errorf("%w: %v", ErrInvalidAddress, err)
	}
	return addr, nil
}

// ParseBOC decodes a base64-encoded single-root BOC.
func ParseBOC(encoded string) (*cell.Cell, error) {
	raw, err := DecodeBase64Flexible(encoded)
	if err != nil {
		return nil, fmt.Errorf("decode boc base64: %w", err)
	}
	c, err := cell.FromBOC(raw)
	if err != nil {
		return nil, fmt.Errorf("parse boc: %w", err)
	}
	return c, nil
}
