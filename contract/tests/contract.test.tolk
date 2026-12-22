import "@acton/build"
import "@acton/crypto"
import "@acton/emulation/network"
import "@acton/emulation/testing"
import "@acton/testing/expect"
import "@acton/types/message"

import "@contracts/types"
import "@contracts/Authority"
import "@contracts/Note"
import "@contracts/jetton"
import "@wrappers/IsssuingAuthority.gen"
import "@wrappers/IssuedNote.gen"
import "../.acton/crypto"
import "../contracts/Authority"
import "../contracts/types"

const TEST_ISSUE_TIMEOUT = 3600;

fun buildAuthorityStorage(
    publicKey: uint256,
    domain: cell,
    noteCode: cell,
): Storage {
    return Storage {
        publicKey,
        oldQueries: [],
        queries: [],
        lastCleanTime: 0,
        timeout: TEST_ISSUE_TIMEOUT,
        issuedCount: 0,
        domain,
        noteSmartContract: noteCode,
    };
}

fun signIssue(kp: KeyPair, domain: cell, payload: IssueNote): IssueNoteRequest {
    val payloadCell = payload.toCell();
    val signedCell = beginCell()
        .storeRef(domain)
        .storeRef(payloadCell)
        .endCell();
    val signature = crypto.sign(kp.privateKey, signedCell);
    return IssueNoteRequest {
        signature: signature as bits512,
        payload: payloadCell,
    };
}

fun signNoteLink(signer: KeyPair, data: cell, recipientPublicKey: uint256): SignedNote {
    val hash = calcSignedNoteHash(data, recipientPublicKey);
    val signature = crypto.rawSign(signer.privateKey, hash);
    return SignedNote {
        data,
        recipientPublicKey,
        signature: signature as bits512,
    };
}

fun signWithdrawal(
    holder: KeyPair,
    noteAddress: address,
    destination: address,
    attachment: cell,
): bits512 {
    val hash = calcWithdrawalHash(noteAddress, destination, attachment);
    return crypto.rawSign(holder.privateKey, hash) as bits512;
}

fun buildNoteChain(
    issuer: KeyPair,
    alice: KeyPair,
    bob: KeyPair,
    noteAddress: address,
    finalHolder: KeyPair,
): cell {
    val initial = InitialNote { address: noteAddress }.toCell();
    val root = signNoteLink(issuer, initial, alice.publicKey as uint256);
    val second = signNoteLink(alice, root.toCell(), bob.publicKey as uint256);
    val third = signNoteLink(bob, second.toCell(), finalHolder.publicKey as uint256);
    return third.toCell();
}

fun buildFundedNote(
    issuerAddress: address,
    masterAddress: address,
    issuerPublicKey: uint256,
    walletCode: cell,
): NoteStorage {
    return NoteStorage {
        issuer: issuerAddress,
        number: 1,
        issuerPublicKey,
        amount: 1000,
        funded: 1000,
        jetton: JettonInfo {
            master: masterAddress,
            walletCode,
        }.toCell(),
        withdrawal: null,
        state: State.Funded,
    };
}

get fun `test authority issues note and deploys note and jetton wallet`() {
    val deployer = testing.treasury("deployer");
    val master = testing.treasury("master");
    val kp = crypto.generateKeyPair();
    val domain = beginCell().storeUint(0x0ff11e, 32).endCell();
    val noteCode = build("IssuedNote");
    val walletCode = build("IssuedNote");

    val authority = IsssuingAuthority.fromStorage(buildAuthorityStorage(
        kp.publicKey as uint256,
        domain,
        noteCode,
    ));
    val deployRes = authority.deploy(deployer.address, { value: grams("2") });
    expect(deployRes).toHaveSuccessfulDeploy({ to: authority.address });

    val payload = IssueNote {
        queryId: 0,
        createdAt: testing.getNow() as uint64,
        timeout: TEST_ISSUE_TIMEOUT,
        amount: 1000,
        jettonMaster: master.address,
        jettonWalletCode: walletCode,
    };
    val user = testing.treasury("user");
    val request = signIssue(kp, domain, payload);
    val issueRes = authority.sendIssueNoteRequest(
        user.address,
        request.signature,
        request.payload,
        { value: grams("0.2") },
    );
    expect(issueRes).toHaveSuccessfulTx({
        from: user.address,
        to: authority.address,
    });

    val rootOut = issueRes.at(0).outMessages;
    expect(rootOut.size()).toEqual(2);

    val expectedNoteStorage = NoteStorage {
        issuer: authority.address,
        number: 1,
        issuerPublicKey: kp.publicKey as uint256,
        amount: 1000,
        funded: 0,
        jetton: JettonInfo {
            master: master.address,
            walletCode,
        }.toCell(),
        withdrawal: null,
        state: State.Initialized,
    };
    val noteAddress = AutoDeployAddress {
        workchain: BASECHAIN,
        stateInit: ContractState {
            code: noteCode,
            data: expectedNoteStorage.toCell(),
        },
    }.calculateAddress();
    val walletAddress = calcJettonWalletAddress(walletCode, master.address, noteAddress);

    val noteMsg = rootOut.atCell(0).beginParse().loadAny<TlbMessageRelaxedGeneric>();
    val walletMsg = rootOut.atCell(1).beginParse().loadAny<TlbMessageRelaxedGeneric>();
    expect(noteMsg.info.dest).toEqual(noteAddress);
    expect(walletMsg.info.dest).toEqual(walletAddress);

    val note = IssuedNote.fromAddress(noteAddress);
    val noteStorage = note.getStorage();
    expect(noteStorage.issuer).toEqual(authority.address);
    expect(noteStorage.number).toEqual(1);
    expect(noteStorage.amount).toEqual(1000);
    expect(noteStorage.funded).toEqual(0);
    expect(noteStorage.state).toEqual(State.Initialized);
    expect(noteStorage.jetton.load().master).toEqual(master.address);
    expect(noteStorage.jetton.load().walletCode.hash()).toEqual(walletCode.hash());

    val stored = authority.getStorage();
    expect(stored.issuedCount).toEqual(1);
}

get fun `test authority rejects bad signature and query replay`() {
    val deployer = testing.treasury("deployer");
    val master = testing.treasury("master");
    val user = testing.treasury("user");
    val kp = crypto.generateKeyPair();
    val otherKp = crypto.generateKeyPair();
    val domain = beginCell().storeUint(0x0ff11e, 32).endCell();
    val noteCode = build("IssuedNote");
    val walletCode = noteCode;
    val nowTs = testing.getNow();

    val authority = IsssuingAuthority.fromStorage(buildAuthorityStorage(
        kp.publicKey as uint256,
        domain,
        noteCode,
    ));
    val deployRes = authority.deploy(deployer.address, { value: grams("2") });
    expect(deployRes).toHaveSuccessfulDeploy({ to: authority.address });

    val payload = IssueNote {
        queryId: 0,
        createdAt: nowTs as uint64,
        timeout: TEST_ISSUE_TIMEOUT,
        amount: 1000,
        jettonMaster: master.address,
        jettonWalletCode: walletCode,
    };

    // User must attach enough TON to pay for deployment.
    val validRequest = signIssue(kp, domain, payload);
    val underfunded = authority.sendIssueNoteRequest(
        user.address,
        validRequest.signature,
        validRequest.payload,
        { value: grams("0.1") },
    );
    expect(underfunded).toHaveFailedTx({
        from: user.address,
        to: authority.address,
        exitCode: AuthorityErrors.InsufficientValue,
    });

    val badRequest = signIssue(otherKp, domain, payload);
    val badSigRes = authority.sendIssueNoteRequest(
        user.address,
        badRequest.signature,
        badRequest.payload,
        { value: grams("0.2") },
    );
    expect(badSigRes).toHaveFailedTx({
        from: user.address,
        to: authority.address,
        exitCode: AuthorityErrors.InvalidSignature,
    });

    val expiredRequest = signIssue(kp, domain, IssueNote {
        queryId: 1,
        createdAt: (nowTs - 10_000) as uint64,
        timeout: TEST_ISSUE_TIMEOUT,
        amount: 1000,
        jettonMaster: master.address,
        jettonWalletCode: walletCode,
    });
    val expiredRes = authority.sendIssueNoteRequest(
        user.address,
        expiredRequest.signature,
        expiredRequest.payload,
        { value: grams("0.2") },
    );
    expect(expiredRes).toHaveFailedTx({
        from: user.address,
        to: authority.address,
        exitCode: AuthorityErrors.InvalidCreatedAt,
    });

    val wrongTimeoutRequest = signIssue(kp, domain, IssueNote {
        queryId: 2,
        createdAt: nowTs as uint64,
        timeout: TEST_ISSUE_TIMEOUT - 1,
        amount: 1000,
        jettonMaster: master.address,
        jettonWalletCode: walletCode,
    });
    val wrongTimeoutRes = authority.sendIssueNoteRequest(
        user.address,
        wrongTimeoutRequest.signature,
        wrongTimeoutRequest.payload,
        { value: grams("0.2") },
    );
    expect(wrongTimeoutRes).toHaveFailedTx({
        from: user.address,
        to: authority.address,
        exitCode: AuthorityErrors.InvalidTimeout,
    });

    val invalidQueryIdRequest = signIssue(kp, domain, IssueNote {
        queryId: 1023,
        createdAt: nowTs as uint64,
        timeout: TEST_ISSUE_TIMEOUT,
        amount: 1000,
        jettonMaster: master.address,
        jettonWalletCode: walletCode,
    });
    val invalidQueryIdRes = authority.sendIssueNoteRequest(
        user.address,
        invalidQueryIdRequest.signature,
        invalidQueryIdRequest.payload,
        { value: grams("0.2") },
    );
    expect(invalidQueryIdRes).toHaveFailedTx({
        from: user.address,
        to: authority.address,
        exitCode: AuthorityErrors.InvalidQueryId,
    });

    val first = authority.sendIssueNoteRequest(
        user.address,
        validRequest.signature,
        validRequest.payload,
        { value: grams("0.2") },
    );
    expect(first).toHaveSuccessfulTx({
        from: user.address,
        to: authority.address,
    });

    val replay = authority.sendIssueNoteRequest(
        user.address,
        validRequest.signature,
        validRequest.payload,
        { value: grams("0.2") },
    );
    expect(replay).toHaveFailedTx({
        from: user.address,
        to: authority.address,
        exitCode: AuthorityErrors.QueryAlreadyProcessed,
    });

    // External issuance is not accepted; the user has to pay via an internal message.
    val extRes = authority.sendAnyExternal(validRequest.toCell());
    expect(extRes).toBeNotAccepted();
    expect(extRes).toHaveExternalVmExitCode(AuthorityErrors.UnexpectedExternalMessage);

    val stored = authority.getStorage();
    expect(stored.issuedCount).toEqual(1);
}

get fun `test authority accepts concurrent query ids and rotates bitmaps`() {
    val deployer = testing.treasury("deployer");
    val master = testing.treasury("master");
    val user = testing.treasury("user");
    val kp = crypto.generateKeyPair();
    val domain = beginCell().storeUint(0x0ff11e, 32).endCell();
    val noteCode = build("IssuedNote");
    val walletCode = noteCode;

    val baseNow = testing.getNow();
    testing.setNow(baseNow);

    val authority = IsssuingAuthority.fromStorage(buildAuthorityStorage(
        kp.publicKey as uint256,
        domain,
        noteCode,
    ));
    val deployRes = authority.deploy(deployer.address, { value: grams("2") });
    expect(deployRes).toHaveSuccessfulDeploy({ to: authority.address });

    // Three different query ids can be accepted independently: two share the
    // same bitmap (shift 0), one uses a different bitmap (shift 1).
    val queryIds = [0, 1, 1024];
    var i = 0;
    while (i < queryIds.size()) {
        val request = signIssue(kp, domain, IssueNote {
            queryId: queryIds.get(i) as uint64,
            createdAt: baseNow as uint64,
            timeout: TEST_ISSUE_TIMEOUT,
            amount: 1000,
            jettonMaster: master.address,
            jettonWalletCode: walletCode,
        });
        val res = authority.sendIssueNoteRequest(
            user.address,
            request.signature,
            request.payload,
            { value: grams("0.2") },
        );
        expect(res).toHaveSuccessfulTx({
            from: user.address,
            to: authority.address,
        });
        i += 1;
    }

    var stored = authority.getStorage();
    expect(stored.issuedCount).toEqual(3);
    expect(stored.queries.exists(0 as uint13)).toBeTrue();
    expect(stored.queries.exists(1 as uint13)).toBeTrue();

    // Advance past the timeout. A successful request triggers rotation:
    // previous bitmaps move to oldQueries and new queries start fresh.
    val nextNow = (baseNow as int) + TEST_ISSUE_TIMEOUT + 1;
    testing.setNow(nextNow as uint32);

    val nextRequest = signIssue(kp, domain, IssueNote {
        queryId: 2,
        createdAt: nextNow as uint64,
        timeout: TEST_ISSUE_TIMEOUT,
        amount: 1000,
        jettonMaster: master.address,
        jettonWalletCode: walletCode,
    });
    val nextRes = authority.sendIssueNoteRequest(
        user.address,
        nextRequest.signature,
        nextRequest.payload,
        { value: grams("0.2") },
    );
    expect(nextRes).toHaveSuccessfulTx({
        from: user.address,
        to: authority.address,
    });

    stored = authority.getStorage();
    expect(stored.issuedCount).toEqual(4);
    expect(stored.oldQueries.exists(0 as uint13)).toBeTrue();
    expect(stored.oldQueries.exists(1 as uint13)).toBeTrue();
    expect(stored.queries.exists(1 as uint13)).toBeFalse();

    // Reusing an old query id with a fresh timestamp is still rejected while
    // its bitmap is retained in oldQueries.
    val reusedRequest = signIssue(kp, domain, IssueNote {
        queryId: 0,
        createdAt: nextNow as uint64,
        timeout: TEST_ISSUE_TIMEOUT,
        amount: 1000,
        jettonMaster: master.address,
        jettonWalletCode: walletCode,
    });
    val reusedRes = authority.sendIssueNoteRequest(
        user.address,
        reusedRequest.signature,
        reusedRequest.payload,
        { value: grams("0.2") },
    );
    expect(reusedRes).toHaveFailedTx({
        from: user.address,
        to: authority.address,
        exitCode: AuthorityErrors.QueryAlreadyProcessed,
    });
}

get fun `test note accumulates jetton top-ups only from its calculated wallet`() {
    val issuer = testing.treasury("issuer");
    val master = testing.treasury("master");
    val stranger = testing.treasury("stranger");
    val walletCode = build("IssuedNote");

    val noteStorage = NoteStorage {
        issuer: issuer.address,
        number: 1,
        issuerPublicKey: 123,
        amount: 1000,
        funded: 0,
        jetton: JettonInfo {
            master: master.address,
            walletCode,
        }.toCell(),
        withdrawal: null,
        state: State.Initialized,
    };
    val note = IssuedNote.fromStorage(noteStorage);
    val deployRes = note.deploy(issuer.address, { value: grams("1") });
    expect(deployRes).toHaveSuccessfulDeploy({ to: note.address });

    val walletAddress = calcJettonWalletAddress(walletCode, master.address, note.address);

    val badMsg = createMessage({
        bounce: BounceMode.NoBounce,
        value: grams("0.1"),
        dest: note.address,
        body: JettonTransferNotification {
            queryId: 0,
            amount: 1000,
            sender: issuer.address,
            forwardPayload: createEmptySlice(),
        },
    });
    val badRes = net.send(stranger.address, badMsg);
    expect(badRes).toHaveFailedTx({
        from: stranger.address,
        to: note.address,
        exitCode: Errors.NotJettonWallet,
    });

    val partialBody = JettonTransferNotification {
        queryId: 0,
        amount: 600,
        sender: issuer.address,
        forwardPayload: createEmptySlice(),
    };
    val partialMsg = createMessage({
        bounce: BounceMode.NoBounce,
        value: grams("0.1"),
        dest: note.address,
        body: partialBody,
    });
    val partialTxs = net.send(walletAddress, partialMsg);
    expect(partialTxs).toHaveSuccessfulTx({
        from: walletAddress,
        to: note.address,
    });

    var stored = note.getStorage();
    expect(stored.funded).toEqual(600);
    expect(stored.state).toEqual(State.Initialized);

    val restMsg = createMessage({
        bounce: BounceMode.NoBounce,
        value: grams("0.1"),
        dest: note.address,
        body: JettonTransferNotification {
            queryId: 0,
            amount: 400,
            sender: issuer.address,
            forwardPayload: createEmptySlice(),
        },
    });
    val restTxs = net.send(walletAddress, restMsg);
    expect(restTxs).toHaveSuccessfulTx({
        from: walletAddress,
        to: note.address,
    });

    stored = note.getStorage();
    expect(stored.funded).toEqual(1000);
    expect(stored.state).toEqual(State.Funded);
}

get fun `test signed note chain withdraws and excesses complete withdrawal`() {
    val issuer = testing.treasury("issuer");
    val master = testing.treasury("master");
    val relayer = testing.treasury("relayer");
    val destination = testing.treasury("destination").address;
    val issuerKp = crypto.generateKeyPair();
    val aliceKp = crypto.generateKeyPair();
    val bobKp = crypto.generateKeyPair();
    val charlieKp = crypto.generateKeyPair();
    val walletCode = build("IssuedNote");

    val noteStorage = buildFundedNote(
        issuer.address,
        master.address,
        issuerKp.publicKey as uint256,
        walletCode,
    );
    val note = IssuedNote.fromStorage(noteStorage);
    val deployRes = note.deploy(issuer.address, { value: grams("1") });
    expect(deployRes).toHaveSuccessfulDeploy({ to: note.address });

    val chain = buildNoteChain(issuerKp, aliceKp, bobKp, note.address, charlieKp);
    val signature = signWithdrawal(charlieKp, note.address, destination, chain);
    val pay = createMessage({
        bounce: BounceMode.NoBounce,
        value: grams("0.2"),
        dest: note.address,
        body: Pay {
            address: destination,
            attachment: chain,
            signature,
        },
    });

    val payRes = testing.processSingleTraceStep(relayer.address, pay);
    expect(payRes.outMessages.size()).toEqual(1);

    val walletAddress = calcJettonWalletAddress(walletCode, master.address, note.address);
    val transferMsg = payRes.outMessages.atCell(0).beginParse().loadAny<TlbMessageRelaxedGeneric>();
    expect(transferMsg.info.dest).toEqual(walletAddress);
    expect(transferMsg.loadOpcode()).toEqual(0x0f8a7ea5);

    var stored = note.getStorage();
    expect(stored.state).toEqual(State.Withdrawing);
    val withdrawal = stored.withdrawal!.load();
    expect(withdrawal.destination).toEqual(destination);

    val destinationWallet = calcJettonWalletAddress(walletCode, master.address, destination);
    val excessMsg = createMessage({
        bounce: BounceMode.NoBounce,
        value: grams("0.1"),
        dest: note.address,
        body: Excesses { queryId: 1 },
    });
    val excessRes = net.send(destinationWallet, excessMsg);
    expect(excessRes).toHaveSuccessfulTx({
        from: destinationWallet,
        to: note.address,
    });

    stored = note.getStorage();
    expect(stored.state).toEqual(State.Withdrawed);
}

get fun `test long signed note chain continues in separate transactions`() {
    val issuer = testing.treasury("issuer");
    val master = testing.treasury("master");
    val relayer = testing.treasury("relayer");
    val destination = testing.treasury("destination").address;
    val issuerKp = crypto.generateKeyPair();
    val aliceKp = crypto.generateKeyPair();
    val bobKp = crypto.generateKeyPair();
    val walletCode = build("IssuedNote");

    val note = IssuedNote.fromStorage(buildFundedNote(
        issuer.address,
        master.address,
        issuerKp.publicKey as uint256,
        walletCode,
    ));
    val deployRes = note.deploy(issuer.address, { value: grams("1") });
    expect(deployRes).toHaveSuccessfulDeploy({ to: note.address });

    // Build a 12-link chain: 10 links fit into the first transaction, and the
    // remaining 2 links are verified through a self-continuation message.
    val initial = InitialNote { address: note.address }.toCell();
    var chain = signNoteLink(issuerKp, initial, aliceKp.publicKey as uint256);
    var holderIsAlice = true;
    var links = 1;
    while (links < 12) {
        if (holderIsAlice) {
            chain = signNoteLink(aliceKp, chain.toCell(), bobKp.publicKey as uint256);
            holderIsAlice = false;
        } else {
            chain = signNoteLink(bobKp, chain.toCell(), aliceKp.publicKey as uint256);
            holderIsAlice = true;
        }
        links += 1;
    }

    val finalHolderKp = holderIsAlice ? aliceKp : bobKp;
    val chainCell = chain.toCell();
    val signature = signWithdrawal(finalHolderKp, note.address, destination, chainCell);
    val pay = createMessage({
        bounce: BounceMode.NoBounce,
        value: grams("0.2"),
        dest: note.address,
        body: Pay {
            address: destination,
            attachment: chainCell,
            signature,
        },
    });

    val payRes = testing.processSingleTraceStep(relayer.address, pay);
    expect(payRes.outMessages.size()).toEqual(1);

    val continueMsg = payRes.outMessages.atCell(0).beginParse().loadAny<TlbMessageRelaxedGeneric>();
    expect(continueMsg.info.dest).toEqual(note.address);
    expect(continueMsg.loadOpcode()).toEqual(0x636f6e74);

    var stored = note.getStorage();
    expect(stored.state).toEqual(State.Withdrawing);
    val pending = stored.withdrawal!.load();
    expect(pending.destination).toEqual(destination);
    expect(pending.snapshotForContinuation).toBeNotNull();

    val contRes = testing.processSingleTraceStep(
        note.address,
        OutMessage { messageCell: payRes.outMessages.atCell(0) },
    );
    expect(contRes.outMessages.size()).toEqual(1);

    val walletAddress = calcJettonWalletAddress(walletCode, master.address, note.address);
    val transferMsg = contRes.outMessages.atCell(0).beginParse().loadAny<TlbMessageRelaxedGeneric>();
    expect(transferMsg.info.dest).toEqual(walletAddress);
    expect(transferMsg.loadOpcode()).toEqual(0x0f8a7ea5);

    stored = note.getStorage();
    expect(stored.state).toEqual(State.Withdrawing);
    val withdrawal = stored.withdrawal!.load();
    expect(withdrawal.destination).toEqual(destination);
    expect(withdrawal.snapshotForContinuation).toBeNull();

    val destinationWallet = calcJettonWalletAddress(walletCode, master.address, destination);
    val excessRes = net.send(destinationWallet, createMessage({
        bounce: BounceMode.NoBounce,
        value: grams("0.1"),
        dest: note.address,
        body: Excesses { queryId: 1 },
    }));
    expect(excessRes).toHaveSuccessfulTx({
        from: destinationWallet,
        to: note.address,
    });
    expect(note.getStorage().state).toEqual(State.Withdrawed);
}

get fun `test signed note chain rejects invalid chain and withdrawal signatures`() {
    val issuer = testing.treasury("issuer");
    val master = testing.treasury("master");
    val relayer = testing.treasury("relayer");
    val destination = testing.treasury("destination").address;
    val otherDestination = testing.treasury("otherDestination").address;
    val issuerKp = crypto.generateKeyPair();
    val aliceKp = crypto.generateKeyPair();
    val bobKp = crypto.generateKeyPair();
    val charlieKp = crypto.generateKeyPair();
    val attackerKp = crypto.generateKeyPair();
    val walletCode = build("IssuedNote");

    val note = IssuedNote.fromStorage(buildFundedNote(
        issuer.address,
        master.address,
        issuerKp.publicKey as uint256,
        walletCode,
    ));
    val deployRes = note.deploy(issuer.address, { value: grams("1") });
    expect(deployRes).toHaveSuccessfulDeploy({ to: note.address });

    val chain = buildNoteChain(issuerKp, aliceKp, bobKp, note.address, charlieKp);
    val signature = signWithdrawal(charlieKp, note.address, destination, chain);

    // Wrong signer on the root link (must be the issuer).
    val initial = InitialNote { address: note.address }.toCell();
    val badRoot = signNoteLink(attackerKp, initial, aliceKp.publicKey as uint256);
    val badRootSecond = signNoteLink(aliceKp, badRoot.toCell(), bobKp.publicKey as uint256);
    val badRootChain = signNoteLink(bobKp, badRootSecond.toCell(), charlieKp.publicKey as uint256).toCell();
    val badRootSig = signWithdrawal(charlieKp, note.address, destination, badRootChain);
    val badRootRes = note.sendPay(
        relayer.address,
        destination,
        badRootChain,
        badRootSig,
        { value: grams("0.2") },
    );
    expect(badRootRes).toHaveFailedTx({
        from: relayer.address,
        to: note.address,
        exitCode: Errors.InvalidNoteSignature,
    });

    // Chain bound to a different Note address.
    val otherInitial = InitialNote { address: issuer.address }.toCell();
    val otherRoot = signNoteLink(issuerKp, otherInitial, aliceKp.publicKey as uint256);
    val otherSecond = signNoteLink(aliceKp, otherRoot.toCell(), bobKp.publicKey as uint256);
    val wrongAddressChain = signNoteLink(bobKp, otherSecond.toCell(), charlieKp.publicKey as uint256).toCell();
    val wrongAddressSig = signWithdrawal(charlieKp, note.address, destination, wrongAddressChain);
    val wrongAddressRes = note.sendPay(
        relayer.address,
        destination,
        wrongAddressChain,
        wrongAddressSig,
        { value: grams("0.2") },
    );
    expect(wrongAddressRes).toHaveFailedTx({
        from: relayer.address,
        to: note.address,
        exitCode: Errors.InvalidNoteAddress,
    });

    // Middle link signed by the wrong key.
    val root = signNoteLink(issuerKp, initial, aliceKp.publicKey as uint256);
    val badSecond = signNoteLink(attackerKp, root.toCell(), bobKp.publicKey as uint256);
    val badInnerChain = signNoteLink(bobKp, badSecond.toCell(), charlieKp.publicKey as uint256).toCell();
    val badInnerSig = signWithdrawal(charlieKp, note.address, destination, badInnerChain);
    val badInnerRes = note.sendPay(
        relayer.address,
        destination,
        badInnerChain,
        badInnerSig,
        { value: grams("0.2") },
    );
    expect(badInnerRes).toHaveFailedTx({
        from: relayer.address,
        to: note.address,
        exitCode: Errors.InvalidNoteSignature,
    });

    // Withdrawal signed by the wrong holder.
    val wrongHolderSig = signWithdrawal(aliceKp, note.address, destination, chain);
    val wrongHolderRes = note.sendPay(
        relayer.address,
        destination,
        chain,
        wrongHolderSig,
        { value: grams("0.2") },
    );
    expect(wrongHolderRes).toHaveFailedTx({
        from: relayer.address,
        to: note.address,
        exitCode: Errors.InvalidWithdrawalSignature,
    });

    // Destination changed after the signature.
    val wrongDestinationRes = note.sendPay(
        relayer.address,
        otherDestination,
        chain,
        signature,
        { value: grams("0.2") },
    );
    expect(wrongDestinationRes).toHaveFailedTx({
        from: relayer.address,
        to: note.address,
        exitCode: Errors.InvalidWithdrawalSignature,
    });

    // Not enough attached TON to pay for the transfer.
    val insufficientRes = note.sendPay(
        relayer.address,
        destination,
        chain,
        signature,
        { value: grams("0.05") },
    );
    expect(insufficientRes).toHaveFailedTx({
        from: relayer.address,
        to: note.address,
        exitCode: Errors.InsufficientValue,
    });

    val stored = note.getStorage();
    expect(stored.state).toEqual(State.Funded);
}

get fun `test withdrawal bounce restores funded state`() {
    val issuer = testing.treasury("issuer");
    val master = testing.treasury("master");
    val relayer = testing.treasury("relayer");
    val destination = testing.treasury("destination").address;
    val issuerKp = crypto.generateKeyPair();
    val aliceKp = crypto.generateKeyPair();
    val bobKp = crypto.generateKeyPair();
    val charlieKp = crypto.generateKeyPair();
    val walletCode = build("IssuedNote");

    val noteStorage = buildFundedNote(
        issuer.address,
        master.address,
        issuerKp.publicKey as uint256,
        walletCode,
    );
    val note = IssuedNote.fromStorage(noteStorage);
    val deployRes = note.deploy(issuer.address, { value: grams("1") });
    expect(deployRes).toHaveSuccessfulDeploy({ to: note.address });

    val chain = buildNoteChain(issuerKp, aliceKp, bobKp, note.address, charlieKp);
    val signature = signWithdrawal(charlieKp, note.address, destination, chain);
    val pay = createMessage({
        bounce: BounceMode.NoBounce,
        value: grams("0.2"),
        dest: note.address,
        body: Pay {
            address: destination,
            attachment: chain,
            signature,
        },
    });
    testing.processSingleTraceStep(relayer.address, pay);
    expect(note.getStorage().state).toEqual(State.Withdrawing);

    val walletAddress = calcJettonWalletAddress(walletCode, master.address, note.address);
    val originalBody = buildJettonTransfer(1, 1000, destination, note.address);
    var originalSlice = originalBody.beginParse();
    val bouncedBody = beginCell()
        .storeUint(0xffffffff, 32)
        .storeSlice(originalSlice.loadBits(256))
        .endCell();
    val bouncedMsg = createMessage({
        bounce: BounceMode.NoBounce,
        value: grams("0.1"),
        dest: note.address,
        body: bouncedBody,
    }).bounced();
    testing.processSingleTraceStep(walletAddress, bouncedMsg);

    val stored = note.getStorage();
    expect(stored.state).toEqual(State.Funded);
    expect(stored.withdrawal).toBeNull();
}
