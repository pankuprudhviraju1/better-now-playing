"use strict";
const assert = require("node:assert/strict");
const test = require("node:test");
const fs = require("node:fs");
const vm = require("node:vm");
const crypto = require("node:crypto");
const manifest = require("../../Extension/manifest.json");
const host = require("../../Resources/org.betternowplaying.bridge.json");
const source = fs.readFileSync("Extension/worker.js", "utf8");
const tick = () => new Promise(resolve => setImmediate(resolve));
function event() {
  const callbacks = [];
  return {addListener(fn) { callbacks.push(fn); }, fire(...args) { callbacks.forEach(fn => fn(...args)); }};
}
function port() {
  return {onMessage:event(),onDisconnect:event(), log:[],
    postMessage(data) { this.log.push(JSON.parse(JSON.stringify(data))); },
    disconnect() { this.onDisconnect.fire(); }};
}

function fixture({tabs = [], allowPrivate = false} = {}) {
  const native = port(), calls = [], injected = [];
  const target = {id:107,windowId:12,active:false};
  let state = "minimized";
  const chrome = {
    runtime: {id:"extension",connectNative(name) {assert.equal(name,host.name);return native;},
      onConnect:event(),onInstalled:event(),onStartup:event(),getManifest:() => manifest},
    commands: {onCommand:event()},
    extension: {async isAllowedIncognitoAccess() {return allowPrivate;}},
    scripting: {async executeScript({target,files}) {injected.push([target.tabId,files[0]]);}},
    tabs: {onRemoved:event(),onAttached:event(),onReplaced:event(),
      async query({url}) {assert.deepEqual(url,manifest.host_permissions);return tabs;},
      async get(id) {assert.equal(id,107); return {...target};},
      async update(id,options) {calls.push(["tab",id,options.active]);return Object.assign(target,options);}},
    windows: {async get(id) {return {id,state};},
      async update(id,options) {calls.push(["window",id,options.state || options.focused]);state = options.state || state;}},
    alarms: {onAlarm:event(),create(){},clear(){}}
  };
  vm.runInNewContext(source,{chrome,setTimeout,clearTimeout});
  function open(documentId = "doc", url = "https://www.youtube.com/watch?v=local") {
    const content = port();
    Object.assign(content,{name:"player",sender:{tab:{...target},id:"extension",frameId:0,documentId,url}});
    chrome.runtime.onConnect.fire(content);
    content.onMessage.fire({kind:"state",token:"track",state:{title:"Hello",tabId:999,windowId:999,incognito:!target.incognito}});
    return content;
  }
  function sync() {native.onMessage.fire({kind:"sync",v:1});}
  function send(action,id = "doc.track") {
    native.onMessage.fire({kind:"command",v:1,id,action,tabId:107,windowId:12,request:"r",value:1});
  }
  sync();
  return {chrome,native,calls,target,open,sync,send,injected};
}

test("LionPlay includes each declared toolbar icon at its native size", () => {
  assert.equal(manifest.name,"LionPlay");
  for (const size of [16, 32, 48, 128]) {
    const png = fs.readFileSync("Extension/" + manifest.icons[size]);
    assert.equal(png.toString("ascii",1,4),"PNG");
    assert.equal(png.readUInt32BE(16),size);
    assert.equal(png.readUInt32BE(20),size);
  }
});

test("stable extension identity and explicit host allowlist", () => {
  const id = crypto.createHash("sha256").update(Buffer.from(manifest.key,"base64")).digest("hex")
    .slice(0,32).replace(/./g,x => String.fromCharCode(97+parseInt(x,16)));
  assert.equal(id,"fkmmhhpihfmebddgpgfgkjbnjmnolchg");
  assert.equal(host.name,"org.betternowplaying.bridge");
  assert.deepEqual(host.allowed_origins,["chrome-extension://" + id + "/"]);
  assert.ok(fs.readFileSync("Sources/Bridge/main.swift","utf8").includes(host.allowed_origins[0]));
  assert.deepEqual(manifest.host_permissions,["https://www.youtube.com/*", "https://music.youtube.com/*",
    "https://m.youtube.com/*","https://www.instagram.com/*"]);
  assert.deepEqual(manifest.host_permissions,manifest.content_scripts.flatMap(s => s.matches));
  assert.deepEqual(manifest.permissions.sort(),["alarms","nativeMessaging","scripting"]);
});
test("verified sender overrides content-supplied IDs", () => {
  const {open,native} = fixture();open();
  assert.equal(native.log.at(-1).media.tabId,107);
  assert.equal(native.log.at(-1).media.windowId,12);
  assert.equal(native.log.at(-1).media.incognito,false);
});
test("reject an unrelated page", () => {
  const {open,native} = fixture();open("other","https://www.youtube.com.example.org/");
  assert.equal(native.log.length,1);
});
test("target by tab ID, unminimize then select then focus", async () => {
  const {open,send,calls,native} = fixture();open();send("focus");await tick();
  assert.deepEqual(calls,[["window",12,"normal"],["tab",107,true],["window",12,true]]);
  assert.equal(native.log.at(-1).kind,"result");
});
test("use fresh window after drag to a different window", async () => {
  const {open,send,calls,target,chrome} = fixture();open();target.windowId = 41;
  chrome.tabs.onAttached.fire(107,{newWindowId:41});send("focus");await tick();
  assert.equal(calls.at(-1)[1],41);
});
test("reject stale actions after a track change", async () => {
  const {open,send,calls,native} = fixture();const page = open();
  page.onMessage.fire({kind:"state",token:"new",state:{}});
  send("focus");send("loop");await tick();
  assert.equal(calls.length,0);assert.equal(page.log.length,0);assert.ok(native.log.at(-1).error);
});
test("a mid-command tab close prevents focus", async () => {
  const {open,send,calls,chrome} = fixture();open();send("focus");chrome.tabs.onRemoved.fire(107);await tick();
  assert.deepEqual(calls,[]);
});
test("replacement document takes ownership, old disconnect is harmless", () => {
  const {open,send} = fixture();const first = open();const second = open("replacement");
  first.disconnect();send("loop","replacement.track");
  assert.equal(second.log[0].token,"track");assert.equal(second.log[0].value,1);
});
test("app reconnect replays artwork and requests a fresh position", () => {
  const {open,sync,native} = fixture();const page = open();
  page.onMessage.fire({kind:"art",token:"track",jpeg:"eA=="});
  native.log.length = 0;sync();
  assert.deepEqual(native.log.map(m => m.kind),["hello","update","artwork"]);
  assert.equal(page.log.at(-1).kind,"refresh");
});

test("worker startup respects private access and skips discarded, loading and connected tabs",async () => {
  assert.equal(manifest.incognito,"spanning");
  const tabs = [{id:107,status:"complete"},{id:108,status:"complete"},{id:109,status:"loading"},
    {id:110,discarded:true,status:"complete"},{id:111,incognito:true,status:"complete"}];
  for (const tab of tabs) tab.url = "https://www.youtube.com/watch?v=test";
  tabs.push({id:112,url:"https://www.instagram.com/reels/",status:"complete"});
  for (const allowPrivate of [false,true]) {
    const {open,injected} = fixture({tabs,allowPrivate});
    open();
    await tick();
    assert.deepEqual(injected.pop(),[112,"reels.js"]);
    assert.deepEqual(injected,allowPrivate ? [[108,"player.js"],[111,"player.js"]] : [[108,"player.js"]]);
  }
});

test("private playback uses browser identity and closing it removes metadata and art from sync", async () => {
  const {chrome,native,calls,target,open,send,sync} = fixture({allowPrivate:true});
  target.id = 106;
  const regular = open("regular");
  Object.assign(target,{id:107,incognito:true,windowId:32});
  const player = open("private","https://music.youtube.com/watch?v=local");
  assert.equal(native.log.at(-1).media.incognito,true);
  player.onMessage.fire({kind:"art",token:"track",jpeg:"eA=="});
  send("loop","private.track");
  send("focus","private.track");
  await tick();
  assert.equal(player.log[0].action,"loop");
  assert.equal(regular.log.length,0);
  assert.deepEqual(calls,[["window",32,"normal"],["tab",107,true],["window",32,true]]);
  chrome.tabs.onRemoved.fire(107);
  assert.equal(native.log.at(-1).kind,"remove");
  native.log.length = 0;
  sync();
  assert.deepEqual(native.log.map(m => m.kind),["hello","update"]);
  assert.equal(native.log[1].media.id,"regular.track");
  send("loop","private.track");
  assert.ok(native.log.at(-1).error);
  assert.equal(player.log.length,1);
});

test("route one of 100 same-title players across 20 windows by IDs alone", async () => {
  const {target,open,send,calls} = fixture();
  const tabs = new Map();
  for (let id = 100; id < 200; id++) {
    // All players have the same title. Seven tabs in window 12, then nineteen more windows.
    const windowId = id >= 101 && id <= 107 ? 12 : 13 + (id % 19);
    Object.assign(target, {id, windowId});
    tabs.set(id,open("doc" + id));
  }
  Object.assign(target,{id:107,windowId:12});
  send("loop","doc107.track");
  send("focus","doc107.track");
  await tick();
  assert.deepEqual([...tabs].filter(([,p]) => p.log.length).map(([id]) => id), [107]);
  assert.deepEqual(calls, [["window",12,"normal"],["tab",107,true],["window",12,true]]);
});

test("native disconnect alarm reopens the port and syncs snapshots", () => {
  const {chrome, native, open} = fixture();
  const replacement = port();
  open();
  chrome.runtime.connectNative = () => replacement;
  native.disconnect();
  chrome.alarms.onAlarm.fire({name:"reconnect"});
  replacement.onMessage.fire({kind:"sync", v:1});
  assert.deepEqual(replacement.log.map(m => m.kind),["hello","update"]);
  assert.equal(replacement.log[1].media.tabId,107);
});


test("Shorts shortcuts only route to one eligible PiP document", () => {
  const {chrome,open,target} = fixture();
  const normal = open();
  chrome.commands.onCommand.fire("next-short");
  assert.equal(normal.log.length,0);
  target.id = 108;
  const pip = open("short","https://www.youtube.com/shorts/one");
  pip.onMessage.fire({kind:"state",token:"a",state:{shorts:true,inPiP:true,previous:false,next:true}});
  chrome.commands.onCommand.fire("previous-short");
  chrome.commands.onCommand.fire("next-short");
  assert.equal(pip.log.length,1);
  assert.equal(pip.log[0].action,"next");
  assert.equal(pip.log[0].pipOnly,true);
  assert.equal(pip.log[0].token,"a");
  normal.onMessage.fire({kind:"state",token:"b",state:{shorts:true,inPiP:true,next:true}});
  chrome.commands.onCommand.fire("next-short");
  assert.equal(pip.log.length,1);
  assert.equal(normal.log.length,0);
  pip.disconnect();
  normal.onMessage.fire({kind:"state",token:"c",state:{shorts:true,inPiP:false,next:true}});
  chrome.commands.onCommand.fire("next-short");
  assert.equal(normal.log.length,0);
  for (const shortcut of Object.values(manifest.commands)) assert.equal(shortcut.suggested_key,undefined);
});

test("only Instagram can report a Reel and shortcuts require one floating player", () => {
  const {chrome,open,native,target} = fixture();
  open("fake","https://www.instagram.com.example.org/reels/");
  assert.equal(native.log.length,1);
  const player = open("ig","https://www.instagram.com/reels/");
  player.onMessage.fire({kind:"state",token:"r",state:{shorts:true,inPiP:true,next:true}});
  assert.equal(native.log.at(-1).media.reel,true);
  assert.equal(native.log.at(-1).media.shorts,false);
  chrome.commands.onCommand.fire("next-short");
  assert.equal(player.log.at(-1).token,"r");
  target.id = 108;
  const other = open("yt");
  other.onMessage.fire({kind:"state",token:"s",state:{reel:true,shorts:true,inPiP:true,next:true}});
  assert.equal(native.log.at(-1).media.reel,false);
  chrome.commands.onCommand.fire("next-short");
  assert.equal(player.log.length,1);
  assert.equal(other.log.length,0);
});
