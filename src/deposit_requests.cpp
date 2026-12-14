#include "deposit_requests.h"

#include <utility>

DepositRequests::Answers DepositRequests::take(const std::string &dispatch, const std::string &requester,
                                               std::int64_t now) {
    Answers out;
    if (!m_shown.dispatch.empty() && m_shown.dispatch != dispatch)
        out.push_back({m_shown.dispatch, "cancelled", "a newer request took its place"});
    m_shown = {dispatch, requester, now};
    return out;
}

bool DepositRequests::answer(const std::string &dispatch) {
    if (dispatch.empty() || dispatch != m_shown.dispatch) return false;
    m_shown = {};
    return true;
}

DepositRequests::Answers DepositRequests::decline(const std::string &dispatch) {
    return refuse(dispatch, "cancelled", "the person closed the dialog");
}

DepositRequests::Answers DepositRequests::refuse(const std::string &dispatch, const std::string &error,
                                                 const std::string &why) {
    if (dispatch.empty() || dispatch != m_shown.dispatch) return {};
    Answers out{{m_shown.dispatch, error, why}};
    m_shown = {};
    return out;
}

bool DepositRequests::expire(std::int64_t now, std::int64_t deadlineMs) {
    if (m_shown.dispatch.empty() || now < m_shown.since + deadlineMs) return false;
    m_shown = {};
    return true;
}

DepositRequests::Answers DepositRequests::closeAll(const std::string &why) {
    if (m_shown.dispatch.empty()) return {};
    Answers out{{m_shown.dispatch, "cancelled", why}};
    m_shown = {};
    return out;
}

std::size_t DepositRequests::forget() {
    const std::size_t n = m_shown.dispatch.empty() ? 0 : 1;
    m_shown = {};
    return n;
}
