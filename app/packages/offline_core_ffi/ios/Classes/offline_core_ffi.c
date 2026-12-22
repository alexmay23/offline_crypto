#include <stdint.h>

extern uint32_t offline_abi_version(void);

// Keeps a reference to the vendored Rust archive in the plugin framework.
__attribute__((visibility("default"))) __attribute__((used))
uint32_t offline_core_ffi_linked_abi_version(void) {
    return offline_abi_version();
}
