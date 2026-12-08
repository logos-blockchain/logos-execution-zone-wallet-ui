// The deposit code and base58 the backend hands other apps (src/deposit_target.h), checked against
// what Base58.js in the view gives for the same bytes. Built and run by
// `nix build .#checks.<system>.deposit-target`.
#include "deposit_target.h"

#include <cstdio>

using namespace deposit_target;

static int failures = 0;
#define EXPECT(cond)                                                              \
    do {                                                                          \
        if (!(cond)) {                                                            \
            std::fprintf(stderr, "FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond); \
            ++failures;                                                           \
        }                                                                         \
    } while (0)

static std::string rep(const std::string &s, int n) {
    std::string out;
    for (int i = 0; i < n; ++i) out += s;
    return out;
}

// Base58.js's encode() of the same hex, the account id the view shows.
static void base58_matches_the_view() {
    EXPECT(base58FromHex(rep("ab", 32)) == "CZ8YUVdk7znjrUmnb5n7kgySk9yRAsQDYmyCxzfSky9t");
    EXPECT(base58FromHex(rep("00", 32)) == "11111111111111111111111111111111");
    EXPECT(base58FromHex("0f" + rep("e1", 31)) == "24ztSkQaNWs3c72bKFTyTN8daggRGo676fCAQZvok1je");
    EXPECT(base58FromHex("0000ff") == "115Q");
}

// 01 00 00 + the commitment, as the view built it, either case in.
static void the_deposit_code_is_a_public_accounts_metadata() {
    EXPECT(depositCode(rep("ab", 32)) == "6nfTYfwrnWUH4CCm1eoxz3YQB7joLbwMoxMATcWRrFw3Htn");
    EXPECT(depositCode(rep("AB", 32)) == "6nfTYfwrnWUH4CCm1eoxz3YQB7joLbwMoxMATcWRrFw3Htn");
    EXPECT(depositCode(rep("00", 32)) == "6nfFzYQPHsjA4QTuXt2NuGReV9J4BdXBwZ8cgeJTrbVHKju");
    EXPECT(depositCode("7f3a9c" + rep("55", 29)) == "6nfQZC1x5hQRQyEAknWkcm2gYuyX4bkXHwtzASHgE9Q1YHi");
}

// Anything but 32 bytes of hex gives no code, so no deposit target is built from it.
static void no_code_without_a_commitment() {
    EXPECT(depositCode("").empty());
    EXPECT(depositCode(rep("ab", 31)).empty());
    EXPECT(depositCode(rep("ab", 33)).empty());
    EXPECT(depositCode(rep("zz", 32)).empty());
    EXPECT(depositCode("0x" + rep("ab", 31)).empty());
    EXPECT(base58FromHex("abc").empty());
    EXPECT(base58FromHex("zz").empty());
}

int main() {
    base58_matches_the_view();
    the_deposit_code_is_a_public_accounts_metadata();
    no_code_without_a_commitment();
    if (failures) {
        std::fprintf(stderr, "%d failed\n", failures);
        return 1;
    }
    std::printf("deposit target: all passed\n");
    return 0;
}
