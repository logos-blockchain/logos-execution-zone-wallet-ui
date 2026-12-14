// lez.choose_deposit_account's bookkeeping (src/deposit_requests.*), without Qt or Basecamp.
// Built and run by `nix build .#checks.<system>.deposit-requests`.
#include "deposit_requests.h"

#include <cstdio>

static int failures = 0;
#define EXPECT(cond)                                                              \
    do {                                                                          \
        if (!(cond)) {                                                            \
            std::fprintf(stderr, "FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond); \
            ++failures;                                                           \
        }                                                                         \
    } while (0)

// A request waits for the person; the account picked answers it, once.
static void a_pick_answers_the_request_waiting() {
    DepositRequests b;
    EXPECT(b.take("d1", "blockchain_ui", 0).empty());
    EXPECT(b.shown() == "d1");
    EXPECT(b.requester() == "blockchain_ui");
    EXPECT(b.answer("d1"));
    EXPECT(b.shown().empty());
    EXPECT(!b.answer("d1"));
}

// A newer request takes the dialog; the older is answered cancelled, and a pick made for it
// answers nothing.
static void a_newer_request_replaces_the_older() {
    DepositRequests b;
    b.take("d1", "a", 0);
    const auto out = b.take("d2", "b", 5);
    EXPECT(out.size() == 1 && out[0].dispatch == "d1" && out[0].error == "cancelled");
    EXPECT(b.shown() == "d2" && b.requester() == "b");
    EXPECT(!b.answer("d1"));
    EXPECT(b.shown() == "d2");
}

// The same delivery taken twice replaces nothing.
static void the_same_request_again_cancels_nothing() {
    DepositRequests b;
    b.take("d1", "a", 0);
    EXPECT(b.take("d1", "a", 1).empty());
    EXPECT(b.shown() == "d1");
}

// Closing the dialog answers cancelled; closing one it no longer shows answers nothing.
static void declining_answers_only_the_request_shown() {
    DepositRequests b;
    b.take("d1", "a", 0);
    b.take("d2", "a", 0);
    EXPECT(b.decline("d1").empty());
    EXPECT(b.shown() == "d2");
    const auto out = b.decline("d2");
    EXPECT(out.size() == 1 && out[0].dispatch == "d2" && out[0].error == "cancelled");
    EXPECT(b.shown().empty());
    EXPECT(b.decline("d2").empty());
}

// A refusal (no deposit channel) answers only the request shown, with its own error.
static void refusing_answers_only_the_request_shown() {
    DepositRequests b;
    b.take("d1", "a", 0);
    b.take("d2", "a", 0);
    EXPECT(b.refuse("d1", "failed", "no channel").empty());
    EXPECT(b.shown() == "d2");
    const auto out = b.refuse("d2", "failed", "no channel");
    EXPECT(out.size() == 1 && out[0].dispatch == "d2" && out[0].error == "failed");
    EXPECT(b.shown().empty());
    EXPECT(b.refuse("d2", "failed", "no channel").empty());
}

// Once intents_module has given up on it, the request is dropped unanswered.
static void a_request_past_the_broker_deadline_is_dropped() {
    DepositRequests b;
    b.take("d1", "a", 1000);
    EXPECT(b.deadline() == 1000 + DepositRequests::kBrokerDeadlineMs);
    EXPECT(!b.expire(1000 + DepositRequests::kBrokerDeadlineMs - 1));
    EXPECT(b.shown() == "d1");
    EXPECT(b.expire(1000 + DepositRequests::kBrokerDeadlineMs));
    EXPECT(b.shown().empty());
    EXPECT(b.deadline() == 0);
    EXPECT(!b.expire(1 << 30));
}

// The app closes: the request waiting is answered cancelled.
static void the_close_cancels_the_request_waiting() {
    DepositRequests b;
    EXPECT(b.closeAll("closing").empty());
    b.take("d1", "a", 0);
    const auto out = b.closeAll("closing");
    EXPECT(out.size() == 1 && out[0].dispatch == "d1" && out[0].error == "cancelled");
    EXPECT(b.shown().empty());
}

// intents_module started over: nobody waits for the answer, so it is dropped unanswered.
static void a_restart_drops_the_request_unanswered() {
    DepositRequests b;
    EXPECT(b.forget() == 0);
    b.take("d1", "a", 0);
    EXPECT(b.forget() == 1);
    EXPECT(b.shown().empty());
    EXPECT(!b.answer("d1"));
}

int main() {
    a_pick_answers_the_request_waiting();
    a_newer_request_replaces_the_older();
    the_same_request_again_cancels_nothing();
    declining_answers_only_the_request_shown();
    refusing_answers_only_the_request_shown();
    a_request_past_the_broker_deadline_is_dropped();
    the_close_cancels_the_request_waiting();
    a_restart_drops_the_request_unanswered();
    if (failures) {
        std::fprintf(stderr, "%d failed\n", failures);
        return 1;
    }
    std::printf("deposit requests: all passed\n");
    return 0;
}
