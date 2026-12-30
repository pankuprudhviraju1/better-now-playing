// Exercise the shipped extension and host with an isolated, disposable Brave profile.
// The DevTools pipe has no network listener and never attaches to existing windows.
const fs = require("node:fs");
const path = require("node:path");
const {spawn} = require("node:child_process");
const os = require("node:os");
const assert = require("node:assert/strict");
const readline = require("node:readline");
const {once} = require("node:events");
const wait = ms => new Promise(resolve => setTimeout(resolve, ms));
const qa = path.resolve(".build/Integration");
const privateTest = process.argv.includes("--private");
const live = process.argv.includes("--live");
const profile = fs.mkdtempSync(path.join(os.tmpdir(), "lionplay-qa-"));
const host = require("../../Resources/org.betternowplaying.bridge.json");
host.path = path.join(qa, "Contents/Helpers/LionPlayHost");
// Brave for macOS resolves per-user manifests outside even a custom --user-data-dir.
// Register a distinct test-only name with exclusive create, never replace the user's host.
const extension = path.join(profile, "qa-extension");
fs.cpSync("Extension", extension, {recursive:true});
const worker = path.join(extension, "worker.js");
const original = host.name;
host.name += ".test" + process.pid;
fs.writeFileSync(worker, fs.readFileSync(worker, "utf8").replace(original, host.name));
const hosts = path.join(os.homedir(),"Library/Application Support/Google/Chrome/NativeMessagingHosts");
fs.mkdirSync(hosts, {recursive:true});
const registration = path.join(hosts, host.name + ".json");
fs.writeFileSync(registration, JSON.stringify(host), {mode:0o600,flag:"wx"});
process.on("exit", () => fs.rmSync(registration,{force:true}));
let app, lines, browser, id = 0, callbacks = new Map();
const pending = [];
const startApp = () => {
  app = spawn(path.join(qa, "Contents/MacOS/LionPlay"), [qa], {stdio:["pipe","pipe","inherit"]});
  lines = readline.createInterface({input:app.stdout});
  lines.on("line", line => pending.shift()?.(JSON.parse(line)));
};
const ask = (command = "state") => new Promise((resolve, reject) => {
  const timeout = setTimeout(() => reject(Error("The test controller did not respond")), 6000);
  pending.push(result => {clearTimeout(timeout);resolve(result);});
  app.stdin.write(command + "\n");
});
async function until(name, predicate, ms = 8000) {
  const end = Date.now() + ms;
  let state;
  while (Date.now() < end) {
    state = await ask();
    if (state.error) throw Error(state.error);
    if (await predicate(state)) {console.log("PASS", name); return state;}
    await wait(160);
  }
  throw Error("Timed out: " + name + " " + JSON.stringify(state));
}

function cdp(method, params = {}, sessionId) {
  return new Promise((resolve, reject) => {
    const request = ++id;
    const timeout = setTimeout(() => reject(Error("No reply to " + method)), 12000);
    callbacks.set(request, message => {
      clearTimeout(timeout);
      message.error ? reject(Error(message.error.message)) : resolve(message.result);
    });
    browser.stdio[3].write(JSON.stringify({id:request, method, params, sessionId}) + "\0");
  });
}
async function startBrowser() {
  browser = spawn("/Applications/Brave Browser.app/Contents/MacOS/Brave Browser", [
    "--user-data-dir=" + profile, "--no-first-run", "--no-default-browser-check",
    "--load-extension=" + extension, "--remote-debugging-pipe",
    "--mute-audio", "--disable-background-networking", "about:blank"
  ], {stdio:["ignore","ignore","pipe","pipe","pipe"]});
  browser.stderr.on("data", d => {
    if (/native.messag|native_process|lionplay|betternowplaying|extension error|native host/i.test(String(d))) console.error(String(d).slice(0,400));
  });
  let input = "";
  browser.stdio[4].setEncoding("utf8");
  browser.stdio[4].on("data", chunk => {
    input += chunk;
    for (let split; (split = input.indexOf("\0")) >= 0;) {
      const m = JSON.parse(input.slice(0,split));
      input = input.slice(split + 1);
      if (m.id) {callbacks.get(m.id)?.(m);callbacks.delete(m.id);}
      if (m.method === "Fetch.requestPaused") fixture(m.params, m.sessionId);
    }
  });
  console.log("Browser", (await cdp("Browser.getVersion")).product);
  try { await until("Brave → native host → Swift handshake", s => s.connected, 12000); }
  catch (e) {
    const {targetInfos} = await cdp("Target.getTargets");
    for (const t of targetInfos.filter(t => t.type === "service_worker" && t.url.includes("fkmmhhpi"))) {
      const {sessionId} = await cdp("Target.attachToTarget", {targetId:t.targetId,flatten:true});
      console.log("Extension:", await evaluate(sessionId, "JSON.stringify({host:HOST,hasHost:!!native,connected,retry,connectionError})"));
    }
    throw e;
  }
}
async function stopBrowser() {
  if (browser && browser.exitCode === null) {
    const exited = once(browser, "exit");
    await cdp("Browser.close").catch(() => {});
    await Promise.race([exited, wait(2400)]);
    if (browser.exitCode === null) browser.kill("SIGTERM");
  }
}
async function evaluate(session, expression) {
  const {result, exceptionDetails} = await cdp("Runtime.evaluate", {expression, returnByValue:true, awaitPromise:true}, session);
  if (exceptionDetails) throw Error(exceptionDetails.exception?.description || exceptionDetails.text);
  return result.value;
}
function fixture(params, session) {
  const label = new URL(params.request.url).searchParams.get("v");
  const clip = fs.readFileSync(path.join(qa, "video.webm")).toString("base64");
  let html = '<!doctype html><title>' + label + ' - YouTube</title><div id="movie_player" class="html5-video-player">' +
    '<video muted autoplay class="html5-main-video" src="data:video/webm;base64,' + clip + '"></video>' +
    '<button class="ytp-prev-button" onclick="document.title=\'Previous\'">Previous</button>' +
    '<button class="ytp-next-button" onclick="document.title=\'Next\'">Next</button></div>' +
    '<div id="upload-info"><div id="channel-name"><a>Local test pattern</a></div></div>';
  if (params.request.url.startsWith("https://www.youtube.com/shorts/")) {
    html = `<!doctype html><title>First Short - YouTube</title>
      <div id="shorts-player" class="html5-video-player">
        <video muted autoplay loop class="html5-main-video" src="data:video/webm;base64,${clip}"></video>
      </div>
      <div id="navigation-button-up" style="visibility:hidden"><button>Previous video</button></div>
      <div id="navigation-button-down"><button>Next video</button></div>
      <script>
        const video = document.querySelector('video');
        const up = document.querySelector('#navigation-button-up');
        const down = document.querySelector('#navigation-button-down');
        function change(next) {
          video.currentTime = 0;
          history.pushState({}, "", next ? "/shorts/two" : "/shorts/one");
          document.title = (next ? "Second" : "First") + " Short - YouTube";
          up.style.visibility = next ? "visible" : "hidden";
          down.style.visibility = next ? "hidden" : "visible";
          document.dispatchEvent(new Event("yt-navigate-finish"));
        }
        up.onclick = () => change(false);
        down.onclick = () => change(true);
      </script>`;
  }
  if (params.request.url.startsWith("https://www.instagram.com/")) {
    const portrait = fs.readFileSync(path.join(qa, "portrait.webm")).toString("base64");
    html = `<!doctype html><title>Instagram test</title>
      <style>body{margin:0}main{overflow-y:auto;scroll-snap-type:y mandatory;width:260px;height:400px}
      article{height:400px;scroll-snap-align:start}video{width:260px;height:400px}</style>
      <main><article></article><article></article></main>
      <div role="toolbar" aria-label="Reels navigation controls">
        <div role="button" aria-label="Navigate to next Reel">↓</div>
      </div>
      <script>
        const feed = document.querySelector("main");
        const articles = document.querySelectorAll("article");
        const down = document.querySelector('[aria-label="Navigate to next Reel"]');
        let presses = 0;
        down.onclick = () => {
          presses++;
          down.hidden = true;
          feed.scrollBy({top:400,behavior:"instant"});
        };
        function load(i) {
          const v = document.createElement("video");
          v.muted = true;
          v.loop = true;
          v.src = "data:video/webm;base64," + (i ? "${portrait}" : "${clip}");
          articles[i].append(v);
          return v;
        }
        let index = 0;
        load(0).play();
        load(1);
        feed.onscroll = () => {
          const next = Math.round(feed.scrollTop / 400);
          if (index === next) return;
          const previous = articles[index].querySelector("video");
          previous.pause();
          previous.removeAttribute("src");
          previous.load();
          previous.remove();
          index = next;
          history.replaceState({}, "", "/reels/" + index + "/");
          if (!articles[index].firstChild) load(index);
        };
      </script>`;
  }
  if (params.request.url.startsWith("https://music.")) {
    html += `<ytmusic-player-bar><span class="title">Music fixture</span>
      <span class="byline"><a>Local artist</a></span>
      <button class="next-button" onclick="document.querySelector('.title').textContent='Another track'">Next</button>
      <button class="previous-button" onclick="document.querySelector('.title').textContent='Music fixture'">Prev</button>
      </ytmusic-player-bar>`;
  }
  cdp("Fetch.fulfillRequest", {requestId:params.requestId,responseCode:200,
    responseHeaders:[{name:"Content-Type",value:"text/html"}],body:Buffer.from(html).toString("base64")},session).catch(console.error);
}
async function page(label, newWindow = false, music = false, existingTarget) {
  const targetId = existingTarget || (await cdp("Target.createTarget", {url:"about:blank", newWindow})).targetId;
  const {sessionId} = await cdp("Target.attachToTarget", {targetId,flatten:true});
  const base = music ? "https://music.youtube.com/" : "https://www.youtube.com/";
  if (!live) await cdp("Fetch.enable", {patterns:[{urlPattern:base + "*"}]}, sessionId);
  await cdp("Page.navigate", {url:base + "watch?v=" + label}, sessionId);
  return {targetId, sessionId, ...(await cdp("Browser.getWindowForTarget",{targetId}))};
}
const video = (tab, expr) => evaluate(tab.sessionId, 'document.querySelector("video").' + expr);
// This page and worker belong to the temporary test profile only. Use Brave's
// own UI so the extension runs across a real permission change and reload.
async function privatePlayback() {
  const extensionID = "fkmmhhpihfmebddgpgfgkjbnjmnolchg";
  const {targetId} = await cdp("Target.createTarget", {url:"about:blank"});
  const {sessionId} = await cdp("Target.attachToTarget", {targetId,flatten:true});
  await cdp("Page.navigate", {url:"brave://extensions/?id=" + extensionID},sessionId);
  const toggle = `document.querySelector('extensions-manager')?.shadowRoot
    ?.querySelector('extensions-detail-view')?.shadowRoot
    ?.querySelector('#allow-incognito')?.shadowRoot?.querySelector('cr-toggle')`;
  await until("private access is off by default", async () =>
    await evaluate(sessionId, toggle + "?.checked") === false);
  const clickSetting = async selector => {
    await cdp("Target.activateTarget", {targetId});
    await until("extension settings focused", () => evaluate(sessionId,"document.hasFocus()"));
    await evaluate(sessionId, selector + ".scrollIntoView({block:'center',behavior:'instant'})");
    await wait(450);
    const {x,y,hit} = await evaluate(sessionId, `(() => {
      const button = ${selector};
      const rect = button.getBoundingClientRect();
      const x = rect.x + rect.width/2, y = rect.y + rect.height/2;
      return {x,y,hit:button.getRootNode().elementFromPoint(x,y) === button};
    })()`);
    assert.ok(hit);
    for (const type of ["mouseMoved","mousePressed","mouseReleased"]) {
      await cdp("Input.dispatchMouseEvent",{type,x,y,button:"left",clickCount:1},sessionId);
    }
    await wait(500);
  };
  // An unpacked extension must survive Brave reloading it on permission changes.
  const devMode = "document.querySelector('extensions-manager').shadowRoot.querySelector('extensions-toolbar').shadowRoot.querySelector('#devMode')";
  if (!await evaluate(sessionId, devMode + ".checked")) await clickSetting(devMode);
  const switchAccess = async (enabled, returnTo) => {
    await clickSetting(toggle);
    await until("Brave private access " + (enabled ? "enabled" : "disabled"), async () =>
      await evaluate(sessionId, toggle + "?.checked") === enabled);
    await cdp("Target.activateTarget", {targetId:returnTo});
  };
  async function newPrivateTab() {
    const {targetInfos} = await cdp("Target.getTargets");
    const worker = targetInfos.find(t => t.type === "service_worker" && t.url === "chrome-extension://" + extensionID + "/worker.js");
    assert.ok(worker);
    const background = (await cdp("Target.attachToTarget", {targetId:worker.targetId,flatten:true})).sessionId;
    await evaluate(background, 'chrome.windows.create({incognito:true,url:"about:blank"}).then(() => true)');
    await cdp("Target.detachFromTarget", {sessionId:background});
    const settings = targetInfos.find(t => t.targetId === targetId);
    const tab = (await cdp("Target.getTargets")).targetInfos.find(t => t.type === "page" &&
      t.browserContextId !== settings.browserContextId && !targetInfos.some(old => old.targetId === t.targetId));
    assert.ok(tab);
    return tab.targetId;
  }

  if (process.argv.includes("--shorts") || process.argv.includes("--reels")) {
    const privateTarget = await newPrivateTab();
    await switchAccess(true,privateTarget);
    return process.argv.includes("--reels") ? reelsPlayback(privateTarget) : shortsPlayback(privateTarget);
  }
  const regular = live ? null : await page("Regular");
  if (regular) await until("regular playback before opt-in", s => s.sessions.length === 1 && !s.sessions[0].incognito);
  const tab = await page(live ? "jNQXAC9IVRw" : "Private", false, false, await newPrivateTab());
  await until("private video ready before opt-in", async () => await evaluate(tab.sessionId, 'document.querySelector("video")?.readyState > 0'), live ? 25000 : 9000);
  await wait(500);
  assert.equal((await ask()).sessions.length, regular ? 1 : 0);
  console.log("PASS no private player before opt-in");
  await switchAccess(true,tab.targetId);
  const ready = await until("already-open private player identified without navigation", s => s.connected &&
    s.sessions.length === (regular ? 2 : 1) && s.sessions.filter(t => t.incognito && t.duration > 0).length === 1);
  const index = ready.sessions.findIndex(t => t.incognito);
  if (live) {
    const start = await cdp("Runtime.evaluate", {expression:'document.querySelector("video").play()',userGesture:true,awaitPromise:true},tab.sessionId);
    if (start.exceptionDetails) throw Error(start.exceptionDetails.exception?.description);
  }
  await ask("loop " + index + " 1");
  await until("private loop affects only the selected player", async s => s.sessions[index]?.loop &&
    await video(tab,"loop") && (!regular || !await video(regular,"loop")));
  await ask("pause " + index);
  await until("private pause", async s => !s.sessions[index]?.playing && await video(tab,"paused"));
  await ask("seek " + index + " 3");
  await until("private seek", s => Math.abs(s.sessions[index]?.position - 3) < 0.1);
  await ask("play " + index);
  await until("private play and thumbnail", async s => s.sessions[index]?.playing && s.sessions[index]?.art && !await video(tab,"paused"));
  await ask("render");
  await cdp("Target.activateTarget", {targetId});
  await ask("focus " + index);
  await until("focus returns to the private tab", async s => s.focused && await evaluate(tab.sessionId,"document.hasFocus()"));
  const onlyRegular = s => s.connected && s.sessions.length === (regular ? 1 : 0) && s.sessions.every(t => !t.incognito);
  await switchAccess(false,tab.targetId);
  await until("revoking access removes private playback", onlyRegular);
  await switchAccess(true,tab.targetId);
  await until("private playback recovers on re-enabling access", s => s.sessions.some(t => t.incognito));
  await cdp("Target.closeTarget", {targetId:tab.targetId});
  await until("closing the private window clears the player", onlyRegular);
  if (!live) {
    const music = await page("PrivateMusic", false, true, await newPrivateTab());
    await until("new private Music player detected", s => s.sessions.some(t => t.incognito && t.title === "Music fixture"));
    await cdp("Target.closeTarget", {targetId:music.targetId});
    await until("regular player remains after private Music window closes", onlyRegular);
  }
}
// Only the initial PiP request uses a gesture. Every navigation is a press on
// the actual NSButton in the test controller, never a DevTools click on YouTube.
async function activateOtherApp() {
  await ask("activate");
  await wait(500);
  if (!(await ask()).otherApp) {
    const finder = spawn("/usr/bin/open",["-a","Finder",path.resolve("dist")]);
    await once(finder,"exit");
  }
}

async function shortsPlayback(existingTarget) {
  const targetId = existingTarget || (await cdp("Target.createTarget", {url:"about:blank"})).targetId;
  const {sessionId} = await cdp("Target.attachToTarget", {targetId,flatten:true});
  const ev = expression => evaluate(sessionId,expression);
  const base = "https://www.youtube.com/";
  if (!live) await cdp("Fetch.enable", {patterns:[{urlPattern:base + "*"}]},sessionId);
  const initial = live ? "QazQbr7aFWo" : "one";
  await cdp("Page.navigate", {url:base + "shorts/" + initial},sessionId);
  const buttonsVisible = s => s.arrows.length === 2 && s.arrows.every(a => a.visible && !a.key);
  const visible = s => s.pipWindow && buttonsVisible(s);
  const hidden = s => !s.pipWindow && s.arrows.every(a => !a.visible);
  const short = s => s.sessions.find(v => v.shorts);
  await until("Shorts detected without an overlay before PiP",s => short(s)?.duration > 0 && hidden(s),25000);
  assert.equal(short(await ask()).incognito,privateTest);
  if (privateTest) {
    await until("private artwork stays out of the status bar", s => short(s)?.art &&
      s.indicator.visible && !s.indicator.hasImage);
  }
  const first = await ev("location.pathname");
  if (!live) {
    const normal = await page("Regular");
    await until("regular video ready", s => s.sessions.some(v => !v.shorts && v.duration > 0));
    const request = await cdp("Runtime.evaluate", {userGesture:true, awaitPromise:true,
      expression:'document.querySelector("video").requestPictureInPicture()'},normal.sessionId);
    if (request.exceptionDetails) throw Error(request.exceptionDetails.exception?.description);
    await until("regular PiP never triggers Shorts arrows", s => hidden(s) && s.sessions.some(v => v.pip && !v.shorts));
    await evaluate(normal.sessionId,"document.exitPictureInPicture()");
    await until("regular PiP closed before switching to Shorts", s => s.sessions.every(v => !v.pip));
    await wait(650);
    await cdp("Target.activateTarget",{targetId});
  }
  const start = await cdp("Runtime.evaluate", {userGesture:true, awaitPromise:true, expression:`(async()=>{
    const v = window.testVideo = document.querySelector('#shorts-player video') ||
      [...document.querySelectorAll('video')].find(v=>v.readyState>=1);
    v.muted = true;
    await v.play();
    window.exits = 0;
    v.addEventListener("leavepictureinpicture",()=>window.exits++);
    window.testPiP = await v.requestPictureInPicture();
  })()`},sessionId);
  if (start.exceptionDetails) throw Error(start.exceptionDetails.exception?.description);
  const ready = await until("two nonactivating arrows beside Brave PiP",s =>
    short(s)?.pip && visible(s) && s.arrows[1].enabled,15000);
  assert.ok(short(ready).pipWidth > 0 && short(ready).pipHeight > 0);
  if (!live) assert.equal(ready.arrows[0].enabled,false);
  assert.equal(ready.arrows[0].x,ready.arrows[1].x);
  assert.equal(ready.arrows[0].y-ready.arrows[1].y,72);
  await cdp("Target.createTarget",{url:"about:blank"});
  await activateOtherApp();
  await until("another app is in front of the Shorts tab",async s => s.otherApp && visible(s) && await ev('!document.hasFocus()'));
  await wait(700);
  let navigationWindow = ready.pipWindow;
  if (!live) {
    // A just-closed regular PiP can overlap the first native window snapshot.
    // Verify the browser document and actual video across forced window loss.
    const before = await ask();
    const background = before.front;
    await ask("hideGeometry");
    await until("missing geometry keeps both buttons available", s => buttonsVisible(s) && !s.pipWindow);
    const fallback = await until("arrows use the edge when the window stays missing", s => s.atEdge && !s.pipWindow);
    assert.ok(buttonsVisible(fallback) && !fallback.pipWindow && fallback.arrows[1].enabled);
    assert.equal(fallback.arrows[0].y - fallback.arrows[1].y,72);
    assert.equal(fallback.front, background);
    assert.ok(await ev("document.pictureInPictureElement === testVideo && exits === 0"));
    await ask("restoreGeometry");
    const recovered = await until("arrows reattach to the same Shorts session", s =>
      visible(s) && !s.atEdge && short(s)?.id === short(ready).id && short(s)?.pip);
    assert.ok(await ev("document.pictureInPictureElement === testVideo && exits === 0"));
    assert.equal(recovered.front, background);
    console.log("PiP window IDs at entry, before simulated loss, after recovery:",
      ready.pipWindow, before.pipWindow, recovered.pipWindow);
    navigationWindow = recovered.pipWindow;
  }
  const front = (await ask()).front;
  const playing = () => ev('document.pictureInPictureElement === testVideo && exits === 0 && !testVideo.paused && testVideo.currentTime > 0.2');
  const remainsOpen = s => visible(s) && s.pipWindow === navigationWindow && short(s)?.pip && short(s).tab === short(ready).tab;
  await ask("arrowDown");
  const second = await until("down advances playback in the same PiP window",async s =>
    remainsOpen(s) && short(s).id !== short(ready).id && s.arrows[0].enabled &&
    (await ev("location.pathname")) !== first && await playing(),15000);
  assert.ok(second.front === front && !await ev("document.hasFocus()"));
  await ask("renderArrows");
  await wait(550);
  await ask("arrowUp");
  const back = await until("up returns to the first Short without leaving PiP",async s =>
    remainsOpen(s) && short(s).id !== short(second).id && (await ev("location.pathname")) === first &&
    await playing(),15000);
  assert.ok(back.front === front && !await ev("document.hasFocus()"));
  console.log("PASS foreground app unchanged after both presses");
  assert.equal(await ev("exits"),0);
  await ev("document.exitPictureInPicture()");
  await until("exiting PiP removes both arrows",s => hidden(s) && !short(s)?.pip);
  if (!live) {
    await cdp("Target.activateTarget",{targetId});
    await cdp("Runtime.evaluate",{userGesture:true,awaitPromise:true,expression:"testVideo.requestPictureInPicture()"},sessionId);
    await until("re-entering PiP restores the arrows",visible);
    await cdp("Target.closeTarget",{targetId});
    await until("closing the Shorts tab removes both arrows",s => hidden(s) && !short(s));
  }
}

async function reelsPlayback(existingTarget) {
  assert(!live,"The Reels test uses a local fixture, never a signed-in feed.");
  const targetId = existingTarget || (await cdp("Target.createTarget", {url:"about:blank"})).targetId;
  const {sessionId} = await cdp("Target.attachToTarget", {targetId,flatten:true});
  const ev = expression => evaluate(sessionId,expression);
  const base = "https://www.instagram.com/";
  await cdp("Fetch.enable", {patterns:[{urlPattern:base + "*"}]},sessionId);
  await cdp("Page.navigate", {url:base + "direct/inbox/"},sessionId);
  const button = 'document.querySelector("#lionplay-reels-pip")';
  const idle = s => !s.sessions.length && !s.pipWindow && s.arrows.every(a=>!a.visible);
  await until("Instagram outside Reels has no controls or sessions", async s => idle(s) &&
    await ev('document.querySelector("video")?.readyState >= 2 && !' + button));
  await ev('history.pushState({}, "", "/reels/0/")');
  const reel = s => s.sessions[0];
  const first = await until("entering feed attaches once to the visible Reel", async s =>
    s.sessions.length === 1 && reel(s).reel && !reel(s).shorts && !reel(s).pip && reel(s).playing &&
    await ev('document.querySelectorAll("#lionplay-reels-pip").length === 1'));
  assert.equal(reel(first).incognito, privateTest);
  const clickPiP = async () => {
    const point = await ev('(()=>{const r=' + button + '.getBoundingClientRect();return {x:r.x+12,y:r.y+10}})()');
    for (const type of ["mousePressed","mouseReleased"]) {
      await cdp("Input.dispatchMouseEvent", {type,...point,button:"left",clickCount:1},sessionId);
    }
  };
  const visible = s => reel(s)?.pip && s.arrows.every(a=>a.visible && !a.key);
  await clickPiP();
  const ready = await until("PiP button opens the native Reel controls", visible);
  console.log("PiP dimensions",reel(ready).pipWidth,reel(ready).pipHeight);
  const anchored = await until("Reel arrows attach beside Brave’s PiP window", s => visible(s) && s.pipWindow);
  assert.deepEqual(anchored.arrows.map(a=>a.enabled),[false,true]);
  assert.deepEqual(anchored.arrows.map(a=>a.label),["Previous Reel","Next Reel"]);
  assert.equal(anchored.arrows[0].y - anchored.arrows[1].y,72);
  await ev('window.originalPiP = documentPictureInPicture.window; window.exits = 0; originalPiP.addEventListener("pagehide",()=>exits++);true');
  // Target.createTarget opens regular tabs even when the feed is private.
  // Create the background tab through the disposable extension in that window.
  const {targetInfos} = await cdp("Target.getTargets");
  const worker = targetInfos.find(t => t.type === "service_worker" && t.url.includes("fkmmhhpi"));
  const backgroundPort = (await cdp("Target.attachToTarget",{targetId:worker.targetId,flatten:true})).sessionId;
  await evaluate(backgroundPort, `chrome.tabs.create({windowId:${reel(first).window}, active:true, url:"about:blank"}).then(()=>true)`);
  await cdp("Target.detachFromTarget",{sessionId:backgroundPort});
  await until("the source tab is hidden", async () => await ev("document.hidden"));
  // macOS may return focus to an existing Brave instance while the
  // disposable one is running. Use the exact test PID for this check.
  await wait(800);
  if ((await ask()).front === browser.pid) await activateOtherApp();
  // A Space change can renumber the native window. Measure from immediately
  // before the first click, also checking the original DOM window throughout.
  const background = await until("Reels in the background", async s =>
    visible(s) && s.pipWindow && s.front && s.front !== browser.pid && await ev("document.hidden"));
  console.log("PiP window before navigation",background.pipWindow);
  const same = s => visible(s) && s.pipWindow === background.pipWindow && reel(s).tab === reel(first).tab;
  const playing = index => ev(`index === ${index} && !document.hasFocus() && !exits &&
    documentPictureInPicture.window === originalPiP && originalPiP.document.querySelector("canvas")?.width === (index ? 180 : 320) &&
    !articles[index].firstChild?.paused && articles[index].firstChild?.currentTime > 0.25`);
  await ask("arrowDown");
  const second = await until("down plays the preloaded second Reel in the original PiP", async s =>
    same(s) && reel(s).id !== reel(first).id && s.arrows[0].enabled && reel(s).playing && await playing(1));
  assert.equal(second.front,background.front);
  assert.equal(await ev("presses"),1,"down uses the dedicated Instagram control");
  assert(!second.arrows[1].enabled);
  await ask("pause 0");
  await until("pause targets the visible Reel",s => same(s) && !reel(s).playing);
  await ask("play 0");
  await until("play resumes the visible Reel",s => same(s) && reel(s).playing);
  await wait(600);
  await ask("arrowUp");
  const back = await until("up plays a replacement video without losing PiP or stealing focus",async s =>
    same(s) && reel(s).id !== reel(second).id && reel(s).playing && await playing(0));
  assert.equal(back.front,background.front);
  console.log("PASS foreground process unchanged after both Reel presses");
  await ask("render");
  await ev("originalPiP.close()");
  await until("closing Reel PiP removes the arrows", s => !reel(s)?.pip && !s.pipWindow && s.arrows.every(a=>!a.visible));
  await cdp("Target.activateTarget",{targetId});
  await clickPiP();
  await until("reopening PiP restores Reel controls",visible);
  await ev('history.pushState({}, "", "/")');
  await until("leaving Reels closes PiP and drops the session", async s => idle(s) &&
    await ev("!documentPictureInPicture.window && !" + button));
}

async function run() {
  startApp();
  await startBrowser();
  if (privateTest) return privatePlayback();
  if (process.argv.includes("--reels")) return reelsPlayback();
  if (process.argv.includes("--shorts")) return shortsPlayback();
  const a = await page(live ? "jNQXAC9IVRw" : "First");
  try {
    await until("media detection", s => s.sessions.length && s.sessions[0].duration > 0, live ? 25000 : 9000);
  } catch (err) {
    console.log("Page diagnostic", await evaluate(a.sessionId,
      'JSON.stringify({title:document.title,player:!!document.querySelector("video"),message:document.querySelector(".ytp-error-content-wrap, #main-message")?.innerText?.slice(0,180)})'));
    throw err;
  }
  if (live) {
    await wait(2400);
    console.log("Player",await ask(),await evaluate(a.sessionId,'JSON.stringify({video:document.querySelectorAll("video").length,title:document.title,current:document.querySelector("video")?.currentTime,notice:document.querySelector(".ytp-error-content-wrap")?.innerText?.slice(0,180)})'));
    // A first user gesture is needed under Brave's normal autoplay policy.
    const start = await cdp("Runtime.evaluate", {expression:'document.querySelector("video").play()',userGesture:true,awaitPromise:true},a.sessionId);
    if (start.exceptionDetails) throw Error(start.exceptionDetails.exception?.description);
    await until("playback started in browser",s => s.sessions[0]?.playing);
  }
  if (!live) {
    const before = (await ask()).sessions[0];
    await evaluate(a.sessionId, `history.pushState({}, "", "/watch?v=changed");
      document.title = "Changed - YouTube";
      document.dispatchEvent(new Event("yt-navigate-finish"))`);
    const changed = await until("same-tab video switch", s =>
      s.sessions.length === 1 && s.sessions[0].title === "Changed");
    assert.equal(changed.sessions[0].tab, before.tab);
    assert.equal(changed.sessions[0].window, before.window);
    assert.notEqual(changed.sessions[0].id, before.id);
  }
  await ask("loop 0 1");
  await until("element loop enabled", async s => s.sessions[0]?.loop && await video(a, "loop"));
  await ask("pause 0");
  await until("pause", async s => !s.sessions[0]?.playing && await video(a, "paused"));
  await until("paused status has six still dots", s => s.indicator.visible && !s.indicator.playing &&
    !s.indicator.animated && s.indicator.bars.length === 6 && s.indicator.bars.every(h => h < 2));
  await ask("renderStatus paused");
  await ask("seek 0 4");
  await until("seek forward", s => Math.abs(s.sessions[0].position - 4) < 0.1);
  await ask("seek 0 1");
  await until("seek backward", s => Math.abs(s.sessions[0].position - 1) < 0.1);
  await ask("play 0");
  await until("play", async s => s.sessions[0]?.playing && !await video(a,"paused"));
  await until("local thumbnail", s => s.sessions[0]?.art);
  await until("menu artwork and playing waveform", s => s.indicator.visible && s.indicator.hasImage &&
    s.indicator.width >= 60 && s.indicator.playing && s.indicator.bars.some(h => h > 8) &&
    s.indicator.animated === !s.indicator.reducedMotion);
  await ask("renderStatus playing");
  await ask("render");
  for (const appearance of ["light","dark"]) {
    assert.ok(fs.statSync(path.join(qa, "popup-" + appearance + ".png")).size > 1024);
  }
  console.log("PASS light and dark SwiftUI render");
  await video(a, "loop = false");
  await until("website loop change", s => !s.sessions[0]?.loop);
  await ask("loop 0 1");
  await until("loop on again", s => s.sessions[0]?.loop);
  await ask("loop 0 0");
  await until("loop off from Swift", async s => !s.sessions[0]?.loop && !await video(a,"loop"));
  let b,c;
  if (live) {
    const blank = async newWindow => {
      const {targetId} = await cdp("Target.createTarget",{url:"about:blank",newWindow});
      const {sessionId} = await cdp("Target.attachToTarget",{targetId,flatten:true});
      return {sessionId,...(await cdp("Browser.getWindowForTarget",{targetId}))};
    };
    await ask("loop 0 1");
    await until("loop ready", s => s.sessions[0]?.loop);
    b = await blank(false);
    c = await blank(true);
  } else {
    await ask("next 0");
    await until("site next", s => s.sessions[0].title === "Next");
    await ask("previous 0");
    await until("site previous", s => s.sessions[0].title === "Previous");
    await ask("loop 0 1");
    b = await page("Second");
    await until("two tabs", s => s.sessions.length === 2);
    c = await page("Third", true);
    await until("multiple windows", s => s.sessions.length === 3 && new Set(s.sessions.map(t => t.window)).size === 2);
  }
  assert.equal(a.windowId,b.windowId);
  assert.notEqual(a.windowId,c.windowId);
  await cdp("Browser.setWindowBounds",{windowId:a.windowId,bounds:{windowState:"minimized"}});
  await wait(650);
  assert.equal((await cdp("Browser.getWindowBounds",{windowId:a.windowId})).bounds.windowState,"minimized");
  const duration = (await ask()).sessions[0].duration;
  await ask("seek 0 " + (duration - 0.65));
  await until("seek near end",async () => await video(a, "currentTime") > duration - 1);
  await wait(live ? 2400 : 1300);
  assert.ok(await video(a,"currentTime") < 4 && !await video(a, "paused"));
  console.log("PASS actual loop across end while minimized");
  if (!(await ask()).otherApp) await activateOtherApp();
  await until("another app active", s => s.otherApp);
  await ask("focus 0");
  await until("exact restored window and tab in foreground", async s => s.focused && !s.otherApp &&
    (await cdp("Browser.getWindowBounds",{windowId:a.windowId})).bounds.windowState !== "minimized" &&
    await evaluate(a.sessionId,"document.hasFocus()") && await evaluate(b.sessionId,'document.visibilityState === "hidden"'));
  if (live) return;
  await cdp("Target.closeTarget", {targetId:a.targetId});
  await until("closed tab removed", s => s.sessions.length === 2 && !s.sessions.some(t => t.title === "Previous"));
  const done = once(app,"exit"); app.stdin.write("quit\n"); await done;
  startApp();
  await until("app restart restores sessions", s => s.connected && s.sessions.length === 2);
  const workers = (await cdp("Target.getTargets")).targetInfos;
  const worker = workers.find(t => t.type === "service_worker" && t.url.includes("fkmmhhpi"));
  assert.ok(worker);
  await cdp("Target.closeTarget", {targetId:worker.targetId});
  await until("new worker reattaches to existing players", async s => {
    const targets = (await cdp("Target.getTargets")).targetInfos;
    const restarted = targets.some(t => t.type === "service_worker" && t.url === worker.url && t.targetId !== worker.targetId);
    return restarted && s.connected && s.sessions.length === 2;
  },15000);
  await stopBrowser();
  await until("browser quit invalidates sessions", s => !s.connected && !s.sessions.length);
  await startBrowser();
  const music = await page("Fourth",false,true);
  const ready = await until("browser restart detects Music fixture", s => s.sessions.some(t => t.title === "Music fixture"));
  const index = ready.sessions.findIndex(t => t.title === "Music fixture");
  await ask("loop " + index + " 1");
  await until("Music fixture loop", async s => s.sessions[index]?.loop && await video(music,"loop"));
  await ask("next " + index);
  await until("Music fixture track change", s => s.sessions[index]?.title === "Another track");
  await ask("previous " + index);
  await until("Music fixture previous", s => s.sessions[index]?.title === "Music fixture");
}
run().catch(e => {console.error(e);process.exitCode = 1;}).finally(async () => {
  await stopBrowser();
  app.stdin.end();
  fs.rmSync(profile,{recursive:true,force:true,maxRetries:3});
});
