((cssText, artDataUrl) => {
  const stateKey = "__CODEX_ONE_CLICK_SKIN_STATE__";
  const version = "2.0.0";
  const styleId = "codex-one-click-skin-style";
  const layerId = "codex-one-click-skin-layer";
  window.__CODEX_ONE_CLICK_SKIN_DISABLED__ = false;

  const previous = window[stateKey];
  previous?.observer?.disconnect();
  if (previous?.timer) clearInterval(previous.timer);
  if (previous?.scheduled) clearTimeout(previous.scheduled);
  // The injector inlines the same file used by the offline preview.
  __SKIN_COMPOSER_JS__
  const composer = window.__MIKU_COMPOSER_FX__;

  function ensure() {
    if (window.__CODEX_ONE_CLICK_SKIN_DISABLED__) return;
    const root = document.documentElement;
    if (!root || !document.body) return;

    root.classList.add("codex-one-click-skin");
    root.style.setProperty("--skin-art", `url("${artDataUrl}")`);

    let style = document.getElementById(styleId);
    if (!style) {
      style = document.createElement("style");
      style.id = styleId;
      (document.head || root).appendChild(style);
    }
    if (style.textContent !== cssText) style.textContent = cssText;
    if (style.disabled) style.disabled = false;
    style.dataset.version = version;

    const main = document.querySelector("main[data-app-shell-main-surface],main.main-surface") || document.querySelector("main");
    const homes = new Set(document.querySelectorAll('[role="main"]:has([data-testid="home-icon"],.heading-xl[data-feature="game-source"] > [class~="group/title"])'));
    const voices = new Set(document.querySelectorAll('[class~="group/realtime-voice-thread"]'));
    if (!voices.size) {
      const legacy = document.querySelector('[class*="realtime-voice-thread"]');
      if (legacy) voices.add(legacy);
    }

    document.querySelectorAll(".skin-home").forEach((node) => {
      if (!homes.has(node)) node.classList.remove("skin-home");
    });
    document.querySelectorAll(".skin-voice").forEach((node) => {
      if (!voices.has(node)) node.classList.remove("skin-voice");
    });
    homes.forEach(node => node.classList.add("skin-home"));
    voices.forEach(node => node.classList.add("skin-voice"));

    if (!main) return;
    let layer = document.getElementById(layerId);
    if (!layer || layer.parentElement !== document.body) {
      layer?.remove();
      layer = document.createElement("div");
      layer.id = layerId;
      layer.setAttribute("aria-hidden", "true");
      layer.innerHTML = '<div class="skin-art"></div><div class="skin-grid"></div><div class="skin-badge"><b>ONE CLICK SKIN</b><small>LOCAL · REVERSIBLE</small></div><div class="skin-sparkles"><i></i><i></i><i></i><i></i><i></i></div>';
      document.body.appendChild(layer);
    }

    const box = main.getBoundingClientRect();
    Object.assign(layer.style, {
      left: `${Math.round(box.left)}px`,
      top: `${Math.round(box.top)}px`,
      width: `${Math.round(box.width)}px`,
      height: `${Math.round(box.height)}px`,
    });
  }

  function cleanup() {
    composer?.cleanup();
    window.__CODEX_ONE_CLICK_SKIN_DISABLED__ = true;
    document.documentElement?.classList.remove("codex-one-click-skin");
    document.documentElement?.style.removeProperty("--skin-art");
    document.querySelectorAll(".skin-home, .skin-voice").forEach((node) =>
      node.classList.remove("skin-home", "skin-voice"));
    document.getElementById(styleId)?.remove();
    document.getElementById(layerId)?.remove();
    const state = window[stateKey];
    state?.observer?.disconnect();
    if (state?.timer) clearInterval(state.timer);
    if (state?.scheduled) clearTimeout(state.scheduled);
    delete window[stateKey];
    return true;
  }

  let scheduled = null;
  const schedule = () => {
    if (scheduled) clearTimeout(scheduled);
    scheduled = setTimeout(() => { scheduled = null; ensure(); }, 180);
    if (window[stateKey]) window[stateKey].scheduled = scheduled;
  };
  const observer = new MutationObserver(schedule);
  observer.observe(document.documentElement, { childList: true, subtree: true });
  const timer = setInterval(ensure, 5000);
  window[stateKey] = { cleanup, observer, timer, scheduled, version, composer };
  ensure();
  return { installed: true, version };
})(__SKIN_CSS_JSON__, __SKIN_ART_JSON__)
