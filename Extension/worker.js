"use strict";

const HOST = "org.betternowplaying.bridge";
const sources = new Map();
const retryAlarm = "reconnect";
let native = null;
let retry = 500;
let timer;
let connected = false;
let connectionError = null;

function send(message) {
  if (!native || !connected) return;
  try { native.postMessage({v: 1, ...message}); } catch { /* onDisconnect handles recovery */ }
}

function publish(source, withArtwork = false) {
  if (!source.media) return;
  send({kind: "update", media: source.media});
  if (withArtwork && source.jpeg) {
    send({kind: "artwork", id: source.media.id, jpeg: source.jpeg});
  }
}

function sync() {
  connected = true;
  connectionError = null;
  retry = 500;
  chrome.alarms.clear(retryAlarm);
  send({kind: "hello"});
  for (const source of sources.values()) {
    publish(source, true);
    try { source.port.postMessage({kind: "refresh"}); } catch { /* disconnect pending */ }
  }
}

function reconnect() {
  connected = false;
  native = null;
  clearTimeout(timer);
  // A one-shot alarm survives suspension even when the host isn't installed yet.
  chrome.alarms.create(retryAlarm, {delayInMinutes: 1});
  if (retry < 30000) timer = setTimeout(connect, retry);
  retry = Math.min(60000, retry * 2);
}

function connect() {
  if (native) return;
  clearTimeout(timer);
  try {
    const channel = chrome.runtime.connectNative(HOST);
    native = channel;
    channel.onMessage.addListener(message => {
      if (native !== channel || message.v !== 1) return;
      if (message.kind === "sync") sync();
      if (message.kind === "command" && connected) handle(message);
    });
    channel.onDisconnect.addListener(() => {
      connectionError = chrome.runtime.lastError?.message || "Host disconnected";
      if (channel === native) reconnect();
    });
  } catch { reconnect(); }
}

function remove(source) {
  if (source.media) send({kind: "remove", id: source.media.id});
  source.media = source.jpeg = null;
}

function forget(tabId, source = sources.get(tabId)) {
  if (!source || sources.get(tabId) !== source) return;
  remove(source);
  sources.delete(tabId);
}

chrome.runtime.onConnect.addListener(port => {
  const sender = port.sender;
  const instagram = sender.url?.startsWith("https://www.instagram.com/");
  if (port.name !== "player" || sender.id !== chrome.runtime.id || !sender.tab ||
      sender.frameId !== 0 || !sender.documentId ||
      !instagram && !/^https:\/\/(www|m|music)\.youtube\.com\//.test(sender.url)) {
    port.disconnect();
    return;
  }
  // Brave only delivers private content scripts after the user opts in.
  // Trust the browser's tab metadata, never a flag supplied by the page.
  const {id: tabId, windowId, incognito} = sender.tab;
  const previous = sources.get(tabId);
  if (previous) {
    forget(tabId, previous);
    previous.port.disconnect();
  }
  const source = {port, windowId, media: null, jpeg: null};
  sources.set(tabId, source);
  port.onDisconnect.addListener(() => forget(tabId, source));
  port.onMessage.addListener(message => {
    if (sources.get(tabId) !== source) return;
    if (message.kind === "empty") remove(source);
    if (message.kind === "state") {
      const {token, state} = message;
      const id = sender.documentId + "." + token;
      if (id !== source.media?.id) source.jpeg = null;
      source.media = {...state, reel: instagram, shorts: !instagram && state.shorts === true,
        music: !instagram && state.music === true, id, tabId, windowId: source.windowId, incognito: incognito === true};
      publish(source);
    }
    if (message.kind === "art" && source.media?.id === sender.documentId + "." + message.token &&
        message.jpeg.length < 128000) {
      source.jpeg = message.jpeg;
      send({kind: "artwork", id: source.media.id, jpeg: message.jpeg});
    }
    if (message.kind === "result") {
      send({kind: "result", request: message.request, error: message.error});
    }
  });
  if (!native) connect();
});

function checkTarget(source, message) {
  if (!source || sources.get(message.tabId) !== source || source.media?.id !== message.id) {
    throw new Error("This video changed or closed. Choose a current source.");
  }
}

async function focus(source, message) {
  const tabId = message.tabId;
  // Indices change on reorder. A tab may also move between windows during a click.
  for (let attempt = 0; attempt < 2; attempt++) {
    const tab = await chrome.tabs.get(tabId);
    checkTarget(source, message);
    const windowId = tab.windowId;
    const window = await chrome.windows.get(windowId);
    checkTarget(source, message);
    if (window.state === "minimized") await chrome.windows.update(windowId, {state: "normal"});
    checkTarget(source, message);
    const active = await chrome.tabs.update(tabId, {active: true});
    checkTarget(source, message);
    if (active.windowId !== windowId) continue;
    await chrome.windows.update(windowId, {focused: true});
    const finalTab = await chrome.tabs.get(tabId);
    checkTarget(source, message);
    if (finalTab.active && finalTab.windowId === windowId) {
      source.windowId = source.media.windowId = windowId;
      publish(source);
      return;
    }
  }
  throw new Error("The tab moved. Try opening it again.");
}

async function handle(message) {
  const source = sources.get(message.tabId);
  try {
    checkTarget(source, message);
    if (message.action === "focus") {
      await focus(source, message);
      send({kind: "result", request: message.request});
    } else {
      source.port.postMessage({...message, token: message.id.split(".").at(-1)});
    }
  } catch (error) {
    send({kind: "result", request: message.request,
      error: error.message.startsWith("This video") ? error.message : "Brave could not reach the tab. Try again."});
  }
}

// Optional shortcuts have no default keys. Never fall back to an unrelated tab.
chrome.commands.onCommand.addListener(name => {
  const action = name === "previous-short" ? "previous" : name === "next-short" ? "next" : null;
  if (!action) return;
  const players = [...sources.values()].filter(s => s.media?.inPiP && (s.media.shorts || s.media.reel));
  if (players.length !== 1 || !players[0].media[action]) return;
  const {id, tabId} = players[0].media;
  handle({kind: "command", action, tabId, id, pipOnly: true, request: "shortcut"});
});

chrome.tabs.onRemoved.addListener(id => forget(id));
chrome.tabs.onReplaced.addListener((_, oldId) => forget(oldId));
chrome.tabs.onAttached.addListener((tabId, info) => {
  const source = sources.get(tabId);
  if (!source) return;
  source.windowId = info.newWindowId;
  if (source.media) {
    source.media.windowId = source.windowId;
    publish(source);
  }
});
chrome.alarms.onAlarm.addListener(alarm => { if (alarm.name === retryAlarm) connect(); });
chrome.runtime.onStartup.addListener(connect);
chrome.runtime.onInstalled.addListener(connect);
// Changing private access reloads the extension without navigating existing tabs.
// On each worker start, attach once to eligible pages that finished loading.
async function attachOpenTabs() {
  const {host_permissions: patterns, content_scripts: scripts} = chrome.runtime.getManifest();
  const [tabs, allowPrivate] = await Promise.all([
    chrome.tabs.query({url: patterns}),
    chrome.extension.isAllowedIncognitoAccess().catch(() => false)
  ]);
  for (const {id, url, discarded, incognito, status} of tabs) {
    if (discarded || (incognito && !allowPrivate) || status !== "complete" || sources.has(id)) continue;
    // Each manifest match is an exact HTTPS origin followed by /*.
    const script = scripts.find(s => s.matches.some(pattern => url?.startsWith(pattern.slice(0, -1))));
    if (!script) continue;
    try {
      await chrome.scripting.executeScript({target: {tabId: id}, files: script.js});
    } catch { /* Tab closed, navigated away or site access was withheld. */ }
  }
}
connect();
attachOpenTabs().catch(() => { /* Declarative scripts still handle future navigations. */ });
