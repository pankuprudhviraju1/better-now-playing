(() => {
  "use strict";

  // Installation may overlap document_idle on a recently opened player.
  if (globalThis.betterNowPlayingAttached?.()) return;
  globalThis.betterNowPlayingAttached = () => !!chrome.runtime?.id;

  const music = location.hostname === "music.youtube.com";
  const query = selector => document.querySelector(selector);
  const text = node => node?.textContent?.trim().replace(/\s+/g, " ").slice(0, 500) || "";
  let port, media, loopObserver, artwork, track, token, lastState;
  let activity = 0, lastTime = 0, attempts = 0;
  let waiting = false, suspended = false, queued = false;
  let retryTimer, metadataTimer;

  function findPlayer() {
    const list = [...document.querySelectorAll(
      "#movie_player video, ytmusic-player video, #player video.html5-main-video, " +
      "ytd-reel-video-renderer[is-active] video, ytmusic-player audio, video.html5-main-video"
    )].filter(el => !el.closest("ytd-video-preview, #inline-preview-player, ytd-moving-thumbnail-renderer"));
    return list.find(el => !el.paused && !el.ended) ||
      list.find(el => el.closest("ytd-reel-video-renderer[is-active]")) ||
      list.find(el => el.readyState > 0) || list[0];
  }

  function transportButton(name) {
    const selector = music ? "ytmusic-player-bar ." + name + "-button" :
      ".ytp-" + (name === "previous" ? "prev" : name) + "-button";
    const button = music ? query(selector) : media?.closest(".html5-video-player")?.querySelector(selector);
    if (!button || button.disabled || button.hidden || button.getAttribute("aria-disabled") === "true" ||
        button.hasAttribute("disabled") || getComputedStyle(button).display === "none") return null;
    return button;
  }

  function metadata() {
    const session = navigator.mediaSession?.metadata;
    const channel = music ? query("ytmusic-player-bar .byline a, ytmusic-player-bar .byline") :
      query("ytd-watch-metadata #owner #channel-name a, #upload-info #channel-name a, .ytp-title-channel-name a, ytm-slim-owner-renderer .slim-owner-channel-name");
    const heading = music ? query("ytmusic-player-bar .title") :
      query("ytd-watch-metadata h1 yt-formatted-string, #above-the-fold h1, .ytp-title-link, ytm-slim-video-metadata-section-renderer h1");
    const title = text(heading) || session?.title || document.title.replace(/^(\(\d+\) )?/, "").replace(/ - YouTube( Music)?$/, "");
    return {
      title: title.trim().slice(0, 500) || (music ? "YouTube Music" : "YouTube"),
      artist: (text(channel) || session?.artist || "").trim().slice(0, 500)
    };
  }

  // Use decoded pixels only. No page URL, CDN fetch, cookies or browsing history.
  function thumbnail() {
    const cover = music && query("ytmusic-player-bar img.image, #song-image img, ytmusic-player-bar img");
    for (const image of [cover, media]) {
      if (!image) continue;
      const width = image.videoWidth || image.naturalWidth;
      const height = image.videoHeight || image.naturalHeight;
      if (!width || !height) continue;
      try {
        const canvas = document.createElement("canvas");
        canvas.width = canvas.height = 192;
        const ctx = canvas.getContext("2d", {willReadFrequently: true});
        const size = Math.min(width, height);
        ctx.drawImage(image, (width - size) / 2, (height - size) / 2, size, size, 0, 0, 192, 192);
        const pixels = ctx.getImageData(0, 0, 192, 192).data;
        if (!pixels.some((value, i) => i % 4 !== 3 && value > 30)) continue;
        return canvas.toDataURL("image/jpeg", 0.82).split(",")[1];
      } catch { /* Protected or cross-origin artwork is not readable. */ }
    }
  }

  function post(message) {
    try { port?.postMessage(message); } catch { /* onDisconnect reconnects */ }
  }

  function attach() {
    if (port || suspended || !chrome.runtime?.id) return;
    try {
      const channel = chrome.runtime.connect({name: "player"});
      port = channel;
      channel.onMessage.addListener(message => {
        if (message.kind === "refresh") report(true);
        if (message.kind === "command") command(message);
      });
      channel.onDisconnect.addListener(() => {
        void chrome.runtime.lastError;
        if (port !== channel) return;
        port = null;
        clearTimeout(retryTimer);
        if (!suspended && chrome.runtime?.id) retryTimer = setTimeout(() => report(true), 600);
      });
    } catch { /* Extension reload invalidates old content scripts. */ }
  }

  function reset() {
    track = lastState = artwork = token = null;
    attempts = 0;
    activity = 0;
  }

  function report(force = false) {
    if (suspended) return;
    const current = findPlayer();
    const changed = media !== current;
    if (changed) {
      loopObserver?.disconnect();
      media = current;
      reset();
      waiting = false;
      if (media) {
        loopObserver = new MutationObserver(() => report(true));
        loopObserver.observe(media, {attributes: true, attributeFilter: ["loop"]});
      }
    }
    if (!media || media.readyState < 1 || media.error || media.closest(".ad-showing, .ad-interrupting")) {
      if (port && (lastState || changed)) post({kind: "empty"});
      reset();
      return;
    }
    const {title, artist} = metadata();
    // Keep the website's own media key local. Send only a random instance token.
    const key = new URL(location.href).searchParams.get("v") || location.pathname;
    const identity = music ? title : key;
    if (identity !== track) {
      reset();
      track = identity;
      token = crypto.randomUUID();
      activity = Date.now();
    }
    const playing = !media.paused && !media.ended;
    if (playing && !lastState?.playing) activity = Date.now();
    const state = {
      music, title, artist, playing, loop: media.loop,
      advancing: !waiting && !media.seeking && media.readyState >= 3,
      duration: Number.isFinite(media.duration) ? Math.max(0, media.duration) : 0,
      position: Math.max(0, media.currentTime || 0), rate: Math.max(0, media.playbackRate),
      previous: !!transportButton("previous"), next: !!transportButton("next"), activity
    };
    const fresh = !port;
    attach();
    if (fresh || force || !lastState || Object.keys(state).some(k => k !== "position" && lastState[k] !== state[k])) {
      post({kind: "state", token, state});
      lastState = state;
      lastTime = performance.now();
    }
    const cached = artwork;
    if (!artwork && media.readyState >= 2 && attempts < 6 && (media.currentTime > 0.15 || music)) {
      attempts++;
      artwork = thumbnail();
    }
    if (artwork && (!cached || fresh)) post({kind: "art", token, jpeg: artwork});
  }

  async function command(message) {
    let error;
    try {
      report();
      if (!media || !token || token !== message.token) throw new Error("This video has changed.");
      switch (message.action) {
        case "play":
          await media.play().catch(() => { throw new Error("Start playback in Brave first."); });
          break;
        case "pause": media.pause(); break;
        case "loop":
          if (![0, 1].includes(message.value)) throw new Error("Invalid loop setting.");
          media.loop = !!message.value;
          break;
        case "seek":
          if (!Number.isFinite(message.value) || !Number.isFinite(media.duration) || !media.duration)
            throw new Error("This stream does not support seeking.");
          media.currentTime = Math.min(media.duration, Math.max(0, message.value));
          break;
        case "previous":
        case "next": {
          const button = transportButton(message.action);
          if (!button) throw new Error("This player has no " + message.action + " button.");
          button.click();
          break;
        }
        default: throw new Error("Unknown action.");
      }
    } catch (e) { error = e.message; }
    report(true);
    post({kind: "result", request: message.request, error});
  }

  function schedule() {
    if (queued || suspended) return;
    queued = true;
    queueMicrotask(() => { queued = false; report(); });
  }
  for (const name of ["play", "playing", "pause", "ended", "waiting", "canplay", "emptied",
    "loadedmetadata", "loadeddata", "durationchange", "ratechange", "seeking", "seeked", "error", "timeupdate"]) {
    document.addEventListener(name, event => {
      if (!(event.target instanceof HTMLMediaElement)) return;
      if (name === "timeupdate") {
        if (event.target !== media) return; // Ignore hover previews and unrelated videos.
        if (performance.now() - lastTime < (artwork || attempts >= 6 ? 5000 : 1200)) return;
      }
      if (event.target === media) {
        if (name === "waiting") waiting = true;
        if (["playing", "canplay", "seeked", "pause", "emptied"].includes(name)) waiting = false;
      }
      report(true);
    }, true);
  }
  for (const name of ["yt-navigate-finish", "yt-page-data-updated", "yt-player-updated", "ytmusic-player-bar-update", "visibilitychange"]) {
    document.addEventListener(name, () => {
      schedule();
      clearTimeout(metadataTimer);
      metadataTimer = setTimeout(schedule, 800);
    });
  }
  const observer = new MutationObserver(records => {
    if (media && !media.isConnected) return schedule();
    for (const record of records) {
      if (record.target.closest?.("title, ytd-watch-metadata h1, ytmusic-player-bar .title, ytmusic-player-bar .byline") ||
        (!media && [...record.addedNodes].some(n => n.nodeType === 1 && (n.matches("video,audio") || n.querySelector("video,audio"))))) {
        return schedule();
      }
    }
  });
  observer.observe(document.documentElement, {childList: true, subtree: true});
  window.addEventListener("pagehide", () => {
    suspended = true;
    port?.disconnect();
    port = null;
  });
  window.addEventListener("pageshow", () => { suspended = false; report(true); });
  report(true);
})();
