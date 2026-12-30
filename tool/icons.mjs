// Draws every icon from icon.svg (a whole scene that runs on past its edges): node tool/icons.mjs
import fs from 'node:fs';
import {createRequire} from 'node:module';
import path from 'node:path';
// The project's own Playwright, else the one Claude's cloud has for every folder.
const {chromium} = await import('@playwright/test').catch(() => createRequire('/')('playwright'));
const root = path.join(import.meta.dirname, '..'), svg = fs.readFileSync(path.join(root, 'icon.svg'), 'utf8');
const cloud = '/opt/pw-browsers/chromium', b = await chromium.launch(fs.existsSync(cloud) ? {executablePath: cloud} : {}), p = await b.newPage();
const web = fs.existsSync(path.join(root, 'public')) ? 'public' : 'web';
// [size, the part of the scene that shows, how round the corners are]
const draw = async (size, view, round = 0) => {
  await p.setViewportSize({width: size, height: size});
  await p.setContent(`<style>*{margin:0}body{background:transparent}svg{width:${size}px;height:${size}px;display:block;border-radius:${size * round}px}</style>${svg.replace(/viewBox="[^"]*"/, `viewBox="${view}"`)}`);
  return p.screenshot({omitBackground: true});
};
const all = '0 0 100 100', near = '12 6 76 76';
// Android cuts its own shape out of the middle two thirds; the rest only shows when the icon moves.
for (const [file, size, view, round] of [['icons/app-1024.png', 1024, all], ['icons/foreground-432.png', 432, '-25 -25 150 150'], ['icons/hub-96.png', 96, all], [web + '/icon-180.png', 180, all], [web + '/icon-192.png', 192, all], [web + '/icon-512.png', 512, all], [web + '/favicon.png', 64, near, .22]]) {
  fs.mkdirSync(path.join(root, path.dirname(file)), {recursive: true}); fs.writeFileSync(path.join(root, file), await draw(size, view, round));
}
// Windows: one file with every size; the small ones come closer, so the boat stays clear.
const sizes = [16, 20, 24, 32, 40, 48, 64, 256], pngs = [];
// Only the largest stays a PNG: some corners of Windows can't show small ones that way, so those are plain pixels.
const plain = async (png, s) => {
  const px = Buffer.from(await p.evaluate(async ([d, s]) => { const i = new Image(); i.src = 'data:image/png;base64,' + d; await i.decode(); const c = new OffscreenCanvas(s, s).getContext('2d'); c.drawImage(i, 0, 0); return [...c.getImageData(0, 0, s, s).data]; }, [png.toString('base64'), s]));
  const head = Buffer.alloc(40), rows = Buffer.alloc(s * s * 4), line = Math.ceil(s / 32) * 4, mask = Buffer.alloc(line * s);
  head.writeUInt32LE(40, 0); head.writeInt32LE(s, 4); head.writeInt32LE(s * 2, 8); head.writeUInt16LE(1, 12); head.writeUInt16LE(32, 14); head.writeUInt32LE(rows.length + mask.length, 20);
  for (let y = 0; y < s; y++) for (let x = 0; x < s; x++) { const a = (y * s + x) * 4, o = ((s - 1 - y) * s + x) * 4; rows[o] = px[a + 2]; rows[o + 1] = px[a + 1]; rows[o + 2] = px[a]; rows[o + 3] = px[a + 3]; if (px[a + 3] === 0) mask[(s - 1 - y) * line + (x >> 3)] |= 128 >> (x & 7); }
  return Buffer.concat([head, rows, mask]);
};
for (const s of sizes) { const png = await draw(s, s <= 40 ? near : all, .2); pngs.push(s < 256 ? await plain(png, s) : png); }
const head = Buffer.alloc(6 + 16 * sizes.length); head.writeUInt16LE(1, 2); head.writeUInt16LE(sizes.length, 4);
let at = head.length;
sizes.forEach((s, i) => { const o = 6 + 16 * i; head[o] = head[o + 1] = s % 256; head.writeUInt16LE(1, o + 4); head.writeUInt16LE(32, o + 6); head.writeUInt32LE(pngs[i].length, o + 8); head.writeUInt32LE(at, o + 12); at += pngs[i].length; });
fs.writeFileSync(path.join(root, 'icons/app.ico'), Buffer.concat([head, ...pngs]));
await b.close();
// The same picture in the page's first frame, so it's there before anything loads.
const page = path.join(root, web === 'public' ? 'index.html' : 'web/index.html'), html = fs.readFileSync(page, 'utf8'), mark = svg.replace(/<!--[\s\S]*?-->|<\?xml[^>]*>| xmlns(:\w+)?="[^"]*"/g, '').trim().replace(/^<svg/, '<svg class="ff-mark"');
fs.writeFileSync(page, html.replace(/(<!-- MARK -->)[\s\S]*?(<!-- \/MARK -->)/, (_, a, z) => a + mark + z));
console.log('icons drawn');
