// ExplorerService against a fake lez_core and blockchain_module (fakes/logos_sdk.h): the follower
// is started and asked only while the Blockchain node is online. lez_core runs one call at a time,
// and a call that asks the follower while the node catches up waits for the node, so the wallet's
// calls time out behind it (RC test 2026-12-16, item 1; logos-execution-zone-module#96).
#include <QtTest>

#include "logos_sdk.h"
#include "explorer/ExplorerService.h"
#include "explorer/sync_status.h"

namespace {
const QString kChannel = QStringLiteral("cd").repeated(32);
const QString kChain = QStringLiteral("0.3.1");
// Long enough for two 2 s polls.
constexpr int kTwoPolls = 4500;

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
    void writeConfig(const QString &nodeUrl) {
        QFile f(dir->filePath(QStringLiteral("sequencer_config.json")));
        QVERIFY(f.open(QIODevice::WriteOnly));
        QJsonObject config = QJsonDocument::fromJson(explorer::defaultSequencerConfig(kChannel).toUtf8()).object();
        QJsonObject bedrock = config.value(QStringLiteral("bedrock_config")).toObject();
        bedrock.insert(QStringLiteral("node_url"), nodeUrl);
        config.insert(QStringLiteral("bedrock_config"), bedrock);
        f.write(QJsonDocument(config).toJson());
    }

private slots:
    void initTestCase() { QStandardPaths::setTestModeEnabled(true); }
    void init() {
        m = new LogosModules;
        dir = new QTemporaryDir;
        svc = new ExplorerService(nullptr);
        answers.clear();
        node().chainId = kChain;
        connect(svc, &ExplorerService::settingsAnswered, this, [this](const QString &action, const QString &code, qlonglong) {
            answers << QStringList{action, code};
        });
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
    }

    // The node off, or the Blockchain app closed: no start (one would come up as soon as the
    // node answers, catching up), and a status read is still safe.
    void aNodeThatIsOffIsNotStartedAgainst() {
        node().running = false;
        startOn(testnet());
        QTRY_COMPARE_WITH_TIMEOUT(nodeVerdict(), int(ExplorerNode::NotRunning), 5000);
        QTest::qWait(kTwoPolls);
        QCOMPARE(lez().count(QStringLiteral("start_sequencer")), 0);
        QVERIFY(lez().count(QStringLiteral("getStatus")) > 0);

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
        QCOMPARE(answers.last(), (QStringList{"save", "node_catching_up"}));
        svc->resetSequencerCache();
        QTRY_COMPARE_WITH_TIMEOUT(answers.size(), 2, 2000);
        QCOMPARE(answers.last(), (QStringList{"reset_cache", "node_catching_up"}));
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
};

QTEST_GUILESS_MAIN(ExplorerServiceTest)
#include "explorer_service_test.moc"
