import assert from "node:assert/strict";
import { mkdtemp, writeFile, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { Script, runInNewContext } from "node:vm";
import { loadPayload, verifySession, removeFromSession } from "../scripts/injector.mjs";

// Exercise the actual assembly code without launching Codex or opening a port.
const dir = await mkdtemp(join(tmpdir(), "skin-composer-"));
try {
  await writeFile(join(dir, "settings.json"), '\uFEFF{"mimeType":"image/png"}');
  await writeFile(join(dir, "artwork.bin"), "fixture");
  const payload = await loadPayload(dir);
  assert.doesNotMatch(payload, /__SKIN_\w+__/);
  assert.match(payload, /data:image\/png;base64,Zml4dHVyZQ==/);
  assert.match(payload, /installComposer/);
  new Script(payload);
} finally {
  await rm(dir, { recursive: true, force: true });
}

const version = "2.0.0";
const fx = {
  dataset: { mikuFx: version }, pointerEvents: "none", clientWidth: 736, clientHeight: 98,
  getAttribute: name => name === "aria-hidden" ? "true" : null,
};
let layers = [fx];
const surface = {
  clientWidth: 736, clientHeight: 98,
  querySelector: () => ({ closest: () => surface }),
  querySelectorAll: () => layers,
  getBoundingClientRect: () => ({ x: 0, y: 0, width: 736, height: 98 }),
};
const state = { version, composer: { version }, cleanup() { layers = []; return true; } };
const document = {
  documentElement: { classList: { contains: () => true }, scrollWidth: 960, clientWidth: 960 },
  getElementById: () => ({ pointerEvents: "none" }),
  querySelector: () => surface,
  querySelectorAll: () => [{ ...surface, clientWidth: 0 }, surface],
};
const session = {
  evaluate: code => runInNewContext(code, {
    document, window: { __CODEX_ONE_CLICK_SKIN_STATE__: state },
    innerWidth: 960, innerHeight: 720, getComputedStyle: el => el,
  }),
};
assert.equal((await verifySession(session)).pass, true);
layers = [fx, fx];
assert.equal((await verifySession(session)).pass, false);
layers = [{ ...fx, pointerEvents: "auto" }];
assert.equal((await verifySession(session)).pass, false);
assert.equal(await removeFromSession(session), true);
assert.equal((await verifySession(session)).pass, false);
console.log("Composer payload and readiness tests passed.");
