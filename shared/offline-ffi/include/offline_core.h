#ifndef OFFLINE_CORE_H
#define OFFLINE_CORE_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define OFFLINE_ABI_VERSION 1u

enum OfflineStatus {
    OFFLINE_OK = 0,
    OFFLINE_ERR_INVALID_ARGUMENT = 1,
    OFFLINE_ERR_CELL_OVERFLOW = 2,
    OFFLINE_ERR_TOO_MANY_REFS = 3,
    OFFLINE_ERR_INVALID_BIT_LENGTH = 4,
    OFFLINE_ERR_INTEGER_OVERFLOW = 5,
    OFFLINE_ERR_SLICE_UNDERFLOW = 6,
    OFFLINE_ERR_TRAILING_DATA = 7,
    OFFLINE_ERR_INVALID_COINS = 8,
    OFFLINE_ERR_INVALID_ADDRESS = 9,
    OFFLINE_ERR_INVALID_CELL = 10,
    OFFLINE_ERR_INVALID_BOC = 11,
    OFFLINE_ERR_CRC_MISMATCH = 12,
    OFFLINE_ERR_INVALID_KEY = 13,
    OFFLINE_ERR_INVALID_SIGNATURE = 14,
    OFFLINE_ERR_INVALID_CHAIN = 15,
    OFFLINE_ERR_NOTE_ADDRESS_MISMATCH = 16,
    OFFLINE_ERR_CHAIN_TOO_LONG = 17,
    OFFLINE_ERR_HOLDER_MISMATCH = 18,
    OFFLINE_ERR_INVALID_MESSAGE = 19
};

/*
 * Dynamic byte output. Call offline_buffer_free() on every non-null data
 * returned, even when len == 0.
 */
typedef struct OfflineBuffer {
    uint8_t *data;
    size_t len;
} OfflineBuffer;

typedef struct OfflineIssuePayload {
    uint64_t query_id;
    uint64_t created_at;
    uint32_t timeout;
    int8_t jetton_master_workchain;
    uint8_t jetton_master_hash[32];
    uint64_t amount_lo;
    uint64_t amount_hi;
} OfflineIssuePayload;

/*
 * Bare-metal builds of liboffline_ffi (--no-default-features) require the
 * firmware to provide these allocator and abort hooks. Host/Flutter builds use
 * the system allocator and do not call them.
 */
void *offline_platform_alloc(size_t size, size_t align);
void *offline_platform_realloc(
    void *ptr,
    size_t old_size,
    size_t new_size,
    size_t align);
void offline_platform_free(void *ptr, size_t size, size_t align);
void offline_platform_abort(void);

uint32_t offline_abi_version(void);
void offline_buffer_free(OfflineBuffer *buffer);

int32_t offline_base64url_encode(
    const uint8_t *data,
    size_t data_len,
    OfflineBuffer *out);

/* Raw address text format: "workchain:64_lowercase_hex_chars". */
int32_t offline_address_parse(
    const uint8_t *text,
    size_t text_len,
    int8_t *out_workchain,
    uint8_t out_hash32[32]);

int32_t offline_cell_hash(
    const uint8_t *boc,
    size_t boc_len,
    uint8_t out_hash32[32]);

int32_t offline_ed25519_public_key(
    const uint8_t seed32[32],
    uint8_t out_public_key32[32]);

int32_t offline_ed25519_sign(
    const uint8_t seed32[32],
    const uint8_t *message,
    size_t message_len,
    uint8_t out_signature64[64]);

int32_t offline_ed25519_verify(
    const uint8_t public_key32[32],
    const uint8_t *message,
    size_t message_len,
    const uint8_t signature64[64]);

/* Offline note chain. All BOC inputs are parsed as ordinary cells. */
int32_t offline_build_initial_note(
    int8_t workchain,
    const uint8_t addr_hash32[32],
    OfflineBuffer *out_boc);

int32_t offline_parse_initial_note(
    const uint8_t *boc,
    size_t boc_len,
    int8_t *out_workchain,
    uint8_t out_hash32[32]);

int32_t offline_build_root_signed_note(
    int8_t note_workchain,
    const uint8_t note_hash32[32],
    const uint8_t holder_public_key32[32],
    const uint8_t authority_seed32[32],
    OfflineBuffer *out_boc);

int32_t offline_build_signed_note(
    const uint8_t *data_boc,
    size_t data_boc_len,
    const uint8_t recipient_public_key32[32],
    const uint8_t signer_seed32[32],
    OfflineBuffer *out_boc);

/* Sign previous_boc with the current final holder's seed and wrap it. */
int32_t offline_append_signed_note(
    const uint8_t *previous_boc,
    size_t previous_boc_len,
    const uint8_t new_holder_public_key32[32],
    const uint8_t current_holder_seed32[32],
    OfflineBuffer *out_boc);

int32_t offline_calc_signed_note_hash(
    const uint8_t *data_boc,
    size_t data_boc_len,
    const uint8_t recipient_public_key32[32],
    uint8_t out_hash32[32]);

int32_t offline_verify_note_chain(
    const uint8_t *chain_boc,
    size_t chain_boc_len,
    int8_t expected_note_workchain,
    const uint8_t expected_note_hash32[32],
    const uint8_t issuer_public_key32[32],
    size_t max_links,
    uint8_t out_holder_public_key32[32],
    size_t *out_links);

int32_t offline_calc_withdrawal_hash(
    int8_t note_workchain,
    const uint8_t note_hash32[32],
    int8_t destination_workchain,
    const uint8_t destination_hash32[32],
    const uint8_t *attachment_boc,
    size_t attachment_boc_len,
    uint8_t out_hash32[32]);

int32_t offline_sign_withdrawal(
    const uint8_t holder_seed32[32],
    int8_t note_workchain,
    const uint8_t note_hash32[32],
    int8_t destination_workchain,
    const uint8_t destination_hash32[32],
    const uint8_t *attachment_boc,
    size_t attachment_boc_len,
    uint8_t out_signature64[64]);

int32_t offline_verify_withdrawal_signature(
    const uint8_t holder_public_key32[32],
    int8_t note_workchain,
    const uint8_t note_hash32[32],
    int8_t destination_workchain,
    const uint8_t destination_hash32[32],
    const uint8_t *attachment_boc,
    size_t attachment_boc_len,
    const uint8_t signature64[64]);

int32_t offline_build_pay_message(
    int8_t destination_workchain,
    const uint8_t destination_hash32[32],
    const uint8_t *attachment_boc,
    size_t attachment_boc_len,
    const uint8_t signature64[64],
    OfflineBuffer *out_boc);

/* Authority.IssueNote payload and signed IssueNoteRequest. */
int32_t offline_build_issue_payload(
    uint64_t query_id,
    uint64_t created_at,
    uint32_t timeout,
    uint64_t amount,
    int8_t jetton_master_workchain,
    const uint8_t jetton_master_hash32[32],
    const uint8_t *wallet_code_boc,
    size_t wallet_code_boc_len,
    OfflineBuffer *out_boc);

int32_t offline_parse_issue_payload(
    const uint8_t *payload_boc,
    size_t payload_boc_len,
    OfflineIssuePayload *out_payload);

int32_t offline_build_issue_request(
    const uint8_t *payload_boc,
    size_t payload_boc_len,
    const uint8_t *domain_boc,
    size_t domain_boc_len,
    const uint8_t authority_seed32[32],
    OfflineBuffer *out_boc);

int32_t offline_verify_issue_request(
    const uint8_t *request_boc,
    size_t request_boc_len,
    const uint8_t *domain_boc,
    size_t domain_boc_len,
    const uint8_t authority_public_key32[32],
    OfflineIssuePayload *out_payload);

/* Canonical backend auth messages. Text inputs are raw UTF-8 bytes. */
int32_t offline_ephemeral_certificate_message(
    const uint8_t *master_public_key,
    size_t master_public_key_len,
    const uint8_t *ephemeral_public_key,
    size_t ephemeral_public_key_len,
    OfflineBuffer *out);

int32_t offline_login_proof_message(
    const uint8_t *master_public_key,
    size_t master_public_key_len,
    const uint8_t *ephemeral_public_key,
    size_t ephemeral_public_key_len,
    int64_t timestamp,
    const uint8_t *nonce,
    size_t nonce_len,
    OfflineBuffer *out);

int32_t offline_request_signature_message(
    const uint8_t *method,
    size_t method_len,
    const uint8_t *path,
    size_t path_len,
    const uint8_t *raw_query,
    size_t raw_query_len,
    const uint8_t *raw_body,
    size_t raw_body_len,
    int64_t timestamp,
    const uint8_t *nonce_b64url,
    size_t nonce_b64url_len,
    const uint8_t *session_id,
    size_t session_id_len,
    OfflineBuffer *out);

#ifdef __cplusplus
}
#endif

#endif /* OFFLINE_CORE_H */
