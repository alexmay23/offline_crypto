use outscript::ton::cell::{Cell, CellBuilder, MAX_DEPTH};

use crate::crypto::{
    ed25519_public_key, ed25519_sign, ed25519_verify, ED25519_PUBLIC_KEY_LEN, ED25519_SEED_LEN,
    ED25519_SIGNATURE_LEN,
};
use crate::error::CoreError;
use crate::TonAddress;

pub const NOTE_INITIAL_PREFIX: u32 = 0x4e4f_5445; // "NOTE"
pub const NOTE_SIGNED_PREFIX: u32 = 0x5349_474e; // "SIGN"
pub const NOTE_WITHDRAWAL_DOMAIN: u32 = 0x5749_5448; // "WITH"
pub const ISSUE_NOTE_OP: u32 = 0x4973_7375; // "Issu"
pub const PAY_OP: u32 = 0xfe8f_223c;

/// One SignedNote link's contents.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SignedNote {
    pub data: Cell,
    pub recipient_public_key: [u8; ED25519_PUBLIC_KEY_LEN],
    pub signature: [u8; ED25519_SIGNATURE_LEN],
}

/// Result of verifying an offline note chain.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct VerifiedNoteChain {
    /// Outermost `recipientPublicKey`, i.e. the current final holder.
    pub holder_public_key: [u8; ED25519_PUBLIC_KEY_LEN],
    /// Number of SignedNote links checked.
    pub links: usize,
}

/// Authority.IssueNote payload.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct IssuePayload {
    pub query_id: u64,
    pub created_at: u64,
    pub timeout: u32,
    pub amount: u128,
    pub jetton_master: TonAddress,
    pub jetton_wallet_code: Cell,
}

/// One Pay message body as accepted by IssuedNote.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct PayMessage {
    pub destination: TonAddress,
    pub attachment: Cell,
    pub signature: [u8; ED25519_SIGNATURE_LEN],
}

pub fn build_initial_note(note_address: &TonAddress) -> Result<Cell, CoreError> {
    let mut builder = CellBuilder::new();
    builder.store_uint(NOTE_INITIAL_PREFIX as u128, 32)?;
    builder.store_address(note_address)?;
    Ok(builder.build()?)
}

pub fn parse_initial_note(cell: &Cell) -> Result<TonAddress, CoreError> {
    let mut slice = cell.parse();
    let prefix = slice.load_uint(32).map_err(|_| CoreError::InvalidChain)?;
    if prefix != NOTE_INITIAL_PREFIX as u128 {
        return Err(CoreError::InvalidChain);
    }
    let address = slice
        .load_address()
        .map_err(|_| CoreError::InvalidChain)?
        .ok_or(CoreError::InvalidChain)?;
    slice.end_parse().map_err(|_| CoreError::InvalidChain)?;
    Ok(address)
}

pub fn calc_signed_note_hash(
    data: &Cell,
    recipient_public_key: &[u8; ED25519_PUBLIC_KEY_LEN],
) -> Result<[u8; 32], CoreError> {
    let mut builder = CellBuilder::new();
    builder.store_uint(NOTE_SIGNED_PREFIX as u128, 32)?;
    builder.store_bits(&data.hash(), 256)?;
    builder.store_bits(recipient_public_key, 256)?;
    Ok(builder.build()?.hash())
}

pub fn build_signed_note(
    data: &Cell,
    recipient_public_key: &[u8; ED25519_PUBLIC_KEY_LEN],
    signer_seed: &[u8; ED25519_SEED_LEN],
) -> Result<Cell, CoreError> {
    let signing_hash = calc_signed_note_hash(data, recipient_public_key)?;
    let signature = ed25519_sign(signer_seed, &signing_hash);
    let mut builder = CellBuilder::new();
    builder.store_uint(NOTE_SIGNED_PREFIX as u128, 32)?;
    builder.store_ref(data.clone())?;
    builder.store_bits(recipient_public_key, 256)?;
    builder.store_bits(&signature, 512)?;
    Ok(builder.build()?)
}

pub fn build_root_signed_note(
    note_address: &TonAddress,
    holder_public_key: &[u8; ED25519_PUBLIC_KEY_LEN],
    authority_seed: &[u8; ED25519_SEED_LEN],
) -> Result<Cell, CoreError> {
    let initial = build_initial_note(note_address)?;
    build_signed_note(&initial, holder_public_key, authority_seed)
}

struct SignedNoteRef<'a> {
    data: &'a Cell,
    recipient_public_key: [u8; ED25519_PUBLIC_KEY_LEN],
    signature: [u8; ED25519_SIGNATURE_LEN],
}

fn parse_signed_note_ref(cell: &Cell) -> Result<SignedNoteRef<'_>, CoreError> {
    let mut slice = cell.parse();
    let prefix = slice.load_uint(32).map_err(|_| CoreError::InvalidChain)?;
    if prefix != NOTE_SIGNED_PREFIX as u128 {
        return Err(CoreError::InvalidChain);
    }
    let data = slice.load_ref().map_err(|_| CoreError::InvalidChain)?;
    let recipient_public_key = slice
        .load_array::<ED25519_PUBLIC_KEY_LEN>()
        .map_err(|_| CoreError::InvalidChain)?;
    let signature = slice
        .load_array::<ED25519_SIGNATURE_LEN>()
        .map_err(|_| CoreError::InvalidChain)?;
    slice.end_parse().map_err(|_| CoreError::InvalidChain)?;
    Ok(SignedNoteRef {
        data,
        recipient_public_key,
        signature,
    })
}

pub fn parse_signed_note(cell: &Cell) -> Result<SignedNote, CoreError> {
    let parsed = parse_signed_note_ref(cell)?;
    Ok(SignedNote {
        data: parsed.data.clone(),
        recipient_public_key: parsed.recipient_public_key,
        signature: parsed.signature,
    })
}

/// Wraps an existing chain (or InitialNote) with a new SignedNote signed by
/// the current final holder. The signer seed must match the outermost
/// recipient public key of `previous_chain`.
pub fn append_signed_note(
    previous_chain: &Cell,
    new_holder_public_key: &[u8; ED25519_PUBLIC_KEY_LEN],
    current_holder_seed: &[u8; ED25519_SEED_LEN],
) -> Result<Cell, CoreError> {
    let outer = parse_signed_note_ref(previous_chain)?;
    let derived_public_key = ed25519_public_key(current_holder_seed);
    if outer.recipient_public_key != derived_public_key {
        return Err(CoreError::HolderMismatch);
    }
    build_signed_note(previous_chain, new_holder_public_key, current_holder_seed)
}

/// Verifies an outer-to-inner SignedNote chain against the expected note
/// address and the Authority Ed25519 public key.
///
/// `max_links` bounds how many SignedNote links are accepted (the on-chain
/// contract processes at most 10 links per transaction and continues across
/// transactions for longer chains).
pub fn verify_note_chain(
    chain: &Cell,
    expected_note_address: &TonAddress,
    issuer_public_key: &[u8; ED25519_PUBLIC_KEY_LEN],
    max_links: usize,
) -> Result<VerifiedNoteChain, CoreError> {
    let max_links = max_links.min(MAX_DEPTH as usize);
    let outermost = parse_signed_note_ref(chain)?;
    let holder_public_key = outermost.recipient_public_key;
    let mut current = chain;
    for links in 1..=max_links {
        let signed = parse_signed_note_ref(current)?;
        let signing_hash = calc_signed_note_hash(signed.data, &signed.recipient_public_key)?;
        let mut inner_slice = signed.data.parse();
        let inner_prefix = inner_slice
            .load_uint(32)
            .map_err(|_| CoreError::InvalidChain)?;
        if inner_prefix == NOTE_INITIAL_PREFIX as u128 {
            let bound_address = parse_initial_note(signed.data)?;
            if bound_address != *expected_note_address {
                return Err(CoreError::NoteAddressMismatch);
            }
            ed25519_verify(issuer_public_key, &signing_hash, &signed.signature)?;
            return Ok(VerifiedNoteChain {
                holder_public_key,
                links,
            });
        }
        if inner_prefix == NOTE_SIGNED_PREFIX as u128 {
            let inner = parse_signed_note_ref(signed.data)?;
            ed25519_verify(
                &inner.recipient_public_key,
                &signing_hash,
                &signed.signature,
            )?;
            current = signed.data;
        } else {
            return Err(CoreError::InvalidChain);
        }
    }
    Err(CoreError::ChainTooLong)
}

pub fn calc_withdrawal_hash(
    note_address: &TonAddress,
    destination: &TonAddress,
    attachment: &Cell,
) -> Result<[u8; 32], CoreError> {
    let mut builder = CellBuilder::new();
    builder.store_uint(NOTE_WITHDRAWAL_DOMAIN as u128, 32)?;
    builder.store_address(note_address)?;
    builder.store_address(destination)?;
    builder.store_bits(&attachment.hash(), 256)?;
    Ok(builder.build()?.hash())
}

pub fn sign_withdrawal(
    holder_seed: &[u8; ED25519_SEED_LEN],
    note_address: &TonAddress,
    destination: &TonAddress,
    attachment: &Cell,
) -> Result<[u8; ED25519_SIGNATURE_LEN], CoreError> {
    let hash = calc_withdrawal_hash(note_address, destination, attachment)?;
    Ok(ed25519_sign(holder_seed, &hash))
}

pub fn verify_withdrawal_signature(
    holder_public_key: &[u8; ED25519_PUBLIC_KEY_LEN],
    note_address: &TonAddress,
    destination: &TonAddress,
    attachment: &Cell,
    signature: &[u8; ED25519_SIGNATURE_LEN],
) -> Result<(), CoreError> {
    let hash = calc_withdrawal_hash(note_address, destination, attachment)?;
    ed25519_verify(holder_public_key, &hash, signature)
}

pub fn build_pay_message(
    destination: &TonAddress,
    attachment: &Cell,
    signature: &[u8; ED25519_SIGNATURE_LEN],
) -> Result<Cell, CoreError> {
    let mut builder = CellBuilder::new();
    builder.store_uint(PAY_OP as u128, 32)?;
    builder.store_address(destination)?;
    builder.store_ref(attachment.clone())?;
    builder.store_bits(signature, 512)?;
    Ok(builder.build()?)
}

pub fn parse_pay_message(cell: &Cell) -> Result<PayMessage, CoreError> {
    let mut slice = cell.parse();
    let op = slice.load_uint(32).map_err(|_| CoreError::InvalidMessage)?;
    if op != PAY_OP as u128 {
        return Err(CoreError::InvalidMessage);
    }
    let destination = slice
        .load_address()
        .map_err(|_| CoreError::InvalidMessage)?
        .ok_or(CoreError::InvalidMessage)?;
    let attachment = slice
        .load_ref()
        .map_err(|_| CoreError::InvalidMessage)?
        .clone();
    let signature = slice
        .load_array::<ED25519_SIGNATURE_LEN>()
        .map_err(|_| CoreError::InvalidMessage)?;
    slice.end_parse().map_err(|_| CoreError::InvalidMessage)?;
    Ok(PayMessage {
        destination,
        attachment,
        signature,
    })
}

/// Serializes Authority.IssueNote:
/// `queryId:uint64 createdAt:uint64 timeout:uint32 amount:coins
///  jettonMaster:address walletCode:cell`
pub fn build_issue_payload(
    query_id: u64,
    created_at: u64,
    timeout: u32,
    amount: u128,
    jetton_master: &TonAddress,
    jetton_wallet_code: &Cell,
) -> Result<Cell, CoreError> {
    let mut builder = CellBuilder::new();
    builder.store_uint(query_id as u128, 64)?;
    builder.store_uint(created_at as u128, 64)?;
    builder.store_uint(timeout as u128, 32)?;
    builder
        .store_coins(amount)
        .map_err(|_| CoreError::InvalidCoins)?;
    builder.store_address(jetton_master)?;
    builder.store_ref(jetton_wallet_code.clone())?;
    Ok(builder.build()?)
}

pub fn parse_issue_payload(cell: &Cell) -> Result<IssuePayload, CoreError> {
    let mut slice = cell.parse();
    let query_id = slice.load_uint(64).map_err(|_| CoreError::InvalidMessage)? as u64;
    let created_at = slice.load_uint(64).map_err(|_| CoreError::InvalidMessage)? as u64;
    let timeout = slice.load_uint(32).map_err(|_| CoreError::InvalidMessage)? as u32;
    let amount = slice.load_coins().map_err(|_| CoreError::InvalidMessage)?;
    let jetton_master = slice
        .load_address()
        .map_err(|_| CoreError::InvalidMessage)?
        .ok_or(CoreError::InvalidMessage)?;
    let jetton_wallet_code = slice
        .load_ref()
        .map_err(|_| CoreError::InvalidMessage)?
        .clone();
    slice.end_parse().map_err(|_| CoreError::InvalidMessage)?;
    Ok(IssuePayload {
        query_id,
        created_at,
        timeout,
        amount,
        jetton_master,
        jetton_wallet_code,
    })
}

/// Builds the Authority internal message body:
/// opcode 32 bits, Authority Ed25519 signature 512 bits, ref payload.
pub fn build_issue_request(
    payload: &Cell,
    domain: &Cell,
    authority_seed: &[u8; ED25519_SEED_LEN],
) -> Result<Cell, CoreError> {
    let signed_cell = build_issue_signed_cell(domain, payload)?;
    let signature = ed25519_sign(authority_seed, &signed_cell.hash());
    let mut builder = CellBuilder::new();
    builder.store_uint(ISSUE_NOTE_OP as u128, 32)?;
    builder.store_bits(&signature, 512)?;
    builder.store_ref(payload.clone())?;
    Ok(builder.build()?)
}

pub fn build_issue_signed_cell(domain: &Cell, payload: &Cell) -> Result<Cell, CoreError> {
    let mut builder = CellBuilder::new();
    builder.store_ref(domain.clone())?;
    builder.store_ref(payload.clone())?;
    Ok(builder.build()?)
}

/// Parses and verifies an Authority.IssueNoteRequest cell before the user
/// pays TON for its execution.
pub fn verify_issue_request(
    request: &Cell,
    domain: &Cell,
    authority_public_key: &[u8; ED25519_PUBLIC_KEY_LEN],
) -> Result<IssuePayload, CoreError> {
    let mut slice = request.parse();
    let op = slice.load_uint(32).map_err(|_| CoreError::InvalidMessage)?;
    if op != ISSUE_NOTE_OP as u128 {
        return Err(CoreError::InvalidMessage);
    }
    let signature = slice
        .load_array::<ED25519_SIGNATURE_LEN>()
        .map_err(|_| CoreError::InvalidMessage)?;
    let payload = slice
        .load_ref()
        .map_err(|_| CoreError::InvalidMessage)?
        .clone();
    slice.end_parse().map_err(|_| CoreError::InvalidMessage)?;
    let parsed = parse_issue_payload(&payload)?;
    let signed_cell = build_issue_signed_cell(domain, &payload)?;
    ed25519_verify(authority_public_key, &signed_cell.hash(), &signature)?;
    Ok(parsed)
}
