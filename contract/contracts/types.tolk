// Shared storage and message-facing types for the offline note contracts.

enum State {
    Initialized, Funded, Withdrawing, Withdrawed
}

struct JettonInfo {
    master: address
    walletCode: cell
}

struct WithdrawalInformation {
    destination: address
    snapshotForContinuation: cell?
}

struct NoteStorage {
    issuer: address
    number: uint32
    issuerPublicKey: uint256
    amount: coins
    funded: coins
    jetton: Cell<JettonInfo>
    withdrawal: Cell<WithdrawalInformation>?
    state: State
}

// Domain separation prefixes for offline note signatures.
const NOTE_INITIAL_PREFIX = 0x4e4f5445;     // "NOTE"
const NOTE_SIGNED_PREFIX = 0x5349474e;      // "SIGN"
const NOTE_WITHDRAWAL_DOMAIN = 0x57495448;  // "WITH"

// Root of an offline note chain. It binds the chain to a specific Note contract.
struct (0x4e4f5445) InitialNote {
    address: address
}

// A recursive offline ownership link.
//
// The first link (whose `data` is InitialNote) is signed by the issuer.
// Every following link is signed by the holder of the previous SignedNote,
// authorizing `recipientPublicKey` as the next holder.
//
// Signature is over calcSignedNoteHash(data, recipientPublicKey).
struct (0x5349474e) SignedNote {
    data: cell
    recipientPublicKey: uint256
    signature: bits512
}

type NoteChain = InitialNote | SignedNote;

// Hash that the previous holder (or issuer for the root link) signs when
// transferring ownership of the note to `recipientPublicKey`.
fun calcSignedNoteHash(data: cell, recipientPublicKey: uint256): uint256 {
    return beginCell()
        .storeUint(NOTE_SIGNED_PREFIX, 32)
        .storeUint(data.hash(), 256)
        .storeUint(recipientPublicKey, 256)
        .endCell()
        .hash();
}

// Hash that the final holder signs to authorize withdrawal of the note's
// jettons to `destination`.
fun calcWithdrawalHash(noteAddress: address, destination: address, attachment: cell): uint256 {
    return beginCell()
        .storeUint(NOTE_WITHDRAWAL_DOMAIN, 32)
        .storeAddress(noteAddress)
        .storeAddress(destination)
        .storeUint(attachment.hash(), 256)
        .endCell()
        .hash();
}
