// The steps of the wallet's sync (src/sync_chunks.h). Built and run by
// `nix build .#checks.<system>.sync-chunks`.
#include "sync_chunks.h"

#include <cstdio>
#include <vector>

using namespace sync_chunks;

static int failures = 0;
#define EXPECT(cond)                                                              \
    do {                                                                          \
        if (!(cond)) {                                                            \
            std::fprintf(stderr, "FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond); \
            ++failures;                                                           \
        }                                                                         \
    } while (0)

// The blocks a sync from `synced` to `target` asks for, as LEZWalletBackend::syncNextChunk walks.
static std::vector<std::uint64_t> steps(std::uint64_t synced, std::uint64_t target) {
    std::vector<std::uint64_t> out;
    while (synced < target) {
        synced = nextBlock(synced, target);
        out.push_back(synced);
    }
    return out;
}

// logos-execution-zone#1059: a 100-block range passed the sequencer's 10 MiB reply cap.
static void a_step_asks_for_five_blocks_at_most() {
    EXPECT(kChunkSize == 5);
    EXPECT(nextBlock(0, 1000) == 5);
    EXPECT(nextBlock(995, 1000) == 1000);
    std::uint64_t from = 7;
    for (std::uint64_t to : steps(7, 1000)) {
        EXPECT(to - from <= 5);
        from = to;
    }
}

static void the_last_step_stops_at_the_target() {
    EXPECT((steps(0, 12) == std::vector<std::uint64_t>{5, 10, 12}));
    EXPECT((steps(10, 11) == std::vector<std::uint64_t>{11}));
    EXPECT(steps(12, 12).empty());
}

int main() {
    a_step_asks_for_five_blocks_at_most();
    the_last_step_stops_at_the_target();
    if (failures) {
        std::fprintf(stderr, "%d failure(s)\n", failures);
        return 1;
    }
    std::puts("sync_chunks_test: ok");
    return 0;
}
