use core::fmt;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CoreError {
    CellOverflow,
    TooManyRefs,
    InvalidBitLength,
    IntegerOverflow,
    SliceUnderflow,
    TrailingData,
    InvalidCoins,
    InvalidAddress,
    InvalidCell,
    InvalidBoc,
    CrcMismatch,
    InvalidKey,
    InvalidSignature,
    InvalidChain,
    NoteAddressMismatch,
    ChainTooLong,
    HolderMismatch,
    InvalidMessage,
}

impl From<outscript::Error> for CoreError {
    fn from(error: outscript::Error) -> Self {
        use outscript::Error::*;
        match error {
            TooLarge => CoreError::CellOverflow,
            Overflow => CoreError::IntegerOverflow,
            UnexpectedEof => CoreError::SliceUnderflow,
            TrailingData => CoreError::TrailingData,
            InvalidLength => CoreError::InvalidBitLength,
            InvalidAddress | UnsupportedField => CoreError::InvalidAddress,
            BadChecksum => CoreError::CrcMismatch,
            InvalidKey => CoreError::InvalidKey,
            InvalidSignature | SignatureVerification(_) => CoreError::InvalidSignature,
            _ => CoreError::InvalidCell,
        }
    }
}

impl fmt::Display for CoreError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        let message = match self {
            CoreError::CellOverflow => "cell data exceeds 1023 bits",
            CoreError::TooManyRefs => "cell cannot contain more than 4 references",
            CoreError::InvalidBitLength => "invalid bit length",
            CoreError::IntegerOverflow => "integer does not fit in requested bit length",
            CoreError::SliceUnderflow => "not enough bits or references in slice",
            CoreError::TrailingData => "unexpected trailing data in slice",
            CoreError::InvalidCoins => "invalid coins value",
            CoreError::InvalidAddress => "invalid TON address",
            CoreError::InvalidCell => "invalid TON cell",
            CoreError::InvalidBoc => "invalid BOC encoding",
            CoreError::CrcMismatch => "BOC CRC32C mismatch",
            CoreError::InvalidKey => "invalid public key",
            CoreError::InvalidSignature => "invalid signature",
            CoreError::InvalidChain => "invalid note chain cell",
            CoreError::NoteAddressMismatch => "note chain is bound to a different note address",
            CoreError::ChainTooLong => "note chain exceeds verification limit",
            CoreError::HolderMismatch => "signing key does not match the current note holder",
            CoreError::InvalidMessage => "invalid note message or payload",
        };
        f.write_str(message)
    }
}
