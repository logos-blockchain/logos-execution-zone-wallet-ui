#pragma once

#include <cstddef>
#include <cstdint>
#include <string>
#include <vector>

// The lez.choose_deposit_account requests intents_module delivered to the backend. One waits for
// the person at a time: a newer one takes its place, and the one it replaces is answered
// cancelled, so an account picked for one app never answers another. Plain C++, so
// tests/deposit_requests_test.cpp drives it alone; the backend answers and the view shows it.
class DepositRequests {
public:
    struct Answer {
        std::string dispatch;
        std::string error;  // cancelled, or refuse()'s
        std::string why;    // for the log
    };
    using Answers = std::vector<Answer>;

    // intents_module gives up on a delivery it handed over after this long (backstopMs).
    static constexpr std::int64_t kBrokerDeadlineMs = 10 * 60 * 1000;

    // A request from `requester`, delivered `now` (ms). The one waiting before it is answered.
    Answers take(const std::string &dispatch, const std::string &requester, std::int64_t now);
    // The person picked an account for `dispatch`, and the backend answers it: true when it is
    // the request waiting, which then waits no more. False: replaced, answered or dropped.
    bool answer(const std::string &dispatch);
    // The person closed the dialog for `dispatch`. A request it no longer shows stays.
    Answers decline(const std::string &dispatch);
    // `dispatch` can't be answered here (`error`, e.g. failed: the network has no deposit
    // channel). A request it no longer shows stays.
    Answers refuse(const std::string &dispatch, const std::string &error, const std::string &why);
    // Drops the request waiting once intents_module has given up on it: unanswered, since the
    // broker no longer waits. True when one was dropped.
    bool expire(std::int64_t now, std::int64_t deadlineMs = kBrokerDeadlineMs);
    // The app closes: the request waiting is answered cancelled.
    Answers closeAll(const std::string &why);
    // intents_module started over: the request it delivered went with it, dropped unanswered.
    // Returns how many.
    std::size_t forget();

    // The request waiting: its dispatch and the asking app, "" when none waits.
    const std::string &shown() const { return m_shown.dispatch; }
    const std::string &requester() const { return m_shown.requester; }
    // When the one waiting expires, in ms; 0 when none waits.
    std::int64_t deadline(std::int64_t deadlineMs = kBrokerDeadlineMs) const {
        return m_shown.dispatch.empty() ? 0 : m_shown.since + deadlineMs;
    }

private:
    struct Request {
        std::string dispatch;
        std::string requester;
        std::int64_t since = 0;
    };
    Request m_shown;
};
