// Unit tests for the Explorer's plain functions (src/explorer/explorer_data.h, sync_status.h):
// the indexer's shapes, exact numbers, the follower's config, the status parsers and the
// newest-transactions probe. Qt Core only; run with tests/run-unit.sh.
#include "explorer/explorer_data.h"
#include "explorer/sync_status.h"

#include <cstdio>
#include <functional>

static int failures = 0;
#define CHECK(cond) do { if (!(cond)) { ++failures; std::fprintf(stderr, "FAIL %s:%d: %s\n", __FILE__, __LINE__, #cond); } } while (0)
#define CHECK_EQ(a, b) do { const auto va = (a); const auto vb = (b); if (!(va == vb)) { ++failures;     std::fprintf(stderr, "FAIL %s:%d: %s == %s\n  got:  %s\n  want: %s\n", __FILE__, __LINE__, #a, #b,     qPrintable(QVariant::fromValue(va).toString()), qPrintable(QVariant::fromValue(vb).toString())); } } while (0)

using namespace explorer;

// A public transaction with a fee, as devnet's indexer answered getTransaction (2026-12-09).
static const char* kFeeTx = R"JSON({"Public": {"hash": "4018680d47c654e1c02fe953d9569518232ea512ae3ed8ad4c0a891f8a7dafdd", "message": {"public_context": {"actors": [{"actor": {"account_id": "3eZZ7jwyqZkv3y2x6sYXfbTkn2jkYMMNzEbgTmAWsNi8", "program_account_id": "C9RfpF5iMKB9i3CuLTJiw4SxQjZgnUZjLo4wx2nbKjMD"}, "authority": "None"}, {"actor": {"account_id": "3xnZ8wjpEVQszn4XNsbrykqCZF3ofomtVoFAcfsx6gKA", "program_account_id": "7egwFHJdkckH7hMEWfNTEuq2fnTniWdGoJiF5c68xFcW"}, "authority": "None"}, {"actor": {"account_id": "6q6155zLSboSbV4y55Ta94Z9RfCXTgioDdWSRC6KAvjv", "program_account_id": "11111111111111111111111111111111"}, "authority": "Signer"}, {"actor": {"account_id": "97nsgd687evoyJbDQA6n6F5xvZ9kYgbYQ8J6BW6DYBPF", "program_account_id": "11111111111111111111111111111111"}, "authority": "None"}, {"actor": {"account_id": "HcchjP3S4AUGALCFQLBBu8x4qLXQyU9upEwuUCeucVrY", "program_account_id": "C9RfpF5iMKB9i3CuLTJiw4SxQjZgnUZjLo4wx2nbKjMD"}, "authority": "None"}], "authorized_accounts": ["6q6155zLSboSbV4y55Ta94Z9RfCXTgioDdWSRC6KAvjv"], "promotions": [], "private_signers": []}, "root": {"to": {"account_id": "3eZZ7jwyqZkv3y2x6sYXfbTkn2jkYMMNzEbgTmAWsNi8", "program_account_id": "C9RfpF5iMKB9i3CuLTJiw4SxQjZgnUZjLo4wx2nbKjMD"}, "message": [2, 5, 127, 207, 148, 39, 203, 25, 251, 124, 9, 71, 19, 106, 154, 158, 242, 9, 156, 50, 187, 218, 127, 20, 180, 79, 199, 133, 136, 44, 61, 98, 159, 231, 111, 138, 25, 60, 233, 229, 86, 16, 206, 239, 104, 60, 200, 61, 53, 33, 156, 8, 56, 247, 13, 225, 75, 32, 107, 134, 194, 188, 46, 164, 45, 100, 0, 0, 0, 0, 0, 0, 0, 86, 155, 247, 230, 92, 72, 184, 184, 23, 161, 155, 46, 239, 228, 154, 226, 105, 194, 160, 139, 248, 89, 121, 144, 67, 239, 90, 91, 219, 42, 32, 149, 33, 196, 216, 44, 162, 1, 0, 0]}, "fee": {"payer": "6q6155zLSboSbV4y55Ta94Z9RfCXTgioDdWSRC6KAvjv", "gas_limit": 10000000, "tip": 0, "max_fee": 130011414}, "nonces": [["6q6155zLSboSbV4y55Ta94Z9RfCXTgioDdWSRC6KAvjv", 1]], "admission_evidence": [{"Pda": {"program": "C9RfpF5iMKB9i3CuLTJiw4SxQjZgnUZjLo4wx2nbKjMD", "seed": "mfCfntqeQtev7NORkf7/96sdFtUPu5V6V/4qn0WMZMw="}}]}, "witness_set": {"entries": [{"auth_data": "FKXtsNvOM95mjr/u5D6GDGkQ7NMtg4gEwLvJtie5qAx0Hpm0mRcpwwYdisoXoKyO5yJCTm9i7j8aFbdYofxLONoar1QSt2ZOMyXsRLcfKuK4KJHXf4cdJYwh94rDCaye", "next": {"key_type": "Schnorr", "key_commitment": "gfz1JCFlX6iUegXyPcgEygnw+1ujENw/EJ4du3emr8w="}}], "proof": null}}})JSON";

static void exactNumbers() {
    // 16+ digit integers become strings; shorter ones, floats and anything in a string stay.
    CHECK_EQ(quoteBigIntegers(R"({"a":12345678901234567,"b":123,"c":"99999999999999999","d":[1,2],"e":1.5e30,"f":-12345678901234567})"),
             QByteArray(R"({"a":"12345678901234567","b":123,"c":"99999999999999999","d":[1,2],"e":1.5e30,"f":"-12345678901234567"})"));
    CHECK_EQ(quoteBigIntegers(R"({"s":"a \"quoted\" 12345678901234567 \\","n":9007199254740993})"),
             QByteArray(R"({"s":"a \"quoted\" 12345678901234567 \\","n":"9007199254740993"})"));
    // Past 2^53 a double would read 9007199254740992.
    CHECK_EQ(jsonStr(parseExact(R"({"n":9007199254740993})").object().value("n")), QString("9007199254740993"));
    CHECK_EQ(jsonU64(parseExact(R"({"n":18446744073709551615})").object().value("n")), quint64(18446744073709551615ULL));
    CHECK_EQ(jsonStr(QJsonValue(999999999999999.0)), QString("999999999999999"));
    CHECK_EQ(jsonStr(QJsonValue()), QString());
}

static void accountIds() {
    CHECK_EQ(base58Encode(QByteArray(32, '\0')), QString(32, QLatin1Char('1')));
    CHECK_EQ(accountHexToBase58(QString::fromLatin1(nativeTokenProgramHex())), QString(32, QLatin1Char('1')));
    const QString id = "6q6155zLSboSbV4y55Ta94Z9RfCXTgioDdWSRC6KAvjv";
    QByteArray raw;
    CHECK(base58Decode(id, raw));
    CHECK_EQ(raw.size(), qsizetype(32));
    CHECK_EQ(base58Encode(raw), id);
    CHECK_EQ(accountHexToBase58(QString::fromLatin1(raw.toHex())), id);
    CHECK_EQ(accountIdOrEmpty(" " + id + " "), id);
    CHECK_EQ(accountIdOrEmpty(QString(64, QLatin1Char('a'))), QString()); // a hash, not an account
    CHECK_EQ(accountIdOrEmpty("0OIl"), QString());
}

static void indexerShapes() {
    const QJsonObject core = indexerTxToCore(parseExact(kFeeTx).object());
    const QVariantMap tx = txObjectToMap(core);
    CHECK_EQ(tx.value("type").toString(), QString("Public"));
    CHECK_EQ(tx.value("hash").toString(), QString("4018680d47c654e1c02fe953d9569518232ea512ae3ed8ad4c0a891f8a7dafdd"));
    CHECK_EQ(tx.value("signatureCount").toInt(), 1);
    CHECK_EQ(tx.value("programAccountId").toString(), QString("C9RfpF5iMKB9i3CuLTJiw4SxQjZgnUZjLo4wx2nbKjMD"));
    const QVariantList accounts = tx.value("accounts").toList();
    CHECK_EQ(accounts.size(), qsizetype(5));
    // actors[].actor.account_id, not actors[].account_id.
    CHECK_EQ(accounts.at(0).toMap().value("accountId").toString(), QString("3eZZ7jwyqZkv3y2x6sYXfbTkn2jkYMMNzEbgTmAWsNi8"));
    CHECK_EQ(accounts.at(2).toMap().value("accountId").toString(), QString("6q6155zLSboSbV4y55Ta94Z9RfCXTgioDdWSRC6KAvjv"));
    // The payer's nonce, from message.nonces; the others bump none.
    CHECK_EQ(accounts.at(2).toMap().value("nonce").toString(), QString("1"));
    CHECK(!accounts.at(0).toMap().contains("nonce"));
    const QVariantMap fee = tx.value("fee").toMap();
    CHECK_EQ(fee.value("maxFee").toString(), QString("130011414"));
    CHECK_EQ(fee.value("gasLimit").toString(), QString("10000000"));
    CHECK_EQ(fee.value("payer").toString(), QString("6q6155zLSboSbV4y55Ta94Z9RfCXTgioDdWSRC6KAvjv"));
    CHECK(tx.value("message").toString().startsWith("02057fcf"));

    // A fee past 2^53 survives the trip.
    const QByteArray bigFee = QByteArray(kFeeTx).replace("\"max_fee\": 130011414", "\"max_fee\": 340282366920938463463374607431768211455");
    CHECK(bigFee != QByteArray(kFeeTx));
    CHECK_EQ(txObjectToMap(indexerTxToCore(parseExact(bigFee).object())).value("fee").toMap().value("maxFee").toString(),
             QString("340282366920938463463374607431768211455"));

    const QByteArray block = R"({"header":{"block_id":21351,"prev_block_hash":"39ea","hash":"651f","timestamp":1796781373352},
        "body":{"transactions":[)" + QByteArray(kFeeTx) + R"(],"receipts":[]},"bedrock_status":"Finalized"})";
    const QVariantMap b = blockObjectToMap(indexerBlockToCore(parseExact(block).object()));
    CHECK_EQ(b.value("blockId").toULongLong(), 21351ULL);
    CHECK_EQ(b.value("status").toString(), QString("Finalized"));
    CHECK_EQ(b.value("txCount").toInt(), 1);
    CHECK_EQ(b.value("timestampText").toString(), QString("2026-12-09 01:56:13 UTC"));

    // getAccountSummary with a u128 balance.
    const QJsonObject summary = parseExact(R"({"nonce":2,"balance":340282366920938463463374607431768211455,
        "actor_states":[{"program_account_id":"11111111111111111111111111111111","len":16}]})").object();
    const QVariantMap account = accountJsonToMap("acc", compactJson(indexerAccountToCore(summary)));
    CHECK_EQ(account.value("balance").toString(), QString("340282366920938463463374607431768211455"));
    CHECK_EQ(account.value("nonce").toString(), QString("2"));
    CHECK_EQ(account.value("actorStates").toList().at(0).toMap().value("dataSizeBytes").toInt(), 16);
    // A null balance is an invalid encoding.
    CHECK_EQ(accountJsonToMap("acc", R"({"nonce":0,"balance":null,"actor_states":[]})").value("balanceValid").toBool(), false);
}

static void coreShapes() {
    // lez_core's getAccount: the native program's actor state holds 16 LE bytes of the balance.
    const QString json = QStringLiteral(R"({"nonce":"7","actor_states":[{"program":"%1","data":"ffffffffffffffffffffffffffffffff"},
        {"program":"%2","data":"0102"}]})").arg(QString::fromLatin1(nativeTokenProgramHex()), QString(64, QLatin1Char('1')));
    const QVariantMap account = accountJsonToMap("acc", json);
    CHECK_EQ(account.value("balance").toString(), QString("340282366920938463463374607431768211455"));
    CHECK_EQ(account.value("nonce").toString(), QString("7"));
    const QVariantList states = account.value("actorStates").toList();
    CHECK_EQ(states.at(0).toMap().value("programAccountId").toString(), QString(32, QLatin1Char('1')));
    CHECK_EQ(states.at(1).toMap().value("dataSizeBytes").toInt(), 2);
    CHECK(accountJsonToMap("acc", "").isEmpty());
    QString out;
    CHECK(!decodeNativeBalance(QByteArray(16, '\0'), out)); // a zero balance is stored empty
    CHECK(decodeNativeBalance(QByteArray(), out) && out == "0");
    CHECK(!decodeNativeBalance(QByteArray(3, '\1'), out));
}

static void statusParsers() {
    CHECK_EQ(parseSyncStatus("").state, int(ExplorerState::Stopped));
    CHECK_EQ(parseSyncStatus(R"({"state":"Starting"})").state, int(ExplorerState::Starting));
    const SyncStatus failed = parseSyncStatus(R"({"state":"StartFailed","error_code":4})");
    CHECK_EQ(failed.state, int(ExplorerState::StartFailed));
    CHECK_EQ(failed.startError, 4);
    const SyncStatus boot = parseSyncStatus(R"({"state":"Bootstrapping","height":null,"target_slot":"200","replayed_up_to_slot":"50"})");
    CHECK_EQ(boot.state, int(ExplorerState::Syncing));
    CHECK_EQ(boot.targetSlot, quint64(200));
    CHECK_EQ(boot.replayedSlot, quint64(50));
    const SyncStatus online = parseSyncStatus(R"({"state":"Online","height":"12345678901234567890"})");
    CHECK_EQ(online.state, int(ExplorerState::UpToDate));
    CHECK_EQ(online.blockId, quint64(12345678901234567890ULL));
    // A state this app doesn't know, or no JSON at all, is an error: never "syncing".
    CHECK_EQ(parseSyncStatus(R"({"state":"Halted","height":"5"})").state, int(ExplorerState::Error));
    CHECK_EQ(parseSyncStatus(R"({"height":"5"})").state, int(ExplorerState::Error));
    CHECK_EQ(parseSyncStatus("not json").state, int(ExplorerState::Error));

    const auto indexer = [](const char* json) { return parseIndexerStatus(true, parseExact(json).object()); };
    CHECK_EQ(indexer(R"({"state":"CaughtUp","indexed_block_id":21351})").state, int(ExplorerState::UpToDate));
    CHECK_EQ(indexer(R"({"state":"CaughtUp","indexed_block_id":21351})").blockId, quint64(21351));
    CHECK_EQ(indexer(R"({"state":"Stalled","stall_reason":"bad block"})").state, int(ExplorerState::Stalled));
    CHECK_EQ(indexer(R"({"state":"Something"})").state, int(ExplorerState::Error));
    CHECK_EQ(parseIndexerStatus(false, {}).state, int(ExplorerState::Unreachable));
}

// The node check through the Blockchain app's blockchain_module (ExplorerService::probeNode).
static void nodeCheck() {
    const QString online = QStringLiteral("Online");
    // The module isn't loaded or doesn't answer in time: the Blockchain app isn't open.
    CHECK_EQ(nodeVerdict(QStringLiteral("object_unavailable"), false, QString(), QString(), QStringLiteral("0.3.1")), int(ExplorerNode::AppNotOpen));
    CHECK_EQ(nodeVerdict(QStringLiteral("timeout"), false, QString(), QString(), QString()), int(ExplorerNode::AppNotOpen));
    // The module answers "The node is not running.".
    CHECK_EQ(nodeVerdict(QString(), false, QString(), QString(), QStringLiteral("0.3.1")), int(ExplorerNode::NotRunning));
    // Running and online, on this network's chain, or with no chain id to compare.
    CHECK_EQ(nodeVerdict(QString(), true, online, QStringLiteral("0.3.1"), QStringLiteral("0.3.1")), int(ExplorerNode::Answering));
    CHECK_EQ(nodeVerdict(QString(), true, online, QString(), QString()), int(ExplorerNode::Answering));
    CHECK_EQ(nodeVerdict(QString(), true, online, QStringLiteral("devnet-x"), QString()), int(ExplorerNode::Answering));
    // No mode said: taken as online, as before modes were read.
    CHECK_EQ(nodeVerdict(QString(), true, QString(), QString(), QString()), int(ExplorerNode::Answering));
    // Running but not online yet: catching up, on this chain or with none to compare.
    CHECK_EQ(nodeVerdict(QString(), true, QStringLiteral("Bootstrapping"), QStringLiteral("0.3.1"), QStringLiteral("0.3.1")), int(ExplorerNode::CatchingUp));
    CHECK_EQ(nodeVerdict(QString(), true, QStringLiteral("Bootstrapping"), QString(), QString()), int(ExplorerNode::CatchingUp));
    CHECK_EQ(nodeVerdict(QString(), true, QStringLiteral("NotStarted"), QString(), QString()), int(ExplorerNode::CatchingUp));
    // Running on another chain than this network's, online or not.
    CHECK_EQ(nodeVerdict(QString(), true, online, QStringLiteral("devnet-x"), QStringLiteral("0.3.1")), int(ExplorerNode::OtherNetwork));
    CHECK_EQ(nodeVerdict(QString(), true, QStringLiteral("Bootstrapping"), QStringLiteral("devnet-x"), QStringLiteral("0.3.1")), int(ExplorerNode::OtherNetwork));
    // The chain id didn't come back: not called another network on a guess.
    CHECK_EQ(nodeVerdict(QString(), true, online, QString(), QStringLiteral("0.3.1")), int(ExplorerNode::Answering));

    // get_cryptarchia_info's mode, from the node's JSON as a string or as a map.
    CHECK_EQ(cryptarchiaMode(QVariant(QStringLiteral(R"({"mode":"Bootstrapping","slot":12,"height":3})"))), QString("Bootstrapping"));
    CHECK_EQ(cryptarchiaMode(QVariant(QVariantMap{{"mode", "Online"}})), QString("Online"));
    CHECK_EQ(cryptarchiaMode(QVariant(QStringLiteral(R"({"slot":12})"))), QString());
    CHECK_EQ(cryptarchiaMode(QVariant(QStringLiteral("The node is not running."))), QString());
}

static void config() {
    const QString net = QString(64, QLatin1Char('b'));
    const QJsonObject old = parseExact(R"({"allow_chain_reset":true,"channel_id":"0101010101010101010101010101010101010101010101010101010101010101",
        "bedrock_config":{"addr":"http://node:8080","extra":1}})").object();
    // On a network: its channel, whatever the file said.
    const QJsonObject onNet = normalizedSequencerConfig(old, net);
    const QJsonObject bc = onNet.value("bedrock_config").toObject();
    CHECK_EQ(bc.value("channel_id").toString(), net);
    CHECK_EQ(bc.value("node_url").toString(), QString("http://node:8080"));
    CHECK(!bc.contains("addr") && !bc.contains("extra"));
    CHECK(!onNet.contains("allow_chain_reset") && !onNet.contains("channel_id"));
    CHECK_EQ(onNet.value("retry_pending_blocks_timeout").toString(), QString("5s"));
    CHECK(onNet.value("metrics_listen_address").isNull());
    CHECK_EQ(onNet.value("gossip").toObject().value("listen_addr").toString(), QString("/ip4/127.0.0.1/udp/0/quic-v1"));
    // No network channel: the saved one is kept as it is. 01…01 is no longer rewritten to 04…04.
    CHECK_EQ(normalizedSequencerConfig(old, QString()).value("bedrock_config").toObject().value("channel_id").toString(),
             QString("0101010101010101010101010101010101010101010101010101010101010101"));
    // Normalising is stable, and the default is already normal.
    CHECK(normalizedSequencerConfig(onNet, net) == onNet);
    const QJsonObject def = QJsonDocument::fromJson(defaultSequencerConfig(net).toUtf8()).object();
    CHECK(normalizedSequencerConfig(def, net) == def);
    CHECK_EQ(def.value("bedrock_config").toObject().value("node_url").toString(), QString::fromLatin1(defaultNodeUrl()));
}

static void newestTxsProbe() {
    for (const quint64 count : {0ULL, 1ULL, 9ULL, 10ULL, 11ULL, 20ULL, 25ULL, 100ULL, 101ULL, 21351ULL, 1000000ULL}) {
        NewestTxsProbe probe(10);
        int reads = 0;
        while (!probe.done() && reads < 200) {
            const quint64 offset = probe.nextOffset();
            const quint64 size = offset >= count ? 0 : std::min<quint64>(10, count - offset);
            probe.answered(offset, size);
            ++reads;
        }
        CHECK(probe.done());
        CHECK_EQ(probe.count(), count);
        CHECK_EQ(probe.finalOffset(), count > 10 ? count - 10 : 0);
        CHECK(reads <= 2 * 64);
        if (count == 21351)
            std::fprintf(stderr, "probe: %llu transactions found in %d reads\n", static_cast<unsigned long long>(count), reads);
    }
}

int main() {
    exactNumbers();
    accountIds();
    indexerShapes();
    coreShapes();
    statusParsers();
    nodeCheck();
    config();
    newestTxsProbe();
    if (failures) {
        std::fprintf(stderr, "%d check(s) failed\n", failures);
        return 1;
    }
    std::printf("explorer_data_test: all checks passed\n");
    return 0;
}
