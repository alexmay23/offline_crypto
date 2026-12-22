import "jetton"
import "types"
import "@contracts/types"
import "@contracts/jetton"

contract IssuedNote  {
    author: "Alex Moiseenko"
    version: "1.0.0"
    description: "Issued note"
    storage: NoteStorage
    incomingMessages: AllowedMessage
}


fun NoteStorage.load(): NoteStorage {
    return NoteStorage.fromCell(contract.getData());
}

fun NoteStorage.save(self) {
    contract.setData(self.toCell());
}

get fun getStorage(): NoteStorage {
    return NoteStorage.load();
}


// Withdraw the note's jettons to `address`.
// `attachment` is the outermost SignedNote cell, and `signature` is made by
// the final holder (outermost recipientPublicKey) over the withdrawal hash.
struct (0xfe8f223c) Pay {
    address: address
    attachment: cell
    signature: bits512
}

// TEP-74: transfer_notification#7362d09c
// Sent by the sender's jetton wallet to this contract on a jetton top-up.
// forwardPayload uses Either Cell ^Cell in TL-B, so it is left as the
// remaining slice tail; the tag bit is ignored if the payload is unused.
struct (0x7362d09c) JettonTransferNotification {
    queryId: uint64
    amount: coins
    sender: address
    forwardPayload: RemainingBitsAndRefs
}

// TEP-74: excesses#d53276db
// Sent back by the destination jetton wallet after a successful transfer.
struct (0xd53276db) Excesses {
    queryId: uint64
}

// Self-message that asks the Note to continue verifying the remaining
// SignedNote chain stored in WithdrawalInformation.snapshotForContinuation.
struct (0x636f6e74) ContinueWithdrawal {}

type AllowedMessage = Pay | ContinueWithdrawal | JettonTransferNotification | Excesses;


const JETTON_TRANSFER_OP = 0x0f8a7ea5;
// Maximum number of SignedNote links verified in one transaction. If the
// chain is longer, the remaining chain is stored for continuation in a
// separate transaction.
const MAX_CHAIN_STEPS = 10;


enum Errors {
    NotJettonWallet = 100
    InvalidState = 101
    InvalidNoteAddress = 102
    InvalidNoteSignature = 103
    InvalidWithdrawalSignature = 105
    InvalidDestination = 106
    InsufficientValue = 107
    InvalidQueryId = 108
    InvalidSender = 109
}

// Builds a TEP-74 transfer message for the Note's jetton wallet.
fun buildJettonTransfer(
    queryId: uint64,
    amount: coins,
    destination: address,
    responseDestination: address,
): cell {
    return beginCell()
        .storeUint(JETTON_TRANSFER_OP, 32)
        .storeUint(queryId, 64)
        .storeCoins(amount)
        .storeAddress(destination)
        .storeAddress(responseDestination)
        .storeUint(0, 1) // custom_payload: Maybe ^Cell = nothing
        .storeCoins(0)   // forward_ton_amount
        .storeUint(0, 1) // forward_payload: Either inline empty
        .endCell();
}

// Sends the final TEP-74 transfer after the whole note chain was verified.
fun completeWithdrawal(storage: NoteStorage, destination: address) {
    var updatedStorage = storage;
    updatedStorage.state = State.Withdrawing;
    updatedStorage.withdrawal = WithdrawalInformation {
        destination,
        snapshotForContinuation: null,
    }.toCell();
    updatedStorage.save();

    val jetton = updatedStorage.jetton.load();
    val walletAddress = calcJettonWalletAddress(
        jetton.walletCode,
        jetton.master,
        contract.getAddress(),
    );
    val transferBody = buildJettonTransfer(
        updatedStorage.number as uint64,
        updatedStorage.funded,
        destination,
        contract.getAddress(),
    );
    val transferMsg = createMessage({
        bounce: BounceMode.Only256BitsOfBody,
        value: grams("0.1"),
        dest: walletAddress,
        body: transferBody,
    });
    transferMsg.send(SEND_MODE_REGULAR);
}

// Verifies up to MAX_CHAIN_STEPS SignedNote links. If the issuer-signed
// InitialNote is reached, its signature and bound Note address are checked and
// the withdrawal transfer is sent. Otherwise the not-yet-verified remaining
// chain is saved in snapshotForContinuation and a self-message continues the
// verification in a new transaction.
fun continueWithdrawal(
    storage: NoteStorage,
    destination: address,
    remainingChain: cell,
) {
    var currentCell = remainingChain;
    var processed = 0;

    while (processed < MAX_CHAIN_STEPS) {
        val current = SignedNote.fromCell(currentCell);
        val dataCell = current.data;
        val inner = NoteChain.fromCell(dataCell);
        val signingHash = calcSignedNoteHash(dataCell, current.recipientPublicKey);

        match (inner) {
            InitialNote => {
                if (inner.address != contract.getAddress()) {
                    throw Errors.InvalidNoteAddress;
                }
                if (!isSignatureValid(signingHash, current.signature as slice, storage.issuerPublicKey)) {
                    throw Errors.InvalidNoteSignature;
                }
                completeWithdrawal(storage, destination);
                return;
            }
            SignedNote => {
                if (!isSignatureValid(signingHash, current.signature as slice, inner.recipientPublicKey)) {
                    throw Errors.InvalidNoteSignature;
                }
                currentCell = dataCell;
            }
        }

        processed += 1;
    }

    var updatedStorage = storage;
    updatedStorage.withdrawal = WithdrawalInformation {
        destination,
        snapshotForContinuation: currentCell,
    }.toCell();
    updatedStorage.save();

    val continueMsg = createMessage({
        bounce: BounceMode.NoBounce,
        value: grams("0.05"),
        dest: contract.getAddress(),
        body: ContinueWithdrawal {},
    });
    continueMsg.send(SEND_MODE_REGULAR);
}

fun onInternalMessage(in: InMessage) {
    if (in.body.isEmpty()) {
        return;
    }

    val msg = lazy AllowedMessage.fromSlice(in.body);

    match (msg) {
        Pay => {
            var storage = NoteStorage.load();
            if (storage.state != State.Funded) {
                throw Errors.InvalidState;
            }
            if (in.valueCoins < grams("0.1")) {
                throw Errors.InsufficientValue;
            }
            if (msg.address.getWorkchain() != BASECHAIN) {
                throw Errors.InvalidDestination;
            }

            // The outermost recipientPublicKey is the final holder. Bound the
            // withdrawal authorization to the outer chain before continuing.
            val outer = SignedNote.fromCell(msg.attachment);
            val withdrawalHash = calcWithdrawalHash(
                contract.getAddress(),
                msg.address,
                msg.attachment,
            );
            if (!isSignatureValid(withdrawalHash, msg.signature as slice, outer.recipientPublicKey)) {
                throw Errors.InvalidWithdrawalSignature;
            }

            storage.state = State.Withdrawing;
            storage.withdrawal = WithdrawalInformation {
                destination: msg.address,
                snapshotForContinuation: null,
            }.toCell();

            continueWithdrawal(storage, msg.address, msg.attachment);
        }
        ContinueWithdrawal => {
            if (in.senderAddress != contract.getAddress()) {
                throw Errors.InvalidSender;
            }
            val storage = NoteStorage.load();
            if (storage.state != State.Withdrawing) {
                throw Errors.InvalidState;
            }
            val withdrawal = storage.withdrawal!.load();
            val remaining = withdrawal.snapshotForContinuation;
            if (remaining == null) {
                throw Errors.InvalidState;
            }
            continueWithdrawal(storage, withdrawal.destination, remaining);
        }
        JettonTransferNotification => {
            var storage = NoteStorage.load();
            if (storage.state != State.Initialized && storage.state != State.Funded) {
                throw Errors.InvalidState;
            }
            val jetton = storage.jetton.load();
            val expectedWallet = calcJettonWalletAddress(
                jetton.walletCode,
                jetton.master,
                contract.getAddress(),
            );
            if (in.senderAddress != expectedWallet) {
                throw Errors.NotJettonWallet;
            }
            storage.funded += msg.amount;
            if (storage.funded >= storage.amount) {
                storage.state = State.Funded;
            }
            storage.save();
        }
        Excesses => {
            var storage = NoteStorage.load();
            if (storage.state != State.Withdrawing) {
                throw Errors.InvalidState;
            }
            val withdrawal = storage.withdrawal!.load();
            if (withdrawal.snapshotForContinuation != null) {
                throw Errors.InvalidState;
            }
            val jetton = storage.jetton.load();
            val expectedWallet = calcJettonWalletAddress(
                jetton.walletCode,
                jetton.master,
                withdrawal.destination,
            );
            if (in.senderAddress != expectedWallet) {
                throw Errors.NotJettonWallet;
            }
            if (msg.queryId != (storage.number as uint64)) {
                throw Errors.InvalidQueryId;
            }
            storage.withdrawal = WithdrawalInformation {
                destination: withdrawal.destination,
                snapshotForContinuation: null,
            }.toCell();
            storage.state = State.Withdrawed;
            storage.save();
        }
    }
}

fun onExternalMessage(_inMsg: slice) {

}

fun onBouncedMessage(in: InMessageBounced) {
    var storage = NoteStorage.load();
    if (storage.state != State.Withdrawing) {
        return;
    }

    val withdrawal = storage.withdrawal!.load();
    // A non-null snapshot means chain verification is still in progress and no
    // jetton transfer has been sent yet.
    if (withdrawal.snapshotForContinuation != null) {
        return;
    }

    val jetton = storage.jetton.load();
    val walletAddress = calcJettonWalletAddress(
        jetton.walletCode,
        jetton.master,
        contract.getAddress(),
    );
    if (in.senderAddress != walletAddress) {
        return;
    }

    var body = in.bouncedBody;
    body.skipBouncedPrefix();
    if (body.loadUint(32) != JETTON_TRANSFER_OP) {
        return;
    }

    storage.state = State.Funded;
    storage.withdrawal = null;
    storage.save();
}
