//! C ABI wrapper around `offline-core` for BLE firmware, Flutter FFI, and C
//! integration tests.
//!
//! All dynamic output is returned in an [`OfflineBuffer`] that the caller must
//! release with [`offline_buffer_free`]. Inputs are borrowed for the duration
//! of the call only.
//!
//! Default builds use `std` and the system allocator (for Flutter/native
//! hosts). Build with `--no-default-features` for bare-metal firmware; in that
//! mode the platform must provide `offline_platform_alloc`,
//! `offline_platform_realloc`, `offline_platform_free`, and
//! `offline_platform_abort` (see `include/offline_core.h`).

#![cfg_attr(not(feature = "std"), no_std)]

extern crate alloc;

#[cfg(feature = "std")]
#[global_allocator]
static ALLOCATOR: std::alloc::System = std::alloc::System;

#[cfg(not(feature = "std"))]
mod platform {
    use core::alloc::{GlobalAlloc, Layout};

    extern "C" {
        fn offline_platform_alloc(size: usize, align: usize) -> *mut u8;
        fn offline_platform_realloc(
            ptr: *mut u8,
            old_size: usize,
            new_size: usize,
            align: usize,
        ) -> *mut u8;
        fn offline_platform_free(ptr: *mut u8, size: usize, align: usize);
        fn offline_platform_abort() -> !;
    }

    struct PlatformAllocator;

    unsafe impl GlobalAlloc for PlatformAllocator {
        unsafe fn alloc(&self, layout: Layout) -> *mut u8 {
            if layout.size() == 0 {
                return layout.align() as *mut u8;
            }
            unsafe { offline_platform_alloc(layout.size(), layout.align()) }
        }

        unsafe fn dealloc(&self, ptr: *mut u8, layout: Layout) {
            if layout.size() != 0 {
                unsafe { offline_platform_free(ptr, layout.size(), layout.align()) }
            }
        }

        unsafe fn realloc(&self, ptr: *mut u8, layout: Layout, new_size: usize) -> *mut u8 {
            unsafe { offline_platform_realloc(ptr, layout.size(), new_size, layout.align()) }
        }
    }

    #[global_allocator]
    static ALLOCATOR: PlatformAllocator = PlatformAllocator;

    #[panic_handler]
    fn panic(_info: &core::panic::PanicInfo) -> ! {
        unsafe { offline_platform_abort() }
    }
}

use alloc::boxed::Box;
use alloc::vec::Vec;
use core::ptr;
use core::slice;

use offline_core::auth;
use offline_core::base64url;
use offline_core::crypto::{
    ed25519_public_key, ed25519_sign, ed25519_verify, ED25519_PUBLIC_KEY_LEN, ED25519_SEED_LEN,
    ED25519_SIGNATURE_LEN,
};
use offline_core::error::CoreError;
use offline_core::note::{self, IssuePayload};
use offline_core::{Cell, TonAddress};

// Stable status codes mirrored in include/offline_core.h.
pub const OFFLINE_OK: i32 = 0;
pub const OFFLINE_ERR_INVALID_ARGUMENT: i32 = 1;
pub const OFFLINE_ERR_CELL_OVERFLOW: i32 = 2;
pub const OFFLINE_ERR_TOO_MANY_REFS: i32 = 3;
pub const OFFLINE_ERR_INVALID_BIT_LENGTH: i32 = 4;
pub const OFFLINE_ERR_INTEGER_OVERFLOW: i32 = 5;
pub const OFFLINE_ERR_SLICE_UNDERFLOW: i32 = 6;
pub const OFFLINE_ERR_TRAILING_DATA: i32 = 7;
pub const OFFLINE_ERR_INVALID_COINS: i32 = 8;
pub const OFFLINE_ERR_INVALID_ADDRESS: i32 = 9;
pub const OFFLINE_ERR_INVALID_CELL: i32 = 10;
pub const OFFLINE_ERR_INVALID_BOC: i32 = 11;
pub const OFFLINE_ERR_CRC_MISMATCH: i32 = 12;
pub const OFFLINE_ERR_INVALID_KEY: i32 = 13;
pub const OFFLINE_ERR_INVALID_SIGNATURE: i32 = 14;
pub const OFFLINE_ERR_INVALID_CHAIN: i32 = 15;
pub const OFFLINE_ERR_NOTE_ADDRESS_MISMATCH: i32 = 16;
pub const OFFLINE_ERR_CHAIN_TOO_LONG: i32 = 17;
pub const OFFLINE_ERR_HOLDER_MISMATCH: i32 = 18;
pub const OFFLINE_ERR_INVALID_MESSAGE: i32 = 19;

pub const OFFLINE_ABI_VERSION: u32 = 1;

fn error_code(error: CoreError) -> i32 {
    match error {
        CoreError::CellOverflow => OFFLINE_ERR_CELL_OVERFLOW,
        CoreError::TooManyRefs => OFFLINE_ERR_TOO_MANY_REFS,
        CoreError::InvalidBitLength => OFFLINE_ERR_INVALID_BIT_LENGTH,
        CoreError::IntegerOverflow => OFFLINE_ERR_INTEGER_OVERFLOW,
        CoreError::SliceUnderflow => OFFLINE_ERR_SLICE_UNDERFLOW,
        CoreError::TrailingData => OFFLINE_ERR_TRAILING_DATA,
        CoreError::InvalidCoins => OFFLINE_ERR_INVALID_COINS,
        CoreError::InvalidAddress => OFFLINE_ERR_INVALID_ADDRESS,
        CoreError::InvalidCell => OFFLINE_ERR_INVALID_CELL,
        CoreError::InvalidBoc => OFFLINE_ERR_INVALID_BOC,
        CoreError::CrcMismatch => OFFLINE_ERR_CRC_MISMATCH,
        CoreError::InvalidKey => OFFLINE_ERR_INVALID_KEY,
        CoreError::InvalidSignature => OFFLINE_ERR_INVALID_SIGNATURE,
        CoreError::InvalidChain => OFFLINE_ERR_INVALID_CHAIN,
        CoreError::NoteAddressMismatch => OFFLINE_ERR_NOTE_ADDRESS_MISMATCH,
        CoreError::ChainTooLong => OFFLINE_ERR_CHAIN_TOO_LONG,
        CoreError::HolderMismatch => OFFLINE_ERR_HOLDER_MISMATCH,
        CoreError::InvalidMessage => OFFLINE_ERR_INVALID_MESSAGE,
    }
}

#[repr(C)]
pub struct OfflineBuffer {
    pub data: *mut u8,
    pub len: usize,
}

/// Mirrors `OfflineIssuePayload` in include/offline_core.h.
#[repr(C)]
pub struct OfflineIssuePayload {
    pub query_id: u64,
    pub created_at: u64,
    pub timeout: u32,
    pub jetton_master_workchain: i8,
    pub jetton_master_hash: [u8; 32],
    pub amount_lo: u64,
    pub amount_hi: u64,
}

impl OfflineIssuePayload {
    fn from_core(payload: IssuePayload) -> Self {
        Self {
            query_id: payload.query_id,
            created_at: payload.created_at,
            timeout: payload.timeout,
            jetton_master_workchain: payload.jetton_master.workchain,
            jetton_master_hash: payload.jetton_master.hash,
            amount_lo: payload.amount as u64,
            amount_hi: (payload.amount >> 64) as u64,
        }
    }
}

unsafe fn out_buffer<'a>(out: *mut OfflineBuffer) -> Result<&'a mut OfflineBuffer, i32> {
    if out.is_null() {
        return Err(OFFLINE_ERR_INVALID_ARGUMENT);
    }
    let out = unsafe { &mut *out };
    out.data = ptr::null_mut();
    out.len = 0;
    Ok(out)
}

fn store_bytes(out: &mut OfflineBuffer, bytes: Vec<u8>) {
    if bytes.is_empty() {
        out.data = ptr::null_mut();
        out.len = 0;
        return;
    }
    let boxed = bytes.into_boxed_slice();
    let len = boxed.len();
    out.data = Box::into_raw(boxed) as *mut u8;
    out.len = len;
}

unsafe fn read_slice<'a>(data: *const u8, len: usize) -> Result<&'a [u8], i32> {
    if len == 0 {
        return Ok(&[]);
    }
    if data.is_null() {
        return Err(OFFLINE_ERR_INVALID_ARGUMENT);
    }
    Ok(unsafe { slice::from_raw_parts(data, len) })
}

unsafe fn read_str<'a>(data: *const u8, len: usize) -> Result<&'a str, i32> {
    let bytes = unsafe { read_slice(data, len)? };
    core::str::from_utf8(bytes).map_err(|_| OFFLINE_ERR_INVALID_ARGUMENT)
}

unsafe fn read_array<const N: usize>(data: *const u8) -> Result<[u8; N], i32> {
    if data.is_null() {
        return Err(OFFLINE_ERR_INVALID_ARGUMENT);
    }
    let mut out = [0u8; N];
    unsafe {
        ptr::copy_nonoverlapping(data, out.as_mut_ptr(), N);
    }
    Ok(out)
}

unsafe fn write_array<const N: usize>(out: *mut u8, value: &[u8; N]) -> Result<(), i32> {
    if out.is_null() {
        return Err(OFFLINE_ERR_INVALID_ARGUMENT);
    }
    unsafe {
        ptr::copy_nonoverlapping(value.as_ptr(), out, N);
    }
    Ok(())
}

unsafe fn write_value<T>(out: *mut T, value: T) -> Result<(), i32> {
    if out.is_null() {
        return Err(OFFLINE_ERR_INVALID_ARGUMENT);
    }
    unsafe {
        ptr::write(out, value);
    }
    Ok(())
}

unsafe fn address_from_parts(workchain: i8, hash_ptr: *const u8) -> Result<TonAddress, i32> {
    let hash = unsafe { read_array::<32>(hash_ptr)? };
    Ok(TonAddress::new(workchain, hash))
}

fn boc_error_code(error: offline_core::boc::Error) -> i32 {
    match error {
        offline_core::boc::Error::BadChecksum => OFFLINE_ERR_CRC_MISMATCH,
        _ => OFFLINE_ERR_INVALID_BOC,
    }
}

unsafe fn cell_from_boc(data: *const u8, len: usize) -> Result<Cell, i32> {
    let bytes = unsafe { read_slice(data, len)? };
    Cell::from_boc(bytes).map_err(boc_error_code)
}

fn build_boc(cell: &Cell) -> Vec<u8> {
    cell.to_boc()
}

#[no_mangle]
pub extern "C" fn offline_abi_version() -> u32 {
    OFFLINE_ABI_VERSION
}

#[no_mangle]
pub unsafe extern "C" fn offline_buffer_free(buffer: *mut OfflineBuffer) {
    if buffer.is_null() {
        return;
    }
    let buffer = unsafe { &mut *buffer };
    if !buffer.data.is_null() && buffer.len != 0 {
        let slice_ptr = ptr::slice_from_raw_parts_mut(buffer.data, buffer.len);
        unsafe {
            drop(Box::from_raw(slice_ptr));
        }
    }
    buffer.data = ptr::null_mut();
    buffer.len = 0;
}

#[no_mangle]
pub unsafe extern "C" fn offline_base64url_encode(
    data: *const u8,
    data_len: usize,
    out: *mut OfflineBuffer,
) -> i32 {
    let result = (|| -> Result<(), i32> {
        let out = unsafe { out_buffer(out)? };
        let bytes = unsafe { read_slice(data, data_len)? };
        store_bytes(out, base64url::encode(bytes).into_bytes());
        Ok(())
    })();
    match result {
        Ok(()) => OFFLINE_OK,
        Err(code) => code,
    }
}

#[no_mangle]
pub unsafe extern "C" fn offline_address_parse(
    text: *const u8,
    text_len: usize,
    out_workchain: *mut i8,
    out_hash32: *mut u8,
) -> i32 {
    let result = (|| -> Result<(), i32> {
        let text = unsafe { read_str(text, text_len)? };
        let address = TonAddress::from_raw(text).map_err(|_| OFFLINE_ERR_INVALID_ADDRESS)?;
        if out_workchain.is_null() || out_hash32.is_null() {
            return Err(OFFLINE_ERR_INVALID_ARGUMENT);
        }
        unsafe {
            ptr::write(out_workchain, address.workchain);
            write_array(out_hash32, &address.hash)?;
        }
        Ok(())
    })();
    match result {
        Ok(()) => OFFLINE_OK,
        Err(code) => code,
    }
}

#[no_mangle]
pub unsafe extern "C" fn offline_cell_hash(
    boc: *const u8,
    boc_len: usize,
    out_hash32: *mut u8,
) -> i32 {
    let result = (|| -> Result<(), i32> {
        if out_hash32.is_null() {
            return Err(OFFLINE_ERR_INVALID_ARGUMENT);
        }
        let cell = unsafe { cell_from_boc(boc, boc_len)? };
        unsafe { write_array(out_hash32, &cell.hash())? };
        Ok(())
    })();
    match result {
        Ok(()) => OFFLINE_OK,
        Err(code) => code,
    }
}

#[no_mangle]
pub unsafe extern "C" fn offline_ed25519_public_key(
    seed32: *const u8,
    out_public_key32: *mut u8,
) -> i32 {
    let result = (|| -> Result<(), i32> {
        let seed = unsafe { read_array::<ED25519_SEED_LEN>(seed32)? };
        let public_key = ed25519_public_key(&seed);
        unsafe { write_array(out_public_key32, &public_key)? };
        Ok(())
    })();
    match result {
        Ok(()) => OFFLINE_OK,
        Err(code) => code,
    }
}

#[no_mangle]
pub unsafe extern "C" fn offline_ed25519_sign(
    seed32: *const u8,
    message: *const u8,
    message_len: usize,
    out_signature64: *mut u8,
) -> i32 {
    let result = (|| -> Result<(), i32> {
        let seed = unsafe { read_array::<ED25519_SEED_LEN>(seed32)? };
        let message = unsafe { read_slice(message, message_len)? };
        let signature = ed25519_sign(&seed, message);
        unsafe { write_array(out_signature64, &signature)? };
        Ok(())
    })();
    match result {
        Ok(()) => OFFLINE_OK,
        Err(code) => code,
    }
}

#[no_mangle]
pub unsafe extern "C" fn offline_ed25519_verify(
    public_key32: *const u8,
    message: *const u8,
    message_len: usize,
    signature64: *const u8,
) -> i32 {
    let result = (|| -> Result<(), i32> {
        let public_key = unsafe { read_array::<ED25519_PUBLIC_KEY_LEN>(public_key32)? };
        let message = unsafe { read_slice(message, message_len)? };
        let signature = unsafe { read_array::<ED25519_SIGNATURE_LEN>(signature64)? };
        ed25519_verify(&public_key, message, &signature).map_err(error_code)?;
        Ok(())
    })();
    match result {
        Ok(()) => OFFLINE_OK,
        Err(code) => code,
    }
}

#[no_mangle]
pub unsafe extern "C" fn offline_build_initial_note(
    workchain: i8,
    addr_hash32: *const u8,
    out_boc: *mut OfflineBuffer,
) -> i32 {
    let result = (|| -> Result<(), i32> {
        let out = unsafe { out_buffer(out_boc)? };
        let address = unsafe { address_from_parts(workchain, addr_hash32)? };
        let cell = note::build_initial_note(&address).map_err(error_code)?;
        store_bytes(out, build_boc(&cell));
        Ok(())
    })();
    match result {
        Ok(()) => OFFLINE_OK,
        Err(code) => code,
    }
}

#[no_mangle]
pub unsafe extern "C" fn offline_parse_initial_note(
    boc: *const u8,
    boc_len: usize,
    out_workchain: *mut i8,
    out_hash32: *mut u8,
) -> i32 {
    let result = (|| -> Result<(), i32> {
        if out_workchain.is_null() || out_hash32.is_null() {
            return Err(OFFLINE_ERR_INVALID_ARGUMENT);
        }
        let cell = unsafe { cell_from_boc(boc, boc_len)? };
        let address = note::parse_initial_note(&cell).map_err(error_code)?;
        unsafe {
            ptr::write(out_workchain, address.workchain);
            write_array(out_hash32, &address.hash)?;
        }
        Ok(())
    })();
    match result {
        Ok(()) => OFFLINE_OK,
        Err(code) => code,
    }
}

#[no_mangle]
pub unsafe extern "C" fn offline_build_root_signed_note(
    note_workchain: i8,
    note_hash32: *const u8,
    holder_public_key32: *const u8,
    authority_seed32: *const u8,
    out_boc: *mut OfflineBuffer,
) -> i32 {
    let result = (|| -> Result<(), i32> {
        let out = unsafe { out_buffer(out_boc)? };
        let note_address = unsafe { address_from_parts(note_workchain, note_hash32)? };
        let holder_public_key =
            unsafe { read_array::<ED25519_PUBLIC_KEY_LEN>(holder_public_key32)? };
        let authority_seed = unsafe { read_array::<ED25519_SEED_LEN>(authority_seed32)? };
        let cell = note::build_root_signed_note(&note_address, &holder_public_key, &authority_seed)
            .map_err(error_code)?;
        store_bytes(out, build_boc(&cell));
        Ok(())
    })();
    match result {
        Ok(()) => OFFLINE_OK,
        Err(code) => code,
    }
}

#[no_mangle]
pub unsafe extern "C" fn offline_build_signed_note(
    data_boc: *const u8,
    data_boc_len: usize,
    recipient_public_key32: *const u8,
    signer_seed32: *const u8,
    out_boc: *mut OfflineBuffer,
) -> i32 {
    let result = (|| -> Result<(), i32> {
        let out = unsafe { out_buffer(out_boc)? };
        let data = unsafe { cell_from_boc(data_boc, data_boc_len)? };
        let recipient = unsafe { read_array::<ED25519_PUBLIC_KEY_LEN>(recipient_public_key32)? };
        let seed = unsafe { read_array::<ED25519_SEED_LEN>(signer_seed32)? };
        let cell = note::build_signed_note(&data, &recipient, &seed).map_err(error_code)?;
        store_bytes(out, build_boc(&cell));
        Ok(())
    })();
    match result {
        Ok(()) => OFFLINE_OK,
        Err(code) => code,
    }
}

#[no_mangle]
pub unsafe extern "C" fn offline_append_signed_note(
    previous_boc: *const u8,
    previous_boc_len: usize,
    new_holder_public_key32: *const u8,
    current_holder_seed32: *const u8,
    out_boc: *mut OfflineBuffer,
) -> i32 {
    let result = (|| -> Result<(), i32> {
        let out = unsafe { out_buffer(out_boc)? };
        let previous = unsafe { cell_from_boc(previous_boc, previous_boc_len)? };
        let new_holder = unsafe { read_array::<ED25519_PUBLIC_KEY_LEN>(new_holder_public_key32)? };
        let seed = unsafe { read_array::<ED25519_SEED_LEN>(current_holder_seed32)? };
        let cell = note::append_signed_note(&previous, &new_holder, &seed).map_err(error_code)?;
        store_bytes(out, build_boc(&cell));
        Ok(())
    })();
    match result {
        Ok(()) => OFFLINE_OK,
        Err(code) => code,
    }
}

#[no_mangle]
pub unsafe extern "C" fn offline_calc_signed_note_hash(
    data_boc: *const u8,
    data_boc_len: usize,
    recipient_public_key32: *const u8,
    out_hash32: *mut u8,
) -> i32 {
    let result = (|| -> Result<(), i32> {
        if out_hash32.is_null() {
            return Err(OFFLINE_ERR_INVALID_ARGUMENT);
        }
        let data = unsafe { cell_from_boc(data_boc, data_boc_len)? };
        let recipient = unsafe { read_array::<ED25519_PUBLIC_KEY_LEN>(recipient_public_key32)? };
        let hash = note::calc_signed_note_hash(&data, &recipient).map_err(error_code)?;
        unsafe { write_array(out_hash32, &hash)? };
        Ok(())
    })();
    match result {
        Ok(()) => OFFLINE_OK,
        Err(code) => code,
    }
}

#[no_mangle]
pub unsafe extern "C" fn offline_verify_note_chain(
    chain_boc: *const u8,
    chain_boc_len: usize,
    expected_note_workchain: i8,
    expected_note_hash32: *const u8,
    issuer_public_key32: *const u8,
    max_links: usize,
    out_holder_public_key32: *mut u8,
    out_links: *mut usize,
) -> i32 {
    let result = (|| -> Result<(), i32> {
        if out_holder_public_key32.is_null() || out_links.is_null() {
            return Err(OFFLINE_ERR_INVALID_ARGUMENT);
        }
        let chain = unsafe { cell_from_boc(chain_boc, chain_boc_len)? };
        let expected_address =
            unsafe { address_from_parts(expected_note_workchain, expected_note_hash32)? };
        let issuer_public_key =
            unsafe { read_array::<ED25519_PUBLIC_KEY_LEN>(issuer_public_key32)? };
        let verified =
            note::verify_note_chain(&chain, &expected_address, &issuer_public_key, max_links)
                .map_err(error_code)?;
        unsafe {
            write_array(out_holder_public_key32, &verified.holder_public_key)?;
            write_value(out_links, verified.links)?;
        }
        Ok(())
    })();
    match result {
        Ok(()) => OFFLINE_OK,
        Err(code) => code,
    }
}

#[no_mangle]
pub unsafe extern "C" fn offline_calc_withdrawal_hash(
    note_workchain: i8,
    note_hash32: *const u8,
    destination_workchain: i8,
    destination_hash32: *const u8,
    attachment_boc: *const u8,
    attachment_boc_len: usize,
    out_hash32: *mut u8,
) -> i32 {
    let result = (|| -> Result<(), i32> {
        if out_hash32.is_null() {
            return Err(OFFLINE_ERR_INVALID_ARGUMENT);
        }
        let note_address = unsafe { address_from_parts(note_workchain, note_hash32)? };
        let destination = unsafe { address_from_parts(destination_workchain, destination_hash32)? };
        let attachment = unsafe { cell_from_boc(attachment_boc, attachment_boc_len)? };
        let hash = note::calc_withdrawal_hash(&note_address, &destination, &attachment)
            .map_err(error_code)?;
        unsafe { write_array(out_hash32, &hash)? };
        Ok(())
    })();
    match result {
        Ok(()) => OFFLINE_OK,
        Err(code) => code,
    }
}

#[no_mangle]
pub unsafe extern "C" fn offline_sign_withdrawal(
    holder_seed32: *const u8,
    note_workchain: i8,
    note_hash32: *const u8,
    destination_workchain: i8,
    destination_hash32: *const u8,
    attachment_boc: *const u8,
    attachment_boc_len: usize,
    out_signature64: *mut u8,
) -> i32 {
    let result = (|| -> Result<(), i32> {
        let seed = unsafe { read_array::<ED25519_SEED_LEN>(holder_seed32)? };
        let note_address = unsafe { address_from_parts(note_workchain, note_hash32)? };
        let destination = unsafe { address_from_parts(destination_workchain, destination_hash32)? };
        let attachment = unsafe { cell_from_boc(attachment_boc, attachment_boc_len)? };
        let signature = note::sign_withdrawal(&seed, &note_address, &destination, &attachment)
            .map_err(error_code)?;
        unsafe { write_array(out_signature64, &signature)? };
        Ok(())
    })();
    match result {
        Ok(()) => OFFLINE_OK,
        Err(code) => code,
    }
}

#[no_mangle]
pub unsafe extern "C" fn offline_verify_withdrawal_signature(
    holder_public_key32: *const u8,
    note_workchain: i8,
    note_hash32: *const u8,
    destination_workchain: i8,
    destination_hash32: *const u8,
    attachment_boc: *const u8,
    attachment_boc_len: usize,
    signature64: *const u8,
) -> i32 {
    let result = (|| -> Result<(), i32> {
        let holder_public_key =
            unsafe { read_array::<ED25519_PUBLIC_KEY_LEN>(holder_public_key32)? };
        let note_address = unsafe { address_from_parts(note_workchain, note_hash32)? };
        let destination = unsafe { address_from_parts(destination_workchain, destination_hash32)? };
        let attachment = unsafe { cell_from_boc(attachment_boc, attachment_boc_len)? };
        let signature = unsafe { read_array::<ED25519_SIGNATURE_LEN>(signature64)? };
        note::verify_withdrawal_signature(
            &holder_public_key,
            &note_address,
            &destination,
            &attachment,
            &signature,
        )
        .map_err(error_code)?;
        Ok(())
    })();
    match result {
        Ok(()) => OFFLINE_OK,
        Err(code) => code,
    }
}

#[no_mangle]
pub unsafe extern "C" fn offline_build_pay_message(
    destination_workchain: i8,
    destination_hash32: *const u8,
    attachment_boc: *const u8,
    attachment_boc_len: usize,
    signature64: *const u8,
    out_boc: *mut OfflineBuffer,
) -> i32 {
    let result = (|| -> Result<(), i32> {
        let out = unsafe { out_buffer(out_boc)? };
        let destination = unsafe { address_from_parts(destination_workchain, destination_hash32)? };
        let attachment = unsafe { cell_from_boc(attachment_boc, attachment_boc_len)? };
        let signature = unsafe { read_array::<ED25519_SIGNATURE_LEN>(signature64)? };
        let cell =
            note::build_pay_message(&destination, &attachment, &signature).map_err(error_code)?;
        store_bytes(out, build_boc(&cell));
        Ok(())
    })();
    match result {
        Ok(()) => OFFLINE_OK,
        Err(code) => code,
    }
}

#[no_mangle]
pub unsafe extern "C" fn offline_build_issue_payload(
    query_id: u64,
    created_at: u64,
    timeout: u32,
    amount: u64,
    jetton_master_workchain: i8,
    jetton_master_hash32: *const u8,
    wallet_code_boc: *const u8,
    wallet_code_boc_len: usize,
    out_boc: *mut OfflineBuffer,
) -> i32 {
    let result = (|| -> Result<(), i32> {
        let out = unsafe { out_buffer(out_boc)? };
        let jetton_master =
            unsafe { address_from_parts(jetton_master_workchain, jetton_master_hash32)? };
        let wallet_code = unsafe { cell_from_boc(wallet_code_boc, wallet_code_boc_len)? };
        let cell = note::build_issue_payload(
            query_id,
            created_at,
            timeout,
            amount as u128,
            &jetton_master,
            &wallet_code,
        )
        .map_err(error_code)?;
        store_bytes(out, build_boc(&cell));
        Ok(())
    })();
    match result {
        Ok(()) => OFFLINE_OK,
        Err(code) => code,
    }
}

#[no_mangle]
pub unsafe extern "C" fn offline_parse_issue_payload(
    payload_boc: *const u8,
    payload_boc_len: usize,
    out_payload: *mut OfflineIssuePayload,
) -> i32 {
    let result = (|| -> Result<(), i32> {
        if out_payload.is_null() {
            return Err(OFFLINE_ERR_INVALID_ARGUMENT);
        }
        let payload_cell = unsafe { cell_from_boc(payload_boc, payload_boc_len)? };
        let payload = note::parse_issue_payload(&payload_cell).map_err(error_code)?;
        unsafe { write_value(out_payload, OfflineIssuePayload::from_core(payload))? };
        Ok(())
    })();
    match result {
        Ok(()) => OFFLINE_OK,
        Err(code) => code,
    }
}

#[no_mangle]
pub unsafe extern "C" fn offline_build_issue_request(
    payload_boc: *const u8,
    payload_boc_len: usize,
    domain_boc: *const u8,
    domain_boc_len: usize,
    authority_seed32: *const u8,
    out_boc: *mut OfflineBuffer,
) -> i32 {
    let result = (|| -> Result<(), i32> {
        let out = unsafe { out_buffer(out_boc)? };
        let payload = unsafe { cell_from_boc(payload_boc, payload_boc_len)? };
        let domain = unsafe { cell_from_boc(domain_boc, domain_boc_len)? };
        let seed = unsafe { read_array::<ED25519_SEED_LEN>(authority_seed32)? };
        let request = note::build_issue_request(&payload, &domain, &seed).map_err(error_code)?;
        store_bytes(out, build_boc(&request));
        Ok(())
    })();
    match result {
        Ok(()) => OFFLINE_OK,
        Err(code) => code,
    }
}

#[no_mangle]
pub unsafe extern "C" fn offline_verify_issue_request(
    request_boc: *const u8,
    request_boc_len: usize,
    domain_boc: *const u8,
    domain_boc_len: usize,
    authority_public_key32: *const u8,
    out_payload: *mut OfflineIssuePayload,
) -> i32 {
    let result = (|| -> Result<(), i32> {
        if out_payload.is_null() {
            return Err(OFFLINE_ERR_INVALID_ARGUMENT);
        }
        let request = unsafe { cell_from_boc(request_boc, request_boc_len)? };
        let domain = unsafe { cell_from_boc(domain_boc, domain_boc_len)? };
        let authority_public_key =
            unsafe { read_array::<ED25519_PUBLIC_KEY_LEN>(authority_public_key32)? };
        let payload = note::verify_issue_request(&request, &domain, &authority_public_key)
            .map_err(error_code)?;
        unsafe { write_value(out_payload, OfflineIssuePayload::from_core(payload))? };
        Ok(())
    })();
    match result {
        Ok(()) => OFFLINE_OK,
        Err(code) => code,
    }
}

#[no_mangle]
pub unsafe extern "C" fn offline_ephemeral_certificate_message(
    master_public_key: *const u8,
    master_public_key_len: usize,
    ephemeral_public_key: *const u8,
    ephemeral_public_key_len: usize,
    out: *mut OfflineBuffer,
) -> i32 {
    let result = (|| -> Result<(), i32> {
        let out = unsafe { out_buffer(out)? };
        let master = unsafe { read_slice(master_public_key, master_public_key_len)? };
        let ephemeral = unsafe { read_slice(ephemeral_public_key, ephemeral_public_key_len)? };
        store_bytes(out, auth::ephemeral_certificate_message(master, ephemeral));
        Ok(())
    })();
    match result {
        Ok(()) => OFFLINE_OK,
        Err(code) => code,
    }
}

#[no_mangle]
pub unsafe extern "C" fn offline_login_proof_message(
    master_public_key: *const u8,
    master_public_key_len: usize,
    ephemeral_public_key: *const u8,
    ephemeral_public_key_len: usize,
    timestamp: i64,
    nonce: *const u8,
    nonce_len: usize,
    out: *mut OfflineBuffer,
) -> i32 {
    let result = (|| -> Result<(), i32> {
        let out = unsafe { out_buffer(out)? };
        let master = unsafe { read_slice(master_public_key, master_public_key_len)? };
        let ephemeral = unsafe { read_slice(ephemeral_public_key, ephemeral_public_key_len)? };
        let nonce = unsafe { read_slice(nonce, nonce_len)? };
        store_bytes(
            out,
            auth::login_proof_message(master, ephemeral, timestamp, nonce),
        );
        Ok(())
    })();
    match result {
        Ok(()) => OFFLINE_OK,
        Err(code) => code,
    }
}

#[no_mangle]
pub unsafe extern "C" fn offline_request_signature_message(
    method: *const u8,
    method_len: usize,
    path: *const u8,
    path_len: usize,
    raw_query: *const u8,
    raw_query_len: usize,
    raw_body: *const u8,
    raw_body_len: usize,
    timestamp: i64,
    nonce_b64url: *const u8,
    nonce_b64url_len: usize,
    session_id: *const u8,
    session_id_len: usize,
    out: *mut OfflineBuffer,
) -> i32 {
    let result = (|| -> Result<(), i32> {
        let out = unsafe { out_buffer(out)? };
        let method = unsafe { read_str(method, method_len)? };
        let path = unsafe { read_str(path, path_len)? };
        let raw_query = unsafe { read_str(raw_query, raw_query_len)? };
        let raw_body = unsafe { read_slice(raw_body, raw_body_len)? };
        let nonce_b64url = unsafe { read_str(nonce_b64url, nonce_b64url_len)? };
        let session_id = unsafe { read_str(session_id, session_id_len)? };
        store_bytes(
            out,
            auth::request_signature_message(
                method,
                path,
                raw_query,
                raw_body,
                timestamp,
                nonce_b64url,
                session_id,
            ),
        );
        Ok(())
    })();
    match result {
        Ok(()) => OFFLINE_OK,
        Err(code) => code,
    }
}
