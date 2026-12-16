#pragma once

#include <QJsonDocument>
#include <QJsonObject>
#include <QString>
#include <QVariant>
#include <QVariantMap>

#include "explorer_data.h"

// Where the Explorer reads the chain from, and how that is going, as codes: the view words them
// (one mapping, ExplorerStatus.js). The values travel to QML as ints and are documented in
// LEZWalletBackend.rep; keep the two in step.
namespace ExplorerSource {
enum : int {
    // The wallet's network isn't known yet: nothing is read.
    Waiting = 0,
    // The in-app follower, through the Blockchain node on this computer.
    Node = 1,
    // The network's indexer, over HTTP.
    Indexer = 2,
    // This network has neither an indexer nor a channel to follow (Local or Custom without one).
    Unavailable = 3,
};
}

namespace ExplorerState {
enum : int {
    Waiting = 0,      // no source yet (see ExplorerSource::Waiting)
    Unavailable = 1,  // no source for this network
    Starting = 2,     // the follower is starting, or lez_core is still coming up
    Syncing = 3,      // catching up (replayedSlot / targetSlot when known)
    UpToDate = 4,
    Stalled = 5,      // the indexer stopped making progress
    Stopped = 6,      // no follower runs, and nothing failed
    StartFailed = 7,  // the follower didn't start: startError says why
    Error = 8,        // a status this app can't read, or a state it doesn't know
    Unreachable = 9,  // the indexer didn't answer
};
}

// Why a start failed (startError): lez_core's FfiOperationError (> 0) or one of these.
namespace ExplorerStartError {
enum : int {
    None = 0,
    HomeSetupFailed = -1,  // setup_sequencer refused the config (or the home can't be written)
    ConfigRefused = -2,    // the saved config doesn't parse as this LEZ version's
    NotReady = -3,         // lez_core didn't answer yet (still starting): tried again
    WaitsForNode = -4,     // not started: it waits for the node (a settings answer says so)
};
}

// The Blockchain node behind the follower (node mode only).
namespace ExplorerNode {
enum : int {
    Unchecked = 0,
    Answering = 1,
    NotRunning = 2,       // nothing answers, or the Blockchain app says its node is off
    AppNotOpen = 3,       // the Blockchain app's module isn't loaded
    OtherNetwork = 4,     // the node's chain id isn't this network's
    CatchingUp = 5,       // the node runs but isn't online yet (its mode isn't "Online")
};
}

// get_cryptarchia_info's "mode" (Online, Bootstrapping, NotStarted): its value is the node's JSON
// as a string, or already a map. "" when it says none.
inline QString cryptarchiaMode(const QVariant& info) {
    const QVariantMap map = info.typeId() == QMetaType::QVariantMap
                                ? info.toMap()
                                : QJsonDocument::fromJson(info.toString().toUtf8()).object().toVariantMap();
    return map.value(QStringLiteral("mode")).toString();
}

// The node check's verdict (ExplorerNode), from the Blockchain app's blockchain_module:
//   callError  the call's error code, "" when the module answered ("object_unavailable" or
//              "timeout": the Blockchain app's module isn't loaded or doesn't answer)
//   running    get_cryptarchia_info succeeded; its "The node is not running." means false
//   mode       its "mode", "" when it said none (taken as online, as before modes were read)
//   chainId    what get_chain_id said, "" when not asked or not answered
//   expected   this network's chain id from metadata.json, "" when there is none to compare
inline int nodeVerdict(const QString& callError, bool running, const QString& mode, const QString& chainId,
                       const QString& expected) {
    if (!callError.isEmpty()) {
        return ExplorerNode::AppNotOpen;
    }
    if (!running) {
        return ExplorerNode::NotRunning;
    }
    if (!expected.isEmpty() && !chainId.isEmpty() && chainId != expected) {
        return ExplorerNode::OtherNetwork;
    }
    if (!mode.isEmpty() && mode != QLatin1String("Online")) {
        return ExplorerNode::CatchingUp;
    }
    return ExplorerNode::Answering;
}


struct SyncStatus {
    int state = ExplorerState::Stopped;
    // Chain height; 0 until reported.
    quint64 blockId = 0;
    // Bootstrap progress in Bedrock slots; 0 when not reported.
    quint64 replayedSlot = 0;
    quint64 targetSlot = 0;
    // lez_core's FfiOperationError of a failed start; 0 otherwise.
    int startError = ExplorerStartError::None;
};

// lez_core 0.8's getStatus, from bffb708's executorStatusToJson and getStatus:
//   ""                                    no sequencer runs (never started, or stopped)
//   {"state":"Starting"}                  a start is in flight
//   {"state":"StartFailed","error_code":n} the last start failed
//   {"state":"Bootstrapping"|"Online", "height", "target_slot", "replayed_up_to_slot"} (decimal
//   strings or null)
// Anything else is an Error, never Syncing: a state this app doesn't know says nothing about
// progress.
inline SyncStatus parseSyncStatus(const QString& json) {
    SyncStatus status;
    if (json.trimmed().isEmpty()) {
        return status; // Stopped
    }
    QJsonParseError parseError;
    const QJsonDocument doc = explorer::parseExact(json.toUtf8(), &parseError);
    if (parseError.error != QJsonParseError::NoError || !doc.isObject()) {
        status.state = ExplorerState::Error;
        return status;
    }
    const QJsonObject obj = doc.object();
    const QString state = obj.value(QStringLiteral("state")).toString();
    if (state == QLatin1String("StartFailed")) {
        status.state = ExplorerState::StartFailed;
        status.startError = obj.value(QStringLiteral("error_code")).toInt();
        return status;
    }
    if (state == QLatin1String("Starting")) {
        status.state = ExplorerState::Starting;
        return status;
    }
    if (state == QLatin1String("Bootstrapping")) {
        status.state = ExplorerState::Syncing;
    } else if (state == QLatin1String("Online")) {
        status.state = ExplorerState::UpToDate;
    } else {
        status.state = ExplorerState::Error;
        return status;
    }
    status.blockId = explorer::jsonU64(obj.value(QStringLiteral("height")));
    status.replayedSlot = explorer::jsonU64(obj.value(QStringLiteral("replayed_up_to_slot")));
    status.targetSlot = explorer::jsonU64(obj.value(QStringLiteral("target_slot")));
    return status;
}

// The indexer's getStatus: {"state": "CaughtUp"|"Syncing"|"Stalled"|..., "indexed_block_id",
// "last_error", "stall_reason"}; `answered` false when it didn't answer. Its error texts are its
// own English and stay in the log; the view words the state.
inline SyncStatus parseIndexerStatus(bool answered, const QJsonObject& obj) {
    SyncStatus status;
    if (!answered) {
        status.state = ExplorerState::Unreachable;
        return status;
    }
    const QString state = obj.value(QStringLiteral("state")).toString();
    if (state == QLatin1String("CaughtUp")) {
        status.state = ExplorerState::UpToDate;
    } else if (state == QLatin1String("Syncing") || state == QLatin1String("Bootstrapping")) {
        status.state = ExplorerState::Syncing;
    } else if (state == QLatin1String("Stalled")) {
        status.state = ExplorerState::Stalled;
    } else {
        status.state = ExplorerState::Error;
    }
    status.blockId = explorer::jsonU64(obj.value(QStringLiteral("indexed_block_id")));
    return status;
}
