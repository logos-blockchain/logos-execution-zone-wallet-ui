#pragma once

// The Explorer's plain data functions: no lez_core, no network, no event loop, so the unit tests
// (tests/explorer_data_test.cpp) build them with Qt Core alone. ExplorerService does the calls;
// everything here turns their answers into what the pages show.

#include <algorithm>
#include <limits>

#include <QByteArray>
#include <QDateTime>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonValue>
#include <QString>
#include <QStringList>
#include <QTimeZone>
#include <QVariantList>
#include <QVariantMap>

namespace explorer {

// ---- Exact numbers ----------------------------------------------------------------------------
//
// QJsonDocument keeps every number as a double, which is exact only up to 2^53: a balance of
// 10 million TestToken in lepta (10^16) already loses its last digits. The indexer sends u64/u128
// values as bare JSON numbers, so before parsing, every integer literal of 16 digits or more is
// turned into a string; the readers below take a number or a string alike. Shorter literals stay
// numbers (the byte arrays in a transaction's message, say), and nothing inside a string changes.
inline QByteArray quoteBigIntegers(const QByteArray& json) {
    QByteArray out;
    out.reserve(json.size() + 16);
    bool inString = false;
    for (qsizetype i = 0; i < json.size(); ++i) {
        const char c = json.at(i);
        if (inString) {
            out.append(c);
            if (c == '\\' && i + 1 < json.size()) {
                out.append(json.at(++i));
            } else if (c == '"') {
                inString = false;
            }
            continue;
        }
        if (c == '"') {
            inString = true;
            out.append(c);
            continue;
        }
        if (c == '-' || (c >= '0' && c <= '9')) {
            qsizetype end = i;
            while (end < json.size()) {
                const char d = json.at(end);
                if (!(d == '-' || d == '+' || d == '.' || d == 'e' || d == 'E' || (d >= '0' && d <= '9'))) {
                    break;
                }
                ++end;
            }
            const QByteArray token = json.mid(i, end - i);
            const QByteArray digits = token.startsWith('-') ? token.mid(1) : token;
            const bool integer = !digits.isEmpty()
                && std::all_of(digits.cbegin(), digits.cend(), [](char d) { return d >= '0' && d <= '9'; });
            if (integer && digits.size() >= 16) {
                out.append('"').append(token).append('"');
            } else {
                out.append(token);
            }
            i = end - 1;
            continue;
        }
        out.append(c);
    }
    return out;
}

inline QJsonDocument parseExact(const QByteArray& json, QJsonParseError* error = nullptr) {
    return QJsonDocument::fromJson(quoteBigIntegers(json), error);
}

// A u64 from a decimal string or a (small, so exact) JSON number; 0 for anything else.
inline quint64 jsonU64(const QJsonValue& value) {
    if (value.isString()) {
        bool ok = false;
        const qulonglong parsed = value.toString().toULongLong(&ok);
        return ok ? parsed : 0;
    }
    if (value.isDouble()) {
        const double number = value.toDouble();
        return number > 0.0 && number < 9007199254740992.0 ? static_cast<quint64>(number) : 0;
    }
    return 0;
}

// Any number as its decimal digits, never through a double above 2^53 (parseExact made those
// strings); "" for null and anything that isn't a string or a number.
inline QString jsonStr(const QJsonValue& value) {
    if (value.isString()) {
        return value.toString();
    }
    if (value.isDouble()) {
        const double number = value.toDouble();
        if (number >= 0.0 && number < 9007199254740992.0 && number == static_cast<double>(static_cast<qint64>(number))) {
            return QString::number(static_cast<qint64>(number));
        }
        return QString::number(number, 'g', 17);
    }
    return {};
}

// ---- Account ids ------------------------------------------------------------------------------
//
// Account ids are Base58 (plain Bitcoin alphabet, no checksum) of 32 bytes, as the wallet and LEZ
// show them; block and transaction hashes are hex.

inline const char* base58Alphabet() { return "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz"; }

inline bool base58Decode(const QString& s, QByteArray& out) {
    const QString t = s.trimmed();
    if (t.isEmpty()) {
        return false;
    }
    const QByteArray alphabet(base58Alphabet());
    int leadingZeros = 0;
    for (int i = 0; i < t.size() && t.at(i) == QLatin1Char('1'); ++i) {
        ++leadingZeros;
    }
    QByteArray digits; // base-256, least significant first
    for (const QChar qc : t) {
        const int idx = qc.unicode() < 128 ? alphabet.indexOf(static_cast<char>(qc.unicode())) : -1;
        if (idx < 0) {
            return false;
        }
        int carry = idx;
        for (int j = 0; j < digits.size(); ++j) {
            carry += static_cast<unsigned char>(digits[j]) * 58;
            digits[j] = static_cast<char>(carry & 0xFF);
            carry >>= 8;
        }
        while (carry > 0) {
            digits.append(static_cast<char>(carry & 0xFF));
            carry >>= 8;
        }
    }
    out = QByteArray(leadingZeros, '\0');
    for (qsizetype i = digits.size(); i-- > 0;) {
        out.append(digits[i]);
    }
    return true;
}

inline QString base58Encode(const QByteArray& bytes) {
    const char* alphabet = base58Alphabet();
    int leadingZeros = 0;
    while (leadingZeros < bytes.size() && bytes.at(leadingZeros) == '\0') {
        ++leadingZeros;
    }
    QByteArray digits; // base-58, least significant first
    for (qsizetype i = leadingZeros; i < bytes.size(); ++i) {
        int carry = static_cast<unsigned char>(bytes.at(i));
        for (int j = 0; j < digits.size(); ++j) {
            carry += static_cast<unsigned char>(digits[j]) << 8;
            digits[j] = static_cast<char>(carry % 58);
            carry /= 58;
        }
        while (carry > 0) {
            digits.append(static_cast<char>(carry % 58));
            carry /= 58;
        }
    }
    QString out(leadingZeros, QLatin1Char('1'));
    for (qsizetype i = digits.size(); i-- > 0;) {
        out.append(QLatin1Char(alphabet[static_cast<unsigned char>(digits[i])]));
    }
    return out;
}

// lez_core's getAccount names programs in hex; the pages show Base58, as everywhere else. The
// same conversion as lez_core's account_id_to_base58, without a call for each program.
inline QString accountHexToBase58(const QString& hex) {
    const QByteArray bytes = QByteArray::fromHex(hex.toLatin1());
    return bytes.size() == 32 ? base58Encode(bytes) : hex;
}

// The account id if `query` is one (Base58 of 32 bytes), else "". A 64-hex string is a block or
// transaction hash, never an account.
inline QString accountIdOrEmpty(const QString& query) {
    const QString trimmed = query.trimmed();
    QByteArray decoded;
    return base58Decode(trimmed, decoded) && decoded.size() == 32 ? trimmed : QString();
}

// ---- lez_core's JSON shape -> the pages' maps -------------------------------------------------

inline QString timestampText(quint64 timestamp) {
    // Seconds or milliseconds since the epoch.
    const QDateTime dt = timestamp > 1000000000000ULL
        ? QDateTime::fromMSecsSinceEpoch(static_cast<qint64>(timestamp), QTimeZone::UTC)
        : QDateTime::fromSecsSinceEpoch(static_cast<qint64>(timestamp), QTimeZone::UTC);
    if (timestamp == 0 || !dt.isValid()) {
        return {};
    }
    return dt.toString(QStringLiteral("yyyy-MM-dd hh:mm:ss")) + QStringLiteral(" UTC");
}

inline QVariantMap txObjectToMap(const QJsonObject& obj) {
    QVariantMap tx;
    if (obj.isEmpty()) {
        return tx;
    }
    tx.insert(QStringLiteral("hash"), jsonStr(obj.value(QStringLiteral("hash"))));
    const QString type = obj.value(QStringLiteral("type")).toString();
    tx.insert(QStringLiteral("type"), type);

    const auto accountsOf = [](const QJsonArray& arr) {
        QVariantList accounts;
        for (const auto& entry : arr) {
            const QJsonObject account = entry.toObject();
            QVariantMap ref;
            ref.insert(QStringLiteral("accountId"), jsonStr(account.value(QStringLiteral("account_id"))));
            // The program whose actor state the transaction touches on this account.
            const QString programAccountId = jsonStr(account.value(QStringLiteral("program_account_id")));
            if (!programAccountId.isEmpty()) {
                ref.insert(QStringLiteral("programAccountId"), programAccountId);
            }
            // Only accounts whose nonce the transaction bumps carry one.
            const QString nonce = jsonStr(account.value(QStringLiteral("nonce")));
            if (!nonce.isEmpty()) {
                ref.insert(QStringLiteral("nonce"), nonce);
            }
            accounts.append(ref);
        }
        return accounts;
    };

    tx.insert(QStringLiteral("accounts"), accountsOf(obj.value(QStringLiteral("accounts")).toArray()));
    tx.insert(QStringLiteral("signatureCount"), obj.value(QStringLiteral("signature_count")).toInt());
    const QJsonValue feeValue = obj.value(QStringLiteral("fee"));
    if (type == QLatin1String("Public")) {
        tx.insert(QStringLiteral("programAccountId"), jsonStr(obj.value(QStringLiteral("program_account_id"))));
        tx.insert(QStringLiteral("message"), jsonStr(obj.value(QStringLiteral("message"))));
        // Declared fee caps (null for fee-exempt and system transactions): decimal strings.
        if (feeValue.isObject()) {
            const QJsonObject feeObj = feeValue.toObject();
            QVariantMap fee;
            fee.insert(QStringLiteral("payer"), jsonStr(feeObj.value(QStringLiteral("payer"))));
            fee.insert(QStringLiteral("gasLimit"), jsonStr(feeObj.value(QStringLiteral("gas_limit"))));
            fee.insert(QStringLiteral("tip"), jsonStr(feeObj.value(QStringLiteral("tip"))));
            fee.insert(QStringLiteral("maxFee"), jsonStr(feeObj.value(QStringLiteral("max_fee"))));
            tx.insert(QStringLiteral("fee"), fee);
        }
    } else if (type == QLatin1String("PrivacyPreserving")) {
        // One private action = nullifier + root + commitment + encrypted post-state.
        tx.insert(QStringLiteral("privateActionsCount"), obj.value(QStringLiteral("private_actions_count")).toInt());
        tx.insert(QStringLiteral("validityWindowStart"), jsonStr(obj.value(QStringLiteral("validity_window_start"))));
        tx.insert(QStringLiteral("validityWindowEnd"), jsonStr(obj.value(QStringLiteral("validity_window_end"))));
        tx.insert(QStringLiteral("proofSizeBytes"), obj.value(QStringLiteral("proof_size")).toInt());
        // The fee is paid inside the proof; only its refund target is public.
        if (feeValue.isObject()) {
            const QJsonObject feeObj = feeValue.toObject();
            QVariantMap fee;
            fee.insert(QStringLiteral("refundTo"), jsonStr(feeObj.value(QStringLiteral("refund_to"))));
            fee.insert(QStringLiteral("hasFallback"), feeObj.value(QStringLiteral("has_fallback")).toBool());
            tx.insert(QStringLiteral("fee"), fee);
        }
    }
    return tx;
}

inline QVariantMap blockObjectToMap(const QJsonObject& obj) {
    QVariantMap block;
    if (obj.isEmpty()) {
        return block;
    }
    // Block ids stay far below 2^53, so the pages can do arithmetic on them as numbers.
    block.insert(QStringLiteral("blockId"), static_cast<qulonglong>(jsonU64(obj.value(QStringLiteral("block_id")))));
    block.insert(QStringLiteral("hash"), jsonStr(obj.value(QStringLiteral("hash"))));
    block.insert(QStringLiteral("prevBlockHash"), jsonStr(obj.value(QStringLiteral("prev_block_hash"))));
    block.insert(QStringLiteral("timestampText"), timestampText(jsonU64(obj.value(QStringLiteral("timestamp")))));
    block.insert(QStringLiteral("status"), obj.value(QStringLiteral("bedrock_status")).toString(QStringLiteral("Pending")));

    QVariantList transactions;
    for (const auto& txValue : obj.value(QStringLiteral("transactions")).toArray()) {
        const QVariantMap tx = txObjectToMap(txValue.toObject());
        if (!tx.isEmpty()) {
            transactions.append(tx);
        }
    }
    block.insert(QStringLiteral("txCount"), transactions.size());
    block.insert(QStringLiteral("transactions"), transactions);
    return block;
}

inline QVariantMap blockJsonToMap(const QString& json) {
    const QJsonDocument doc = parseExact(json.toUtf8());
    return doc.isObject() ? blockObjectToMap(doc.object()) : QVariantMap();
}

inline QVariantMap txJsonToMap(const QString& json) {
    const QJsonDocument doc = parseExact(json.toUtf8());
    return doc.isObject() ? txObjectToMap(doc.object()) : QVariantMap();
}

inline QVariantList blockArrayJsonToList(const QString& json) {
    QVariantList blocks;
    for (const auto& item : parseExact(json.toUtf8()).array()) {
        const QVariantMap block = blockObjectToMap(item.toObject());
        if (!block.isEmpty()) {
            blocks.append(block);
        }
    }
    return blocks;
}

inline QVariantList txArrayJsonToList(const QString& json) {
    QVariantList txs;
    for (const auto& item : parseExact(json.toUtf8()).array()) {
        const QVariantMap tx = txObjectToMap(item.toObject());
        if (!tx.isEmpty()) {
            txs.append(tx);
        }
    }
    return txs;
}

// The native token program's address; an account's native balance is its actor state there.
inline const char* nativeTokenProgramHex() {
    return "0000000000000000000000000000000000000000000000000000000000000000";
}

// A native balance actor state, as LEZ's `native_token::decode_balance`: empty is 0, otherwise 16
// little-endian bytes of a non-zero u128; false for anything else.
inline bool decodeNativeBalance(const QByteArray& data, QString& out) {
    if (data.isEmpty()) {
        out = QStringLiteral("0");
        return true;
    }
    if (data.size() != 16) {
        return false;
    }
    QByteArray value(16, '\0'); // big-endian, for long division by 10
    for (int i = 0; i < 16; ++i) {
        value[i] = data.at(15 - i);
    }
    const auto isZero = [&value]() {
        return std::all_of(value.cbegin(), value.cend(), [](char byte) { return byte == '\0'; });
    };
    if (isZero()) {
        return false;
    }
    QString digits;
    while (!isZero()) {
        int remainder = 0;
        for (int i = 0; i < value.size(); ++i) {
            const int current = (remainder << 8) | static_cast<unsigned char>(value.at(i));
            value[i] = static_cast<char>(current / 10);
            remainder = current % 10;
        }
        digits.prepend(QLatin1Char(static_cast<char>('0' + remainder)));
    }
    out = digits;
    return true;
}

// Two shapes arrive here: lez_core's getAccount (actor_states as `{ program, data }` in hex, the
// native token program's holding the balance) and the indexer's, already turned into `balance` +
// `{ program_account_id, data_size }` by indexerAccountToCore. {} when the account isn't known.
inline QVariantMap accountJsonToMap(const QString& accountId, const QString& json) {
    const QJsonDocument doc = parseExact(json.toUtf8());
    if (!doc.isObject()) {
        return {};
    }
    const QJsonObject obj = doc.object();

    QVariantMap account;
    account.insert(QStringLiteral("accountId"), accountId); // the answer doesn't name it
    const QString nonce = jsonStr(obj.value(QStringLiteral("nonce")));
    account.insert(QStringLiteral("nonce"), nonce.isEmpty() ? QStringLiteral("0") : nonce);

    const bool indexerShape = obj.contains(QStringLiteral("balance"));
    QString balance = QStringLiteral("0");
    bool balanceValid = true;
    if (indexerShape) {
        // Null means the native actor state holds an invalid encoding.
        const QJsonValue balanceValue = obj.value(QStringLiteral("balance"));
        balanceValid = !balanceValue.isNull();
        const QString s = jsonStr(balanceValue);
        if (!s.isEmpty()) {
            balance = s;
        }
    }

    QVariantList actorStates;
    for (const auto& entry : obj.value(QStringLiteral("actor_states")).toArray()) {
        const QJsonObject stateObj = entry.toObject();
        QVariantMap state;
        if (indexerShape) {
            state.insert(QStringLiteral("programAccountId"), jsonStr(stateObj.value(QStringLiteral("program_account_id"))));
            state.insert(QStringLiteral("dataSizeBytes"), stateObj.value(QStringLiteral("data_size")).toInt());
        } else {
            const QString programHex = stateObj.value(QStringLiteral("program")).toString();
            const QByteArray data = QByteArray::fromHex(stateObj.value(QStringLiteral("data")).toString().toLatin1());
            if (programHex.compare(QLatin1String(nativeTokenProgramHex()), Qt::CaseInsensitive) == 0) {
                balanceValid = decodeNativeBalance(data, balance);
            }
            state.insert(QStringLiteral("programAccountId"), accountHexToBase58(programHex));
            state.insert(QStringLiteral("dataSizeBytes"), data.size());
        }
        actorStates.append(state);
    }
    // The view shows "Invalid encoding" when balanceValid is false.
    account.insert(QStringLiteral("balanceValid"), balanceValid);
    if (balanceValid) {
        account.insert(QStringLiteral("balance"), balance);
    }
    account.insert(QStringLiteral("actorStates"), actorStates);
    return account;
}

// ---- The network indexer's shape -> lez_core's ------------------------------------------------
//
// The indexer answers the reads lez_core does, as JSON-RPC, in the chain's own nested shape
// (checked against devnet's indexer, LEZ v0.4.x, 2026-12-09):
//   {"Public": {"hash", "message": {"public_context": {"actors": [{"actor": {"account_id",
//    "program_account_id"}, "authority"}], ...}, "root": {"to": {...}, "message": [bytes]},
//    "fee": {payer, gas_limit, tip, max_fee} | null, "nonces": [[account_id, nonce], ...]},
//    "witness_set": {"entries": [...], "proof": null}}}
// These turn it into lez_core's flattened shape, so one set of readers serves both sources.

inline QString bytesToHex(const QJsonValue& v) {
    if (v.isString()) {
        return v.toString();
    }
    QByteArray bytes;
    for (const auto& b : v.toArray()) {
        bytes.append(static_cast<char>(b.toInt()));
    }
    return QString::fromLatin1(bytes.toHex());
}

// {"Public": {...}} / {"PrivacyPreserving": {...}} -> lez_core's transaction object.
inline QJsonObject indexerTxToCore(const QJsonObject& wrapped) {
    QJsonObject out;
    if (wrapped.isEmpty()) {
        return out;
    }
    const QString type = wrapped.keys().first();
    const QJsonObject o = wrapped.value(type).toObject();
    const QJsonObject msg = o.value(QStringLiteral("message")).toObject();
    const QJsonObject ctx = msg.value(QStringLiteral("public_context")).toObject();
    const QJsonObject witness = o.value(QStringLiteral("witness_set")).toObject();

    out.insert(QStringLiteral("hash"), o.value(QStringLiteral("hash")));
    out.insert(QStringLiteral("type"), type);

    // The nonces the transaction bumps, by account: [[account_id, nonce], ...].
    QJsonObject nonceOf;
    for (const auto& pair : msg.value(QStringLiteral("nonces")).toArray()) {
        const QJsonArray p = pair.toArray();
        if (p.size() == 2) {
            nonceOf.insert(jsonStr(p.at(0)), p.at(1));
        }
    }

    QJsonArray accounts;
    for (const auto& a : ctx.value(QStringLiteral("actors")).toArray()) {
        const QJsonObject actor = a.toObject().value(QStringLiteral("actor")).toObject();
        QJsonObject ref;
        const QString accountId = jsonStr(actor.value(QStringLiteral("account_id")));
        ref.insert(QStringLiteral("account_id"), accountId);
        ref.insert(QStringLiteral("program_account_id"), actor.value(QStringLiteral("program_account_id")));
        if (nonceOf.contains(accountId)) {
            ref.insert(QStringLiteral("nonce"), nonceOf.value(accountId));
        }
        accounts.append(ref);
    }
    out.insert(QStringLiteral("accounts"), accounts);
    out.insert(QStringLiteral("signature_count"), witness.value(QStringLiteral("entries")).toArray().size());

    const QJsonValue fee = msg.value(QStringLiteral("fee"));
    if (fee.isObject()) {
        out.insert(QStringLiteral("fee"), fee);
    }

    if (type == QLatin1String("Public")) {
        const QJsonObject root = msg.value(QStringLiteral("root")).toObject();
        out.insert(QStringLiteral("program_account_id"),
                   root.value(QStringLiteral("to")).toObject().value(QStringLiteral("program_account_id")));
        out.insert(QStringLiteral("message"), bytesToHex(root.value(QStringLiteral("message"))));
    } else {
        // No private transaction has been seen on devnet yet to check this against: the proof's
        // size, and the private actions when the message lists them.
        const QJsonValue proof = witness.value(QStringLiteral("proof"));
        const int proofSize = proof.isArray() ? static_cast<int>(proof.toArray().size())
                            : proof.isString() ? static_cast<int>(proof.toString().size() / 2) : 0;
        out.insert(QStringLiteral("proof_size"), proofSize);
        out.insert(QStringLiteral("private_actions_count"), msg.value(QStringLiteral("private_actions")).toArray().size());
    }
    return out;
}

inline QJsonObject indexerBlockToCore(const QJsonObject& b) {
    QJsonObject out;
    if (b.isEmpty()) {
        return out;
    }
    const QJsonObject header = b.value(QStringLiteral("header")).toObject();
    out.insert(QStringLiteral("block_id"), header.value(QStringLiteral("block_id")));
    out.insert(QStringLiteral("hash"), header.value(QStringLiteral("hash")));
    out.insert(QStringLiteral("prev_block_hash"), header.value(QStringLiteral("prev_block_hash")));
    out.insert(QStringLiteral("timestamp"), header.value(QStringLiteral("timestamp")));
    if (b.contains(QStringLiteral("bedrock_status"))) {
        out.insert(QStringLiteral("bedrock_status"), b.value(QStringLiteral("bedrock_status")));
    }
    QJsonArray txs;
    for (const auto& t : b.value(QStringLiteral("body")).toObject().value(QStringLiteral("transactions")).toArray()) {
        txs.append(indexerTxToCore(t.toObject()));
    }
    out.insert(QStringLiteral("transactions"), txs);
    return out;
}

// getAccountSummary: {nonce, balance, actor_states: [{program_account_id, len}]}.
inline QJsonObject indexerAccountToCore(const QJsonObject& s) {
    QJsonObject out;
    if (s.isEmpty()) {
        return out;
    }
    out.insert(QStringLiteral("balance"), s.value(QStringLiteral("balance")));
    out.insert(QStringLiteral("nonce"), s.value(QStringLiteral("nonce")));
    QJsonArray states;
    for (const auto& st : s.value(QStringLiteral("actor_states")).toArray()) {
        const QJsonObject o = st.toObject();
        QJsonObject m;
        m.insert(QStringLiteral("program_account_id"), o.value(QStringLiteral("program_account_id")));
        m.insert(QStringLiteral("data_size"), o.value(QStringLiteral("len")));
        states.append(m);
    }
    out.insert(QStringLiteral("actor_states"), states);
    return out;
}

inline QString compactJson(const QJsonObject& o) {
    return o.isEmpty() ? QString() : QString::fromUtf8(QJsonDocument(o).toJson(QJsonDocument::Compact));
}
inline QString compactJson(const QJsonArray& a) {
    return QString::fromUtf8(QJsonDocument(a).toJson(QJsonDocument::Compact));
}

// ---- The follower's config ----------------------------------------------------------------------

// The Blockchain node the follower reads through, unless the person sets another in Settings.
inline const char* defaultNodeUrl() { return "http://localhost:8080"; }

// The starter config (Settings' "Reset to default"): the local node and the network's channel.
inline QString defaultSequencerConfig(const QString& channelId) {
    QJsonObject bedrock{
        {QStringLiteral("node_url"), QString::fromLatin1(defaultNodeUrl())},
        {QStringLiteral("channel_id"), channelId},
    };
    QJsonObject gossip{
        {QStringLiteral("listen_addr"), QStringLiteral("/ip4/127.0.0.1/udp/0/quic-v1")},
        {QStringLiteral("bootstrap_peers"), QJsonArray()},
    };
    QJsonObject config{
        {QStringLiteral("max_num_tx_in_block"), 100},
        {QStringLiteral("mempool_max_size"), 100},
        {QStringLiteral("block_create_timeout"), QStringLiteral("1h")},
        {QStringLiteral("retry_pending_blocks_timeout"), QStringLiteral("7s")},
        {QStringLiteral("metrics_listen_address"), QJsonValue::Null},
        {QStringLiteral("bedrock_config"), bedrock},
        {QStringLiteral("gossip"), gossip},
    };
    return QString::fromUtf8(QJsonDocument(config).toJson(QJsonDocument::Indented));
}

// The v0.4 sequencer reads its config with deny_unknown_fields and requires
// retry_pending_blocks_timeout, so a config written for the old indexer, or by the old Settings
// page (allow_chain_reset, consensus_info_polling_interval), fails to load and start_sequencer
// returns null with nothing said. This brings a config to the shape this LEZ version takes, and
// sets the channel to the network's (`channelId`, unless empty): the follower reads the channel of
// the wallet's network whatever the saved file says. It also keeps the follower off fixed ports:
// no metrics exporter (default 0.0.0.0:9000) and gossip on a port the kernel picks, so two
// Basecamps (or the standalone Explorer) can each run one.
inline QJsonObject normalizedSequencerConfig(const QJsonObject& in, const QString& channelId) {
    QJsonObject obj = in;
    static const QStringList top = {
        QStringLiteral("home"), QStringLiteral("max_num_tx_in_block"), QStringLiteral("mempool_max_size"),
        QStringLiteral("block_create_timeout"), QStringLiteral("retry_pending_blocks_timeout"),
        QStringLiteral("bedrock_config"), QStringLiteral("genesis"), QStringLiteral("cross_zone"),
        QStringLiteral("metrics_listen_address"), QStringLiteral("gossip")};
    static const QStringList bedrock = {
        QStringLiteral("channel_id"), QStringLiteral("node_url"), QStringLiteral("auth"),
        QStringLiteral("priority_fee_percent"), QStringLiteral("stale_refund_slots")};

    for (const QString& key : obj.keys()) {
        if (!top.contains(key)) {
            obj.remove(key);
        }
    }
    QJsonObject bc = obj.value(QStringLiteral("bedrock_config")).toObject();
    // The old indexer shape: addr, and a top-level channel_id.
    if (!bc.contains(QStringLiteral("node_url")) && bc.contains(QStringLiteral("addr"))) {
        bc.insert(QStringLiteral("node_url"), bc.value(QStringLiteral("addr")));
    }
    if (!bc.contains(QStringLiteral("channel_id")) && in.contains(QStringLiteral("channel_id"))) {
        bc.insert(QStringLiteral("channel_id"), in.value(QStringLiteral("channel_id")));
    }
    for (const QString& key : bc.keys()) {
        if (!bedrock.contains(key)) {
            bc.remove(key);
        }
    }
    if (!bc.contains(QStringLiteral("node_url"))) {
        bc.insert(QStringLiteral("node_url"), QString::fromLatin1(defaultNodeUrl()));
    }
    if (!channelId.isEmpty()) {
        bc.insert(QStringLiteral("channel_id"), channelId);
    }
    obj.insert(QStringLiteral("bedrock_config"), bc);

    if (!obj.contains(QStringLiteral("retry_pending_blocks_timeout"))) {
        obj.insert(QStringLiteral("retry_pending_blocks_timeout"), QStringLiteral("5s"));
    }
    if (!obj.contains(QStringLiteral("metrics_listen_address"))) {
        obj.insert(QStringLiteral("metrics_listen_address"), QJsonValue::Null);
    }
    QJsonObject gossip = obj.value(QStringLiteral("gossip")).toObject();
    if (!gossip.contains(QStringLiteral("listen_addr"))) {
        gossip.insert(QStringLiteral("listen_addr"), QStringLiteral("/ip4/127.0.0.1/udp/0/quic-v1"));
    }
    if (!gossip.contains(QStringLiteral("bootstrap_peers"))) {
        gossip.insert(QStringLiteral("bootstrap_peers"), QJsonArray());
    }
    obj.insert(QStringLiteral("gossip"), gossip);
    return obj;
}

// ---- An account's newest transactions -----------------------------------------------------------
//
// getTransactionsByAccount pages oldest first (offset 0 is the account's first transaction, both
// in lez_core's sequencer store and in the indexer: checked on devnet, where an account's nonce-0
// transaction comes before its nonce-1 one) and says nothing of the total. The account page shows
// the newest first, so this finds the count with pages of `limit`: doubling the offset until a
// page comes back short, then halving the gap, about 2*log2(count/limit) small reads. Plain state,
// fed the size of each answered page; ExplorerService makes the calls.
class NewestTxsProbe {
public:
    explicit NewestTxsProbe(quint64 limit) : m_limit(std::max<quint64>(1, limit)) {}

    quint64 limit() const { return m_limit; }
    // The offset to read next; meaningful until done().
    quint64 nextOffset() const { return m_next; }
    bool done() const { return m_done; }
    // Once done: the offset of the newest `limit` transactions, and how many there are.
    quint64 finalOffset() const { return m_count > m_limit ? m_count - m_limit : 0; }
    quint64 count() const { return m_count; }

    // The page at `offset` held `size` transactions.
    void answered(quint64 offset, quint64 size) {
        if (m_done) {
            return;
        }
        if ((size > 0 && size < m_limit) || (size == 0 && offset == 0)) {
            finish(offset + size);
            return;
        }
        if (size >= m_limit) {
            m_min = std::max(m_min, offset + m_limit);
        } else {
            m_max = std::min(m_max, offset);
        }
        if (m_max == kUnknown) {
            m_next = 2 * offset + m_limit; // 0, L, 3L, 7L, ...
            return;
        }
        if (m_max <= m_min) {
            finish(m_min);
            return;
        }
        m_next = m_min + (m_max - m_min - 1) / 2;
    }

private:
    void finish(quint64 count) {
        m_done = true;
        m_count = count;
    }
    static constexpr quint64 kUnknown = std::numeric_limits<quint64>::max();
    quint64 m_limit;
    quint64 m_next = 0;
    quint64 m_min = 0;
    quint64 m_max = kUnknown;
    quint64 m_count = 0;
    bool m_done = false;
};

} // namespace explorer
