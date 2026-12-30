// Verify window placement, private browsing, and page zoom in installed Crest.
import assert from "node:assert/strict";
import { execFile, spawn } from "node:child_process";
import { mkdtemp, readFile, rm, unlink } from "node:fs/promises";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { setTimeout as delay } from "node:timers/promises";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";

// Settle a wait by its deadline, so a window that never answers still reaches cleanup.
const within = (promise, deadline, message) => {
  let timer;
  const timeout = new Promise((_, reject) => {
    timer = setTimeout(() => reject(new Error(message)), Math.max(0, deadline - Date.now()));
  });
  return Promise.race([promise, timeout]).finally(() => clearTimeout(timer));
};

const profile = await mkdtemp(join(tmpdir(), "crest-alpha-"));
const executable = process.argv[2] ?? join(process.env.LOCALAPPDATA, "Crest", "Application", "chrome.exe");
let browser;
let connection;

async function debugTargets() {
  const port = await readFile(join(profile, "DevToolsActivePort"), "utf8").catch(() => "");
  if (!port) return [];
  return fetch(`http://127.0.0.1:${Number(port.split("\n")[0])}/json/list`,
    { signal: AbortSignal.timeout(2000) }).then(response => response.json()).catch(() => []);
}

async function connect(target) {
  const socket = new WebSocket(target.webSocketDebuggerUrl);
  const pending = new Map();
  let sent = 0;
  socket.onmessage = ({ data }) => {
    const message = JSON.parse(data);
    pending.get(message.id)?.(message);
  };
  await within(new Promise((resolve, reject) => {
    socket.onopen = resolve;
    socket.onerror = () => reject(new Error(`Could not connect to ${target.url}`));
  }), Date.now() + 45_000, `Timed out connecting to ${target.url}`);
  async function send(method, params) {
    const id = ++sent;
    try {
      const message = await within(new Promise(resolve => {
        pending.set(id, resolve);
        socket.send(JSON.stringify({ id, method, params }));
      }), Date.now() + 5_000, `${target.url} did not answer ${method}`);
      if (message.error) throw new Error(message.error.message);
      return message.result;
    } finally {
      pending.delete(id);
    }
  }
  async function evaluate(expression) {
    const answer = await send("Runtime.evaluate", { expression, awaitPromise: true, returnByValue: true });
    if (answer.exceptionDetails) throw new Error(JSON.stringify(answer.exceptionDetails));
    return answer.result.value;
  }
  return { send, evaluate, close: () => socket.close() };
}

async function openWindow(allowsSetup) {
  await unlink(join(profile, "DevToolsActivePort")).catch(error => {
    if (error.code !== "ENOENT") throw error;
  });
  browser = spawn(executable, [
    "--no-first-run", "--no-default-browser-check", "--disable-backgrounding-occluded-windows",
    "--remote-debugging-port=0", `--user-data-dir=${profile}`,
  ], { env: { ...process.env, CREST_ISOLATED_SESSION: "1" }, stdio: "inherit" });
  let failure;
  browser.on("error", error => { failure = error; });
  const deadline = Date.now() + 90_000;
  while (Date.now() < deadline) {
    if (failure || browser.exitCode !== null) throw failure ?? new Error(`Crest exited with ${browser.exitCode}`);
    const list = await debugTargets();
    const target = list.find(page => page.url.split("/")[2] === "crest-desktop" && page.url.startsWith("chrome://"));
    if (target) {
      connection = await connect(target);
      break;
    }
    await delay(250);
  }
  if (!connection) throw new Error("Crest did not open its desktop WebUI");
  const settles = Date.now() + 45_000;
  const { evaluate } = connection;
  // The window's page may still be loading, or load again, when the target first lists: the
  // engine then answers with an error and no value, so ask again until it settles.
  let ready, detail;
  while (ready === undefined && Date.now() < settles) {
    const value = await evaluate(`(() => {
      const failure = document.querySelector(".boot-failure");
      if (failure) return failure.textContent;
      const setup = document.querySelector(".setup-window");
      if (!setup) return document.querySelector(".browser-window") ? true : undefined;
      if (${allowsSetup}) {
        const next = [...setup.querySelectorAll(".setup-button.primary:enabled")]
          .findLast(button => button.offsetWidth && !button.closest("[inert]"));
        next?.click();
      }
    })()`).catch(error => { detail = error.message; });
    if (value === true || typeof value === "string") ready = value;
    else {
      await delay(500);
    }
  }
  if (ready !== true) throw new Error(`The installed interface failed to open: ${ready ?? detail ?? "it did not finish opening"}`);
  return evaluate;
}

async function shell(evaluate, ...args) {
  const [status, data] = await evaluate(`new Promise(resolve => {
    const previous = window.crestCoreReply;
    window.crestCoreReply = (id, status, data) => {
      if (id !== -1) return previous(id, status, data);
      window.crestCoreReply = previous;
      resolve([status, data ? JSON.parse(atob(data)) : null]);
    };
    chrome.send("crestCore", ${JSON.stringify([-1, ...args])});
  })`);
  assert.equal(status, 0, `The shell rejected ${args.join(" ")}`);
  return data;
}

async function waitForFrame(evaluate, maximized) {
  const deadline = Date.now() + 5_000;
  do {
    const { window, frame } = await shell(evaluate, "hello");
    if (frame.maximized === maximized) return window;
    await delay(100);
  } while (Date.now() < deadline);
  throw new Error(`The frame did not reach the requested maximized state (${maximized})`);
}

// The outer frame belongs to the native Views widget, so move it through
// Windows. Only the smoke process's first ordinary window is open here.
async function moveAndResize(pid) {
  const script = String.raw`
    $ErrorActionPreference = 'Stop'
    Add-Type @'
    using System;
    using System.Runtime.InteropServices;
    public static class SmokeWindow {
      [StructLayout(LayoutKind.Sequential)]
      public struct Rect {
        public int Left, Top, Right, Bottom;
        public int[] Bounds() {
          return new[] { Left, Top, Right - Left, Bottom - Top };
        }
      }
      [StructLayout(LayoutKind.Sequential)]
      public struct MonitorInfo {
        public int Size;
        public Rect Monitor, Work;
        public int Flags;
      }
      [DllImport("user32.dll")] public static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);
      [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hwnd, out Rect rect);
      [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr hwnd);
      [DllImport("user32.dll")] public static extern IntPtr MonitorFromWindow(IntPtr hwnd, uint flags);
      [DllImport("user32.dll", ExactSpelling = true)]
      public static extern bool GetMonitorInfoW(IntPtr monitor, ref MonitorInfo info);
      [DllImport("user32.dll")] public static extern bool SetWindowPos(
          IntPtr hwnd, IntPtr after, int x, int y, int width, int height, uint flags);
    }
'@
    $hwnd = (Get-Process -Id ${pid}).MainWindowHandle
    $context = [SmokeWindow]::SetThreadDpiAwarenessContext([IntPtr](-4))
    if ($hwnd -eq [IntPtr]::Zero -or $context -eq [IntPtr]::Zero) { throw 'No DPI-aware Crest window' }
    $before = New-Object 'SmokeWindow+Rect'
    $after = New-Object 'SmokeWindow+Rect'
    $monitor = New-Object 'SmokeWindow+MonitorInfo'
    $monitor.Size = [Runtime.InteropServices.Marshal]::SizeOf($monitor)
    if (-not [SmokeWindow]::GetWindowRect($hwnd, [ref]$before) -or
        -not [SmokeWindow]::GetMonitorInfoW([SmokeWindow]::MonitorFromWindow($hwnd, 2), [ref]$monitor)) {
      throw 'Could not measure the first window and its monitor'
    }
    $scale = [SmokeWindow]::GetDpiForWindow($hwnd) / 96
    $left, $top, $workWidth, $workHeight = $monitor.Work.Bounds()
    $x = [int]($left + 40 * $scale)
    $y = [int]($top + 32 * $scale)
    $width = [int][Math]::Min(760 * $scale, $workWidth - 64 * $scale)
    $height = [int][Math]::Min(520 * $scale, $workHeight - 56 * $scale)
    if ($width -lt 640 * $scale -or $height -lt 420 * $scale) {
      throw 'The work area cannot fit the smoke rectangle'
    }
    if (-not [SmokeWindow]::SetWindowPos($hwnd, [IntPtr]::Zero, $x, $y, $width, $height, 20) -or
        -not [SmokeWindow]::GetWindowRect($hwnd, [ref]$after)) {
      throw 'Could not move and resize the first window'
    }
    @{ before = $before.Bounds(); after = $after.Bounds(); expected = @($x, $y, $width, $height) } |
      ConvertTo-Json -Compress
  `;
  const { stdout } = await promisify(execFile)("powershell.exe", [
    "-NoProfile", "-NonInteractive", "-EncodedCommand", Buffer.from(script, "utf16le").toString("base64"),
  ], { timeout: 20_000, windowsHide: true });
  const { before, after, expected } = JSON.parse(stdout);
  assert.deepEqual(after, expected, "Windows did not apply the requested rectangle");
  assert.notDeepEqual(after.slice(0, 2), before.slice(0, 2), "The window did not move");
  assert.notDeepEqual(after.slice(2), before.slice(2), "The window did not resize");
}

const bounds = "[screenX, screenY, outerWidth, outerHeight]";

async function waitForBounds(evaluate, accepts) {
  const deadline = Date.now() + 5_000;
  let measured;
  do {
    measured = await evaluate(bounds);
    if (accepts(measured)) return measured;
    await delay(100);
  } while (Date.now() < deadline);
  throw new Error(`Unexpected browser bounds ${JSON.stringify(measured)}`);
}

async function quit(evaluate) {
  const exited = new Promise(resolve => browser.once("exit", resolve));
  await shell(evaluate, "quit");
  assert.equal(await within(exited, Date.now() + 30_000, "Crest did not quit"), 0);
  connection.close();
  connection = undefined;
}

async function verifyPageZoom(frame, page) {
  const scales = "[devicePixelRatio, visualViewport.scale]";
  const shellBaseline = await frame.evaluate(scales);
  const pageBaseline = await page.evaluate(scales);
  // Sample both layout and compositor zoom. The latter can magnify the entire
  // sidebar without changing its CSS width or the zoom shown by Site Controls.
  async function center(selector) {
    const deadline = Date.now() + 5_000;
    do {
      const point = await frame.evaluate(`(() => {
        const element = document.querySelector(${JSON.stringify(selector)});
        if (!element) return null;
        const bounds = element.getBoundingClientRect();
        const x = bounds.x + bounds.width / 2;
        const y = bounds.y + bounds.height / 2;
        return element.contains(document.elementFromPoint(x, y)) ? { x, y } : null;
      })()`);
      if (point) return point;
      await delay(50);
    } while (Date.now() < deadline);
    throw new Error(`Could not target ${selector} in the installed window`);
  }
  async function expectPageZoom(name, enlarged) {
    const settles = Date.now() + 5_000;
    while (true) {
      const [layout, visual] = await page.evaluate(scales);
      if ((enlarged ? layout > pageBaseline[0] : layout === pageBaseline[0]) && visual === pageBaseline[1]) break;
      if (Date.now() >= settles) throw new Error(`${name} did not reach the webpage (layout ${layout}, visual ${visual})`);
      await delay(50);
    }
    assert.deepEqual(await frame.evaluate(scales), shellBaseline, `${name} scaled the browser controls`);
  }
  const guest = await center("embed.page-frame");
  // Windows supplies a wheel tick that Chromium uses to distinguish native
  // site zoom from a wheel event synthesized through the debugging protocol.
  const input = fileURLToPath(new URL("./windows_zoom_input.py", import.meta.url));
  const native = (...args) => promisify(execFile)("python", [input, String(browser.pid), ...args], { windowsHide: true });
  await native("wheel", String(guest.x), String(guest.y));
  await expectPageZoom("Ctrl+wheel", true);
  await frame.evaluate(`document.querySelector(".site-control-trigger").click()`);
  const deadline = Date.now() + 5_000;
  while (!await frame.evaluate(`!!document.querySelector('.zoom [aria-label="Actual Size"]:enabled')`)) {
    if (Date.now() >= deadline) throw new Error("Site Controls did not offer a page zoom reset");
    await delay(50);
  }
  await frame.evaluate(`document.querySelector('.zoom [aria-label="Actual Size"]').click()`);
  await expectPageZoom("Actual Size", false);
  await frame.evaluate(`document.querySelector(".site-control-trigger").click()`);
  const point = await center(".site-control-trigger");
  // Deliver to the shell itself, where a pinch that starts over browser
  // controls would otherwise enter Chromium's default visual zoom path.
  await frame.send("Input.synthesizePinchGesture", { ...point, scaleFactor: 1.6, gestureSourceType: "mouse" });
  assert.deepEqual(await frame.evaluate(scales), shellBaseline, "A touchpad pinch magnified the browser controls");
  assert.deepEqual(await page.evaluate(scales), pageBaseline, "Pinching the sidebar changed the webpage zoom");
  for (const type of ["mousePressed", "mouseReleased"]) {
    await frame.send("Input.dispatchMouseEvent", { type, ...guest, button: "left", clickCount: 1 });
  }
  for (const [key, enlarged] of [
    ["equal", true], ["minus", false], ["plus", true], ["reset", false],
    ["keypad-plus", true], ["keypad-minus", false], ["keypad-plus", true], ["keypad-reset", false],
  ]) {
    await native(key);
    await expectPageZoom(`Ctrl+${key}`, enlarged);
  }
}

async function verifyPrivateNavigation(evaluate) {
  const title = "Installed Crest private browsing";
  const server = createServer((_request, response) => {
    response.writeHead(200, { "Content-Type": "text/html; charset=utf-8", Connection: "close" });
    response.end(`<!doctype html><title>${title}</title><h1>${title}</h1>`);
  });
  try {
    await new Promise((resolve, reject) => {
      server.once("error", reject);
      server.listen(0, "127.0.0.1", resolve);
    });
    const url = `http://127.0.0.1:${server.address().port}/private`;
    await shell(evaluate, "window", "private", url);
    const deadline = Date.now() + 15_000;
    do {
      const pages = await debugTargets();
      const privateWindow = pages.find(page => page.url.startsWith("chrome://crest-desktop/") &&
        new URL(page.url).searchParams.get("kind") === "private");
      const target = pages.find(page => page.url === url && page.title === title);
      if (privateWindow && target) {
        const frame = await connect(privateWindow);
        try {
          const page = await connect(target);
          try {
            await verifyPageZoom(frame, page);
          } finally {
            page.close();
          }
        } finally {
          frame.close();
        }
        return;
      }
      await delay(100);
    } while (Date.now() < deadline);
    throw new Error("The installed Private Window did not load its first page");
  } finally {
    await new Promise(resolve => server.close(resolve));
  }
}

try {
  let evaluate = await openWindow(true);
  const window = await waitForFrame(evaluate, false);
  const initial = await evaluate(bounds);
  await moveAndResize(browser.pid);
  const restored = await waitForBounds(evaluate, measured =>
    (measured[0] !== initial[0] || measured[1] !== initial[1]) &&
    (measured[2] !== initial[2] || measured[3] !== initial[3]));
  assert.equal(await waitForFrame(evaluate, false), window);
  await shell(evaluate, "window", "maximize", "");
  assert.equal(await waitForFrame(evaluate, true), window);
  await quit(evaluate);

  evaluate = await openWindow(false);
  assert.equal(await waitForFrame(evaluate, true), window);
  await shell(evaluate, "window", "maximize", "");
  assert.equal(await waitForFrame(evaluate, false), window);
  await waitForBounds(evaluate, measured => measured.every((value, index) => value === restored[index]));
  await verifyPrivateNavigation(evaluate);
  await quit(evaluate);
  console.log(`Installed Crest restored window ${window}, maximized, with Restore Down bounds ${JSON.stringify(restored)}.`);
  console.log("Installed Crest loaded the first page in a Private Window.");
  console.log("Page zoom accepted Ctrl+wheel, top-row and keypad shortcuts, and Site Controls. Browser controls kept their scale during pinch.");
} finally {
  connection?.close();
  if (browser?.pid && browser.exitCode === null) {
    const stop = spawn("taskkill", ["/T", "/F", "/PID", String(browser.pid)], { stdio: "inherit" });
    await new Promise(resolve => stop.once("exit", resolve));
  }
  await rm(profile, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 });
}
