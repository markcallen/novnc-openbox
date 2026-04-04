#!/usr/bin/env node

import process from "node:process";
import { chromium } from "playwright";

function die(message) {
  console.error(`[smoke] ERROR: ${message}`);
  process.exit(1);
}

function parseArgs(argv) {
  const options = {
    url: "",
    vncPassword: "",
    screenshot: "",
    ignoreHttpsErrors: "false",
  };

  for (let index = 0; index < argv.length; index += 1) {
    const arg = argv[index];

    switch (arg) {
      case "--url":
        options.url = argv[index + 1] ?? "";
        index += 1;
        break;
      case "--vnc-password":
        options.vncPassword = argv[index + 1] ?? "";
        index += 1;
        break;
      case "--screenshot":
        options.screenshot = argv[index + 1] ?? "";
        index += 1;
        break;
      case "--ignore-https-errors":
        options.ignoreHttpsErrors = argv[index + 1] ?? "false";
        index += 1;
        break;
      default:
        die(`Unknown argument: ${arg}`);
    }
  }

  if (!options.url) {
    die("--url is required");
  }
  if (!options.vncPassword) {
    die("--vnc-password is required");
  }
  if (!options.screenshot) {
    die("--screenshot is required");
  }

  return options;
}

async function waitForCanvasActivity(page) {
  await page.waitForFunction(() => {
    const canvas = document.querySelector("canvas");
    return Boolean(canvas && canvas.width > 0 && canvas.height > 0);
  }, { timeout: 30000 });

  await page.waitForTimeout(5000);

  const activity = await page.evaluate(() => {
    const canvas = document.querySelector("canvas");
    if (!canvas) {
      return { active: false, greenPixels: 0, sampledPixels: 0 };
    }

    const context = canvas.getContext("2d");
    if (!context) {
      return { active: false, greenPixels: 0, sampledPixels: 0 };
    }

    const sampleWidth = Math.min(canvas.width, 500);
    const sampleHeight = Math.min(canvas.height, 300);
    const image = context.getImageData(0, 0, sampleWidth, sampleHeight).data;
    let greenPixels = 0;
    let sampledPixels = 0;

    for (let index = 0; index < image.length; index += 4) {
      const red = image[index];
      const green = image[index + 1];
      const blue = image[index + 2];
      const alpha = image[index + 3];

      if (alpha === 0) {
        continue;
      }

      sampledPixels += 1;
      if (green >= 170 && red <= 120 && blue <= 120) {
        greenPixels += 1;
      }
    }

    return {
      active: greenPixels >= 200,
      greenPixels,
      sampledPixels,
    };
  });

  if (!activity.active) {
    throw new Error(`Desktop marker not detected in VNC canvas; greenPixels=${activity.greenPixels}, sampledPixels=${activity.sampledPixels}`);
  }
}

async function maybeEnterPassword(page, vncPassword) {
  const passwordInput = page.locator("#noVNC_password");
  if (await passwordInput.count() && await passwordInput.isVisible()) {
    await passwordInput.fill(vncPassword);
    await page.locator("#noVNC_connect_button").click();
    return;
  }

  const passwordDialogInput = page.locator('input[type="password"]');
  if (await passwordDialogInput.count() && await passwordDialogInput.first().isVisible()) {
    await passwordDialogInput.first().fill(vncPassword);
    await page.getByRole("button", { name: /connect/i }).click();
  }
}

async function main() {
  const options = parseArgs(process.argv.slice(2));
  const browser = await chromium.launch({ headless: true });
  const context = await browser.newContext({
    ignoreHTTPSErrors: options.ignoreHttpsErrors === "true",
    viewport: { width: 1440, height: 900 },
  });
  const page = await context.newPage();

  try {
    await page.goto(options.url, { waitUntil: "networkidle", timeout: 60000 });
    const vncUrl = new URL("/vnc.html", options.url);
    vncUrl.searchParams.set("autoconnect", "1");
    vncUrl.searchParams.set("resize", "remote");
    vncUrl.searchParams.set("password", options.vncPassword);
    await page.goto(vncUrl.toString(), { waitUntil: "networkidle", timeout: 60000 });
    await maybeEnterPassword(page, options.vncPassword);
    await waitForCanvasActivity(page);
    await page.screenshot({ path: options.screenshot, fullPage: true });
  } finally {
    await context.close();
    await browser.close();
  }
}

main().catch((error) => {
  die(error instanceof Error ? error.message : String(error));
});
