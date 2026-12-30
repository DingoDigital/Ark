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
for (const s of sizes) pngs.push(await draw(s, s <= 40 ? near : all, .2));
const head = Buffer.alloc(6 + 16 * sizes.length); head.writeUInt16LE(1, 2); head.writeUInt16LE(sizes.length, 4);
let at = head.length;
sizes.forEach((s, i) => { const o = 6 + 16 * i; head[o] = head[o + 1] = s % 256; head.writeUInt16LE(1, o + 4); head.writeUInt16LE(32, o + 6); head.writeUInt32LE(pngs[i].length, o + 8); head.writeUInt32LE(at, o + 12); at += pngs[i].length; });
fs.writeFileSync(path.join(root, 'icons/app.ico'), Buffer.concat([head, ...pngs]));
await b.close();
// The same picture in the page's first frame, so it's there before anything loads.
const page = path.join(root, web === 'public' ? 'index.html' : 'web/index.html'), html = fs.readFileSync(page, 'utf8'), mark = svg.replace(/<!--[\s\S]*?-->|<\?xml[^>]*>| xmlns(:\w+)?="[^"]*"/g, '').trim().replace(/^<svg/, '<svg class="ff-mark"');
fs.writeFileSync(page, html.replace(/(<!-- MARK -->)[\s\S]*?(<!-- \/MARK -->)/, (_, a, z) => a + mark + z));
console.log('icons drawn');
