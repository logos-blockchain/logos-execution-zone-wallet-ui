#pragma once

// Stands in for the logos_sdk.h the builder generates: intents_module as bind_intents() binds it,
// answered by the test, so tests/backend/backend_test.cpp drives LezIntents with no Basecamp.

#include <cstdint>
#include <functional>
#include <string>

#include <QHash>
#include <QList>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QTimer>

struct Timeout {
    Timeout() = default;
    explicit Timeout(int ms) : ms(ms) {}
    int ms = 20000;
};

namespace logos {
struct CallError {
    std::string code, message, origin;
    bool ok() const { return code.empty(); }
};
template <typename T>
struct AsyncResult {
    T value{};
    CallError error;
    bool ok() const { return error.ok(); }
};
enum class SubStatus { Armed, Lost, Abandoned };
}  // namespace logos

// intents_module. Every respond, request and cancel is recorded. `replies` says, in turn, what each
// respond gets back: taken, refused (it no longer waits for the delivery), a call that failed (no
// reply in time), or one of those held until release() lets it through; once they run out, it is
// taken. `requestReplies` does the same for request(). result() answers `results[handle]`, else
// pending. Replies arrive from the event loop.
class FakeIntents {
public:
    enum Reply { Take, Refuse, Fail, Hold, HoldFail };
    struct Respond {
        QString dispatch;
        bool ok = false;
        QString dataJson, error;
        int timeoutMs = 0;
    };
    struct Request {
        QString intent, paramsJson, handle;
    };
    QList<Respond> responds;
    QList<Reply> replies;
    QList<Reply> requestReplies;
    QList<Request> requests;
    QStringList cancels;
    QHash<QString, QString> results;
    int resultReads = 0;
    std::function<void(QString)> settled;
    std::function<void(logos::SubStatus, std::uint64_t)> subscription;
    QList<std::function<void()>> held;
    QObject ctx;

    Reply next() { return replies.isEmpty() ? Take : replies.takeFirst(); }
    void release() {
        const auto h = held;
        held.clear();
        for (const auto &f : h) f();
    }
    // The provider answered the request `handle`; `result` is its {ok, data, error}. `announce`:
    // the settled event fires.
    void settle(const QString &handle, const QString &result, bool announce = true) {
        results[handle] = QStringLiteral("{\"ok\":true,\"state\":\"settled\",\"result\":%1}").arg(result);
        if (announce && settled) settled(handle);
    }
};

class IntentsClient {
public:
    explicit IntentsClient(FakeIntents *f) : f(f) {}
    void onSettled(std::function<void(QString)> cb) { f->settled = std::move(cb); }
    void onSubscriptionStatus(std::function<void(logos::SubStatus, std::uint64_t)> cb) { f->subscription = std::move(cb); }
    void requestAsyncResult(const QString &intent, const QString &params, std::function<void(logos::AsyncResult<QString>)> cb, Timeout) {
        const QString handle = QStringLiteral("h%1").arg(f->requests.size() + 1);
        f->requests.push_back({intent, params, handle});
        logos::AsyncResult<QString> res;
        const FakeIntents::Reply r = f->requestReplies.isEmpty() ? FakeIntents::Take : f->requestReplies.takeFirst();
        if (r == FakeIntents::Fail || r == FakeIntents::HoldFail)
            res.error = {"timeout", "no reply from intents_module", "intents_module"};
        else if (r == FakeIntents::Refuse)
            res.value = QStringLiteral("{\"ok\":false,\"error\":\"not_declared\"}");
        else
            res.value = QStringLiteral("{\"ok\":true,\"handle\":\"%1\",\"receipt\":\"r\"}").arg(handle);
        if (r == FakeIntents::Hold || r == FakeIntents::HoldFail) { f->held << [cb, res] { cb(res); }; return; }
        later([cb, res] { cb(res); });
    }
    void resultAsyncResult(const QString &handle, const QString &, std::function<void(logos::AsyncResult<QString>)> cb, Timeout) {
        ++f->resultReads;
        const QString reply = f->results.value(handle, QStringLiteral("{\"ok\":true,\"state\":\"pending\"}"));
        later([cb, reply] { cb({reply, {}}); });
    }
    void cancelAsync(const QString &handle, const QString &, std::function<void(QString)> cb, Timeout) {
        f->cancels << handle;
        later([cb] { cb(QStringLiteral("{\"ok\":true}")); });
    }
    void cancelAsyncResult(const QString &handle, const QString &, std::function<void(logos::AsyncResult<QString>)> cb, Timeout) {
        f->cancels << handle;
        later([cb] { cb({QStringLiteral("{\"ok\":true}"), {}}); });
    }
    void respondAsyncResult(const QString &dispatch, bool ok, const QString &data, const QString &error,
                            std::function<void(logos::AsyncResult<QString>)> cb, Timeout t) {
        f->responds.push_back({dispatch, ok, data, error, t.ms});
        const FakeIntents::Reply r = f->next();
        logos::AsyncResult<QString> res;
        if (r == FakeIntents::Fail || r == FakeIntents::HoldFail)
            res.error = {"timeout", "no reply from intents_module", "intents_module"};
        else
            res.value = r == FakeIntents::Refuse ? QStringLiteral("{\"ok\":false}") : QStringLiteral("{\"ok\":true}");
        if (r == FakeIntents::Hold || r == FakeIntents::HoldFail) { f->held << [cb, res] { cb(res); }; return; }
        later([cb, res] { cb(res); });
    }

private:
    FakeIntents *f;
    void later(std::function<void()> fn) { QTimer::singleShot(0, &f->ctx, std::move(fn)); }
};

struct LogosModules {
    FakeIntents intents;
    IntentsClient bind_intents(const QString &) { return IntentsClient(&intents); }
};
