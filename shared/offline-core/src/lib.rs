#![no_std]
#![forbid(unsafe_code)]

extern crate alloc;

pub mod auth;
pub mod base64url;
pub mod crypto;
pub mod error;
pub mod note;

pub use error::CoreError;
pub use note::{
    append_signed_note, build_initial_note, build_issue_payload, build_issue_request,
    build_issue_signed_cell, build_pay_message, build_root_signed_note, build_signed_note,
    calc_signed_note_hash, calc_withdrawal_hash, parse_initial_note, parse_issue_payload,
    parse_pay_message, parse_signed_note, sign_withdrawal, verify_issue_request, verify_note_chain,
    verify_withdrawal_signature, IssuePayload, PayMessage, SignedNote, VerifiedNoteChain,
};
pub use outscript::ton::boc;
pub use outscript::ton::{Address as TonAddress, Cell, CellBuilder, CellSlice};
