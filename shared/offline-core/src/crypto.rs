use alloc::string::String;
use ed25519_dalek::{Signature, Signer, SigningKey, VerifyingKey};
use sha2::{Digest, Sha256};

use crate::error::CoreError;

pub const ED25519_PUBLIC_KEY_LEN: usize = 32;
pub const ED25519_SEED_LEN: usize = 32;
pub const ED25519_SIGNATURE_LEN: usize = 64;

pub fn sha256(data: &[u8]) -> [u8; 32] {
    let digest = Sha256::digest(data);
    let mut out = [0u8; 32];
    out.copy_from_slice(&digest);
    out
}

/// Lowercase hexadecimal encoding, matching Go's `hex.EncodeToString`.
pub fn hex_lower(data: &[u8]) -> String {
    const HEX: &[u8; 16] = b"0123456789abcdef";
    let mut out = String::with_capacity(data.len() * 2);
    for &byte in data {
        out.push(HEX[(byte >> 4) as usize] as char);
        out.push(HEX[(byte & 0x0f) as usize] as char);
    }
    out
}

pub fn ed25519_public_key(seed: &[u8; ED25519_SEED_LEN]) -> [u8; ED25519_PUBLIC_KEY_LEN] {
    SigningKey::from_bytes(seed).verifying_key().to_bytes()
}

pub fn ed25519_sign(seed: &[u8; ED25519_SEED_LEN], message: &[u8]) -> [u8; ED25519_SIGNATURE_LEN] {
    SigningKey::from_bytes(seed).sign(message).to_bytes()
}

pub fn ed25519_verify(
    public_key: &[u8; ED25519_PUBLIC_KEY_LEN],
    message: &[u8],
    signature: &[u8; ED25519_SIGNATURE_LEN],
) -> Result<(), CoreError> {
    let verifying_key = VerifyingKey::from_bytes(public_key).map_err(|_| CoreError::InvalidKey)?;
    let signature = Signature::from_bytes(signature);
    verifying_key
        .verify_strict(message, &signature)
        .map_err(|_| CoreError::InvalidSignature)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn decode_hex(value: &str) -> alloc::vec::Vec<u8> {
        let bytes = value.as_bytes();
        let mut out = alloc::vec::Vec::with_capacity(bytes.len() / 2);
        for pair in bytes.chunks_exact(2) {
            let hi = (pair[0] as char).to_digit(16).unwrap() as u8;
            let lo = (pair[1] as char).to_digit(16).unwrap() as u8;
            out.push((hi << 4) | lo);
        }
        out
    }

    #[test]
    fn rfc8032_test_vector_1() {
        let mut seed = [0u8; 32];
        seed.copy_from_slice(&decode_hex(
            "9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60",
        ));
        let expected_public_key =
            decode_hex("d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a");
        let expected_signature = decode_hex(
            "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e06522490155\
             5fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b",
        );
        let public_key = ed25519_public_key(&seed);
        assert_eq!(public_key.as_slice(), expected_public_key.as_slice());
        let signature = ed25519_sign(&seed, b"");
        assert_eq!(signature.as_slice(), expected_signature.as_slice());
        ed25519_verify(&public_key, b"", &signature).unwrap();
        let mut tampered = signature;
        tampered[0] ^= 1;
        assert_eq!(
            ed25519_verify(&public_key, b"", &tampered),
            Err(CoreError::InvalidSignature)
        );
    }

    #[test]
    fn sha256_and_hex() {
        assert_eq!(
            hex_lower(&sha256(b"")),
            "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        );
        assert_eq!(hex_lower(&[0x00, 0x0a, 0xff]), "000aff");
    }
}
