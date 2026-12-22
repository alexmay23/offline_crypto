use alloc::fmt::Write;
use alloc::string::String;
use alloc::vec::Vec;

use crate::base64url;
use crate::crypto::sha256;

/// `EPHEMERAL_CERT_V1|<master_b64url>|<ephemeral_b64url>`
///
/// Signed with the long-term ML-DSA-65 key during login.
pub fn ephemeral_certificate_message(
    master_public_key: &[u8],
    ephemeral_public_key: &[u8],
) -> Vec<u8> {
    let mut out = String::from("EPHEMERAL_CERT_V1|");
    out.push_str(&base64url::encode(master_public_key));
    out.push('|');
    out.push_str(&base64url::encode(ephemeral_public_key));
    out.into_bytes()
}

/// `LOGIN_PROOF_V1|<master_b64url>|<ephemeral_b64url>|<timestamp>|<nonce_b64url>`
///
/// Signed with the ephemeral Ed448 key to prove possession.
pub fn login_proof_message(
    master_public_key: &[u8],
    ephemeral_public_key: &[u8],
    timestamp: i64,
    nonce: &[u8],
) -> Vec<u8> {
    let mut out = String::from("LOGIN_PROOF_V1|");
    out.push_str(&base64url::encode(master_public_key));
    out.push('|');
    out.push_str(&base64url::encode(ephemeral_public_key));
    let _ = write!(&mut out, "|{}|", timestamp);
    out.push_str(&base64url::encode(nonce));
    out.into_bytes()
}

/// Computes the canonical authenticated-request message, hashing `raw_body`
/// with SHA-256 and formatting it as lowercase hex.
pub fn request_signature_message(
    method: &str,
    path: &str,
    raw_query: &str,
    raw_body: &[u8],
    timestamp: i64,
    nonce_b64url: &str,
    session_id: &str,
) -> Vec<u8> {
    let body_hash = crate::crypto::hex_lower(&sha256(raw_body));
    request_signature_message_with_hash(
        method,
        path,
        raw_query,
        &body_hash,
        timestamp,
        nonce_b64url,
        session_id,
    )
}

/// Same as [`request_signature_message`], but with an already-computed
/// lowercase hex SHA-256 of the request body.
pub fn request_signature_message_with_hash(
    method: &str,
    path: &str,
    raw_query: &str,
    body_hash_hex: &str,
    timestamp: i64,
    nonce_b64url: &str,
    session_id: &str,
) -> Vec<u8> {
    let mut out = String::from("REQUEST_SIGNATURE_V1\n");
    out.push_str(method);
    out.push('\n');
    out.push_str(path);
    out.push('\n');
    out.push_str(raw_query);
    out.push('\n');
    out.push_str(body_hash_hex);
    let _ = write!(&mut out, "\n{}", timestamp);
    out.push('\n');
    out.push_str(nonce_b64url);
    out.push('\n');
    out.push_str(session_id);
    out.into_bytes()
}

#[cfg(test)]
mod tests {
    use super::*;
    use alloc::format;

    #[test]
    fn cert_and_login_messages_match_backend_contract() {
        let master = [0x01, 0x02, 0x03];
        let ephemeral = [0xfb, 0xff, 0xfe];
        assert_eq!(
            ephemeral_certificate_message(&master, &ephemeral),
            b"EPHEMERAL_CERT_V1|AQID|-__-".to_vec()
        );
        assert_eq!(
            login_proof_message(&master, &ephemeral, 1_700_000_000, b"f"),
            b"LOGIN_PROOF_V1|AQID|-__-|1700000000|Zg".to_vec()
        );
    }

    #[test]
    fn request_message_is_newline_delimited() {
        let message = request_signature_message(
            "POST",
            "/v1/notes/issue",
            "",
            b"{\"amount\":1}",
            1_700_000_000,
            "nonce_value",
            "session_123",
        );
        let expected = format!(
            "REQUEST_SIGNATURE_V1\nPOST\n/v1/notes/issue\n\n{}\n1700000000\nnonce_value\nsession_123",
            crate::crypto::hex_lower(&sha256(b"{\"amount\":1}"))
        );
        assert_eq!(message, expected.as_bytes());
    }
}
