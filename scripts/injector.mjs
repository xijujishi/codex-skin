import fs from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, "..");

function parseArgs(argv) {
  const options = { port: 9335, mode: "watch", timeoutMs: 30000, screenshot: null };
  for (let index = 0; index < argv.length; index += 1) {
    const arg = argv[index];
    if (arg === "--port") options.port = Number(argv[++index]);
    else if (arg === "--watch") options.mode = "watch";
    else if (arg === "--once") options.mode = "once";
    else if (arg === "--verify") options.mode = "verify";
    else if (arg === "--remove") options.mode = "remove";
    else if (arg === "--timeout-ms") options.timeoutMs = Number(argv[++index]);
    else if (arg === "--screenshot") options.screenshot = path.resolve(argv[++index]);
    else throw new Error(`Unknown argument: ${arg}`);
  }
  if (!Number.isInteger(options.port) || options.port < 1024 || options.port > 65535) {
    throw new Error(`Invalid port: ${options.port}`);
  }
  return options;
}

class CdpSession {
  constructor(target) {
    this.target = target;
    this.socket = new WebSocket(target.webSocketDebuggerUrl);
    this.nextId = 1;
    this.pending = new Map();
    this.listeners = new Map();
    this.closed = false;
  }

  async open() {
    await new Promise((resolve, reject) => {
      this.socket.addEventListener("open", resolve, { once: true });
      this.socket.addEventListener("error", reject, { once: true });
    });
    this.socket.addEventListener("message", (event) => this.onMessage(event));
    this.socket.addEventListener("close", () => {
      this.closed = true;
      for (const waiter of this.pending.values()) waiter.reject(new Error("CDP socket closed"));
      this.pending.clear();
    });
    await this.send("Runtime.enable");
    await this.send("Page.enable");
    return this;
  }

  onMessage(event) {
    const message = JSON.parse(String(event.data));
    if (message.id) {
      const waiter = this.pending.get(message.id);
      if (!waiter) return;
      this.pending.delete(message.id);
      if (message.error) waiter.reject(new Error(message.error.message));
      else waiter.resolve(message.result);
      return;
    }
    for (const listener of this.listeners.get(message.method) ?? []) listener(message.params ?? {});
  }

  on(method, listener) {
    const listeners = this.listeners.get(method) ?? [];
    listeners.push(listener);
    this.listeners.set(method, listeners);
  }

  send(method, params = {}) {
    if (this.closed) return Promise.reject(new Error("CDP session is closed"));
    return new Promise((resolve, reject) => {
      const id = this.nextId++;
      this.pending.set(id, { resolve, reject });
      this.socket.send(JSON.stringify({ id, method, params }));
    });
  }

  async evaluate(expression) {
    const result = await this.send("Runtime.evaluate", {
      expression,
      awaitPromise: true,
      returnByValue: true,
      userGesture: false,
    });
    if (result.exceptionDetails) {
      const detail = result.exceptionDetails.exception?.description ?? result.exceptionDetails.text;
      throw new Error(`Renderer evaluation failed: ${detail}`);
    }
    return result.result?.value;
  }

  close() {
    if (!this.closed) this.socket.close();
    this.closed = true;
  }
}

async function waitForTargets(port, timeoutMs) {
  const deadline = Date.now() + timeoutMs;
  let lastError;
  while (Date.now() < deadline) {
    try {
      const response = await fetch(`http://127.0.0.1:${port}/json/list`, {
        signal: AbortSignal.timeout(1800), redirect: "error",
      });
      if (!response.ok) throw new Error(`HTTP ${response.status}`);
      const targets = await response.json();
      const pages = targets.filter((item) => {
        if (item.type !== "page" || !item.url?.startsWith("app://")) return false;
        try {
          return new URL(item.url).searchParams.get("initialRoute") !== "/avatar-overlay" &&
            new URL(item.webSocketDebuggerUrl).origin === `ws://127.0.0.1:${port}`;
        } catch { return false; }
      });
      if (pages.length) return pages;
    } catch (error) {
      lastError = error;
    }
    await new Promise((resolve) => setTimeout(resolve, 350));
  }
  throw new Error(`No Codex renderer target on 127.0.0.1:${port}: ${lastError?.message ?? "timed out"}`);
}

async function loadPayload(runtimeRoot = process.env.CODEX_SKIN_RUNTIME) {
  if (!runtimeRoot) throw new Error("CODEX_SKIN_RUNTIME is not set");
  const [css, template, composer, settingsText, artwork] = await Promise.all([
    fs.readFile(path.join(root, "assets", "skin.css"), "utf8"),
    fs.readFile(path.join(root, "assets", "renderer-inject.js"), "utf8"),
    fs.readFile(path.join(root, "assets", "composer.js"), "utf8"),
    fs.readFile(path.join(runtimeRoot, "settings.json"), "utf8"),
    fs.readFile(path.join(runtimeRoot, "artwork.bin")),
  ]);
  const settings = JSON.parse(settingsText.replace(/^\uFEFF/, ""));
  const artDataUrl = `data:${settings.mimeType};base64,${artwork.toString("base64")}`;
  return template
    .replace("__SKIN_COMPOSER_JS__", () => composer)
    .replace("__SKIN_CSS_JSON__", () => JSON.stringify(css))
    .replace("__SKIN_ART_JSON__", () => JSON.stringify(artDataUrl));
}

async function removeFromSession(session) {
  return session.evaluate(`(() => {
    window.__CODEX_ONE_CLICK_SKIN_DISABLED__ = true;
    const state = window.__CODEX_ONE_CLICK_SKIN_STATE__;
    if (state?.cleanup) return state.cleanup();
    window.__MIKU_COMPOSER_FX__?.cleanup?.();
    document.documentElement?.classList.remove('codex-one-click-skin');
    document.documentElement?.style.removeProperty('--skin-art');
    document.getElementById('codex-one-click-skin-style')?.remove();
    document.getElementById('codex-one-click-skin-layer')?.remove();
    document.querySelectorAll('.skin-home, .skin-voice').forEach((node) =>
      node.classList.remove('skin-home', 'skin-voice'));
    return true;
  })()`);
}

async function verifySession(session) {
  return session.evaluate(`(() => {
    const box = (node) => {
      if (!node) return null;
      const value = node.getBoundingClientRect();
      return { x: Math.round(value.x), y: Math.round(value.y), width: Math.round(value.width), height: Math.round(value.height) };
    };
    const layer = document.getElementById('codex-one-click-skin-layer');
    const state = window.__CODEX_ONE_CLICK_SKIN_STATE__;
    const visible = el => el.clientWidth > 0 && el.clientHeight > 0 && getComputedStyle(el).visibility !== 'hidden';
    const selector = '.composer-surface-chrome, [data-composer-surface], [data-composer-layout][data-composer-surface-variant]';
    const surfaces = [...document.querySelectorAll(selector)].filter(el => {
      const editor = el.querySelector('[data-codex-composer], .ProseMirror, [contenteditable="true"][role="textbox"], textarea');
      return visible(el) && editor?.closest(selector) === el;
    });
    const fxReady = surfaces.length > 0 && surfaces.every(el => {
      const layers = el.querySelectorAll(':scope > canvas[data-miku-fx]');
      const fx = layers[0];
      return layers.length === 1 && fx.dataset.mikuFx === state?.version &&
        getComputedStyle(fx).pointerEvents === 'none' && fx.getAttribute('aria-hidden') === 'true' &&
        fx.clientWidth > 0 && fx.clientHeight > 0;
    });
    const result = {
      installed: document.documentElement.classList.contains('codex-one-click-skin'),
      version: state?.version ?? null,
      mainWindow: Boolean(document.querySelector('main')),
      stylePresent: Boolean(document.getElementById('codex-one-click-skin-style')),
      layerPresent: Boolean(layer),
      layerPointerEvents: layer ? getComputedStyle(layer).pointerEvents : null,
      composer: box(surfaces[0]),
      composerEffects: fxReady && state?.composer?.version === '2.0.0',
      sidebar: box(document.querySelector('aside.app-shell-left-panel')),
      viewport: { width: innerWidth, height: innerHeight },
      overflow: document.documentElement.scrollWidth > document.documentElement.clientWidth,
    };
    result.pass = result.installed && result.version === '2.0.0' && result.stylePresent &&
      result.layerPresent && result.layerPointerEvents === 'none' && result.composerEffects &&
      Boolean(result.sidebar) && !result.overflow;
    return result;
  })()`);
}

async function capture(session, outputPath) {
  await fs.mkdir(path.dirname(outputPath), { recursive: true });
  const result = await session.send("Page.captureScreenshot", {
    format: "png",
    fromSurface: true,
    captureBeyondViewport: false,
  });
  await fs.writeFile(outputPath, Buffer.from(result.data, "base64"));
}

async function runOneShot(options) {
  const targets = await waitForTargets(options.port, options.timeoutMs);
  const payload = options.mode === "once" ? await loadPayload() : null;
  const results = [];
  for (const target of targets) {
    const session = await new CdpSession(target).open();
    try {
      if (options.mode === "remove") await removeFromSession(session);
      else if (options.mode === "once") await session.evaluate(payload);
      if (options.mode === "once") await new Promise((resolve) => setTimeout(resolve, 700));
      const result = options.mode === "remove"
        ? await session.evaluate("!document.documentElement.classList.contains('codex-one-click-skin')")
        : await verifySession(session);
      results.push({ targetId: target.id, result });
      if (options.screenshot) await capture(session, options.screenshot);
    } finally {
      session.close();
    }
  }
  console.log(JSON.stringify({ mode: options.mode, port: options.port, targets: results }, null, 2));
  if (options.mode === "verify") {
    const windows = results.filter(item => item.result.mainWindow);
    if (!windows.length || windows.some(item => !item.result.pass)) process.exitCode = 2;
  }
}

async function runWatch(options) {
  const payload = await loadPayload();
  const sessions = new Map();
  let stopping = false;
  const stop = () => { stopping = true; };
  process.on("SIGINT", stop);
  process.on("SIGTERM", stop);

  while (!stopping) {
    let targets = [];
    try {
      targets = await waitForTargets(options.port, 2000);
    } catch (error) {
      console.error(`[codex-skin] ${new Date().toISOString()} ${error.message}`);
      await new Promise((resolve) => setTimeout(resolve, 1000));
      continue;
    }

    const activeIds = new Set(targets.map((target) => target.id));
    for (const [id, session] of sessions) {
      if (!activeIds.has(id) || session.closed) {
        session.close();
        sessions.delete(id);
      }
    }

    for (const target of targets) {
      if (sessions.has(target.id)) continue;
      try {
        const session = await new CdpSession(target).open();
        session.on("Page.loadEventFired", () => {
          setTimeout(() => session.evaluate(payload).catch((error) => {
            console.error(`[codex-skin] reinject failed: ${error.message}`);
          }), 250);
        });
        await session.evaluate(payload);
        sessions.set(target.id, session);
        console.log(`[codex-skin] injected target ${target.id}`);
      } catch (error) {
        console.error(`[codex-skin] inject failed for ${target.id}: ${error.message}`);
      }
    }
    await new Promise((resolve) => setTimeout(resolve, 900));
  }

  for (const session of sessions.values()) session.close();
}

export { loadPayload, verifySession, removeFromSession };

if (process.argv[1] && path.relative(fileURLToPath(import.meta.url), path.resolve(process.argv[1])) === "") {
  const options = parseArgs(process.argv.slice(2));
  if (options.mode === "watch") await runWatch(options);
  else await runOneShot(options);
}
