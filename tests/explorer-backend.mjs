// The Explorer's calls to the backend: nothing waits, so every answer arrives later, by signal,
// and only the one still wanted is used. Run with `nix run .#ui-tests`.
//
// The run opens a wallet on a sequencer nothing answers at (127.0.0.1:3999): a "custom" network.
// Without a deposit channel it has no Explorer source, so the backend answers every read at once
// with nothing, which is what the filing cases need; the stale and out-of-order cases hand the
// view answers directly, as the backend would.
//
// The app keeps settings in QSettings (XDG_CONFIG_HOME): run it with HOME and the XDG
// directories pointed at a scratch folder.
import { resolve } from "node:path";

const root = process.env.LOGOS_QT_MCP || new URL("../result-mcp", import.meta.url).pathname;
const { test, run } = await import(resolve(root, "test-framework/framework.mjs"));

const SEQUENCER = "http://127.0.0.1:3999";

async function evalOn(app, property, value, expression) {
  const res0 = value === undefined ? await app.findByProperty(property)
                                   : await app.inspector.send("findByProperty", { property, value });
  const match = (res0.matches ?? [])[0];
  if (!match) throw new Error(`no object with ${property}${value === undefined ? "" : "=" + value}`);
  const res = await app.inspector.send("evaluate", { objectId: match.id, expression });
  if (res.error) throw new Error(res.error);
  return res.result;
}
// The top view, found by a property only it has (tabKeys). The Explorer tab's own ids (root, d)
// resolve only in an object its file declares: the network and source line.
const onView = (app, expression) => evalOn(app, "tabKeys", undefined, expression);
const onExplorer = (app, expression) => evalOn(app, "objectName", "lezExplorerSource", expression);

function expectEqual(actual, expected, what) {
  if (actual !== expected) throw new Error(`${what}: expected ${JSON.stringify(expected)}, got ${JSON.stringify(actual)}`);
}

async function until(app, what, fn, timeout = 60000) {
  await app.waitFor(async () => { if (!(await fn())) throw new Error(`not yet: ${what}`); },
                    { timeout, interval: 500, description: what });
}

// A wallet open on SEQUENCER with no deposit channel, and the Explorer tab loaded.
async function explorerOnCustom(app) {
  await until(app, "the view and its backend", async () =>
    (await onView(app, "root.backend !== null && root.backend.isStartupResolved")) === true);
  if ((await onView(app, "d.isWalletOpen")) !== true) {
    await onView(app, `(function () {
        logos.watch(root.backend.createNew("ui-test-passphrase", "${SEQUENCER}", ""), function () {}, function () {})
        return true
    })()`);
    await until(app, "the wallet to open", async () => (await onView(app, "d.isWalletOpen")) === true, 120000);
  }
  await until(app, "the network key", async () => (await onView(app, "root.networkKey")) === "custom");
  // Another test may have set a channel for this sequencer.
  await onView(app, `(function () { logos.watch(root.backend.setDepositChannel(""), function () {}, function () {}); return true })()`);
  await until(app, "no channel", async () => (await onView(app, "root.backend.depositChannelId")) === "");
  await onView(app, `(function () { root.currentTab = "explorer"; return true })()`);
  await until(app, "the Explorer tab", async () =>
    (await app.inspector.send("findByProperty", { property: "objectName", value: "lezExplorerSource" })).matches?.length > 0);
}

test("explorer: a network without a channel has no source, and says so in words", async (app) => {
  await explorerOnCustom(app);
  await until(app, "the source", async () => (await onView(app, "root.backend.explorerSource")) === 3);
  expectEqual(await onView(app, "root.backend.explorerNetworkKey"), "custom", "the Explorer's network");
  expectEqual(await onView(app, "root.backend.explorerChannelId"), "", "the Explorer's channel");
  expectEqual(await onView(app, "root.backend.explorerSyncStatus.state"), 1, "the state code");
  expectEqual(await onView(app, "root.explorerWords.chip"), "Not available", "the chip");
  const line = await onView(app, "root.explorerWords.line");
  if (!/isn't available for Custom/.test(line)) throw new Error(`status line: ${line}`);
  expectEqual(await onExplorer(app, "root.sourceLine"), "Custom · not available", "the network and source line");
  expectEqual(await onExplorer(app, "root.connectionStatus"), "", "search, with nothing to read");
});

// The Home page's empty list used to word itself from a legacy state of its own: under "The
// Explorer isn't available for Custom yet…" it said "No sequencer running. Open Settings to
// configure and start it." It now takes describe()'s `empty`, which leaves the reason to the
// status bar.
test("explorer: the Home page's empty list never contradicts the status bar", async (app) => {
  await explorerOnCustom(app);
  await until(app, "the source", async () => (await onView(app, "root.backend.explorerSource")) === 3);
  const message = async () => evalOn(app, "objectName", "lezExplorerEmpty", "visible ? message : ''");
  await until(app, "the empty list", async () => (await message()) !== "");
  expectEqual(await message(), await onView(app, "root.explorerWords.empty"), "the empty list's words");
  expectEqual(await message(), "No blocks to show.", "the empty list on a network with no source");
  // Every state and node answer: no sequencer words and no reason of its own.
  const all = JSON.parse(await onView(app, `(function () {
      const out = []
      for (let state = 0; state < 10; ++state)
          for (let node = 0; node < 6; ++node)
              out.push(ExplorerStatus.describe({ state: state, node: node, startError: 1, nodeChainId: "devnet-x" }, 1, 0, "Testnet").empty)
      return JSON.stringify(out)
  })()`));
  expectEqual(all.length, 60, "the cases");
  for (const empty of all)
    if (!/^(No blocks to show\.|No blocks yet\.|Blocks appear here once the Explorer has caught up with the chain\. The first time takes a few minutes\.)$/.test(empty))
      throw new Error(`empty list: ${JSON.stringify(empty)}`);
  const words = (state, node, height = 0) =>
    onView(app, `ExplorerStatus.describe({ state: ${state}, node: ${node} }, 1, ${height}, "Testnet").empty`);
  expectEqual(await words(3, 0), "Blocks appear here once the Explorer has caught up with the chain. The first time takes a few minutes.", "syncing");
  expectEqual(await words(4, 0), "No blocks yet.", "up to date at no height");
  expectEqual(await words(4, 0, 12), "No blocks to show.", "up to date, the blocks not read yet");
  expectEqual(await words(5, 0), "No blocks to show.", "stalled");
  expectEqual(await words(6, 0), "No blocks to show.", "stopped");
  expectEqual(await words(3, 3), "No blocks to show.", "syncing with the node offline");
});

test("explorer: the node check asks the Blockchain app's module, and says when it isn't open", async (app) => {
  await explorerOnCustom(app);
  // A channel for this sequencer: the Explorer follows it through the Blockchain node.
  const channel = "01".repeat(32);
  await onView(app, `(function () { logos.watch(root.backend.setDepositChannel("${channel}"), function () {}, function () {}); return true })()`);
  await until(app, "the follower as the source", async () => (await onView(app, "root.backend.explorerSource")) === 1);
  // No Blockchain app runs in this test: blockchain_module isn't loaded, so the check says so.
  await until(app, "the node check's answer", async () => (await onView(app, "root.backend.explorerSyncStatus.node")) === 3, 60000);
  expectEqual(await onView(app, "root.explorerWords.chip"), "Node offline", "the chip");
  expectEqual(await onView(app, "root.explorerWords.title"), "The Blockchain app isn't open", "the status title");
  expectEqual(await onView(app, "root.explorerWords.nodeOffline"), true, "the open-the-Blockchain-app offer");
  // A node on another chain than the network's: said in words, with the chain it is on.
  const other = JSON.parse(await onView(app, `JSON.stringify(ExplorerStatus.describe({ state: 4, node: 4, nodeChainId: "devnet-x" }, 1, 5, "Testnet"))`));
  expectEqual(other.chip, "Other network", "the chip for another network");
  if (!/on chain devnet-x; this wallet is on Testnet/.test(other.line)) throw new Error(`other-network line: ${other.line}`);
  // A node still catching up: the follower waits for it, whatever it last said, and search is off.
  const behind = JSON.parse(await onView(app, `JSON.stringify(ExplorerStatus.describe({ state: 4, node: 5 }, 1, 5, "Testnet"))`));
  expectEqual(behind.chip, "Node catching up", "the chip while the node catches up");
  expectEqual(behind.title, "The Blockchain node is catching up", "the status title while the node catches up");
  expectEqual(behind.line, "The Explorer reads the chain once the node is online. Its progress is in the Blockchain app.", "the status line while the node catches up");
  expectEqual(behind.readable, false, "search while the node catches up");
  expectEqual(behind.nodeOffline, false, "no node-offline offer while the node catches up");
  // Settings while it catches up: the save waits for the node, the cache delete is refused.
  const reply = (action) => onView(app, `JSON.stringify(ExplorerStatus.settingsReplyText("${action}", "node_catching_up", 0))`);
  expectEqual(await reply("save"), JSON.stringify({ text: "Saved. The Explorer restarts with it once the Blockchain node is online.", isError: false }), "a save while the node catches up");
  expectEqual(await reply("reset_cache"), JSON.stringify({ text: "The Blockchain node is catching up. Delete the cache once it's online.", isError: true }), "a cache delete while the node catches up");
  // Back to no channel, so the follower stops and the other cases see no source.
  await onView(app, `(function () { logos.watch(root.backend.setDepositChannel(""), function () {}, function () {}); return true })()`);
  await until(app, "no source again", async () => (await onView(app, "root.backend.explorerSource")) === 3);
});

test("explorer: a page's answer arrives later, by signal, filed by its key", async (app) => {
  await explorerOnCustom(app);
  const r = JSON.parse(await onView(app, `(function () {
      explorerStore.load({ key: "block:5", type: "block", param: 5 }, false)
      return JSON.stringify(explorerStore.page)
  })()`));
  expectEqual(r.key, "block:5", "the page asked for");
  expectEqual(r.loaded, false, "loaded right after the call");
  await until(app, "the answer", async () => (await onView(app, "explorerStore.page.loaded")) === true, 20000);
  expectEqual(await onView(app, "JSON.stringify(explorerStore.page.value)"), "{}", "the block, with no source");
  // An account answers twice: its state and its transactions.
  await onView(app, `(function () {
      explorerStore.load({ key: "account:x", type: "account", param: "${"1".repeat(32)}" }, false); return true })()`);
  await until(app, "both answers", async () =>
    (await onView(app, "explorerStore.page.loaded && explorerStore.page.txsLoaded")) === true, 20000);
});

test("explorer: an answer to an earlier request, or another page, is dropped", async (app) => {
  await explorerOnCustom(app);
  const r = JSON.parse(await onView(app, `(function () {
      const page = { key: "block:5", type: "block", param: 5 }
      explorerStore.load(page, false)
      const first = explorerStore.page.requestKey
      explorerStore.load(page, true)      // asked again while the first is out
      const second = explorerStore.page.requestKey
      explorerStore.pageLoaded(second, "value", { blockId: 5, hash: "new" })
      explorerStore.pageLoaded(first, "value", { blockId: 5, hash: "old" })   // arrives late
      explorerStore.pageLoaded("block:6#" + explorerStore.requests, "value", { blockId: 6 })
      return JSON.stringify({ first: first, second: second, value: explorerStore.page.value })
  })()`));
  if (r.first === r.second) throw new Error(`one request key for two requests: ${r.first}`);
  expectEqual(r.value.hash, "new", "the page after a late answer");
  expectEqual(r.value.blockId, 5, "the page after another page's answer");
});

test("explorer: only the latest search is applied, and not after Home", async (app) => {
  await explorerOnCustom(app);
  const r = JSON.parse(await onExplorer(app, `(function () {
      root.goHome()
      d.search("111")
      const t1 = d.pendingSearch.ticket
      d.search("222")
      const t2 = d.pendingSearch.ticket
      root.searchAnswered(t1, "111", { blocks: [{ blockId: 111 }] })   // the earlier query, late
      const afterStale = d.current.key
      root.searchAnswered(t2, "222", { blocks: [{ blockId: 222 }] })
      const afterLatest = d.current.key
      d.search("333")
      const t3 = d.pendingSearch.ticket
      root.goHome()                                                      // moved on meanwhile
      root.searchAnswered(t3, "333", { blocks: [{ blockId: 333 }] })
      return JSON.stringify({ afterStale: afterStale, afterLatest: afterLatest, afterHome: d.current.key,
                              tickets: [t1, t2, t3] })
  })()`));
  expectEqual(r.afterStale, "home", "the page after an earlier query's answer");
  expectEqual(r.afterLatest, "block:222", "the page after the latest query's answer");
  expectEqual(r.afterHome, "home", "the page after Home, when the answer came");
  if (!(r.tickets[0] < r.tickets[1] && r.tickets[1] < r.tickets[2])) throw new Error(`tickets: ${r.tickets}`);
});

test("explorer: a real search is answered once, with nothing on a network with no source", async (app) => {
  await explorerOnCustom(app);
  await onExplorer(app, `(function () { root.goHome(); d.search("42"); return true })()`);
  await until(app, "the answer", async () => (await onExplorer(app, "d.pendingSearch === null")) === true, 20000);
  expectEqual(await onExplorer(app, "d.current.key"), "search:42", "the results page");
  expectEqual(await onExplorer(app, "d.current.param.blocks.length"), 0, "blocks found");
});

await run();
