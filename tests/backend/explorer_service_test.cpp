// ExplorerService against a fake lez_core and blockchain_module (fakes/logos_sdk.h): the follower
// is started, stopped and asked only while the Blockchain node is online, each on a check of the
// node made just before. lez_core runs one call at a time, and a call that reaches the follower
// while the node catches up waits for the node, so the wallet's calls time out behind it (RC test
// 2026-12-16, item 1; logos-execution-zone-module#96).
#include <QtTest>

#include "logos_sdk.h"
#include "explorer/ExplorerService.h"
#include "explorer/sync_status.h"

namespace {
const QString kChannel = QStringLiteral("cd").repeated(32);
const QString kChain = QStringLiteral("0.3.1");
const QString kElsewhere = QStringLiteral("http://192.0.2.10:8080");
// Long enough for two 2 s polls.
constexpr int kTwoPolls = 4500;

ExplorerService::Network localNetwork() {
    ExplorerService::Network n;
    n.key = QStringLiteral("local"); // no channel, no indexer: nothing reads the follower
    return n;
}

ExplorerService::Network testnet() {
    ExplorerService::Network n;
    n.key = QStringLiteral("testnet");
    n.channelId = kChannel;
    n.chainId = kChain;
    return n;
}

// Every call made to lez_core (the node check is blockchain_module's).
QStringList followerCalls(const FakeLezCore &lez) { return lez.calls; }
}  // namespace

class ExplorerServiceTest : public QObject {
    Q_OBJECT

    LogosModules *m = nullptr;
    ExplorerService *svc = nullptr;
    QTemporaryDir *dir = nullptr;
    QList<QStringList> answers;  // action, code

    FakeLezCore &lez() { return m->lez_core; }
    FakeBlockchainModule &node() { return m->blockchain_module; }
    int nodeVerdict() const { return svc->syncStatus().value(QStringLiteral("node")).toInt(); }

    void startOn(const ExplorerService::Network &network) {
        svc->attach(m, dir->path(), kChannel);
        svc->start();
        svc->setNetwork(network);
    }
    static QString configOn(const QString &nodeUrl) {
        QJsonObject config = QJsonDocument::fromJson(explorer::defaultSequencerConfig(kChannel).toUtf8()).object();
        QJsonObject bedrock = config.value(QStringLiteral("bedrock_config")).toObject();
        bedrock.insert(QStringLiteral("node_url"), nodeUrl);
        config.insert(QStringLiteral("bedrock_config"), bedrock);
        return QString::fromUtf8(QJsonDocument(config).toJson());
    }
    void writeConfig(const QString &nodeUrl) {
        QFile f(dir->filePath(QStringLiteral("sequencer_config.json")));
        QVERIFY(f.open(QIODevice::WriteOnly));
        f.write(configOn(nodeUrl).toUtf8());
    }
    // A new backend on the same data folder and lez_core, as when the app is opened again.
    void newService() {
        delete svc;
        svc = new ExplorerService(nullptr);
        connect(svc, &ExplorerService::settingsAnswered, this, [this](const QString &action, const QString &code, qlonglong) {
            answers << QStringList{action, code};
        });
    }
    int state() const { return svc->syncStatus().value(QStringLiteral("state")).toInt(); }

private slots:
    void initTestCase() { QStandardPaths::setTestModeEnabled(true); }
    void init() {
        m = new LogosModules;
        dir = new QTemporaryDir;
        svc = nullptr;
        newService();
        answers.clear();
        node().chainId = kChain;
    }
    void cleanup() {
        delete svc;
        delete m;
        delete dir;
    }

    // The report's case: the node was started after the app and is still catching up. Nothing is
    // asked of lez_core, so the wallet's calls aren't held; once the node is online the follower
    // starts and its status is read.
    void aNodeCatchingUpIsWaitedFor() {
        node().mode = QStringLiteral("Bootstrapping");
        startOn(testnet());
        QTRY_COMPARE_WITH_TIMEOUT(nodeVerdict(), int(ExplorerNode::CatchingUp), 5000);
        QTest::qWait(kTwoPolls);
        QCOMPARE(followerCalls(lez()), QStringList());
        QVERIFY(node().infoCalls >= 2);  // the node is still checked on every poll

        node().mode = QStringLiteral("Online");
        QTRY_COMPARE_WITH_TIMEOUT(lez().count(QStringLiteral("start_sequencer")), 1, 5000);
        QTRY_VERIFY_WITH_TIMEOUT(lez().count(QStringLiteral("getStatus")) > 0, 5000);
        QCOMPARE(nodeVerdict(), int(ExplorerNode::Answering));
    }

    // An online node: the follower starts on the first check, as before.
    void anOnlineNodeStartsTheFollower() {
        startOn(testnet());
        QTRY_COMPARE_WITH_TIMEOUT(lez().count(QStringLiteral("start_sequencer")), 1, 5000);
        lez().status = QStringLiteral("{\"state\":\"Online\",\"height\":7}");
        QTRY_COMPARE_WITH_TIMEOUT(svc->syncStatus().value(QStringLiteral("state")).toInt(), int(ExplorerState::UpToDate), 5000);

        // Closing the app stops it.
        const int stops = lez().count(QStringLiteral("stop_sequencer"));
        svc->shutdown();
        QTRY_COMPARE_WITH_TIMEOUT(lez().count(QStringLiteral("stop_sequencer")), stops + 1, 2000);
    }

    // The node off, or the Blockchain app closed: no start (one would come up as soon as the
    // node answers, catching up). Nothing else is asked meanwhile: a follower that may run isn't
    // the one the start is for.
    void aNodeThatIsOffIsNotStartedAgainst() {
        node().running = false;
        startOn(testnet());
        QTRY_COMPARE_WITH_TIMEOUT(nodeVerdict(), int(ExplorerNode::NotRunning), 5000);
        QTest::qWait(kTwoPolls);
        QCOMPARE(followerCalls(lez()), QStringList());
        QCOMPARE(svc->syncStatus().value(QStringLiteral("state")).toInt(), int(ExplorerState::Starting));

        node().callError = "object_unavailable";
        QTRY_COMPARE_WITH_TIMEOUT(nodeVerdict(), int(ExplorerNode::AppNotOpen), 5000);
        QTest::qWait(kTwoPolls);
        QCOMPARE(lez().count(QStringLiteral("start_sequencer")), 0);
    }

    // A follower that runs when its node falls behind: its status isn't read until the node is
    // online again.
    void aNodeFallingBehindStopsTheStatusReads() {
        startOn(testnet());
        lez().status = QStringLiteral("{\"state\":\"Online\",\"height\":7}");
        QTRY_VERIFY_WITH_TIMEOUT(lez().count(QStringLiteral("getStatus")) > 0, 5000);

        node().mode = QStringLiteral("Bootstrapping");
        QTRY_COMPARE_WITH_TIMEOUT(nodeVerdict(), int(ExplorerNode::CatchingUp), 5000);
        const int reads = lez().count(QStringLiteral("getStatus"));
        QTest::qWait(kTwoPolls);
        QCOMPARE(lez().count(QStringLiteral("getStatus")), reads);

        node().mode = QStringLiteral("Online");
        QTRY_VERIFY_WITH_TIMEOUT(lez().count(QStringLiteral("getStatus")) > reads, 5000);
        QCOMPARE(lez().count(QStringLiteral("start_sequencer")), 1);  // not restarted
    }

    // Opening a page or searching while the node catches up answers with nothing, asking nothing.
    void readsWhileCatchingUpAskNothing() {
        node().mode = QStringLiteral("Bootstrapping");
        startOn(testnet());
        QTRY_COMPARE_WITH_TIMEOUT(nodeVerdict(), int(ExplorerNode::CatchingUp), 5000);

        QSignalSpy pages(svc, &ExplorerService::pageLoaded);
        QSignalSpy searches(svc, &ExplorerService::searchAnswered);
        svc->loadPage(QStringLiteral("p1"), QStringLiteral("block"), QStringLiteral("5"));
        svc->loadPage(QStringLiteral("p2"), QStringLiteral("account"), QStringLiteral("CZ8YUVdk7znjrUmnb5n7kgySk9yRAsQDYmyCxzfSky9t"));
        svc->search(1, QStringLiteral("5"));
        QTRY_VERIFY_WITH_TIMEOUT(pages.count() >= 2 && searches.count() == 1, 5000);
        QCOMPARE(followerCalls(lez()), QStringList());
    }

    // Settings while the node catches up: a save is kept and applied once the node is online;
    // deleting the cache (which stops the follower) is refused, with the reason.
    void settingsWhileCatchingUpWait() {
        node().mode = QStringLiteral("Bootstrapping");
        startOn(testnet());
        QTRY_COMPARE_WITH_TIMEOUT(nodeVerdict(), int(ExplorerNode::CatchingUp), 5000);

        svc->applyConfigJson(explorer::defaultSequencerConfig(kChannel));
        QTRY_COMPARE_WITH_TIMEOUT(answers.size(), 1, 2000);
        QCOMPARE(answers.last(), (QStringList{"save", "waits_for_node"}));
        svc->resetSequencerCache();
        QTRY_COMPARE_WITH_TIMEOUT(answers.size(), 2, 2000);
        QCOMPARE(answers.last(), (QStringList{"reset_cache", "waits_for_node"}));
        QTest::qWait(kTwoPolls);
        QCOMPARE(followerCalls(lez()), QStringList());

        node().mode = QStringLiteral("Online");
        QTRY_COMPARE_WITH_TIMEOUT(lez().count(QStringLiteral("start_sequencer")), 1, 5000);
        QCOMPARE(lez().count(QStringLiteral("reset_storage")), 0);
    }

    // A node elsewhere, set in Settings: the Blockchain app's node says nothing about it, so the
    // follower starts whatever that says.
    void aNodeElsewhereIsNotWaitedFor() {
        writeConfig(QStringLiteral("http://192.0.2.10:8080"));
        node().callError = "object_unavailable";
        startOn(testnet());
        QTRY_COMPARE_WITH_TIMEOUT(lez().count(QStringLiteral("start_sequencer")), 1, 5000);
    }

    // The review on #81/#82: a slow node check. The status is read only once the check has
    // answered: asked alongside it, the read goes by the last poll's check, from before the node
    // fell behind.
    void aStatusReadWaitsForTheNodeCheck() {
        startOn(testnet());
        lez().status = QStringLiteral("{\"state\":\"Online\",\"height\":7}");
        QTRY_VERIFY_WITH_TIMEOUT(lez().count(QStringLiteral("getStatus")) > 0, 5000);

        node().hold = true;
        QTRY_VERIFY_WITH_TIMEOUT(!node().held.isEmpty(), 5000);
        const int reads = lez().count(QStringLiteral("getStatus"));
        node().mode = QStringLiteral("Bootstrapping");
        QTest::qWait(kTwoPolls);
        QCOMPARE(lez().count(QStringLiteral("getStatus")), reads);

        node().hold = false;
        node().release();
        QTRY_COMPARE_WITH_TIMEOUT(nodeVerdict(), int(ExplorerNode::CatchingUp), 5000);
        QTest::qWait(kTwoPolls);
        QCOMPARE(lez().count(QStringLiteral("getStatus")), reads);
    }

    // A page opened right after the node fell behind, before a poll has seen it: the read checks
    // the node first.
    void aReadRightAfterTheNodeFallsBehindAsksNothing() {
        startOn(testnet());
        lez().status = QStringLiteral("{\"state\":\"Online\",\"height\":7}");
        QTRY_COMPARE_WITH_TIMEOUT(svc->syncStatus().value(QStringLiteral("state")).toInt(), int(ExplorerState::UpToDate), 5000);

        node().mode = QStringLiteral("Bootstrapping");
        QSignalSpy pages(svc, &ExplorerService::pageLoaded);
        svc->loadPage(QStringLiteral("p1"), QStringLiteral("block"), QStringLiteral("5"));
        QTRY_VERIFY_WITH_TIMEOUT(pages.count() >= 1, 5000);
        QCOMPARE(lez().count(QStringLiteral("getBlockById")), 0);
    }

    // A save restarts the follower: a stop, then a start on the saved node. With the node off it
    // waits, and runs once the node is online.
    void aSaveWaitsForANodeThatIsOff() {
        node().running = false;
        startOn(testnet());
        QTRY_COMPARE_WITH_TIMEOUT(nodeVerdict(), int(ExplorerNode::NotRunning), 5000);

        svc->applyConfigJson(explorer::defaultSequencerConfig(kChannel));
        QTRY_COMPARE_WITH_TIMEOUT(answers.size(), 1, 2000);
        QCOMPARE(answers.last(), (QStringList{"save", "waits_for_node"}));
        QTest::qWait(kTwoPolls);
        QCOMPARE(lez().count(QStringLiteral("stop_sequencer")), 0);
        QCOMPARE(lez().count(QStringLiteral("start_sequencer")), 0);

        node().running = true;
        QTRY_COMPARE_WITH_TIMEOUT(lez().count(QStringLiteral("start_sequencer")), 1, 5000);
    }

    // A save before the node has been checked waits for the check.
    void aSaveBeforeTheFirstCheckWaitsForIt() {
        node().mode = QStringLiteral("Bootstrapping");
        node().hold = true;
        startOn(testnet());
        QTRY_VERIFY_WITH_TIMEOUT(!node().held.isEmpty(), 5000);

        svc->applyConfigJson(explorer::defaultSequencerConfig(kChannel));
        QTest::qWait(300);
        QCOMPARE(answers.size(), 0);
        QCOMPARE(followerCalls(lez()), QStringList());

        node().hold = false;
        node().release();
        QTRY_COMPARE_WITH_TIMEOUT(answers.size(), 1, 2000);
        QCOMPARE(answers.last(), (QStringList{"save", "waits_for_node"}));
        QCOMPARE(followerCalls(lez()), QStringList());
    }

    // A follower on a node elsewhere, saved back to the Blockchain app's node while that catches
    // up: the save goes by the node it now names, not the one the follower was started on.
    void aSaveToTheLocalNodeWaitsForIt() {
        writeConfig(QStringLiteral("http://192.0.2.10:8080"));
        node().mode = QStringLiteral("Bootstrapping");
        startOn(testnet());
        QTRY_COMPARE_WITH_TIMEOUT(lez().count(QStringLiteral("start_sequencer")), 1, 5000);

        svc->applyConfigJson(explorer::defaultSequencerConfig(kChannel)); // the local node
        QTRY_COMPARE_WITH_TIMEOUT(answers.size(), 1, 2000);
        QCOMPARE(answers.last(), (QStringList{"save", "waits_for_node"}));
        QCOMPARE(nodeVerdict(), int(ExplorerNode::CatchingUp));
        QTest::qWait(kTwoPolls);
        QCOMPARE(lez().count(QStringLiteral("start_sequencer")), 1);
        QCOMPARE(lez().count(QStringLiteral("stop_sequencer")), 1); // the first start's

        node().mode = QStringLiteral("Online");
        QTRY_COMPARE_WITH_TIMEOUT(lez().count(QStringLiteral("start_sequencer")), 2, 5000);
    }

    // The wallet moves to a network the follower doesn't serve while the node catches up: the
    // stop waits for the node too.
    void aNetworkSwitchWaitsToStopTheFollower() {
        startOn(testnet());
        QTRY_COMPARE_WITH_TIMEOUT(lez().count(QStringLiteral("start_sequencer")), 1, 5000);
        node().mode = QStringLiteral("Bootstrapping");
        QTRY_COMPARE_WITH_TIMEOUT(nodeVerdict(), int(ExplorerNode::CatchingUp), 5000);
        const int stops = lez().count(QStringLiteral("stop_sequencer"));

        svc->setNetwork(localNetwork());
        QTest::qWait(kTwoPolls);
        QCOMPARE(lez().count(QStringLiteral("stop_sequencer")), stops);

        node().mode = QStringLiteral("Online");
        QTRY_COMPARE_WITH_TIMEOUT(lez().count(QStringLiteral("stop_sequencer")), stops + 1, 5000);
    }

    // A follower on a node elsewhere while the Blockchain app's node catches up: that node isn't
    // asked about or shown, and the follower is read as usual.
    void aFollowerElsewhereIgnoresTheLocalNode() {
        writeConfig(QStringLiteral("http://192.0.2.10:8080"));
        node().mode = QStringLiteral("Bootstrapping");
        startOn(testnet());
        QTRY_COMPARE_WITH_TIMEOUT(lez().count(QStringLiteral("start_sequencer")), 1, 5000);
        lez().status = QStringLiteral("{\"state\":\"Online\",\"height\":7}");
        QTRY_COMPARE_WITH_TIMEOUT(svc->syncStatus().value(QStringLiteral("state")).toInt(), int(ExplorerState::UpToDate), 5000);
        QTest::qWait(kTwoPolls);
        QCOMPARE(nodeVerdict(), int(ExplorerNode::Unchecked));
        QCOMPARE(node().infoCalls, 0);

        QSignalSpy pages(svc, &ExplorerService::pageLoaded);
        svc->loadPage(QStringLiteral("p1"), QStringLiteral("block"), QStringLiteral("5"));
        QTRY_VERIFY_WITH_TIMEOUT(pages.count() >= 1, 5000);
        QCOMPARE(lez().count(QStringLiteral("getBlockById")), 1);
    }

    // A stop left waiting for the node, then the wallet moves back to a network the follower
    // serves before the check answers: the waiting stop is dropped, and the restart's own stop
    // (before its start) is the only one.
    void aWaitingStopDoesNotStopTheNextFollower() {
        startOn(testnet());
        QTRY_COMPARE_WITH_TIMEOUT(lez().count(QStringLiteral("start_sequencer")), 1, 5000);
        lez().status = QStringLiteral("{\"state\":\"Online\",\"height\":7}"); // no launch retries
        node().mode = QStringLiteral("Bootstrapping");
        QTRY_COMPARE_WITH_TIMEOUT(nodeVerdict(), int(ExplorerNode::CatchingUp), 5000);

        node().hold = true;
        svc->setNetwork(localNetwork()); // the stop waits for this check
        QVERIFY(!node().held.isEmpty());
        const int stops = lez().count(QStringLiteral("stop_sequencer"));
        svc->setNetwork(testnet());
        node().mode = QStringLiteral("Online");
        node().hold = false;
        node().release();

        QTRY_COMPARE_WITH_TIMEOUT(lez().count(QStringLiteral("start_sequencer")), 2, 5000);
        QTest::qWait(kTwoPolls);
        QCOMPARE(lez().count(QStringLiteral("stop_sequencer")), stops + 1);
        QVERIFY(lez().calls.lastIndexOf(QStringLiteral("stop_sequencer"))
                < lez().calls.lastIndexOf(QStringLiteral("start_sequencer")));
    }

    // A save while a start on a node elsewhere runs, naming the Blockchain app's node while it
    // catches up: that start runs on the config it was allowed for, and the saved one waits.
    void aStartRunsOnTheConfigItWasAllowedFor() {
        writeConfig(kElsewhere);
        node().mode = QStringLiteral("Bootstrapping");
        startOn(testnet()); // the start is under way, nothing answered yet
        QCOMPARE(lez().count(QStringLiteral("version")), 1);
        svc->applyConfigJson(explorer::defaultSequencerConfig(kChannel)); // the local node

        QTRY_COMPARE_WITH_TIMEOUT(lez().count(QStringLiteral("start_sequencer")), 1, 5000);
        QCOMPARE(lez().startedOn, QStringList{kElsewhere});
        QTRY_COMPARE_WITH_TIMEOUT(answers.size(), 1, 2000);
        QCOMPARE(answers.last(), (QStringList{"save", "waits_for_node"}));
        QTest::qWait(kTwoPolls);
        QCOMPARE(lez().count(QStringLiteral("start_sequencer")), 1);

        node().mode = QStringLiteral("Online");
        QTRY_COMPARE_WITH_TIMEOUT(lez().count(QStringLiteral("start_sequencer")), 2, 5000);
        QVERIFY(QUrl(lez().startedOn.last()).host() == QLatin1String("localhost")
                || QUrl(lez().startedOn.last()).host() == QLatin1String("127.0.0.1"));
    }

    // A start asked for while another runs (a save on a node elsewhere), then a save naming the
    // Blockchain app's node while it catches up: the queued start is checked again on the config
    // it would now read, and waits.
    void aQueuedStartIsCheckedAgain() {
        writeConfig(kElsewhere);
        node().mode = QStringLiteral("Bootstrapping");
        startOn(testnet());
        QJsonObject other = QJsonDocument::fromJson(explorer::defaultSequencerConfig(kChannel).toUtf8()).object();
        QJsonObject bedrock = other.value(QStringLiteral("bedrock_config")).toObject();
        bedrock.insert(QStringLiteral("node_url"), QStringLiteral("http://192.0.2.20:8080"));
        other.insert(QStringLiteral("bedrock_config"), bedrock);
        svc->applyConfigJson(QString::fromUtf8(QJsonDocument(other).toJson())); // queued behind the start
        svc->applyConfigJson(explorer::defaultSequencerConfig(kChannel));       // the local node

        QTRY_COMPARE_WITH_TIMEOUT(answers.size(), 2, 5000);
        QCOMPARE(answers[0], (QStringList{"save", "waits_for_node"}));
        QCOMPARE(answers[1], (QStringList{"save", "waits_for_node"}));
        QTest::qWait(kTwoPolls);
        QCOMPARE(lez().startedOn, QStringList{kElsewhere});
    }

    // A node check asked for on one network and answered after the wallet moved to another: its
    // answer is dropped, and the new network's check decides (here: the node is on the old one).
    void aCheckForTheLastNetworkDoesNotStartTheNext() {
        node().hold = true;
        startOn(testnet());
        QVERIFY(!node().held.isEmpty());
        ExplorerService::Network devnet = testnet();
        devnet.key = QStringLiteral("devnet");
        devnet.channelId = QStringLiteral("ef").repeated(32);
        devnet.chainId = QStringLiteral("devnet-chain");
        svc->setNetwork(devnet);
        node().hold = false;
        node().release(); // both checks: the node is online, on testnet's chain

        QTRY_COMPARE_WITH_TIMEOUT(nodeVerdict(), int(ExplorerNode::OtherNetwork), 5000);
        QTest::qWait(kTwoPolls);
        QCOMPARE(lez().count(QStringLiteral("start_sequencer")), 0);
    }

    // The re-review on #82: a follower left running on the Blockchain app's node (closed while it
    // caught up, after a save naming a node elsewhere), and the app opened again. The new backend
    // knows that follower from its start's copy of the config, so it isn't stopped until the
    // node is online.
    void aFollowerLeftRunningIsCheckedAfterAReopen() {
        startOn(testnet());
        QTRY_COMPARE_WITH_TIMEOUT(lez().count(QStringLiteral("start_sequencer")), 1, 5000);
        lez().status = QStringLiteral("{\"state\":\"Online\",\"height\":7}");
        node().mode = QStringLiteral("Bootstrapping");
        QTRY_COMPARE_WITH_TIMEOUT(nodeVerdict(), int(ExplorerNode::CatchingUp), 5000);
        svc->applyConfigJson(configOn(kElsewhere));
        QTRY_COMPARE_WITH_TIMEOUT(answers.size(), 1, 2000);
        QCOMPARE(answers.last(), (QStringList{"save", "waits_for_node"}));
        svc->shutdown();
        const int stops = lez().count(QStringLiteral("stop_sequencer"));
        const int starts = lez().count(QStringLiteral("start_sequencer"));

        newService();
        startOn(testnet());
        QTest::qWait(kTwoPolls);
        QCOMPARE(lez().count(QStringLiteral("stop_sequencer")), stops);
        QCOMPARE(lez().count(QStringLiteral("start_sequencer")), starts);

        node().mode = QStringLiteral("Online");
        QTRY_COMPARE_WITH_TIMEOUT(lez().count(QStringLiteral("start_sequencer")), starts + 1, 5000);
        QCOMPARE(lez().startedOn.last(), kElsewhere);
    }

    // While a restart runs, the follower it replaces isn't read: its status and blocks are the
    // last network's or config's.
    void aFollowerBeingReplacedIsNotRead() {
        startOn(testnet());
        lez().status = QStringLiteral("{\"state\":\"Online\",\"height\":7}");
        QTRY_COMPARE_WITH_TIMEOUT(state(), int(ExplorerState::UpToDate), 5000);

        lez().holdCalls << QStringLiteral("version"); // the restart stays under way
        svc->applyConfigJson(explorer::defaultSequencerConfig(kChannel));
        QTRY_VERIFY_WITH_TIMEOUT(!lez().held.isEmpty(), 5000);
        const int reads = lez().count(QStringLiteral("getStatus"));
        svc->loadPage(QStringLiteral("p1"), QStringLiteral("block"), QStringLiteral("5"));
        QTest::qWait(kTwoPolls);
        QCOMPARE(lez().count(QStringLiteral("getStatus")), reads);
        QCOMPARE(lez().count(QStringLiteral("getBlockById")), 0);
        QCOMPARE(state(), int(ExplorerState::Starting));

        lez().holdCalls.clear();
        lez().release();
        QTRY_COMPARE_WITH_TIMEOUT(lez().count(QStringLiteral("start_sequencer")), 2, 5000);
        QTRY_VERIFY_WITH_TIMEOUT(lez().count(QStringLiteral("getStatus")) > reads, 5000);
    }

    // get_chain_id timing out is taken like get_cryptarchia_info timing out: the module may be
    // busy with a node that is catching up, so the follower isn't asked.
    void aChainIdTimeoutStopsTheFollowerCalls() {
        startOn(testnet());
        lez().status = QStringLiteral("{\"state\":\"Online\",\"height\":7}");
        QTRY_COMPARE_WITH_TIMEOUT(state(), int(ExplorerState::UpToDate), 5000);

        node().chainCallError = "timeout";
        QTRY_COMPARE_WITH_TIMEOUT(nodeVerdict(), int(ExplorerNode::AppNotOpen), 5000);
        const int reads = lez().count(QStringLiteral("getStatus"));
        QTest::qWait(kTwoPolls);
        QCOMPARE(lez().count(QStringLiteral("getStatus")), reads);
    }

    // The re-review on #82 at bb3cd7d: a restart from the Blockchain app's node to a node
    // elsewhere that ends before its stop (lez_core doesn't answer). The follower still runs on
    // the Blockchain app's node, and is checked as such, after a reopen too.
    void aRestartThatEndsBeforeItsStopKeepsTheFollowersNode() {
        startOn(testnet());
        lez().status = QStringLiteral("{\"state\":\"Online\",\"height\":7}");
        QTRY_COMPARE_WITH_TIMEOUT(state(), int(ExplorerState::UpToDate), 5000);
        const int stops = lez().count(QStringLiteral("stop_sequencer"));
        const int starts = lez().count(QStringLiteral("start_sequencer"));

        lez().version = QString(); // not answering: the restart ends before its stop
        svc->applyConfigJson(configOn(kElsewhere));
        QTRY_COMPARE_WITH_TIMEOUT(answers.size(), 1, 2000);
        QCOMPARE(answers.last(), (QStringList{"save", "start_failed"}));
        QCOMPARE(lez().count(QStringLiteral("stop_sequencer")), stops);

        node().mode = QStringLiteral("Bootstrapping");
        QTRY_COMPARE_WITH_TIMEOUT(nodeVerdict(), int(ExplorerNode::CatchingUp), 5000);
        const int reads = lez().count(QStringLiteral("getStatus"));
        QTest::qWait(kTwoPolls);
        QCOMPARE(lez().count(QStringLiteral("getStatus")), reads);

        svc->shutdown();
        newService();
        lez().version = QStringLiteral("0.8.1");
        startOn(testnet());
        QTest::qWait(kTwoPolls);
        QCOMPARE(lez().count(QStringLiteral("stop_sequencer")), stops);
        QCOMPARE(lez().count(QStringLiteral("start_sequencer")), starts);

        node().mode = QStringLiteral("Online");
        QTRY_COMPARE_WITH_TIMEOUT(lez().count(QStringLiteral("start_sequencer")), starts + 1, 5000);
        QCOMPARE(lez().startedOn.last(), kElsewhere);
    }

    // The same when the stop itself gets no answer: the follower may still run, so nothing is
    // started and it is still taken to be on the Blockchain app's node.
    void aRestartWhoseStopGetsNoAnswerKeepsTheFollowersNode() {
        startOn(testnet());
        lez().status = QStringLiteral("{\"state\":\"Online\",\"height\":7}");
        QTRY_COMPARE_WITH_TIMEOUT(state(), int(ExplorerState::UpToDate), 5000);
        const int starts = lez().count(QStringLiteral("start_sequencer"));

        lez().stopCallError = "timeout";
        svc->applyConfigJson(configOn(kElsewhere));
        QTRY_COMPARE_WITH_TIMEOUT(answers.size(), 1, 2000);
        QCOMPARE(answers.last(), (QStringList{"save", "start_failed"}));
        QCOMPARE(lez().count(QStringLiteral("start_sequencer")), starts);

        node().mode = QStringLiteral("Bootstrapping");
        QTRY_COMPARE_WITH_TIMEOUT(nodeVerdict(), int(ExplorerNode::CatchingUp), 5000);
        const int reads = lez().count(QStringLiteral("getStatus"));
        QTest::qWait(kTwoPolls);
        QCOMPARE(lez().count(QStringLiteral("getStatus")), reads);
    }

    // Closing the app while the node catches up leaves the follower running: stopping it would
    // hold lez_core until the node is online. The next start stops it first.
    void closingWhileCatchingUpLeavesTheFollower() {
        startOn(testnet());
        QTRY_COMPARE_WITH_TIMEOUT(lez().count(QStringLiteral("start_sequencer")), 1, 5000);
        node().mode = QStringLiteral("Bootstrapping");
        QTRY_COMPARE_WITH_TIMEOUT(nodeVerdict(), int(ExplorerNode::CatchingUp), 5000);
        const int stops = lez().count(QStringLiteral("stop_sequencer"));

        svc->shutdown();
        QTest::qWait(300);
        QCOMPARE(lez().count(QStringLiteral("stop_sequencer")), stops);
    }
};

QTEST_GUILESS_MAIN(ExplorerServiceTest)
#include "explorer_service_test.moc"
