use std::ptr;
use std::slice;

use offline_ffi::*;

struct Buffer {
    raw: OfflineBuffer,
}

impl Buffer {
    fn new() -> Self {
        Self {
            raw: OfflineBuffer {
                data: ptr::null_mut(),
                len: 0,
            },
        }
    }

    fn as_slice(&self) -> &[u8] {
        if self.raw.data.is_null() || self.raw.len == 0 {
            &[]
        } else {
            unsafe { slice::from_raw_parts(self.raw.data, self.raw.len) }
        }
    }
}

impl Drop for Buffer {
    fn drop(&mut self) {
        unsafe { offline_buffer_free(&mut self.raw) };
    }
}

fn hash(byte: u8) -> [u8; 32] {
    [byte; 32]
}

#[test]
fn ffi_abi_and_primitive_helpers() {
    assert_eq!(offline_abi_version(), OFFLINE_ABI_VERSION);

    let mut encoded = Buffer::new();
    let status = unsafe { offline_base64url_encode(b"foobar".as_ptr(), 6, &mut encoded.raw) };
    assert_eq!(status, OFFLINE_OK);
    assert_eq!(encoded.as_slice(), b"Zm9vYmFy");

    let text = b"0:2222222222222222222222222222222222222222222222222222222222222222";
    let mut workchain = 0i8;
    let mut parsed_hash = [0u8; 32];
    let status = unsafe {
        offline_address_parse(
            text.as_ptr(),
            text.len(),
            &mut workchain,
            parsed_hash.as_mut_ptr(),
        )
    };
    assert_eq!(status, OFFLINE_OK);
    assert_eq!(workchain, 0);
    assert_eq!(parsed_hash, [0x22; 32]);

    let status = unsafe {
        offline_address_parse(
            b"bogus".as_ptr(),
            5,
            &mut workchain,
            parsed_hash.as_mut_ptr(),
        )
    };
    assert_eq!(status, OFFLINE_ERR_INVALID_ADDRESS);
}

#[test]
fn ffi_ed25519_and_note_chain_flow() {
    let authority_seed = [1u8; 32];
    let alice_seed = [2u8; 32];
    let bob_seed = [3u8; 32];
    let mut authority_pub = [0u8; 32];
    let mut alice_pub = [0u8; 32];
    let mut bob_pub = [0u8; 32];
    for (seed, out) in [
        (&authority_seed, &mut authority_pub),
        (&alice_seed, &mut alice_pub),
        (&bob_seed, &mut bob_pub),
    ] {
        let status = unsafe { offline_ed25519_public_key(seed.as_ptr(), out.as_mut_ptr()) };
        assert_eq!(status, OFFLINE_OK);
    }

    let mut signature = [0u8; 64];
    let status = unsafe {
        offline_ed25519_sign(
            alice_seed.as_ptr(),
            b"hello".as_ptr(),
            5,
            signature.as_mut_ptr(),
        )
    };
    assert_eq!(status, OFFLINE_OK);
    let status = unsafe {
        offline_ed25519_verify(alice_pub.as_ptr(), b"hello".as_ptr(), 5, signature.as_ptr())
    };
    assert_eq!(status, OFFLINE_OK);
    let status = unsafe {
        offline_ed25519_verify(bob_pub.as_ptr(), b"hello".as_ptr(), 5, signature.as_ptr())
    };
    assert_eq!(status, OFFLINE_ERR_INVALID_SIGNATURE);

    let note_hash = hash(0x22);
    let mut root = Buffer::new();
    let status = unsafe {
        offline_build_root_signed_note(
            0,
            note_hash.as_ptr(),
            alice_pub.as_ptr(),
            authority_seed.as_ptr(),
            &mut root.raw,
        )
    };
    assert_eq!(status, OFFLINE_OK);
    assert!(!root.as_slice().is_empty());

    let mut holder_pub = [0u8; 32];
    let mut links = 0usize;
    let status = unsafe {
        offline_verify_note_chain(
            root.raw.data,
            root.raw.len,
            0,
            note_hash.as_ptr(),
            authority_pub.as_ptr(),
            10,
            holder_pub.as_mut_ptr(),
            &mut links,
        )
    };
    assert_eq!(status, OFFLINE_OK);
    assert_eq!(holder_pub, alice_pub);
    assert_eq!(links, 1);

    let mut chain = Buffer::new();
    let status = unsafe {
        offline_append_signed_note(
            root.raw.data,
            root.raw.len,
            bob_pub.as_ptr(),
            alice_seed.as_ptr(),
            &mut chain.raw,
        )
    };
    assert_eq!(status, OFFLINE_OK);

    let mut wrong_seed_chain = Buffer::new();
    let status = unsafe {
        offline_append_signed_note(
            root.raw.data,
            root.raw.len,
            bob_pub.as_ptr(),
            bob_seed.as_ptr(),
            &mut wrong_seed_chain.raw,
        )
    };
    assert_eq!(status, OFFLINE_ERR_HOLDER_MISMATCH);

    let status = unsafe {
        offline_verify_note_chain(
            chain.raw.data,
            chain.raw.len,
            0,
            note_hash.as_ptr(),
            authority_pub.as_ptr(),
            10,
            holder_pub.as_mut_ptr(),
            &mut links,
        )
    };
    assert_eq!(status, OFFLINE_OK);
    assert_eq!(holder_pub, bob_pub);
    assert_eq!(links, 2);

    let wrong_note_hash = hash(0x33);
    let status = unsafe {
        offline_verify_note_chain(
            chain.raw.data,
            chain.raw.len,
            0,
            wrong_note_hash.as_ptr(),
            authority_pub.as_ptr(),
            10,
            holder_pub.as_mut_ptr(),
            &mut links,
        )
    };
    assert_eq!(status, OFFLINE_ERR_NOTE_ADDRESS_MISMATCH);

    let mut cell_hash = [0u8; 32];
    let status =
        unsafe { offline_cell_hash(chain.raw.data, chain.raw.len, cell_hash.as_mut_ptr()) };
    assert_eq!(status, OFFLINE_OK);
    assert_ne!(cell_hash, [0u8; 32]);

    // Withdrawal and Pay message.
    let destination_hash = hash(0x66);
    let mut withdrawal_signature = [0u8; 64];
    let status = unsafe {
        offline_sign_withdrawal(
            bob_seed.as_ptr(),
            0,
            note_hash.as_ptr(),
            0,
            destination_hash.as_ptr(),
            chain.raw.data,
            chain.raw.len,
            withdrawal_signature.as_mut_ptr(),
        )
    };
    assert_eq!(status, OFFLINE_OK);
    let status = unsafe {
        offline_verify_withdrawal_signature(
            bob_pub.as_ptr(),
            0,
            note_hash.as_ptr(),
            0,
            destination_hash.as_ptr(),
            chain.raw.data,
            chain.raw.len,
            withdrawal_signature.as_ptr(),
        )
    };
    assert_eq!(status, OFFLINE_OK);
    let status = unsafe {
        offline_verify_withdrawal_signature(
            alice_pub.as_ptr(),
            0,
            note_hash.as_ptr(),
            0,
            destination_hash.as_ptr(),
            chain.raw.data,
            chain.raw.len,
            withdrawal_signature.as_ptr(),
        )
    };
    assert_eq!(status, OFFLINE_ERR_INVALID_SIGNATURE);

    let mut pay = Buffer::new();
    let status = unsafe {
        offline_build_pay_message(
            0,
            destination_hash.as_ptr(),
            chain.raw.data,
            chain.raw.len,
            withdrawal_signature.as_ptr(),
            &mut pay.raw,
        )
    };
    assert_eq!(status, OFFLINE_OK);
    assert!(!pay.as_slice().is_empty());
}

#[test]
fn ffi_issue_and_auth_messages() {
    let authority_seed = [7u8; 32];
    let mut authority_pub = [0u8; 32];
    unsafe {
        offline_ed25519_public_key(authority_seed.as_ptr(), authority_pub.as_mut_ptr());
    }

    // wallet code = cell with 0xdeadbeef.
    let mut wallet_code_seed = Buffer::new();
    let status =
        unsafe { offline_build_initial_note(0, hash(0x11).as_ptr(), &mut wallet_code_seed.raw) };
    assert_eq!(status, OFFLINE_OK);

    let mut payload = Buffer::new();
    let status = unsafe {
        offline_build_issue_payload(
            42,
            1_700_000_000,
            3600,
            100_000_000,
            0,
            hash(0x11).as_ptr(),
            wallet_code_seed.raw.data,
            wallet_code_seed.raw.len,
            &mut payload.raw,
        )
    };
    assert_eq!(status, OFFLINE_OK);

    let mut parsed = OfflineIssuePayload {
        query_id: 0,
        created_at: 0,
        timeout: 0,
        jetton_master_workchain: 0,
        jetton_master_hash: [0; 32],
        amount_lo: 0,
        amount_hi: 0,
    };
    let status =
        unsafe { offline_parse_issue_payload(payload.raw.data, payload.raw.len, &mut parsed) };
    assert_eq!(status, OFFLINE_OK);
    assert_eq!(parsed.query_id, 42);
    assert_eq!(parsed.created_at, 1_700_000_000);
    assert_eq!(parsed.timeout, 3600);
    assert_eq!(parsed.amount_lo, 100_000_000);
    assert_eq!(parsed.amount_hi, 0);
    assert_eq!(parsed.jetton_master_workchain, 0);
    assert_eq!(parsed.jetton_master_hash, hash(0x11));

    let mut domain = Buffer::new();
    let status = unsafe { offline_build_initial_note(0, hash(0x0f).as_ptr(), &mut domain.raw) };
    assert_eq!(status, OFFLINE_OK);

    let mut request = Buffer::new();
    let status = unsafe {
        offline_build_issue_request(
            payload.raw.data,
            payload.raw.len,
            domain.raw.data,
            domain.raw.len,
            authority_seed.as_ptr(),
            &mut request.raw,
        )
    };
    assert_eq!(status, OFFLINE_OK);

    let mut verified = parsed;
    let status = unsafe {
        offline_verify_issue_request(
            request.raw.data,
            request.raw.len,
            domain.raw.data,
            domain.raw.len,
            authority_pub.as_ptr(),
            &mut verified,
        )
    };
    assert_eq!(status, OFFLINE_OK);
    assert_eq!(verified.query_id, 42);
    assert_eq!(verified.amount_lo, 100_000_000);
    assert_eq!(verified.jetton_master_hash, hash(0x11));

    let wrong_domain = {
        let mut b = Buffer::new();
        unsafe {
            offline_build_initial_note(0, hash(0x10).as_ptr(), &mut b.raw);
        }
        b
    };
    let status = unsafe {
        offline_verify_issue_request(
            request.raw.data,
            request.raw.len,
            wrong_domain.raw.data,
            wrong_domain.raw.len,
            authority_pub.as_ptr(),
            &mut verified,
        )
    };
    assert_eq!(status, OFFLINE_ERR_INVALID_SIGNATURE);

    // Auth canonical messages.
    let master = [1u8, 2, 3];
    let ephemeral = [0xfb_u8, 0xff, 0xfe];
    let mut cert_message = Buffer::new();
    let status = unsafe {
        offline_ephemeral_certificate_message(
            master.as_ptr(),
            master.len(),
            ephemeral.as_ptr(),
            ephemeral.len(),
            &mut cert_message.raw,
        )
    };
    assert_eq!(status, OFFLINE_OK);
    assert_eq!(cert_message.as_slice(), b"EPHEMERAL_CERT_V1|AQID|-__-");

    let mut request_message = Buffer::new();
    let method = b"POST";
    let path = b"/v1/notes/issue";
    let body = b"{}";
    let nonce = b"nonce_value";
    let session = b"session_123";
    let status = unsafe {
        offline_request_signature_message(
            method.as_ptr(),
            method.len(),
            path.as_ptr(),
            path.len(),
            ptr::null(),
            0,
            body.as_ptr(),
            body.len(),
            1_700_000_000,
            nonce.as_ptr(),
            nonce.len(),
            session.as_ptr(),
            session.len(),
            &mut request_message.raw,
        )
    };
    assert_eq!(status, OFFLINE_OK);
    let message_text = core::str::from_utf8(request_message.as_slice()).unwrap();
    assert!(message_text.starts_with("REQUEST_SIGNATURE_V1\nPOST\n/v1/notes/issue\n\n"));
    assert!(message_text.ends_with("\n1700000000\nnonce_value\nsession_123"));
}

#[test]
fn ffi_error_paths_and_double_free() {
    let mut out = Buffer::new();
    let status = unsafe { offline_build_initial_note(0, ptr::null(), &mut out.raw) };
    assert_eq!(status, OFFLINE_ERR_INVALID_ARGUMENT);

    let mut hash_out = [0u8; 32];
    let status = unsafe { offline_cell_hash(b"garbage".as_ptr(), 7, hash_out.as_mut_ptr()) };
    assert_eq!(status, OFFLINE_ERR_INVALID_BOC);

    let status = unsafe { offline_build_initial_note(0, hash(0x22).as_ptr(), ptr::null_mut()) };
    assert_eq!(status, OFFLINE_ERR_INVALID_ARGUMENT);

    // Freeing a buffer twice (and a null pointer) must be safe.
    let mut maybe_free = Buffer::new();
    unsafe {
        offline_buffer_free(&mut maybe_free.raw);
        offline_buffer_free(&mut maybe_free.raw);
        offline_buffer_free(ptr::null_mut());
    }
}
