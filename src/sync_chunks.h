#pragma once

#include <cstdint>

// How far each step of the wallet's sync asks lez_core's sync_to_block to go. The sequencer
// refuses a getBlockRange reply over 10 MiB with -32008 (logos-execution-zone#1059), and 100
// blocks passed that on testnet, so the sync stalled. Plain C++, so tests/sync_chunks_test.cpp
// checks it alone.
namespace sync_chunks {

constexpr std::uint64_t kChunkSize = 5;

// The block the next step syncs to: at most kChunkSize past `synced`, never past `target`.
constexpr std::uint64_t nextBlock(std::uint64_t synced, std::uint64_t target) {
    return target - synced > kChunkSize ? synced + kChunkSize : target;
}

} // namespace sync_chunks
