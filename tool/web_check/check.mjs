/**
 * Opens a talk built for the web in real browsers and presents it.
 *
 * node check.mjs <site folder> [--browsers chromium,firefox,webkit]
 *   [--pictures <folder>] [--sound] [--headed]
 *
 * The site is served from a folder below the root, the way a project page
 * is, to a desktop and to a phone. Every other host is cut off. It fails
 * when the talk does not open, does not move, does not follow a link to a
 * slide, asks for a file that is not there, asks another host for something
 * or logs an error. With --sound the talk has a sound on its first step,
 * which should wait for the first press and stop with A. A talk that plays
 * by itself moves away from the slides this asks for, so give it one that
 * waits for next. Firefox only draws fast enough and sounds on a machine
 * with a screen, real or virtual, a sound card, and --headed.
 */
import { createReadStream, mkdirSync, statSync } from "node:fs";
import { createServer } from "node:http";
import { extname, join, resolve } from "node:path";
import { parseArgs } from "node:util";
import * as playwright from "playwright";

const { positionals, values } = parseArgs({
  allowPositionals: true,
  options: {
    browsers: { type: "string", default: "chromium" },
    pictures: { type: "string" },
    sound: { type: "boolean", default: false },
    headed: { type: "boolean", default: false },
  },
});
if (positionals.length !== 1) {
  console.error(
    "node check.mjs <site folder> [--browsers chromium,firefox,webkit] [--pictures <folder>] [--sound] [--headed]",
  );
  process.exit(2);
}

const folder = "/some/folder/";
const types = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript",
  ".json": "application/json",
  ".mp3": "audio/mpeg",
  ".mp4": "video/mp4",
  ".png": "image/png",
  ".wasm": "application/wasm",
  ".woff2": "font/woff2",
};

const devices = {
  desktop: { viewport: { width: 1280, height: 720 } },
  phone: {
    viewport: { width: 390, height: 844 },
    deviceScaleFactor: 2,
    hasTouch: true,
  },
};

const engines = {
  chromium: {
    args: [
      "--use-angle=swiftshader",
      "--enable-unsafe-swiftshader",
      "--autoplay-policy=document-user-activation-required",
    ],
  },
  firefox: {
    firefoxUserPrefs: {
      "webgl.force-enabled": true,
      "media.autoplay.default": 1,
      "media.autoplay.blocking_policy": 0,
    },
  },
  webkit: {},
};

const patience = 45_000;

function serve(root) {
  const server = createServer((request, response) => {
    const path = decodeURIComponent(new URL(request.url, "http://site").pathname);
    const file = join(root, path.slice(folder.length) || "index.html");
    if (!path.startsWith(folder) || !statSync(file, { throwIfNoEntry: false })?.isFile()) {
      response.writeHead(404).end();
      return;
    }
    response.writeHead(200, {
      "content-type": types[extname(file)] ?? "application/octet-stream",
    });
    createReadStream(file).pipe(response);
  });
  return new Promise((ready) => {
    server.listen(0, "127.0.0.1", () => ready(server));
  });
}

/** One talk in one browser on one device, and what went wrong with it. */
class Visit {
  constructor(name, context, home) {
    this.name = name;
    this.context = context;
    this.home = home;
    this.problems = [];
    context.on("page", (page) => this.#listen(page));
  }

  #listen(page) {
    page.on("pageerror", (error) => this.problems.push(`threw ${error.message || error.stack || error.name}`));
    page.on("console", (message) => {
      if (message.type() === "error") this.problems.push(`logged ${message.text()}`);
    });
    page.on("response", (response) => {
      if (response.status() >= 400) {
        this.problems.push(`${response.status()} for ${response.url()}`);
      }
    });
  }

  async open(address = "") {
    const page = await this.context.newPage();
    await page.goto(this.home + address);
    await this.opened(page);
    return page;
  }

  async opened(page) {
    this.step = "opening a page";
    const isOpen = () =>
      document.querySelector("flutter-view") !== null &&
      document.querySelector("#opening") === null;
    try {
      await page.waitForFunction(isOpen, null, { timeout: patience, polling: 200 });
    } catch (error) {
      const found = await page
        .evaluate(() => `${document.visibilityState}, ${document.body.innerText.trim()}`)
        .catch(() => "closed");
      throw new Error(`${page.url()} did not open: ${found}`, { cause: error });
    }
    await page.waitForTimeout(700);
  }

  async picture(page, name) {
    this.step = `picture ${name}`;
    const path = values.pictures && join(values.pictures, `${this.name}-${name}.png`);
    return page.screenshot(path ? { path } : {});
  }

  async expect(what, page, holds, argument) {
    this.step = what;
    try {
      await page.waitForFunction(holds, argument, { timeout: 8_000, polling: 100 });
    } catch {
      const at = page.isClosed() ? "a closed page" : page.url();
      this.problems.push(`${what} (it is at ${at})`);
    }
  }
}

/** Measures in the page how loud what it sends to the speakers is. */
function measureSound() {
  const connect = AudioNode.prototype.connect;
  let meter;
  AudioNode.prototype.connect = function (to, ...rest) {
    if (this.context instanceof AudioContext && to === this.context.destination) {
      meter = this.context.createAnalyser();
      connect.call(this, meter);
    }
    return connect.call(this, to, ...rest);
  };
  window.loudness = () => {
    if (!meter) return 0;
    const samples = new Float32Array(meter.fftSize);
    meter.getFloatTimeDomainData(samples);
    return Math.max(...samples.map(Math.abs));
  };
}

const isLoud = () => window.loudness() > 0.05;
const isSilent = () => window.loudness() < 0.001;

async function hear(visit, press) {
  const page = await visit.open();
  const mayPlay = await page.evaluate(async () => {
    const context = new AudioContext();
    await new Promise((waited) => setTimeout(waited, 3_000));
    return context.state === "running";
  });
  if (!mayPlay) await visit.expect("nothing should sound before the first press", page, isSilent);
  await press(page);
  await visit.expect("the first press should let the talk be heard", page, isLoud);
  await page.waitForTimeout(4_000);
  await visit.expect("a loop should sound on", page, isLoud);
  if (visit.name.endsWith("desktop")) {
    await page.keyboard.press("a");
    await visit.expect("A should silence the talk", page, isSilent);
  }
  await page.close();
}

const hashIs = (hash) => location.hash === hash;
const hashIsNot = (hash) => location.hash !== hash;

async function onDesktop(visit) {
  if (values.sound) await hear(visit, (page) => page.keyboard.press("t"));
  const page = await visit.open();
  const first = await visit.picture(page, "1-open");
  await page.keyboard.press("ArrowRight");
  await visit.expect("the right arrow should move the talk", page, hashIsNot, "");
  await page.waitForTimeout(1_500);
  const next = await visit.picture(page, "2-next");
  if (first.equals(next)) visit.problems.push("the next step looks like the first");

  const { width, height } = devices.desktop.viewport;
  await page.evaluate(() => (location.hash = "#1"));
  await visit.expect("a link should go to the start", page, hashIs, "");
  await page.mouse.click(width - 40, height / 2);
  await visit.expect("a click on the right edge should go on", page, hashIsNot, "");
  await page.mouse.click(40, height / 2);
  await visit.expect("a click on the left edge should go back", page, hashIs, "");

  await page.evaluate(() => (location.hash = "#3"));
  await page.waitForTimeout(1_500);
  await visit.expect("a link on the page should be followed", page, hashIs, "#3");
  await visit.picture(page, "3-link");

  await page.keyboard.press("f");
  await visit.expect(
    "F should fill the screen",
    page,
    () => !document.fullscreenEnabled || document.fullscreenElement !== null,
  );
  await page.waitForTimeout(700);
  await page.keyboard.press("f");
  await visit.expect(
    "F again should give the screen back",
    page,
    () => document.fullscreenElement === null,
  );
  await page.waitForTimeout(500);

  // Two windows that draw without a graphics chip starve each other, so the
  // slides stay small beside the presenter view, and that view gets small
  // while the slides reload.
  await page.setViewportSize({ width: 320, height: 180 });
  const [presenter] = await Promise.all([
    visit.context.waitForEvent("page", { timeout: 8_000 }),
    page.keyboard.press("p"),
  ]).catch(() => [null]);
  if (!presenter) {
    visit.problems.push("P should open the presenter view");
    return;
  }
  await visit.opened(presenter);
  await visit.picture(presenter, "4-presenter");
  await presenter.keyboard.press("ArrowRight");
  await visit.expect("the presenter view should move the slides", page, hashIsNot, "#3");
  await visit.picture(page, "5-slides-with-presenter");
  await page.keyboard.press("ArrowRight");
  await page.waitForTimeout(1_200);
  await visit.picture(presenter, "6-presenter-after");

  const shown = await visit.picture(page, "7-before-blank");
  await presenter.keyboard.press("b");
  await page.waitForTimeout(1_200);
  const blank = await visit.picture(page, "8-blank");
  if (shown.equals(blank)) visit.problems.push("B should blank the slides");
  await presenter.setViewportSize({ width: 480, height: 270 });
  await page.reload();
  await visit.opened(page);
  let reloaded = await visit.picture(page, "9-reloaded");
  for (let look = 0; look < 20 && !blank.equals(reloaded); look++) {
    await page.waitForTimeout(500);
    reloaded = await visit.picture(page, "9-reloaded");
  }
  if (!blank.equals(reloaded)) {
    visit.problems.push("slides that reload should stay blank beside the presenter view");
  }
  await page.keyboard.press("b");
  await page.waitForTimeout(1_200);
  await Promise.all([
    presenter.waitForEvent("close", { timeout: 8_000 }),
    page.keyboard.press("p"),
  ]).catch(() => visit.problems.push("P again should close the presenter view"));
}

async function onPhone(visit) {
  const lost = await visit.open("#%FF");
  await visit.expect("a link that is not written right should open the start", lost, hashIs, "");
  await lost.close();
  if (values.sound) await hear(visit, (page) => page.touchscreen.tap(195, 420));
  const page = await visit.open("#2");
  await visit.expect("a link should open its slide", page, hashIs, "#2");
  await visit.picture(page, "1-link");
  const { width, height } = devices.phone.viewport;
  await page.touchscreen.tap(width - 20, height / 2);
  await visit.expect("a tap on the right edge should go on", page, hashIsNot, "#2");
  await page.waitForTimeout(1_200);
  await visit.picture(page, "2-next");
  await page.touchscreen.tap(20, height / 2);
  await visit.expect("a tap on the left edge should go back", page, hashIs, "#2");
  await page.touchscreen.tap(width / 2, height - 20);
  await page.waitForTimeout(700);
  await visit.picture(page, "3-bar");
}

const visits = { desktop: onDesktop, phone: onPhone };

async function visit(browser, engine, device, home) {
  const context = await browser.newContext(devices[device]);
  await context.route(
    (url) => url.protocol.startsWith("http") && !url.href.startsWith(home),
    (route) => {
      seen.problems.push(`asked for ${route.request().url()}`);
      return route.abort();
    },
  );
  if (values.sound) await context.addInitScript(measureSound);
  const seen = new Visit(`${engine}-${device}`, context, home);
  try {
    await visits[device](seen);
  } catch (error) {
    seen.problems.push(`stopped at "${seen.step}": ${error.message.split("\n")[0]}`);
  }
  await context.close();
  return seen;
}

if (values.pictures) mkdirSync(values.pictures, { recursive: true });
const server = await serve(resolve(positionals[0]));
const home = `http://127.0.0.1:${server.address().port}${folder}`;
const seen = await Promise.all(
  values.browsers.split(",").map(async (engine) => {
    const browser = await playwright[engine].launch({
      ...engines[engine],
      headless: !values.headed,
    });
    const both = [];
    for (const device of Object.keys(devices)) {
      both.push(await visit(browser, engine, device, home));
    }
    await browser.close();
    return both;
  }),
);
server.close();

for (const { name, problems } of seen.flat()) {
  console.log(`${problems.length === 0 ? "ok" : "FAILED"} ${name}`);
  for (const problem of new Set(problems)) console.log(`  ${problem}`);
}
process.exit(seen.flat().some(({ problems }) => problems.length > 0) ? 1 : 0);
