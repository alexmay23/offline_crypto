package main

import (
	"bytes"
	"crypto/ed25519"
	"encoding/json"
	"fmt"
	"os"
	"strconv"
	"strings"
	"time"

	"github.com/xssnick/tonutils-go/address"
	"github.com/xssnick/tonutils-go/tvm/cell"

	"offline/backend/pkg/notes"
	"offline/backend/shared"
)

type appConfig struct {
	HTTPAddr            string
	MongoURI            string
	MongoDatabase       string
	AuthorityAddress    *address.Address
	AuthorityPrivateKey ed25519.PrivateKey
	Domain              *cell.Cell
	Timeout             uint32
	NoteCodeHash        []byte
	Jettons             map[string]notes.JettonConfig
	ToncenterURL        string
	ToncenterAPIKey     string
	ToncenterTimeout    time.Duration
	SessionTTL          time.Duration
	ClockSkew           time.Duration
	MaxBodyBytes        int64
}

type jettonFileEntry struct {
	Symbol        string `json:"symbol"`
	Master        string `json:"master"`
	WalletCodeBOC string `json:"wallet_code_boc"`
}

func loadConfig() (*appConfig, error) {
	cfg := &appConfig{
		HTTPAddr:         envOrDefault("HTTP_ADDR", ":8080"),
		MongoURI:         envOrDefault("MONGO_URI", "mongodb://localhost:27017"),
		MongoDatabase:    envOrDefault("MONGO_DATABASE", "offline"),
		ToncenterURL:     envOrDefault("TONCENTER_URL", "https://testnet.toncenter.com"),
		ToncenterAPIKey:  os.Getenv("TONCENTER_API_KEY"),
		ToncenterTimeout: 10 * time.Second,
		SessionTTL:       336 * time.Hour, // 14 days
		ClockSkew:        5 * time.Minute,
		MaxBodyBytes:     1 << 20,
	}

	var err error

	authorityAddressValue := os.Getenv("AUTHORITY_ADDRESS")
	if authorityAddressValue == "" {
		return nil, fmt.Errorf("AUTHORITY_ADDRESS is required")
	}
	cfg.AuthorityAddress, err = shared.ParseAddress(authorityAddressValue)
	if err != nil {
		return nil, fmt.Errorf("AUTHORITY_ADDRESS: %w", err)
	}

	privateKeyValue := os.Getenv("AUTHORITY_PRIVATE_KEY")
	if privateKeyValue == "" {
		return nil, fmt.Errorf("AUTHORITY_PRIVATE_KEY is required")
	}
	cfg.AuthorityPrivateKey, err = parseEd25519PrivateKey(privateKeyValue)
	if err != nil {
		return nil, fmt.Errorf("AUTHORITY_PRIVATE_KEY: %w", err)
	}
	if publicKeyValue := os.Getenv("AUTHORITY_PUBLIC_KEY"); publicKeyValue != "" {
		expected, err := decodeKeyMaterial(publicKeyValue)
		if err != nil {
			return nil, fmt.Errorf("AUTHORITY_PUBLIC_KEY: %w", err)
		}
		derived := cfg.AuthorityPrivateKey.Public().(ed25519.PublicKey)
		if !bytes.Equal(expected, derived) {
			return nil, fmt.Errorf("AUTHORITY_PUBLIC_KEY does not match AUTHORITY_PRIVATE_KEY")
		}
	}

	if domainValue := os.Getenv("AUTHORITY_DOMAIN_BOC"); domainValue != "" {
		cfg.Domain, err = shared.ParseBOC(domainValue)
		if err != nil {
			return nil, fmt.Errorf("AUTHORITY_DOMAIN_BOC: %w", err)
		}
	} else {
		cfg.Domain = cell.BeginCell().MustStoreUInt(0x0ff11e, 32).EndCell()
	}

	timeoutValue := envOrDefault("AUTHORITY_TIMEOUT", "3600")
	timeout64, err := strconv.ParseUint(timeoutValue, 10, 32)
	if err != nil || timeout64 == 0 {
		return nil, fmt.Errorf("AUTHORITY_TIMEOUT must be a positive uint32")
	}
	cfg.Timeout = uint32(timeout64)

	noteCodeValue := os.Getenv("NOTE_CODE_BOC")
	if noteCodeValue == "" {
		return nil, fmt.Errorf("NOTE_CODE_BOC is required")
	}
	noteCodeCell, err := shared.ParseBOC(noteCodeValue)
	if err != nil {
		return nil, fmt.Errorf("NOTE_CODE_BOC: %w", err)
	}
	cfg.NoteCodeHash = append([]byte(nil), noteCodeCell.Hash()...)

	if value := os.Getenv("SESSION_TTL"); value != "" {
		cfg.SessionTTL, err = time.ParseDuration(value)
		if err != nil || cfg.SessionTTL <= 0 {
			return nil, fmt.Errorf("SESSION_TTL must be a positive duration")
		}
	}
	if value := os.Getenv("AUTH_CLOCK_SKEW"); value != "" {
		cfg.ClockSkew, err = time.ParseDuration(value)
		if err != nil || cfg.ClockSkew <= 0 {
			return nil, fmt.Errorf("AUTH_CLOCK_SKEW must be a positive duration")
		}
	}
	if value := os.Getenv("TONCENTER_TIMEOUT"); value != "" {
		cfg.ToncenterTimeout, err = time.ParseDuration(value)
		if err != nil || cfg.ToncenterTimeout <= 0 {
			return nil, fmt.Errorf("TONCENTER_TIMEOUT must be a positive duration")
		}
	}
	if value := os.Getenv("MAX_BODY_BYTES"); value != "" {
		cfg.MaxBodyBytes, err = strconv.ParseInt(value, 10, 64)
		if err != nil || cfg.MaxBodyBytes <= 0 {
			return nil, fmt.Errorf("MAX_BODY_BYTES must be a positive integer")
		}
	}

	cfg.Jettons = map[string]notes.JettonConfig{}
	if file := os.Getenv("JETTONS_FILE"); file != "" {
		raw, err := os.ReadFile(file)
		if err != nil {
			return nil, fmt.Errorf("read JETTONS_FILE: %w", err)
		}
		cfg.Jettons, err = parseJettons(raw)
		if err != nil {
			return nil, fmt.Errorf("JETTONS_FILE: %w", err)
		}
	} else if raw := os.Getenv("JETTONS_JSON"); strings.TrimSpace(raw) != "" {
		cfg.Jettons, err = parseJettons([]byte(raw))
		if err != nil {
			return nil, fmt.Errorf("JETTONS_JSON: %w", err)
		}
	}

	return cfg, nil
}

func envOrDefault(key, fallback string) string {
	if value := os.Getenv(key); value != "" {
		return value
	}
	return fallback
}

func parseEd25519PrivateKey(value string) (ed25519.PrivateKey, error) {
	data, err := decodeKeyMaterial(value)
	if err != nil {
		return nil, err
	}
	switch len(data) {
	case ed25519.SeedSize:
		return ed25519.NewKeyFromSeed(data), nil
	case ed25519.PrivateKeySize:
		derived := ed25519.NewKeyFromSeed(data[:ed25519.SeedSize])
		if !bytes.Equal(derived, data) {
			return nil, fmt.Errorf("64-byte Ed25519 private key does not match its seed")
		}
		return ed25519.PrivateKey(data), nil
	default:
		return nil, fmt.Errorf("expected 32-byte seed or 64-byte private key, got %d bytes", len(data))
	}
}

func decodeKeyMaterial(value string) ([]byte, error) {
	value = strings.TrimSpace(value)
	if data, err := shared.DecodeHex(value); err == nil {
		return data, nil
	}
	return shared.DecodeBase64Flexible(value)
}

func parseJettons(raw []byte) (map[string]notes.JettonConfig, error) {
	var entries []jettonFileEntry
	dec := json.NewDecoder(bytes.NewReader(raw))
	dec.DisallowUnknownFields()
	if err := dec.Decode(&entries); err != nil {
		return nil, fmt.Errorf("parse jettons JSON: %w", err)
	}
	jettons := make(map[string]notes.JettonConfig, len(entries))
	for i, entry := range entries {
		if entry.Master == "" {
			return nil, fmt.Errorf("entry %d: master is required", i)
		}
		if entry.WalletCodeBOC == "" {
			return nil, fmt.Errorf("entry %d: wallet_code_boc is required", i)
		}
		master, err := shared.ParseAddress(entry.Master)
		if err != nil {
			return nil, fmt.Errorf("entry %d: master: %w", i, err)
		}
		walletCode, err := shared.ParseBOC(entry.WalletCodeBOC)
		if err != nil {
			return nil, fmt.Errorf("entry %d: wallet_code_boc: %w", i, err)
		}
		rawMaster := master.StringRaw()
		if _, exists := jettons[rawMaster]; exists {
			return nil, fmt.Errorf("entry %d: duplicate jetton master %s", i, rawMaster)
		}
		jettons[rawMaster] = notes.JettonConfig{
			Symbol:        entry.Symbol,
			MasterAddress: master,
			MasterRaw:     rawMaster,
			WalletCode:    walletCode,
		}
	}
	return jettons, nil
}
