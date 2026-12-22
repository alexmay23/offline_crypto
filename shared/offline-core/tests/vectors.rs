use offline_core::boc::crc32c;
use offline_core::crypto::ed25519_public_key;
use offline_core::error::CoreError;
use offline_core::note::{
    append_signed_note, build_initial_note, build_issue_payload, build_issue_request,
    build_pay_message, build_root_signed_note, build_signed_note, calc_signed_note_hash,
    calc_withdrawal_hash, parse_initial_note, parse_issue_payload, parse_pay_message,
    parse_signed_note, sign_withdrawal, verify_issue_request, verify_note_chain,
    verify_withdrawal_signature, NOTE_SIGNED_PREFIX,
};
use offline_core::{Cell, CellBuilder, TonAddress};

fn decode_hex(value: &str) -> Vec<u8> {
    let value: String = value.chars().filter(|c| !c.is_whitespace()).collect();
    assert!(value.len() % 2 == 0);
    let bytes = value.as_bytes();
    let mut out = Vec::with_capacity(bytes.len() / 2);
    for pair in bytes.chunks_exact(2) {
        let hi = (pair[0] as char).to_digit(16).unwrap() as u8;
        let lo = (pair[1] as char).to_digit(16).unwrap() as u8;
        out.push((hi << 4) | lo);
    }
    out
}

fn encode_hex(bytes: &[u8]) -> String {
    let mut out = String::with_capacity(bytes.len() * 2);
    for byte in bytes {
        out.push_str(&format!("{:02x}", byte));
    }
    out
}

fn addr(byte: u8) -> TonAddress {
    TonAddress::new(0, [byte; 32])
}

fn cell_with_u32(value: u32) -> Cell {
    let mut builder = CellBuilder::new();
    builder.store_uint(value as u128, 32).unwrap();
    builder.build().unwrap()
}

fn versioned_initial() -> TonAddress {
    addr(0x22)
}

fn root_cell_with_zero_signature() -> Cell {
    let initial = build_initial_note(&versioned_initial()).unwrap();
    let mut builder = CellBuilder::new();
    builder.store_uint(NOTE_SIGNED_PREFIX as u128, 32).unwrap();
    builder.store_ref(initial).unwrap();
    builder.store_bits(&[0x33; 32], 256).unwrap();
    builder.store_bits(&[0; 64], 512).unwrap();
    builder.build().unwrap()
}

#[test]
fn crc32c_check_value() {
    assert_eq!(crc32c(b"123456789"), 0xe306_9283);
}

#[test]
fn initial_note_matches_go_and_tolk_vector() {
    let note = build_initial_note(&versioned_initial()).unwrap();
    assert_eq!(
        encode_hex(&note.hash()),
        "1a1511961221c7f7e69d71d4fb48b24cbb418353cebe82806893dcef82f372d2"
    );
    assert_eq!(
        encode_hex(&note.to_boc()),
        "b5ee9c7241010101002800004b4e4f5445800444444444444444444444444444444444444444444444444444444444444444507c015ab6"
    );
    let from_go = Cell::from_boc(&decode_hex(
        "b5ee9c7241010101002800004b4e4f5445800444444444444444444444444444444444444444444444444444444444444444507c015ab6",
    ))
    .unwrap();
    assert_eq!(from_go.hash(), note.hash());
    assert_eq!(parse_initial_note(&from_go).unwrap(), versioned_initial());
}

#[test]
fn signed_note_layout_matches_go_and_tolk_vector() {
    let signed = root_cell_with_zero_signature();
    assert_eq!(
        encode_hex(&signed.hash()),
        "b680c8747727260eb3a1fb6fcc5c987e1b61412f2354078a51ad2f4b3e0f709d"
    );
    assert_eq!(
        encode_hex(&signed.to_boc()),
        "b5ee9c7241010201008f0001c85349474e33333333333333333333333333333333333333333333333333333333333333330000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001004b4e4f544580044444444444444444444444444444444444444444444444444444444444444450f6cecd28"
    );
    let parsed = parse_signed_note(&signed).unwrap();
    assert_eq!(parsed.recipient_public_key, [0x33; 32]);
    assert_eq!(parsed.signature, [0; 64]);
    assert_eq!(
        parse_initial_note(&parsed.data).unwrap(),
        versioned_initial()
    );
}

#[test]
fn issue_payload_matches_go_vector() {
    let wallet_code = cell_with_u32(0xdead_beef);
    let payload = build_issue_payload(
        1,
        1_700_000_000,
        3600,
        100_000_000,
        &addr(0x11),
        &wallet_code,
    )
    .unwrap();
    assert_eq!(
        encode_hex(&payload.hash()),
        "60ad813ae669a7350989205ae6a5866cc5468c664090dd9022664a92e72431fa"
    );
    let expected_boc = "b5ee9c724101020100430001730000000000000001000000006553f10000000e10405f5e1008002222222222222222222222222222222222222222222222222222222222222223010008deadbeef8e940b1b";
    assert_eq!(encode_hex(&payload.to_boc()), expected_boc);
    let from_go = Cell::from_boc(&decode_hex(expected_boc)).unwrap();
    assert_eq!(from_go.hash(), payload.hash());
    let decoded = parse_issue_payload(&payload).unwrap();
    assert_eq!(decoded.query_id, 1);
    assert_eq!(decoded.created_at, 1_700_000_000);
    assert_eq!(decoded.timeout, 3600);
    assert_eq!(decoded.amount, 100_000_000);
    assert_eq!(decoded.jetton_master, addr(0x11));
    assert_eq!(decoded.jetton_wallet_code.hash(), wallet_code.hash());
}

#[test]
fn withdrawal_hash_and_pay_message_match_go_vectors() {
    let attachment = root_cell_with_zero_signature();
    let note_address = versioned_initial();
    let destination = addr(0x66);
    let withdrawal_hash = calc_withdrawal_hash(&note_address, &destination, &attachment).unwrap();
    assert_eq!(
        encode_hex(&withdrawal_hash),
        "7cfd8776591dec30f6a4e9010ae07c0d1c9c1a5c40d06fdcef3a0ed8702487c3"
    );

    let mut withdrawal_cell_builder = CellBuilder::new();
    withdrawal_cell_builder.store_uint(0x5749_5448, 32).unwrap();
    withdrawal_cell_builder
        .store_address(&note_address)
        .unwrap();
    withdrawal_cell_builder.store_address(&destination).unwrap();
    withdrawal_cell_builder
        .store_bits(&attachment.hash(), 256)
        .unwrap();
    let withdrawal_cell = withdrawal_cell_builder.build().unwrap();
    assert_eq!(
        encode_hex(&withdrawal_cell.to_boc()),
        "b5ee9c724101010100690000cd574954488004444444444444444444444444444444444444444444444444444444444444445001999999999999999999999999999999999999999999999999999999999999999ada0321d1dc9c983ace87edbf317261f86d8504bc8d501e2946b4bd2cf83dc2767962e46f"
    );

    let pay = build_pay_message(&destination, &attachment, &[0; 64]).unwrap();
    assert_eq!(
        encode_hex(&pay.hash()),
        "3db236018fe5197f76b0cf09dfcad0754e09899a9f608a3adcf34d47bd28453c"
    );
    assert_eq!(
        encode_hex(&pay.to_boc()),
        "b5ee9c724101030100f80001cbfe8f223c800cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc0000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000100101c85349474e33333333333333333333333333333333333333333333333333333333333333330000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000002004b4e4f544580044444444444444444444444444444444444444444444444444444444444444450a4700725"
    );
    let parsed = parse_pay_message(&pay).unwrap();
    assert_eq!(parsed.destination, destination);
    assert_eq!(parsed.attachment.hash(), attachment.hash());
    assert_eq!(parsed.signature, [0; 64]);
}

#[test]
fn boc_roundtrip_with_multiple_refs_and_crc_checks() {
    let mut leaf_a_builder = CellBuilder::new();
    leaf_a_builder.store_uint(123, 10).unwrap();
    let leaf_a = leaf_a_builder.build().unwrap();
    let mut leaf_b_builder = CellBuilder::new();
    leaf_b_builder.store_uint(0xabc, 12).unwrap();
    leaf_b_builder.store_bits(&[1, 2, 3, 4, 5], 40).unwrap();
    let leaf_b = leaf_b_builder.build().unwrap();
    let mut builder = CellBuilder::new();
    builder.store_uint(0x1234, 16).unwrap();
    builder.store_ref(leaf_a.clone()).unwrap();
    builder.store_ref(leaf_b.clone()).unwrap();
    let root = builder.build().unwrap();
    let boc = root.to_boc();
    let parsed = Cell::from_boc(&boc).unwrap();
    assert_eq!(parsed.hash(), root.hash());
    assert_eq!(parsed.data(), root.data());
    assert_eq!(parsed.bit_len(), root.bit_len());
    assert_eq!(parsed.refs().len(), 2);
    assert_eq!(parsed.refs()[0].hash(), leaf_a.hash());
    assert_eq!(parsed.refs()[1].hash(), leaf_b.hash());

    let mut corrupted = boc.clone();
    let last = corrupted.len() - 1;
    corrupted[last] ^= 1;
    assert_eq!(
        Cell::from_boc(&corrupted),
        Err(offline_core::boc::Error::BadChecksum)
    );
    assert_eq!(
        Cell::from_boc(&boc[..boc.len() - 5]),
        Err(offline_core::boc::Error::UnexpectedEof)
    );
}

#[test]
fn note_chain_verify_sign_append_and_withdraw() {
    let authority_seed = [1u8; 32];
    let alice_seed = [2u8; 32];
    let bob_seed = [3u8; 32];
    let carol_seed = [4u8; 32];
    let authority_pub = ed25519_public_key(&authority_seed);
    let alice_pub = ed25519_public_key(&alice_seed);
    let bob_pub = ed25519_public_key(&bob_seed);
    let carol_pub = ed25519_public_key(&carol_seed);
    let note_address = addr(0x22);
    let other_address = addr(0x99);

    let root = build_root_signed_note(&note_address, &alice_pub, &authority_seed).unwrap();
    let verified = verify_note_chain(&root, &note_address, &authority_pub, 10).unwrap();
    assert_eq!(verified.holder_public_key, alice_pub);
    assert_eq!(verified.links, 1);

    // Signature is over calcSignedNoteHash(InitialNote, recipient).
    let initial = parse_signed_note(&root).unwrap().data;
    let signing_hash = calc_signed_note_hash(&initial, &alice_pub).unwrap();
    assert_eq!(root.bit_len(), 800);
    assert!(parse_signed_note(&root).is_ok());
    let signature = parse_signed_note(&root).unwrap().signature;
    offline_core::crypto::ed25519_verify(&authority_pub, &signing_hash, &signature).unwrap();

    let chain2 = append_signed_note(&root, &bob_pub, &alice_seed).unwrap();
    let chain3 = append_signed_note(&chain2, &carol_pub, &bob_seed).unwrap();
    let verified = verify_note_chain(&chain3, &note_address, &authority_pub, 10).unwrap();
    assert_eq!(verified.holder_public_key, carol_pub);
    assert_eq!(verified.links, 3);

    // Wrong note address, wrong issuer key, and link limit.
    assert_eq!(
        verify_note_chain(&chain3, &other_address, &authority_pub, 10),
        Err(CoreError::NoteAddressMismatch)
    );
    let wrong_issuer = ed25519_public_key(&[9u8; 32]);
    assert_eq!(
        verify_note_chain(&chain3, &note_address, &wrong_issuer, 10),
        Err(CoreError::InvalidSignature)
    );
    assert_eq!(
        verify_note_chain(&chain3, &note_address, &authority_pub, 2),
        Err(CoreError::ChainTooLong)
    );

    // Signer seed must match the previous outer recipient.
    assert_eq!(
        append_signed_note(&chain3, &alice_pub, &alice_seed),
        Err(CoreError::HolderMismatch)
    );

    // Tampering with a link's signature breaks verification.
    let parsed_chain3 = parse_signed_note(&chain3).unwrap();
    let mut tampered_signature = parsed_chain3.signature;
    tampered_signature[0] ^= 1;
    let tampered = build_signed_note(
        &parsed_chain3.data,
        &parsed_chain3.recipient_public_key,
        &bob_seed,
    )
    .unwrap();
    // Rebuilding with the correct signer is valid; replacing only the
    // signature on the final link must fail.
    let mut tampered_builder = CellBuilder::new();
    tampered_builder
        .store_uint(NOTE_SIGNED_PREFIX as u128, 32)
        .unwrap();
    tampered_builder.store_ref(parsed_chain3.data).unwrap();
    tampered_builder
        .store_bits(&parsed_chain3.recipient_public_key, 256)
        .unwrap();
    tampered_builder
        .store_bits(&tampered_signature, 512)
        .unwrap();
    let tampered_cell = tampered_builder.build().unwrap();
    assert_eq!(
        verify_note_chain(&tampered_cell, &note_address, &authority_pub, 10),
        Err(CoreError::InvalidSignature)
    );

    // Withdrawal authorization by the final holder.
    let destination = addr(0x66);
    let withdrawal_sig =
        sign_withdrawal(&carol_seed, &note_address, &destination, &chain3).unwrap();
    verify_withdrawal_signature(
        &carol_pub,
        &note_address,
        &destination,
        &chain3,
        &withdrawal_sig,
    )
    .unwrap();
    assert_eq!(
        verify_withdrawal_signature(
            &bob_pub,
            &note_address,
            &destination,
            &chain3,
            &withdrawal_sig,
        ),
        Err(CoreError::InvalidSignature)
    );
    assert_eq!(
        verify_withdrawal_signature(
            &carol_pub,
            &note_address,
            &other_address,
            &chain3,
            &withdrawal_sig,
        ),
        Err(CoreError::InvalidSignature)
    );
    let pay = build_pay_message(&destination, &chain3, &withdrawal_sig).unwrap();
    let parsed_pay = parse_pay_message(&pay).unwrap();
    verify_withdrawal_signature(
        &carol_pub,
        &note_address,
        &parsed_pay.destination,
        &parsed_pay.attachment,
        &parsed_pay.signature,
    )
    .unwrap();
    let _ = tampered;
}

#[test]
fn chain_longer_than_limit_is_rejected_and_full_chain_verifies() {
    let authority_seed = [10u8; 32];
    let authority_pub = ed25519_public_key(&authority_seed);
    let note_address = addr(0x42);
    let first_seed = [11u8; 32];
    let first_pub = ed25519_public_key(&first_seed);
    let mut chain = build_root_signed_note(&note_address, &first_pub, &authority_seed).unwrap();

    let mut previous_seed = first_seed;
    let mut previous_pub = first_pub;
    for index in 0..10u8 {
        let seed = [20 + index; 32];
        let pubkey = ed25519_public_key(&seed);
        chain = append_signed_note(&chain, &pubkey, &previous_seed).unwrap();
        previous_seed = seed;
        previous_pub = pubkey;
    }
    // 11 SignedNote links total.
    assert_eq!(
        verify_note_chain(&chain, &note_address, &authority_pub, 10),
        Err(CoreError::ChainTooLong)
    );
    let verified = verify_note_chain(&chain, &note_address, &authority_pub, 11).unwrap();
    assert_eq!(verified.holder_public_key, previous_pub);
    assert_eq!(verified.links, 11);
}

#[test]
fn issue_request_build_verify_and_tamper() {
    let authority_seed = [1u8; 32];
    let authority_pub = ed25519_public_key(&authority_seed);
    let wallet_code = cell_with_u32(0xdead_beef);
    let payload = build_issue_payload(
        42,
        1_700_000_000,
        3600,
        100_000_000,
        &addr(0x11),
        &wallet_code,
    )
    .unwrap();
    let domain = cell_with_u32(0x0f_f11e);
    let request = build_issue_request(&payload, &domain, &authority_seed).unwrap();
    let parsed = verify_issue_request(&request, &domain, &authority_pub).unwrap();
    assert_eq!(parse_issue_payload(&payload).unwrap(), parsed);
    assert_eq!(parsed.query_id, 42);
    assert_eq!(parsed.amount, 100_000_000);

    let wrong_domain = cell_with_u32(0x0f_f11f);
    assert_eq!(
        verify_issue_request(&request, &wrong_domain, &authority_pub),
        Err(CoreError::InvalidSignature)
    );
    let wrong_key = ed25519_public_key(&[2u8; 32]);
    assert_eq!(
        verify_issue_request(&request, &domain, &wrong_key),
        Err(CoreError::InvalidSignature)
    );

    let parsed_request = {
        let mut slice = request.parse();
        let op = slice.load_uint(32).unwrap();
        assert_eq!(op, 0x4973_7375);
        let mut signature = slice.load_array::<64>().unwrap();
        let payload_ref = slice.load_ref().unwrap().clone();
        assert_eq!(payload_ref.hash(), payload.hash());
        signature[0] ^= 1;
        let mut builder = CellBuilder::new();
        builder.store_uint(0x4973_7375, 32).unwrap();
        builder.store_bits(&signature, 512).unwrap();
        builder.store_ref(payload_ref).unwrap();
        builder.build().unwrap()
    };
    assert_eq!(
        verify_issue_request(&parsed_request, &domain, &authority_pub),
        Err(CoreError::InvalidSignature)
    );
    let _ = build_signed_note(&payload, &authority_pub, &authority_seed).unwrap();
}
