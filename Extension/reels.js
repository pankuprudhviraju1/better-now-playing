(() => {
  "use strict";

  if (location.origin !== "https://www.instagram.com" || window !== top ||
      globalThis.lionPlayReelsAttached?.()) return;
  globalThis.lionPlayReelsAttached = () => !!chrome.runtime?.id;

  // The feed is a single-page app. Stay dormant elsewhere, including Direct.
  const onReels = () => /^\/(?:reels(?:\/[\w-]+)?|reel\/[\w-]+)\/?$/.test(location.pathname);
  const inFeed = () => location.pathname.startsWith("/reels");
  let media, token, identity, last, port, button, pip, pending;
  let activity = 0, reported = 0, stepped = -Infinity, queued = false, suspended = false;

  function visibleVideo() {
    let best, score = 0;
    for (const video of document.querySelectorAll("video")) {
      if (video.error || video.closest("[hidden],[inert],[aria-hidden=true]") ||
          !video.checkVisibility({visibilityProperty:true, opacityProperty:true})) continue;
      const r = video.getBoundingClientRect();
      const w = Math.min(innerWidth, r.right) - Math.max(0, r.left);
      const h = Math.min(innerHeight, r.bottom) - Math.max(0, r.top);
      if (w < 90 || h < 90) continue;
      const area = w * h * (video.paused ? 1 : 1.05);
      if (area > score) { best = video; score = area; }
    }
    return best;
  }

  // Match only the Reel actions. Generic "Next" controls can belong to a
  // carousel or dialog. Fall back to the feed scroller for other layouts.
  function navigation() {
    const steps = {};
    for (const action of ["previous", "next"]) {
      const icon = document.querySelector('[aria-label="Navigate to ' + action + ' reel" i], ' +
        '[aria-label="' + action + ' reel" i]');
      const control = icon?.closest("button,[role=button]");
      if (control && !control.closest("a,[aria-disabled=true],[disabled],[inert],[aria-hidden=true]") &&
          control.checkVisibility({visibilityProperty:true})) steps[action] = () => control.click();
    }
    if (steps.previous && steps.next) return steps;
    for (let node = media.parentElement; node; node = node.parentElement) {
      const style = getComputedStyle(node);
      const snap = /^(y|block|both) /.test(style.scrollSnapType);
      if (node.scrollHeight <= node.clientHeight + 2 || !node.clientHeight ||
          (!snap && (!inFeed() || !/^(auto|scroll)$/.test(style.overflowY)))) continue;
      const rect = media.getBoundingClientRect();
      const center = rect.top + rect.height / 2;
      const distances = [...node.querySelectorAll("video")].filter(v => v !== media)
        .map(v => v.getBoundingClientRect()).filter(r => r.height > 90 && r.width > 90)
        .map(r => r.top + r.height / 2 - center);
      for (const sign of [-1, 1]) {
        const available = sign < 0 ? node.scrollTop : node.scrollHeight - node.clientHeight - node.scrollTop;
        if (available < Math.max(8, node.clientHeight * 0.08)) continue;
        const nearest = Math.min(...distances.map(d => d * sign).filter(d => d > node.clientHeight / 3));
        const delta = nearest < 1.5 * node.clientHeight ? nearest : node.clientHeight;
        steps[sign < 0 ? "previous" : "next"] ??= () => node.scrollBy({top:sign * delta, behavior:"instant"});
      }
      break;
    }
    return steps;
  }

  function makeButton(doc, label, text, handler) {
    const b = doc.createElement("button");
    b.type = "button";
    b.title = label;
    b.setAttribute("aria-label", label);
    b.textContent = text;
    b.style.cssText = "all:revert;box-sizing:border-box;background:rgba(21,21,24,.88);color:white;" +
      "font:600 13px/1 system-ui;border:1px solid #ffffff40;border-radius:22px;padding:9px 14px;" +
      "cursor:pointer;box-shadow:0 2px 8px #0004;display:flex;gap:7px;align-items:center";
    b.addEventListener("click", e => {
      e.stopPropagation();
      if (e.isTrusted && onReels()) handler();
    });
    return b;
  }

  function placeButton() {
    if (!window.documentPictureInPicture || !media || media.disablePictureInPicture || media.mediaKeys) {
      button?.remove();
      return;
    }
    if (!button) {
      button = makeButton(document, "Open Reel in Picture in Picture", "PiP", openPiP);
      button.id = "lionplay-reels-pip";
      Object.assign(button.style, {position:"fixed",zIndex:"2147483646",padding:"8px 12px"});
      const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
      svg.setAttribute("width", "17");
      svg.setAttribute("height", "14");
      const path = document.createElementNS(svg.namespaceURI, "path");
      path.setAttribute("d", "M2 1H15Q16 1 16 2V12Q16 13 15 13H2Q1 13 1 12V2Q1 1 2 1Z M8 7H13V10H8Z");
      path.setAttribute("fill", "none");
      path.setAttribute("stroke", "currentColor");
      path.setAttribute("stroke-width", "1.6");
      svg.append(path);
      button.prepend(svg);
    }
    if (!button.isConnected) document.body.append(button);
    const r = media.getBoundingClientRect();
    button.style.left = Math.round(Math.max(0, r.left) + 12) + "px";
    button.style.top = Math.round(Math.max(0, r.top) + 12) + "px";
    button.style.display = pip ? "none" : "flex";
  }

  function closePiP() {
    const old = pip;
    pip = pending = null;
    old?.win.close();
  }

  function togglePlay() {
    if (!media) return;
    if (media.paused) media.play().catch(schedule);
    else media.pause();
  }

  async function openPiP() {
    if (pip || !media || media !== visibleVideo() || media.disablePictureInPicture || media.mediaKeys) return;
    let win;
    try {
      win = await documentPictureInPicture.requestWindow({width:300, height:533});
      if (!onReels() || !media || suspended) { win.close(); return; }
      const doc = win.document;
      doc.title = "LionPlay · Instagram Reels";
      doc.body.style.cssText = "margin:0;background:black;overflow:hidden";
      const canvas = doc.createElement("canvas");
      canvas.style.cssText = "width:100vw;height:100vh;object-fit:contain;cursor:pointer";
      canvas.addEventListener("click", togglePlay);
      const bar = doc.createElement("div");
      bar.style.cssText = "position:fixed;bottom:12px;inset-inline:0;display:flex;justify-content:center;gap:8px;transition:opacity .15s";
      const play = makeButton(doc, "Play or pause Reel", "Pause", togglePlay);
      const sound = makeButton(doc, "Toggle sound", "Unmute", () => { if (media) media.muted = !media.muted; });
      bar.append(play, sound);
      doc.body.append(canvas, bar);
      const context = canvas.getContext("2d", {alpha:false});
      const view = pip = {win, play, sound, bar, revealUntil:performance.now() + 1800};
      win.addEventListener("pointermove", () => { view.revealUntil = performance.now() + 1800; });
      win.addEventListener("resize", schedule);
      win.addEventListener("pagehide", () => {
        if (pip === view) { pip = pending = null; schedule(); }
      }, {once:true});

      // Only the image is mirrored. Instagram retains the original element,
      // audio and playback position, even when it recycles the next player.
      let lastDraw = -Infinity, lastCheck = -Infinity, drawn, drawnTime;
      view.draw = () => {
        const now = performance.now();
        const v = media;
        if (v && v.readyState >= 2 && v.videoWidth && !v.mediaKeys && !v.disablePictureInPicture &&
            now - lastDraw >= 30 && (drawn !== token || drawnTime !== v.currentTime)) {
          const scale = Math.min(1, 1280 / Math.max(v.videoWidth, v.videoHeight));
          const w = Math.round(v.videoWidth * scale), h = Math.round(v.videoHeight * scale);
          if (canvas.width !== w || canvas.height !== h) { canvas.width = w; canvas.height = h; }
          context.drawImage(v, 0, 0, w, h);
          lastDraw = now;
          drawn = token;
          drawnTime = v.currentTime;
        }
        const show = !v || v.paused || performance.now() < view.revealUntil || bar.matches(":focus-within");
        bar.style.opacity = show ? "1" : "0";
        bar.style.pointerEvents = show ? "auto" : "none";
      };
      function frame() {
        if (view !== pip || win.closed) return;
        const now = performance.now();
        if (now - lastCheck > 300) { lastCheck = now; report(); }
        if (view !== pip) return;
        view.draw();
        win.requestAnimationFrame(frame);
      }
      report(true);
      win.requestAnimationFrame(frame);
    } catch {
      win?.close();
      if (button) {
        button.title = "Couldn’t open Picture in Picture. Try again in Brave.";
        button.lastChild.textContent = "Retry PiP";
      }
    }
  }

  function post(message) {
    try { port?.postMessage(message); } catch { /* retry on the next report */ }
  }

  function connect() {
    if (port) return;
    try {
      const channel = port = chrome.runtime.connect({name:"player"});
      channel.onMessage.addListener(message => {
        if (message.kind === "refresh") report(true);
        if (message.kind === "command") command(message);
      });
      channel.onDisconnect.addListener(() => {
        void chrome.runtime?.lastError;
        if (port === channel) {
          port = null;
          if (!chrome.runtime?.id) clear();
        }
      });
    } catch { /* a reload can invalidate the old script */ }
  }

  function clear() {
    closePiP();
    button?.remove();
    if (port) { port.disconnect(); port = null; }
    last = media = token = identity = button = null;
  }

  function report(force = false) {
    if (suspended || !onReels() || !chrome.runtime?.id) {
      if (media || pip || port || button) clear();
      return;
    }
    if (pip?.win.closed) closePiP();
    const current = visibleVideo();
    if (!current || current.readyState < 1) {
      button?.remove();
      // Keep the same window during virtualization or buffering.
      if (pip && last) {
        media = null;
        if (last.previous || last.next || last.playing) {
          last = {...last, previous:false, next:false, playing:false, advancing:false};
          post({kind:"state", token, state:last});
        }
      } else if (port) clear();
      return;
    }
    if (pip && (current.mediaKeys || current.disablePictureInPicture)) closePiP();
    const key = location.pathname + "|" + current.currentSrc;
    const changed = current !== media || key !== identity;
    if (changed) {
      media = current;
      identity = key;
      token = crypto.randomUUID();
      activity = Date.now();
    }
    if (pending && performance.now() > pending.until) pending = null;
    if (pending && (media !== pending.from || media.currentSrc !== pending.src)) {
      const step = pending;
      pending = null;
      if (step.from !== media) step.from.pause();
      media.muted = step.muted;
      media.play().catch(schedule);
    }
    placeButton();
    const playing = !media.paused && !media.ended;
    if (playing && !last?.playing) activity = Date.now();
    if (pip) {
      pip.play.textContent = playing ? "Pause" : "Play";
      pip.sound.textContent = media.muted ? "Unmute" : "Mute";
    }
    const steps = navigation();
    const state = {
      title:"Instagram Reel", artist:pip ? "Picture in Picture" : "Brave", playing,
      inPiP:!!pip, pipWidth:pip?.win.innerWidth || 0, pipHeight:pip?.win.innerHeight || 0,
      previous:!!steps.previous, next:!!steps.next, loop:media.loop, activity,
      advancing:!media.seeking && media.readyState >= 3,
      duration:Number.isFinite(media.duration) ? Math.max(0, media.duration) : 0,
      position:Math.max(0, media.currentTime || 0), rate:Math.max(0, media.playbackRate)
    };
    if (!port || force || changed || !last || performance.now() - reported > 4500 ||
        Object.keys(state).some(k => k !== "position" && state[k] !== last[k])) {
      connect();
      post({kind:"state", token, state});
      last = state;
      reported = performance.now();
    }
  }

  async function command(message) {
    let error;
    try {
      report();
      if (!media || message.token !== token || (message.pipOnly && !pip)) throw Error("This Reel changed or closed.");
      switch (message.action) {
        case "play": await media.play().catch(() => { throw Error("Start the Reel in Brave first."); }); break;
        case "pause": media.pause(); break;
        case "loop":
          if (![0,1].includes(message.value)) throw Error("Invalid loop setting.");
          media.loop = !!message.value;
          break;
        case "seek":
          if (!Number.isFinite(message.value) || !Number.isFinite(media.duration)) throw Error("Cannot seek this Reel.");
          media.currentTime = Math.min(media.duration, Math.max(0, message.value));
          break;
        case "previous":
        case "next": {
          if (performance.now() - stepped < 450) break;
          const step = navigation()[message.action];
          if (!step) throw Error("Open the Instagram Reels feed to switch videos.");
          stepped = performance.now();
          pending = {from:media, src:media.currentSrc, muted:media.muted, until:stepped + 4000};
          step();
          break;
        }
        default: throw Error("Unknown action.");
      }
    } catch (e) { error = e.message; }
    report(true);
    post({kind:"result", request:message.request, error});
  }

  function schedule() {
    if (queued || suspended || (!onReels() && !port)) return;
    queued = true;
    queueMicrotask(() => { queued = false; report(); });
  }
  for (const name of ["play","playing","pause","ended","seeked","loadedmetadata","volumechange","ratechange"]) {
    document.addEventListener(name, schedule, true);
  }
  // A Space change can suspend animation frames, including in Document PiP.
  // Keep new players and the last decoded frame in sync until painting resumes.
  document.addEventListener("timeupdate", event => {
    if (pip && event.target === media && onReels()) pip.draw();
  }, true);
  document.addEventListener("scrollend", schedule, true);
  window.addEventListener("resize", schedule);
  window.navigation?.addEventListener("currententrychange", schedule);
  window.addEventListener("pagehide", () => { suspended = true; clear(); });
  window.addEventListener("pageshow", () => { suspended = false; schedule(); });
  const timer = setInterval(() => {
    if (!chrome.runtime?.id) { clearInterval(timer); clear(); }
    else schedule();
  }, 750);
  schedule();
})();
