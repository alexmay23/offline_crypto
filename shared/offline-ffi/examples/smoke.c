#include "offline_core.h"

#include <stdio.h>
#include <string.h>

static int check(int32_t status, const char *what) {
    if (status != OFFLINE_OK) {
        fprintf(stderr, "%s failed: %d\n", what, status);
        return 0;
    }
    return 1;
}

int main(void) {
    if (offline_abi_version() != OFFLINE_ABI_VERSION) {
        fprintf(stderr, "ABI version mismatch\n");
        return 1;
    }

    uint8_t authority_seed[32];
    uint8_t alice_seed[32];
    uint8_t bob_seed[32];
    memset(authority_seed, 1, sizeof(authority_seed));
    memset(alice_seed, 2, sizeof(alice_seed));
    memset(bob_seed, 3, sizeof(bob_seed));

    uint8_t authority_pub[32];
    uint8_t alice_pub[32];
    uint8_t bob_pub[32];
    if (!check(offline_ed25519_public_key(authority_seed, authority_pub), "authority pubkey") ||
        !check(offline_ed25519_public_key(alice_seed, alice_pub), "alice pubkey") ||
        !check(offline_ed25519_public_key(bob_seed, bob_pub), "bob pubkey")) {
        return 1;
    }

    uint8_t note_hash[32];
    memset(note_hash, 0x22, sizeof(note_hash));

    OfflineBuffer root = {0};
    if (!check(offline_build_root_signed_note(
                   0, note_hash, alice_pub, authority_seed, &root),
               "build root")) {
        return 1;
    }

    uint8_t holder_pub[32];
    size_t links = 0;
    if (!check(offline_verify_note_chain(
                   root.data, root.len, 0, note_hash, authority_pub, 10,
                   holder_pub, &links),
               "verify root") ||
        links != 1 || memcmp(holder_pub, alice_pub, 32) != 0) {
        offline_buffer_free(&root);
        return 1;
    }

    OfflineBuffer chain = {0};
    if (!check(offline_append_signed_note(
                   root.data, root.len, bob_pub, alice_seed, &chain),
               "append holder")) {
        offline_buffer_free(&root);
        return 1;
    }
    offline_buffer_free(&root);

    if (!check(offline_verify_note_chain(
                   chain.data, chain.len, 0, note_hash, authority_pub, 10,
                   holder_pub, &links),
               "verify chain") ||
        links != 2 || memcmp(holder_pub, bob_pub, 32) != 0) {
        offline_buffer_free(&chain);
        return 1;
    }

    uint8_t destination_hash[32];
    memset(destination_hash, 0x66, sizeof(destination_hash));
    uint8_t signature[64];
    if (!check(offline_sign_withdrawal(
                   bob_seed, 0, note_hash, 0, destination_hash,
                   chain.data, chain.len, signature),
               "sign withdrawal")) {
        offline_buffer_free(&chain);
        return 1;
    }

    OfflineBuffer pay = {0};
    if (!check(offline_build_pay_message(
                   0, destination_hash, chain.data, chain.len, signature, &pay),
               "build pay")) {
        offline_buffer_free(&chain);
        return 1;
    }
    offline_buffer_free(&pay);
    offline_buffer_free(&chain);

    printf("offline_ffi smoke test OK (%u links)\n", (unsigned)links);
    return 0;
}
