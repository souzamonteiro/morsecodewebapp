// Generates Android icon and splash screen assets from a single 512x512 source.
import sharp from 'sharp';
import { mkdirSync } from 'fs';
import { join } from 'path';

const SRC_ICON = '../icons/icon-512x512.png';
const OUT_RES = 'res';

// Android icon sizes (mipmap)
const icons = [
  { dir: 'mipmap-ldpi',    size: 36  },
  { dir: 'mipmap-mdpi',    size: 48  },
  { dir: 'mipmap-hdpi',    size: 72  },
  { dir: 'mipmap-xhdpi',   size: 96  },
  { dir: 'mipmap-xxhdpi',  size: 144 },
  { dir: 'mipmap-xxxhdpi', size: 192 },
];

for (const { dir, size } of icons) {
  const outDir = join(OUT_RES, dir);
  mkdirSync(outDir, { recursive: true });
  await sharp(SRC_ICON)
    .resize(size, size)
    .toFile(join(outDir, 'icon.png'));
  console.log(`icon ${dir}: ${size}x${size}`);
}

// Android 12+ splash screen icon (AndroidWindowSplashScreenAnimatedIcon)
// Android renders this in a 240dp circle inscribed in a 288dp square.
// Safe rule: icon content should occupy the inner ~66% (192dp) of the 288dp canvas.
const SPLASH_CANVAS = 864;   // 288dp × 3x
const SPLASH_ICON   = 400;   // ~46% of canvas — comfortably inside the 240dp clip circle

const splashDir = join(OUT_RES, 'drawable-nodpi');
mkdirSync(splashDir, { recursive: true });

const iconBuf = await sharp(SRC_ICON)
  .resize(SPLASH_ICON, SPLASH_ICON)
  .toBuffer();

await sharp({
  create: {
    width: SPLASH_CANVAS,
    height: SPLASH_CANVAS,
    channels: 4,
    background: { r: 26, g: 42, b: 108, alpha: 0 }, // transparent — Android fills #1a2a6c bg
  }
})
  .composite([{ input: iconBuf, gravity: 'centre' }])
  .png()
  .toFile(join(splashDir, 'splash_icon.png'));

console.log(`splash icon: ${SPLASH_CANVAS}x${SPLASH_CANVAS}px canvas, icon ${SPLASH_ICON}px centred`);
console.log('\nDone.');
