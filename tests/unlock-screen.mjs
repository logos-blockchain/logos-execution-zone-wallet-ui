// With a wallet saved here, the first screen asks for its password. Where the wallet file is stays
// off it: the path holds the computer's user name, often a real one, and this screen ends up in
// screenshots and screen shares. Run with `nix run .#ui-tests`, on Linux: macOS keeps the app's
// settings elsewhere, so the saved wallet set up here isn't found there.
import { mkdirSync, mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";

// Set before the app starts: the app inherits this environment. A wallet is offered as soon as both
// of its files are there, so they needn't be a real one.
const USER = "ada-lovelace";
const scratch = mkdtempSync(join(tmpdir(), "lez-unlock-"));
const wallet = join(scratch, "home", USER, "wallet");
mkdirSync(wallet, { recursive: true });
const configPath = join(wallet, "config.json");
const storagePath = join(wallet, "storage.json");
writeFileSync(configPath, "{}");
writeFileSync(storagePath, "{}");
process.env.XDG_CONFIG_HOME = join(scratch, "config");
mkdirSync(join(scratch, "config", "Logos"), { recursive: true });
writeFileSync(join(scratch, "config", "Logos", "ExecutionZoneWalletUI.conf"),
              `[General]\nconfigPath=${configPath}\nstoragePath=${storagePath}\n`);

const root = process.env.LOGOS_QT_MCP || new URL("../result-mcp", import.meta.url).pathname;
const { test, run } = await import(resolve(root, "test-framework/framework.mjs"));

async function evalOn(app, objectName, expression) {
  const match = ((await app.findByProperty("objectName", objectName)).matches ?? [])[0];
  if (!match) throw new Error(`no ${objectName}`);
  const res = await app.inspector.send("evaluate", { objectId: match.id, expression });
  if (res.error) throw new Error(`${objectName}: ${res.error}`);
  return res.result;
}
const view = (app, e) => evalOn(app, "lezWalletRoot", e);

// Every text a person can see in the view: labels, buttons, fields and their placeholders.
const VISIBLE_TEXTS = `(function () {
  var out = [];
  function walk(it) {
    if (!it || !it.visible || it.opacity === 0) return;
    ["text", "placeholderText"].forEach(function (p) {
      if (typeof it[p] === "string" && it[p] !== "" && out.indexOf(it[p]) < 0) out.push(it[p]);
    });
    for (var i = 0; i < it.children.length; i++) walk(it.children[i]);
  }
  walk(root);
  return JSON.stringify(out);
})()`;

test("unlock screen: a saved wallet's password is asked for", async (app) => {
  await app.waitFor(async () => {
    if (await view(app, "root.ready && root.backend.isStartupResolved") !== true) throw new Error("not yet");
    if (await evalOn(app, "lezUnlockCard", "visible") !== true) throw new Error("no unlock card");
  }, { timeout: 60000, interval: 500, description: "the unlock screen" });
  const saved = await view(app, "root.backend.storagePath");
  if (saved !== storagePath) throw new Error(`the saved wallet: ${saved}`);
});

test("unlock screen: neither the wallet file's path nor the user name in it is shown", async (app) => {
  const texts = JSON.parse(await view(app, VISIBLE_TEXTS));
  if (!texts.includes("Unlock")) throw new Error(`not the unlock screen: ${JSON.stringify(texts)}`);
  const shown = texts.filter((t) => t.includes(USER) || t.includes("storage.json"));
  if (shown.length) throw new Error(`shown: ${shown.join(" | ")}`);
});

run();
