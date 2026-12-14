// The LEZ app's own flows, driven through its views: the deposit channel and the
// deposit intent, Settings, the Send form's From pick and fee retry, account creation
// and the account page. Run with `nix run .#ui-tests`.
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
const COMMITMENT = "ab".repeat(32);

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

test("bridge: without a channel there is no deposit target, and the deposit intent is refused", async (app) => {
  await walletOpen(app);
  const account = await firstPublicAccount(app);
  expectEqual(await onView(app, `root.depositTargetOf("${account}", "${COMMITMENT}") === null`), true, "no deposit target");
  const r = JSON.parse(await onView(app, `(function () {
      receiveDeposit.receive("ui-test-refuse", "Test App")
      return JSON.stringify({ pending: receiveDeposit.requestId, dialog: receiveDepositDialog.opened,
                              notice: d.noticeMessage })
  })()`));
  expectEqual(r.pending, "", "the request left waiting");
  expectEqual(r.dialog, false, "the account dialog");
  if (!/Test App asked for an account to deposit into, but no deposit channel is set for Custom/.test(r.notice))
    throw new Error(`no refusal shown: ${r.notice}`);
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

test("bridge: with a channel, blockchain.bridge carries it and the account's name", async (app) => {
  await walletOpen(app);
  await until(app, "the channel from Settings", async () => (await onView(app, "root.backend.depositChannelId")) === CHANNEL);
  const account = await firstPublicAccount(app);
  const t = JSON.parse(await onView(app, `(function () {
      accountInfoStore.put("${account}", { commitment: "${COMMITMENT}" })
      return JSON.stringify(bridgeIn.targetFor("${account}", "Savings"))
  })()`));
  expectEqual(t.channel_id, CHANNEL, "the channel");
  expectEqual(t.label, "Savings", "the label");
  expectEqual(t.account_id_hex, account, "the account");
  expectEqual(t.deposit_code, await onView(app, `deposit.code("${COMMITMENT}")`), "the deposit code");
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

test("accounts: the account page's way back is the page header", async (app) => {
  await walletOpen(app);
  const account = await firstPublicAccount(app);
  await onAppView(app, `(function () { root.currentTab = "balance"; appView.openAccountId = "${account}"; return true })()`);
  await until(app, "the account page", async () => (await onNamed(app, "lezAccountPage", "visible")) === true);
  expectEqual(await onNamed(app, "lezAccountBack", "canGoBack"), true, "the header's back button");
  await onNamed(app, "lezAccountBack", "backRequested()");
  await until(app, "the list again", async () => (await onAppView(app, "appView.openAccountId")) === "");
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
