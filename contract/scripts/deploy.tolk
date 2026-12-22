import "@acton/io"
import "@acton/build"
import "@acton/crypto"
import "@acton/env"
import "@acton/emulation/network"
import "@acton/emulation/scripts"

import "@contracts/Authority"
import "@wrappers/IsssuingAuthority.gen"

fun main() {
    val deployer = scripts.wallet("deployer");

    // Authority signing key is configured separately from the deployer wallet.
    // In emulation, fall back to a deterministic key so the script can be run offline.
    val publicKey = env<int>("AUTHORITY_PUBLIC_KEY")
        ?? crypto.seedToKeyPair(1 as uint256).publicKey;
    val domain = env<cell>("AUTHORITY_DOMAIN")
        ?? beginCell().storeUint(0x0ff11e, 32).endCell();

    val authority = IsssuingAuthority.fromStorage(Storage {
        publicKey: publicKey as uint256,
        oldQueries: [],
        queries: [],
        lastCleanTime: 0,
        timeout: 3600,
        issuedCount: 0,
        domain,
        noteSmartContract: build("IssuedNote"),
    });

    val res = authority.deploy(deployer.address, { value: grams("1") });
    if (res.waitForFirstTransaction() == null) {
        return;
    }

    println("Deployed authority to {}", authority.address);
}
