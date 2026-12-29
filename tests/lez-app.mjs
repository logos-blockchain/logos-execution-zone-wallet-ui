// The LEZ app's own flows, driven through its views: the deposit channel, Settings, the Send
// form's From pick and fee retry, account creation and the account page. Run with `nix run .#ui-tests`.
//
// The run opens a wallet on a sequencer nothing answers at (127.0.0.1:3999): it is a
// "custom" network, so it has no deposit channel until one is set, and every chain call
// fails, which is what the refusal and retry cases need. The testnet path (the channel
// from metadata.json) is covered by doctests/wallet-ui-receive-deposit.test.yaml.
//
// The app keeps settings in QSettings (XDG_CONFIG_HOME): run it with HOME and the XDG
// directories pointed at a scratch folder.
import { resolve } from "node:path";

const root = process.env.LOGOS_QT_MCP || new URL("../result-mcp", import.meta.url).pathname;
const { test, run } = await import(resolve(root, "test-framework/framework.mjs"));

const SEQUENCER = "http://127.0.0.1:3999";
const CHANNEL = "01".repeat(32);

// Evaluated in the context of the object found, so that file's ids resolve. The top
// view sets no objectName: it is found by a property only it has (tabKeys).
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
// The AppView instance, evaluated where the top view declares it: `appView` and the top
// view's ids resolve there.
const onAppView = (app, expression) => evalOn(app, "openAccountId", undefined, expression);

function expectEqual(actual, expected, what) {
  if (actual !== expected) throw new Error(`${what}: expected ${JSON.stringify(expected)}, got ${JSON.stringify(actual)}`);
}

async function until(app, what, fn, timeout = 60000) {
  await app.waitFor(async () => { if (!(await fn())) throw new Error(`not yet: ${what}`); },
                    { timeout, interval: 500, description: what });
}

// A wallet open on SEQUENCER, made once per run.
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
  // Opened behind the welcome screen's back: show the app, as its own create flow does.
  await onView(app, "(function () { d.updateStack(d.isWalletOpen); return true })()");
  await until(app, "the app's pages", async () => (await app.findByProperty("openAccountId")).matches?.length > 0);
  await until(app, "the network key", async () => (await onView(app, "root.networkKey")) === "custom");
}

// The first public account's id (hex), once the list has one.
async function firstPublicAccount(app) {
  await onView(app, `root.currentTab = "send"`);
  let id = "";
  await until(app, "a public account", async () => {
    id = await onNamed(app, "lezSendFrom", "fromCombo.count > 0 ? String(fromCombo.valueAt(0)) : ''");
    return /^[0-9a-f]{64}$/.test(id);
  });
  return id;
}

test("onboarding: a new wallet's recovery phrase stays full screen until it is acknowledged", async (app) => {
  await until(app, "the view and its backend", async () =>
    (await onView(app, "root.backend !== null && root.backend.isStartupResolved")) === true);
  if ((await onView(app, "d.isWalletOpen")) === true) return; // made by an earlier run: nothing to see
  await onView(app, `(function () {
      logos.watch(root.backend.createNew("ui-test-passphrase", "${SEQUENCER}", ""), function () {}, function () {})
      return true
  })()`);
  await until(app, "the wallet to open", async () => (await onView(app, "d.isWalletOpen")) === true, 120000);
  // Open, but the way in (where the phrase is shown) is still on screen: no frame, no app tabs.
  const before = JSON.parse(await onView(app, `JSON.stringify({ frame: root.frameShown, tabs: root.tabKeys })`));
  expectEqual(before.frame, false, "the frame before the phrase is acknowledged");
  expectEqual(before.tabs.join(","), "wallet,explorer", "the tabs before the phrase is acknowledged");
  await onView(app, "(function () { d.updateStack(d.isWalletOpen); return true })()");
  const after = JSON.parse(await onView(app, `JSON.stringify({ frame: root.frameShown, tab: root.currentTab })`));
  expectEqual(after.frame, true, "the frame once the app is shown");
  expectEqual(after.tab, "balance", "the tab once the app is shown");
});

test("networks: a custom sequencer has no deposit channel, and sync says why in words", async (app) => {
  await walletOpen(app);
  expectEqual(await onView(app, "root.backend.depositChannelId"), "", "the deposit channel");
  await until(app, "the unreachable sequencer to be reported", async () =>
    (await onView(app, "root.backend.syncProblem")) === 1);
  const words = await onView(app, "root.syncProblemShown");
  if (!words.includes(`Can't reach the sequencer at ${SEQUENCER}`)) throw new Error(`sync problem: ${words}`);
});

// The deposit intent's refusal without a channel, and what blockchain.bridge carries once one is
// set, are asked through intents_module: tests/intents.mjs.
test("bridge: without a channel there is no deposit target", async (app) => {
  await walletOpen(app);
  const account = await firstPublicAccount(app);
  await onView(app, `(function () { bridgeIn.request("${account}", "Savings"); return true })()`);
  await until(app, "the no-target note", async () =>
    /Couldn't read this account's key or the deposit channel yet/.test(await onView(app, "bridgeIn.note")), 10000);
  expectEqual(await onView(app, "bridgeIn.noteIsError"), true, "the note is an error");
});

test("settings: a malformed channel can't be saved; a valid one is kept and used", async (app) => {
  await walletOpen(app);
  await onView(app, `root.currentTab = "settings"`);
  await onNamed(app, "lezSettingsChannelField", `channelField.text = "not-a-channel"`);
  expectEqual(await onNamed(app, "lezSettingsChannelSave", "enabled"), false, "Save with a malformed channel");
  await onNamed(app, "lezSettingsChannelField", `channelField.text = "${CHANNEL.toUpperCase()}"`);
  expectEqual(await onNamed(app, "lezSettingsChannelSave", "enabled"), true, "Save with a valid channel");
  await onNamed(app, "lezSettingsChannelField", "root.depositChannelSaveRequested(d.typed)");
  await until(app, "the saved channel", async () => (await onView(app, "root.backend.depositChannelId")) === CHANNEL);
  await until(app, "the Saved line", async () => (await onNamed(app, "lezSettingsChannelSaved", "visible")) === true);
  const help = await onNamed(app, "lezSettingsChannel", "help");
  if (/off until it is set/.test(help)) throw new Error(`help still says the channel is unset: ${help}`);
  await onNamed(app, "lezSettingsChannelField", `channelField.text = "${"ab".repeat(32)}"`);
  expectEqual(await onNamed(app, "lezSettingsChannelSaved", "visible"), false, "Saved after editing again");
  await onNamed(app, "lezSettingsChannelField", `channelField.text = "${CHANNEL}"`);
});

test("send: a failed fee estimate is tried again on the refresh timer", async (app) => {
  await walletOpen(app);
  await onView(app, `root.currentTab = "send"`);
  await firstPublicAccount(app);
  // Any well-formed public address: the dry run fails at the unreachable sequencer.
  await onNamed(app, "lezSendTo", `toField.text = "${"1".repeat(32)}"`);
  await onNamed(app, "lezSendAmount", `amountField.text = "1"`);
  await until(app, "the estimate to fail", async () => (await onNamed(app, "lezSendFeeBlock", "d.estimateFailed")) === true, 90000);
  expectEqual(await onNamed(app, "lezSendFeeBlock", "feeRefreshTimer.running"), true, "the refresh after a failure");
  expectEqual(await onNamed(app, "lezSendButton", "enabled"), false, "Send without a clean estimate");
});

test("accounts: a new public account appears and Creating… clears; a failed one says so", async (app) => {
  await walletOpen(app);
  await onView(app, `root.currentTab = "balance"`);
  const before = await onView(app, "d.countOf(root.publicAccountModel)");
  await onAppView(app, "appView.createPublicAccountRequested()");
  expectEqual(await onView(app, "d.creatingPublicAccount"), true, "Creating… after the press");
  await until(app, "the new account", async () =>
    (await onView(app, "d.countOf(root.publicAccountModel)")) > before && (await onView(app, "d.creatingPublicAccount")) === false);
  // lez_core's "" for a create it couldn't make.
  const r = JSON.parse(await onView(app, `(function () {
      d.creatingPublicAccount = true
      d.createFailed(true, "")
      return JSON.stringify({ creating: d.creatingPublicAccount, notice: d.noticeMessage })
  })()`));
  expectEqual(r.creating, false, "Creating… after a failure");
  if (!/Couldn't create a public account/.test(r.notice)) throw new Error(`no failure shown: ${r.notice}`);
});

test("accounts: the account page's way back is a small \"All accounts\" row, not a title", async (app) => {
  await walletOpen(app);
  const account = await firstPublicAccount(app);
  await onAppView(app, `(function () { root.currentTab = "balance"; appView.openAccountId = "${account}"; return true })()`);
  await until(app, "the account page", async () => (await onNamed(app, "lezAccountPage", "visible")) === true);
  // The first text under the way back: what it reads and how big.
  const back = JSON.parse(await onNamed(app, "lezAccountBack", `(function () {
      var label = null;
      function walk(items) {
          for (var i = 0; i < items.length && !label; i++) {
              var it = items[i];
              if (it.visible && typeof it.text === "string" && it.text.length > 0 && it.font) label = it;
              else walk(it.children);
          }
      }
      walk(children);
      return JSON.stringify({ text: label ? label.text : null, pixelSize: label ? label.font.pixelSize : null,
                              height: height, width: width, columnWidth: parent.width,
                              primaryText: Theme.typography.primaryText, pageTitleText: Theme.typography.pageTitleText });
  })()`));
  expectEqual(back.text, "All accounts", "the way back's text");
  expectEqual(back.pixelSize, back.primaryText, `the way back's size (pageTitleText is ${back.pageTitleText})`);
  if (!(back.height >= 44)) throw new Error(`the way back is ${back.height} px high, under a 44 px tap target`);
  if (!(back.width < back.columnWidth)) throw new Error(`the way back spans the column (${back.width} of ${back.columnWidth}): a tap beside it counts`);
  await onNamed(app, "lezAccountBack", "clicked()");
  await until(app, "the list again", async () => (await onAppView(app, "appView.openAccountId")) === "");
});

// The texts under an item that say when a deposit arrives, each once, joined by newlines.
const textsUnder = (item) => `(function () {
  var out = [];
  function walk(it) {
    if (!it) return;
    if (typeof it.text === "string" && /arrive/i.test(it.text) && out.indexOf(it.text) < 0) out.push(it.text);
    for (var i = 0; i < it.children.length; i++) walk(it.children[i]);
  }
  walk(${item});
  return out.join("\\n");
})()`;

// LEZ credits a deposit once it sees it in a block, before L1 finality: the wait is minutes,
// and the 10 hours is when the deposit is final.
function saysMinutesThenFinal(texts, where) {
  if (!/within minutes/.test(texts)) throw new Error(`${where} doesn't say "within minutes": ${texts}`);
  if (!/final on the Logos Blockchain after about 10 hours/.test(texts))
    throw new Error(`${where} doesn't say when the deposit is final: ${texts}`);
  if (/several hours|about 10 hours\. Bridged tokens are credited only/.test(texts))
    throw new Error(`${where} still says the deposit takes hours: ${texts}`);
}

test("bridge: L1 → LEZ says LEZ usually credits a deposit within minutes", async (app) => {
  await walletOpen(app);
  await onView(app, `root.currentTab = "bridge"`);
  await onNamed(app, "lezBridgeDirection", "currentIndex = 1");
  await until(app, "the L1 → LEZ panel", async () => (await onNamed(app, "lezBridgeDeposit", "visible")) === true, 10000);
  saysMinutesThenFinal(await onNamed(app, "lezBridgeDeposit", textsUnder("root")), "L1 → LEZ");
});

test("bridge: the deposit account dialog says deposits usually arrive within minutes", async (app) => {
  await walletOpen(app);
  saysMinutesThenFinal(await onView(app, textsUnder("receiveDepositDialog.contentItem")), "the deposit account dialog");
});

// A private send can pay its fee inside the proof from another of the wallet's private
// accounts (lez_core reports it as fee.payer, Base58): the form names that account, and the
// From account's numbers count only the amount. Estimates are answered here, in the same
// evaluation, so the unreachable sequencer's own answers can't overwrite them.
test("send: a fee paid from another private account is named, and From loses only the amount", async (app) => {
  await walletOpen(app);
  await onView(app, `root.currentTab = "send"`);
  const A = "aa".repeat(32), P = "cc".repeat(32);
  // The Shielded form from a public account A (0.100990864) to private keys, 0.001.
  const setUp = `
      transferTypeBar.currentIndex = 2
      fromCombo.model = Qt.createQmlObject('import QtQuick; ListModel { ListElement { accountId: "${A}"; name: "A"; balance: "100990864" } }', fromCombo)
      fromCombo.currentIndex = 0
      root.privateAccountModel = Qt.createQmlObject('import QtQuick; ListModel { ListElement { accountId: "${P}"; name: "Savings"; balance: "359481564" } }', root)
      toField.text = '{"nullifier_public_key":"ab","viewing_public_key":"cd"}'
      amountField.text = "0.001"`;
  const report = (payerHex, kind) => `({ is_dry_run: true,
      dry_run: { fee_at_head: "5181024", reserve_at_head: "0" },
      fee: { kind: "${kind}", payer: Base58.encode("${payerHex}"), reserve: "6000000", tip: "0" } })`;
  // The lines by objectName, so a line that doesn't exist reads as hidden and empty.
  const read = `(function () {
      function named(it, name) {
          if (!it) return null
          if (it.objectName === name) return it
          for (var i = 0; i < it.children.length; i++) { var f = named(it.children[i], name); if (f) return f }
          return null
      }
      var payer = named(root, "lezSendFeePayerLine"), total = named(root, "lezSendTotalLine")
      return JSON.stringify({ payerShown: !!payer && payer.visible, payer: payer ? payer.text : "",
                              total: total ? total.text : "", cantCover: d.cantCover, sendable: d.sendableLepta })
  })()`;

  // Another private account pays.
  const other = JSON.parse(await onNamed(app, "lezSendFeeBlock", `(function () {
      ${setUp}
      d.estimate = ${report(P, "private")}; d.estimating = false
      return ${read}
  })()`));
  if (!/^Balance after ≈ 0\.099990864\b/.test(other.total)) throw new Error(`From's balance after (amount only): ${other.total}`);
  expectEqual(other.sendable, "100990864", "what From can send");
  expectEqual(other.cantCover, false, "can't cover");
  expectEqual(other.payerShown, true, "the payer line when another account pays");
  if (!/Savings \(private\)/.test(other.payer)) throw new Error(`payer not named: ${other.payer}`);

  // Max: the whole balance when another account pays (its estimate answered here).
  const max = await onNamed(app, "lezSendFeeBlock", `(function () {
      root.fillMax()
      root.feeEstimated(d.lastTicket, { ok: true, report: ${report(P, "private")} })
      return amountField.text
  })()`);
  expectEqual(max.replace(/[.,]/, "."), "0.100990864", "Max when another account pays");

  // From pays: no payer line, and Total and Balance after count the fee.
  const self = JSON.parse(await onNamed(app, "lezSendFeeBlock", `(function () {
      ${setUp}
      d.estimate = ${report(A, "private")}; d.estimating = false
      return ${read}
  })()`));
  expectEqual(self.payerShown, false, "the payer line when From pays");
  if (!/^Total ≈ 0\.006181024\b.* · Balance after ≈ 0\.09480984\b/.test(self.total))
    throw new Error(`Total and Balance after when From pays: ${self.total}`);
  await onNamed(app, "lezSendFeeBlock", `(function () { d.estimate = null; toField.text = ""; amountField.text = ""; return true })()`);
});

// Last: it replaces the From list with a test model.
test("send: From is picked by balance once, and never moved after", async (app) => {
  await walletOpen(app);
  const A = "aa".repeat(32), B = "bb".repeat(32);
  const model = `Qt.createQmlObject('import QtQuick; ListModel { ListElement { accountId: "${A}"; name: "A"; balance: "" } ListElement { accountId: "${B}"; name: "B"; balance: "" } }', fromCombo)`;
  // Balances arrive: the larger one is picked, once.
  await onNamed(app, "lezSendFeeBlock", `(function () {
      toField.text = ""; amountField.text = ""
      fromCombo.model = ${model}
      fromCombo.model.setProperty(0, "balance", "5000")
      fromCombo.model.setProperty(1, "balance", "9000")
      return true
  })()`);
  await until(app, "the funded pick", async () => (await onNamed(app, "lezSendFeeBlock", "fromCombo.currentIndex")) === 1);
  // A later balance change makes A the largest: From stays on B.
  await onNamed(app, "lezSendFeeBlock", `fromCombo.model.setProperty(0, "balance", "90000")`);
  await new Promise((r) => setTimeout(r, 1000));
  expectEqual(await onNamed(app, "lezSendFeeBlock", "fromCombo.currentIndex"), 1, "From after a balance change");
  // A form that already has a recipient keeps the account shown, even before any balance.
  await onNamed(app, "lezSendFeeBlock", `(function () {
      toField.text = "someone"
      fromCombo.model = ${model}
      fromCombo.model.setProperty(1, "balance", "9000")
      return true
  })()`);
  await new Promise((r) => setTimeout(r, 1000));
  expectEqual(await onNamed(app, "lezSendFeeBlock", "fromCombo.currentIndex"), 0, "From with a recipient typed");
});

await run();
