// The Explorer's pages and its settings, driven through the views: the block, transaction and
// account pages render the data the top view answers with, the search bar shows the key of the
// page opened (however it was opened), Reset to default then Save sends the default config, and
// Save & restart / Delete cache are off while the network's indexer is read. Run with
// `nix run .#ui-tests`.
//
// Page data is set on the ExplorerView directly (pageData), as the top view answers it, so the
// pages are tested without a chain. The settings need an open wallet: the run opens one on a
// sequencer nothing answers at, as tests/lez-app.mjs does (same sequencer and passphrase, so
// either file can open it first).
import { resolve } from "node:path";

const root = process.env.LOGOS_QT_MCP || new URL("../result-mcp", import.meta.url).pathname;
const { test, run } = await import(resolve(root, "test-framework/framework.mjs"));

const SEQUENCER = "http://127.0.0.1:3999";
const hex = (c) => c.repeat(64);
const BLOCK_HASH = hex("a");
const TX_HASH = hex("c");
const ACCOUNT = hex("1");

// Evaluated in the context of the object found, so that file's ids resolve.
async function evalOn(app, property, value, expression) {
  const res0 = value === undefined ? await app.findByProperty(property)
                                   : await app.inspector.send("findByProperty", { property, value });
  const match = (res0.matches ?? [])[0];
  if (!match) throw new Error(`no object with ${property}${value === undefined ? "" : "=" + value}`);
  const res = await app.inspector.send("evaluate", { objectId: match.id, expression });
  if (res.error) throw new Error(res.error);
  return res.result;
}
const onView = (app, expression) => evalOn(app, "tabKeys", undefined, expression);
const onNamed = (app, name, expression) => evalOn(app, "objectName", name, expression);
const onAppView = (app, expression) => evalOn(app, "openAccountId", undefined, expression);
// The ExplorerView's own ids (root, d): its navigation bar is declared in ExplorerView.qml.
const onExplorer = (app, expression) => onNamed(app, "lezExplorerNav", expression);
// The Explorer settings form's own ids (root, d): its Save button is declared in it.
const onSettingsForm = (app, expression) => onNamed(app, "lezExplorerSave", expression);

function expectEqual(actual, expected, what) {
  if (actual !== expected) throw new Error(`${what}: expected ${JSON.stringify(expected)}, got ${JSON.stringify(actual)}`);
}

async function until(app, what, fn, timeout = 60000) {
  await app.waitFor(async () => { if (!(await fn())) throw new Error(`not yet: ${what}`); },
                    { timeout, interval: 500, description: what });
}

async function explorerShown(app) {
  await until(app, "the view and its backend", async () =>
    (await onView(app, "root.backend !== null && root.backend.isStartupResolved")) === true);
  await onView(app, "(function () { root.showInExplorer(function (ex) { ex.goHome() }); return true })()");
  await until(app, "the Explorer", async () => (await onExplorer(app, "root.connectionStatus !== undefined")) === true);
}

// Open a page the way the top view does, then answer it with `data` as pageData.
async function openWith(app, navigate, key, data) {
  await onExplorer(app, `(function () { root.${navigate}; root.pageData = Object.assign({ key: "${key}" }, ${JSON.stringify(data)}); return true })()`);
}

const searchText = (app) => onNamed(app, "lezExplorerSearchField", "text");

// A wallet open on SEQUENCER (custom network: no indexer), made once per run.
async function walletOpen(app) {
  await until(app, "the view and its backend", async () =>
    (await onView(app, "root.backend !== null && root.backend.isStartupResolved")) === true);
  if ((await onView(app, "d.isWalletOpen")) !== true) {
    await onView(app, `(function () {
        logos.watch(root.backend.createNew("ui-test-passphrase", "${SEQUENCER}", ""), function () {}, function () {})
        return true
    })()`);
    await until(app, "the wallet to open", async () => (await onView(app, "d.isWalletOpen")) === true, 120000);
  }
  await onView(app, "(function () { d.updateStack(d.isWalletOpen); return true })()");
  await until(app, "the app's pages", async () => (await app.findByProperty("openAccountId")).matches?.length > 0);
}

test("explorer: a block page shows the block, and the search bar its number", async (app) => {
  await explorerShown(app);
  await openWith(app, "navigateBlock(1234)", "block:1234", { loaded: true, value: {
    blockId: 1234, hash: BLOCK_HASH, prevBlockHash: hex("b"), timestampText: "2026-12-09 08:01:12",
    status: "Finalized", txCount: 1, transactions: [{ hash: TX_HASH, type: "Public" }] } });
  await until(app, "the block's details", async () => (await onNamed(app, "lezExplorerBlockDetails", "visible")) === true);
  expectEqual(await onNamed(app, "lezExplorerBlockHash", "value"), BLOCK_HASH, "the block hash");
  expectEqual(await onNamed(app, "lezExplorerBlockHash", "copyText"), BLOCK_HASH, "the hash copied");
  expectEqual(await onNamed(app, "lezExplorerPreviousBlock", "visible"), true, "the link to the previous block");
  expectEqual(await searchText(app), "1234", "the search bar");
});

test("explorer: a transaction page shows the transaction; an unknown one says it's not in a block yet", async (app) => {
  await explorerShown(app);
  await openWith(app, `navigateTx("${TX_HASH}")`, `tx:${TX_HASH}`, { loaded: true, value: {
    hash: TX_HASH, type: "Public", programAccountId: hex("e"), message: "", signatureCount: 1,
    fee: { payer: hex("f"), gasLimit: "100000", tip: "1000", maxFee: "500000" },
    accounts: [{ accountId: ACCOUNT, nonce: 3, balance: "125000000" }] } });
  await until(app, "the transaction's details", async () => (await onNamed(app, "lezExplorerTxDetails", "visible")) === true);
  expectEqual(await onNamed(app, "lezExplorerTxHash", "value"), TX_HASH, "the transaction hash");
  expectEqual(await onNamed(app, "lezExplorerTxFee", "visible"), true, "the fee declaration");
  expectEqual(await searchText(app), TX_HASH, "the search bar");

  const unknown = hex("9");
  await openWith(app, `navigateTx("${unknown}")`, `tx:${unknown}`, { loaded: true, value: {} });
  await until(app, "the waiting state", async () => (await onNamed(app, "explorerTxWaiting", "visible")) === true);
  expectEqual(await searchText(app), unknown, "the search bar for a transaction in no block yet");
});

test("explorer: an account page shows the account and its transactions", async (app) => {
  await explorerShown(app);
  await openWith(app, `navigateAccount("${ACCOUNT}")`, `account:${ACCOUNT}`, { loaded: true,
    value: { accountId: ACCOUNT, balance: "125000000", balanceValid: true, nonce: "3", actorStates: [] },
    txsLoaded: true, txs: [{ hash: TX_HASH, type: "Public" }] });
  await until(app, "the account's details", async () => (await onNamed(app, "lezExplorerAccountDetails", "visible")) === true);
  expectEqual(await onNamed(app, "lezExplorerAccountId", "value"), ACCOUNT, "the account id");
  expectEqual(await searchText(app), ACCOUNT, "the search bar");
  // Back to the transaction: the search bar follows.
  await onNamed(app, "lezExplorerBack", "clicked()");
  await until(app, "the previous page's key", async () => (await searchText(app)) !== ACCOUNT);
  await onExplorer(app, "(function () { root.goHome(); return true })()");
  await until(app, "an empty search bar at home", async () => (await searchText(app)) === "");
});

test("explorer: search results show their query in the search bar", async (app) => {
  await explorerShown(app);
  await onExplorer(app, `(function () {
      d.navigateTo({ type: "search", query: "12", param: { blocks: [], transactions: [{ hash: "${TX_HASH}", type: "Public" }], accounts: [] } })
      return true
  })()`);
  await until(app, "the query in the search bar", async () => (await searchText(app)) === "12");
});

test("explorer: View in explorer from a sent transaction shows its hash in the search bar", async (app) => {
  await walletOpen(app);
  const sent = hex("7");
  await onAppView(app, `appView.viewTxInExplorerRequested("${sent}")`);
  await until(app, "the Explorer tab", async () => (await onView(app, "root.currentTab")) === "explorer");
  await until(app, "the hash in the search bar", async () => (await searchText(app)) === sent);
});

test("settings: Reset to default, then Save, sends the default config, also when nothing else changed", async (app) => {
  await walletOpen(app);
  await onView(app, `root.currentTab = "settings"`);
  await until(app, "the Explorer settings", async () => (await app.inspector.send("findByProperty", { property: "objectName", value: "lezExplorerSave" })).matches?.length > 0);
  const r = JSON.parse(await onSettingsForm(app, `(function () {
      const sent = []
      const keep = function (json) { sent.push(json) }
      // What Save is expected to write: the default, with the legacy keys it always drops.
      const expected = JSON.parse(root.defaultConfig)
      if (expected.bedrock_config) delete expected.bedrock_config.addr
      delete expected.channel_id
      delete expected.allow_chain_reset
      delete expected.consensus_info_polling_interval
      const saved = root.configText
      root.saveRequested.connect(keep)
      // A broken saved config: the way out is Reset to default, then Save.
      const broken = JSON.parse(root.defaultConfig)
      broken.bedrock_config = Object.assign({}, broken.bedrock_config, { node_url: "http://127.0.0.1:1", bogus: true })
      root.configText = JSON.stringify(broken)
      d.resetToDefault()
      d.save()
      // A saved config equal to the default: Save after a reset still saves.
      root.configText = root.defaultConfig
      d.resetToDefault()
      d.save()
      root.saveRequested.disconnect(keep)
      root.configText = saved
      return JSON.stringify({ sent: sent.map(function (j) { return JSON.stringify(JSON.parse(j)) }),
                              expected: JSON.stringify(expected) })
  })()`));
  expectEqual(r.sent.length, 2, "saves sent");
  expectEqual(r.sent[0], r.expected, "the config sent after a reset");
  expectEqual(r.sent[1], r.expected, "the config sent after a reset, nothing else changed");
});

test("settings: Save & restart and Delete cache are off while the network's indexer is read", async (app) => {
  await walletOpen(app);
  await onView(app, `root.currentTab = "settings"`);
  await until(app, "the Explorer settings", async () => (await app.inspector.send("findByProperty", { property: "objectName", value: "lezExplorerSave" })).matches?.length > 0);
  // A custom network has no indexer: both are on.
  expectEqual(await onNamed(app, "lezExplorerSave", "enabled"), true, "Save without an indexer");
  expectEqual(await onNamed(app, "lezExplorerDeleteCache", "enabled"), true, "Delete cache without an indexer");
  const r = JSON.parse(await onSettingsForm(app, `(function () {
      const sent = []
      const keep = function (json) { sent.push(json) }
      root.saveRequested.connect(keep)
      root.resetCacheRequested.connect(keep)
      root.usesIndexer = true
      d.save()
      d.resetCache()
      d.resetCache()
      root.saveRequested.disconnect(keep)
      root.resetCacheRequested.disconnect(keep)
      return JSON.stringify({ sent: sent.length })
  })()`));
  expectEqual(r.sent, 0, "saves or cache deletes sent in indexer mode");
  expectEqual(await onNamed(app, "lezExplorerSave", "enabled"), false, "Save with an indexer");
  expectEqual(await onNamed(app, "lezExplorerDeleteCache", "enabled"), false, "Delete cache with an indexer");
  expectEqual(await onNamed(app, "lezExplorerIndexerNote", "visible"), true, "the line saying why");
  await onSettingsForm(app, "root.usesIndexer = false");
});

await run();
