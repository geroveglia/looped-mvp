#!/usr/bin/env node
/**
 * Generates the Looped app icon into assets/.
 *
 * Written by hand (zlib is the only dependency) so the icon is reproducible
 * from source instead of being an opaque binary someone has to re-draw in an
 * image editor. Tweak the constants below and re-run:
 *
 *   node tool/generate_icon.js
 *   dart run flutter_launcher_icons
 *
 * Produces:
 *   assets/logo.png             1024², full bleed — legacy launcher icon + iOS
 *   assets/logo_foreground.png  1024², transparent, inside the adaptive-icon
 *                               safe zone — Android 8+ adaptive foreground
 *
 * The mark is a loop drawn as a comet: a ring whose alpha ramps from nothing
 * at the tail to solid at the head, with a rounded cap. Reads as "loop" at
 * 48px and does not turn to mush at 1024px.
 */

const fs = require('fs');
const path = require('path');
const zlib = require('zlib');

const SIZE = 1024;

// Palette lifted from lib/ui/app_theme.dart.
const ACCENT_LIGHT = [0x00, 0xff, 0xb8];
const ACCENT_DARK = [0x00, 0xa6, 0x7d];
const BG_CENTER = [0x10, 0x1a, 0x16];
const BG_EDGE = [0x00, 0x00, 0x00];

const clamp01 = (v) => (v < 0 ? 0 : v > 1 ? 1 : v);
const lerp = (a, b, t) => a + (b - a) * t;
const lerpRgb = (a, b, t) => [
  lerp(a[0], b[0], t),
  lerp(a[1], b[1], t),
  lerp(a[2], b[2], t),
];

/** Smooth 0→1 transition across [edge0, edge1]; the analytic antialiasing. */
function smoothstep(edge0, edge1, x) {
  const t = clamp01((x - edge0) / (edge1 - edge0));
  return t * t * (3 - 2 * t);
}

/**
 * Renders the loop mark.
 *
 * @param {number} radiusRatio  ring centreline radius, as a fraction of SIZE
 * @param {boolean} withBackground  paint the dark backdrop, or leave alpha 0
 */
function render(radiusRatio, withBackground) {
  const px = Buffer.alloc(SIZE * SIZE * 4);
  const c = SIZE / 2;
  const R = SIZE * radiusRatio;
  const T = SIZE * radiusRatio * 0.35; // stroke width
  const half = T / 2;
  const aa = 1.0; // one pixel of feathering

  // Head of the comet, at the top of the ring.
  const headX = c;
  const headY = c - R;

  for (let y = 0; y < SIZE; y++) {
    for (let x = 0; x < SIZE; x++) {
      const dx = x + 0.5 - c;
      const dy = y + 0.5 - c;
      const dist = Math.hypot(dx, dy);

      // --- backdrop -----------------------------------------------------
      let r = 0, g = 0, b = 0, a = 0;
      if (withBackground) {
        const t = clamp01(dist / (SIZE * 0.72));
        const bg = lerpRgb(BG_CENTER, BG_EDGE, t);
        [r, g, b] = bg;
        a = 255;
      }

      // --- ring ---------------------------------------------------------
      // Angle measured from the top, going clockwise, normalised to [0,1).
      let ang = Math.atan2(dx, -dy);
      if (ang < 0) ang += Math.PI * 2;
      const t = ang / (Math.PI * 2);

      const ringCoverage =
        1 - smoothstep(half - aa, half + aa, Math.abs(dist - R));

      // Tail fades in over the first ~30% of the sweep; the rest is solid.
      const tail = smoothstep(0.0, 0.3, t);

      // Rounded cap so the head is a dome, not a guillotine cut.
      const capDist = Math.hypot(x + 0.5 - headX, y + 0.5 - headY);
      const cap = 1 - smoothstep(half - aa, half + aa, capDist);

      const ringAlpha = ringCoverage * tail;
      const strokeAlpha = Math.max(ringAlpha, cap);
      if (strokeAlpha > 0) {
        // The cap straddles t=0, where the sweep gradient is at its darkest.
        // Colouring it by position would paint the head the colour of the
        // tail; pin it to the head colour instead.
        const colorT = cap > ringAlpha ? 1 : clamp01(t);
        const [sr, sg, sb] = lerpRgb(ACCENT_DARK, ACCENT_LIGHT, colorT);
        // Source-over onto whatever the backdrop left behind.
        const outA = strokeAlpha + (a / 255) * (1 - strokeAlpha);
        r = (sr * strokeAlpha + r * (a / 255) * (1 - strokeAlpha)) / outA;
        g = (sg * strokeAlpha + g * (a / 255) * (1 - strokeAlpha)) / outA;
        b = (sb * strokeAlpha + b * (a / 255) * (1 - strokeAlpha)) / outA;
        a = outA * 255;
      }

      const i = (y * SIZE + x) * 4;
      px[i] = Math.round(clamp01(r / 255) * 255);
      px[i + 1] = Math.round(clamp01(g / 255) * 255);
      px[i + 2] = Math.round(clamp01(b / 255) * 255);
      px[i + 3] = Math.round(Math.min(255, a));
    }
  }
  return px;
}

// --- minimal PNG encoder (8-bit RGBA, no interlace) ----------------------

const CRC_TABLE = (() => {
  const t = new Int32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    t[n] = c;
  }
  return t;
})();

function crc32(buf) {
  let c = -1;
  for (let i = 0; i < buf.length; i++) c = CRC_TABLE[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  return (c ^ -1) >>> 0;
}

function chunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length);
  const body = Buffer.concat([Buffer.from(type, 'ascii'), data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(body));
  return Buffer.concat([len, body, crc]);
}

function encodePng(pixels, size) {
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(size, 0);
  ihdr.writeUInt32BE(size, 4);
  ihdr[8] = 8; // bit depth
  ihdr[9] = 6; // colour type: RGBA
  ihdr[10] = 0; // deflate
  ihdr[11] = 0; // adaptive filtering
  ihdr[12] = 0; // no interlace

  // Filter byte 0 (None) in front of every scanline.
  const raw = Buffer.alloc(size * (size * 4 + 1));
  for (let y = 0; y < size; y++) {
    raw[y * (size * 4 + 1)] = 0;
    pixels.copy(raw, y * (size * 4 + 1) + 1, y * size * 4, (y + 1) * size * 4);
  }

  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', ihdr),
    chunk('IDAT', zlib.deflateSync(raw, { level: 9 })),
    chunk('IEND', Buffer.alloc(0)),
  ]);
}

// --- main ----------------------------------------------------------------

const outDir = path.join(__dirname, '..', 'assets');
fs.mkdirSync(outDir, { recursive: true });

const targets = [
  // Full bleed: the mark takes most of the tile.
  { file: 'logo.png', radius: 0.3, background: true },
  // Adaptive foreground: launchers crop to roughly the middle 66% and may
  // shrink further while animating, so the mark has to sit well inside.
  { file: 'logo_foreground.png', radius: 0.2, background: false },
];

for (const { file, radius, background } of targets) {
  const png = encodePng(render(radius, background), SIZE);
  const dest = path.join(outDir, file);
  fs.writeFileSync(dest, png);
  console.log(`${dest}  ${SIZE}x${SIZE}  ${(png.length / 1024).toFixed(1)} KB`);
}
