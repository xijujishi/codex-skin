((cssText, artDataUrl) => {
  const stateKey = "__CODEX_ONE_CLICK_SKIN_STATE__";
  const styleId = "codex-one-click-skin-style";
  const layerId = "codex-one-click-skin-layer";
  window.__CODEX_ONE_CLICK_SKIN_DISABLED__ = false;

  const previous = window[stateKey];
  previous?.observer?.disconnect();
  if (previous?.timer) clearInterval(previous.timer);
  if (previous?.scheduled) clearTimeout(previous.scheduled);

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
    style.dataset.version = "0.1.0";

    const main = document.querySelector("main.main-surface") || document.querySelector("main");
    const home = document.querySelector('[role="main"]:has([data-testid="home-icon"])');
    const voice = document.querySelector('[class*="realtime-voice-thread"]');

    document.querySelectorAll(".skin-home").forEach((node) => {
      if (node !== home) node.classList.remove("skin-home");
    });
    document.querySelectorAll(".skin-voice").forEach((node) => {
      if (node !== voice) node.classList.remove("skin-voice");
    });
    home?.classList.add("skin-home");
    voice?.classList.add("skin-voice");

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
  window[stateKey] = { cleanup, observer, timer, scheduled, version: "0.1.0" };
  ensure();
  return { installed: true, version: "0.1.0" };
})(__SKIN_CSS_JSON__, __SKIN_ART_JSON__)
