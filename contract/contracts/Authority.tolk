import "jetton"
import "types"
import "@contracts/types"
import "@contracts/jetton"

contract IsssuingAuthority  {
    author: "Alex Moiseenko"
    version: "1.0.0"
    description: "Issuing authority"
    storage: Storage
    incomingMessages: IssueNoteRequest
}


struct Storage {
    publicKey: uint256
    oldQueries: map<uint13, cell>
    queries: map<uint13, cell>
    lastCleanTime: uint64
    timeout: uint32
    issuedCount: uint64
    domain: cell
    noteSmartContract: cell
}

fun Storage.load(): Storage {
    return Storage.fromCell(contract.getData());
}

fun Storage.save(self) {
    contract.setData(self.toCell());
}

get fun getStorage(): Storage {
    return Storage.load();
}


// Signed payload created by the backend and paid for by the user.
//
// The signature is made with the Authority key over the hash of:
//   signedCell = beginCell().storeRef(storage.domain).storeRef(payloadCell).endCell()
//
// Replay protection follows Highload Wallet V3:
//   queryId = (shift << 10) | bitNumber, where bitNumber is in 0..1022.
//   queryId is marked in a bitmap, and processed bitmaps are rotated between
//   `queries` and `oldQueries` after `timeout` seconds, giving tickets a
//   `timeout` validity window and retaining replay markers for at least
//   `2 * timeout` seconds.
//
// The backend passes the jetton wallet code for the chosen jetton master so the
// Authority can calculate the Note address, derive the Note's jetton wallet
// address, and deploy both contracts.
struct IssueNote {
    queryId: uint64
    createdAt: uint64
    timeout: uint32
    amount: coins
    jettonMaster: address
    jettonWalletCode: cell
}

// Internal message sent by the user's wallet with attached TON:
//   bits 0..31:  opcode
//   bits 32..543: Ed25519 signature by the Authority key
//   ref 0:       signed payload cell (IssueNote serialized)
struct (0x49737375) IssueNoteRequest {
    signature: bits512
    payload: cell
}

const ISSUE_NOTE_OP = 0x49737375;
const NOTE_DEPLOY_VALUE = 50000000;          // 0.05 TON
const JETTON_WALLET_DEPLOY_VALUE = 50000000; // 0.05 TON
const MIN_ISSUE_VALUE = 150000000;           // 0.15 TON (deployments + gas)

const QUERY_BIT_BITS = 10;
const MAX_QUERY_SHIFT = 8191;
const MAX_QUERY_BIT = 1022;


enum AuthorityErrors {
    InvalidSignature = 128
    InvalidQueryId = 129
    UnexpectedInternalMessage = 130
    InsufficientValue = 131
    UnexpectedExternalMessage = 132
    InvalidCreatedAt = 133
    InvalidTimeout = 134
    QueryAlreadyProcessed = 135
}

fun storeZeroBits(mutate b: builder, count: int) {
    var remaining = count;
    while (remaining > 0) {
        val chunk = remaining > 256 ? 256 : remaining;
        b.storeUint(0, chunk);
        remaining -= chunk;
    }
}

fun bitmapHasBit(bitmap: cell, bitNumber: int): bool {
    var cs = bitmap.beginParse();
    cs.skipBits(bitNumber);
    return cs.loadUint(1) != 0;
}

fun bitmapSetBit(bitmap: cell?, bitNumber: int): cell {
    var b = beginCell();
    if (bitmap == null) {
        if (bitNumber > 0) {
            storeZeroBits(mutate b, bitNumber);
        }
        b.storeUint(1, 1);
        if (bitNumber < MAX_QUERY_BIT) {
            storeZeroBits(mutate b, MAX_QUERY_BIT - bitNumber);
        }
        return b.endCell();
    }

    var cs = bitmap.beginParse();
    if (bitNumber > 0) {
        b.storeSlice(cs.loadBits(bitNumber));
    }
    cs.skipBits(1);
    b.storeUint(1, 1);
    b.storeSlice(cs);
    return b.endCell();
}

fun isQueryProcessed(
    oldQueries: map<uint13, cell>,
    queries: map<uint13, cell>,
    shift: uint13,
    bitNumber: int,
): bool {
    val current = queries.get(shift);
    if (current.isFound) {
        if (bitmapHasBit(current.loadValue(), bitNumber)) {
            return true;
        }
    }

    val old = oldQueries.get(shift);
    if (old.isFound) {
        if (bitmapHasBit(old.loadValue(), bitNumber)) {
            return true;
        }
    }
    return false;
}

fun markQuery(mutate queries: map<uint13, cell>, shift: uint13, bitNumber: int) {
    val existing = queries.get(shift);
    val baseBitmap: cell? = existing.isFound ? existing.loadValue() : null;
    val updatedBitmap = bitmapSetBit(baseBitmap, bitNumber);
    queries.set(shift, updatedBitmap);
}

fun onInternalMessage(in: InMessage) {
    // Accept plain TON top-ups (empty body).
    if (in.body.isEmpty()) {
        return;
    }
    if (in.body.preloadUint(32) != ISSUE_NOTE_OP) {
        throw AuthorityErrors.UnexpectedInternalMessage;
    }

    val msg = IssueNoteRequest.fromSlice(in.body);

    // The user pays for Note and jetton wallet deployment by attaching TON.
    if (in.valueCoins < MIN_ISSUE_VALUE) {
        throw AuthorityErrors.InsufficientValue;
    }

    var storage = Storage.load();

    val signedCell = beginCell()
        .storeRef(storage.domain)
        .storeRef(msg.payload)
        .endCell();

    if (!isSignatureValid(signedCell.hash(), msg.signature as slice, storage.publicKey)) {
        throw AuthorityErrors.InvalidSignature;
    }

    val issue = IssueNote.fromCell(msg.payload);

    val queryId = issue.queryId as int;
    val shift = queryId >> QUERY_BIT_BITS;
    val bitNumber = queryId & 1023;
    if (shift > MAX_QUERY_SHIFT || bitNumber > MAX_QUERY_BIT) {
        throw AuthorityErrors.InvalidQueryId;
    }
    val shiftKey = shift as uint13;

    if (issue.timeout != storage.timeout) {
        throw AuthorityErrors.InvalidTimeout;
    }

    val createdAt = issue.createdAt as int;
    val timeout = issue.timeout as int;
    val nowTs = blockchain.now();
    if (createdAt > nowTs || createdAt <= nowTs - timeout) {
        throw AuthorityErrors.InvalidCreatedAt;
    }

    var oldQueries = storage.oldQueries;
    var queries = storage.queries;
    var lastCleanTime = storage.lastCleanTime as int;

    // Highload Wallet V3 cleanup rotation:
    // old markers are kept for a second timeout window before being discarded.
    if (nowTs > lastCleanTime + timeout) {
        oldQueries = queries;
        queries = [];
        if (nowTs > lastCleanTime + timeout * 2) {
            oldQueries = [];
        }
        lastCleanTime = nowTs;
    }

    if (isQueryProcessed(oldQueries, queries, shiftKey, bitNumber)) {
        throw AuthorityErrors.QueryAlreadyProcessed;
    }
    markQuery(mutate queries, shiftKey, bitNumber);

    storage.oldQueries = oldQueries;
    storage.queries = queries;
    storage.lastCleanTime = lastCleanTime as uint64;
    storage.issuedCount += 1;
    storage.save();

    issueNote(issue, storage);
}

fun onExternalMessage(_inMsg: slice) {
    // Issuance is paid by the user via an internal message, so external
    // messages are not accepted.
    throw AuthorityErrors.UnexpectedExternalMessage;
}

fun issueNote(msg: IssueNote, storage: Storage) {
    val noteStorage = NoteStorage {
        issuer: contract.getAddress(),
        number: storage.issuedCount as uint32,
        issuerPublicKey: storage.publicKey,
        amount: msg.amount,
        funded: 0,
        jetton: JettonInfo {
            master: msg.jettonMaster,
            walletCode: msg.jettonWalletCode,
        }.toCell(),
        withdrawal: null,
        state: State.Initialized,
    };

    val noteStateInit = ContractState {
        code: storage.noteSmartContract,
        data: noteStorage.toCell(),
    };
    val noteAddress = AutoDeployAddress {
        workchain: BASECHAIN,
        stateInit: noteStateInit,
    }.calculateAddress();

    val walletStateInit = calcJettonWalletStateInit(
        msg.jettonWalletCode,
        msg.jettonMaster,
        noteAddress,
    );

    val deployNoteMsg = createMessage({
        bounce: BounceMode.NoBounce,
        value: NOTE_DEPLOY_VALUE,
        dest:  AutoDeployAddress {
            workchain: BASECHAIN,
            stateInit: noteStateInit,
        },
        body: createEmptyCell(),
    });
    deployNoteMsg.send(SEND_MODE_REGULAR);

    val deployWalletMsg = createMessage({
        bounce: BounceMode.NoBounce,
        value: JETTON_WALLET_DEPLOY_VALUE,
        dest: AutoDeployAddress {
            workchain: BASECHAIN,
            stateInit: walletStateInit,
        },
        body: JettonWalletTopUp {},
    });
    deployWalletMsg.send(SEND_MODE_REGULAR);
}

fun onBouncedMessage(_in: InMessageBounced) {}
