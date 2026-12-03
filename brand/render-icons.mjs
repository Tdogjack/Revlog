// Renders the app icon PNGs from the SVG sources in this folder.
// Run from the repo root: node brand/render-icons.mjs
import sharp from "sharp";
import { readFileSync } from "node:fs";

const read = (name) => readFileSync(new URL(name, import.meta.url));
const icon = read("revlog-icon.svg");
const mark = read("revlog-mark.svg");
const mono = read("revlog-mark-mono.svg");
const out = (p) => new URL(`../${p}`, import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, "$1");

const png = (svg, size) => sharp(svg, { density: 72 * (size / 1024) * 2 }).resize(size, size).png();

// Mark scaled into a transparent square, for Android's adaptive icon safe zone and the splash.
async function inset(svg, size, scale) {
  const inner = Math.round(size * scale);
  const buf = await png(svg, inner).toBuffer();
  const pad = Math.round((size - inner) / 2);
  return sharp({ create: { width: size, height: size, channels: 4, background: { r: 0, g: 0, b: 0, alpha: 0 } } })
    .composite([{ input: buf, left: pad, top: pad }])
    .png();
}

// iOS rejects app icons with an alpha channel, so flatten the full icon.
for (const p of ["mobile/assets/images/icon.png", "ios/Revlog/Assets.xcassets/AppIcon.appiconset/icon.png", "ios/Revlog/Assets.xcassets/Logo.imageset/logo.png"]) {
  await png(icon, 1024).flatten({ background: "#1c1c1e" }).toFile(out(p));
}
await (await inset(mark, 1024, 0.66)).toFile(out("mobile/assets/images/android-icon-foreground.png"));
await (await inset(mono, 1024, 0.66)).toFile(out("mobile/assets/images/android-icon-monochrome.png"));
await png(mark, 512).toFile(out("mobile/assets/images/splash-icon.png"));
await png(icon, 48).toFile(out("mobile/assets/images/favicon.png"));
await png(icon, 180).flatten({ background: "#1c1c1e" }).toFile(out("src/app/apple-icon.png"));
console.log("done");
