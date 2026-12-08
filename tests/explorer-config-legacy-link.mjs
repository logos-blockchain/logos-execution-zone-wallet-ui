// The old Explorer config path is a symlink to a file outside the old backend's folder: the
// backend neither copies nor follows it, and starts on its default config. Run with
// `nix run .#ui-tests`.
import { mkdirSync, mkdtempSync, readdirSync, readFileSync, statSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";

const MARKER = "http://localhost:18998";
const dataHome = mkdtempSync(join(tmpdir(), "lez-explorer-link-"));
process.env.XDG_DATA_HOME = dataHome;
const outside = join(mkdtempSync(join(tmpdir(), "lez-explorer-outside-")), "config.json");
writeFileSync(outside, JSON.stringify({ bedrock_config: { node_url: MARKER, channel_id: "04".repeat(32) } }));
mkdirSync(join(dataHome, "Logos", "ui-host"), { recursive: true });
symlinkSync(outside, join(dataHome, "Logos", "ui-host", "sequencer_config.json"));

const root = process.env.LOGOS_QT_MCP || new URL("../result-mcp", import.meta.url).pathname;
const { test, run } = await import(resolve(root, "test-framework/framework.mjs"));

async function onView(app, expression) {
  const match = ((await app.findByProperty("publicAccountModel")).matches ?? [])[0];
  if (!match) throw new Error("no view");
  const res = await app.inspector.send("evaluate", { objectId: match.id, expression });
  if (res.error) throw new Error(res.error);
  return res.result;
}

test("explorer config: a linked old config is not loaded", async (app) => {
  let v;
  await app.waitFor(async () => {
    v = await onView(app, "root.backend ? root.backend.explorerConfigText : ''");
    if (!v) throw new Error("no config yet");
  }, { timeout: 60000, interval: 500, description: "the Explorer's config" });
  if (v.includes(MARKER)) throw new Error("the linked file was loaded");
});

test("explorer config: nothing from the link reaches the data folder", async () => {
  const walk = (dir) => {
    for (const e of readdirSync(dir)) {
      const p = join(dir, e);
      if (statSync(p).isDirectory()) walk(p);
      else if (statSync(p).size < 1 << 20 && readFileSync(p, "utf8").includes(MARKER)) throw new Error(`${p} holds the linked file`);
    }
  };
  walk(join(process.env.BASECAMP_TEST_USER_DIR, "module_data"));
});

run();
