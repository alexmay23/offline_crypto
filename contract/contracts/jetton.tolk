// Helpers for stablecoin-style jettons (USDT / TSC layout).
//
// Wallet storage:
//   status:uint4 balance:Coins owner_address:MsgAddressInt jetton_master_address:MsgAddressInt
//
// USDT/TSC wallet code accepts `top_up#d372158c` with no extra fields, so a
// wallet can be deployed by sending it a message with its StateInit and that
// body.
struct (0xd372158c) JettonWalletTopUp {}

fun packJettonWalletData(owner: address, master: address): cell {
    return beginCell()
        .storeUint(0, 4)
        .storeCoins(0)
        .storeAddress(owner)
        .storeAddress(master)
        .endCell();
}

fun calcJettonWalletStateInit(walletCode: cell, master: address, owner: address): ContractState {
    return ContractState {
        code: walletCode,
        data: packJettonWalletData(owner, master),
    };
}

fun calcJettonWalletAddress(walletCode: cell, master: address, owner: address): address {
    return AutoDeployAddress {
        workchain: BASECHAIN,
        stateInit: calcJettonWalletStateInit(walletCode, master, owner),
    }.calculateAddress();
}
