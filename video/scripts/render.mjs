// Renders a journey without opening the editor by hand:
//
//   npm run render -- kids_mode [--lang de] [--light-blur] [--no-shadow]
//
// First checks that every caption is on screen long enough to read
// (check_reading.mjs) and stops if one isn't. Then starts the Vite dev
// server, opens the Motion Canvas editor in headless Chrome, presses Render
// and waits for it to finish. The ffmpeg exporter writes output/<journey>.mp4
// (settings in src/<journey>.meta), which is renamed to
// output/<journey>_<lang>.mp4. If audio/music.mp3 exists, it is laid under
// the video with fades: output/<journey>_<lang>_music.mp4, and the version
// without music is deleted.
//
// --lang xx      recording recordings/<journey>/xx/ and text.xx.json (default en)
// --light-blur   background blurred once by ffmpeg (backdrop.mp4) instead of
//                every frame: faster, a little less smooth; adds _lightblur
// --no-shadow    no soft shadow under the phone (it is blurred every frame)
//
// The options reach the scene as VITE_* env variables (src/lib/language.ts).
import {spawnSync} from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import puppeteer from 'puppeteer';
import {createServer} from 'vite';
import {addMusic, defaultTrack} from './add_music.mjs';
import {checkReading} from './check_reading.mjs';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const args = process.argv.slice(2);
const option = name => {
  const i = args.indexOf(name);
  return i >= 0 ? args[i + 1] : undefined;
};
const lang = option('--lang') ?? 'en';
const lightBlur = args.includes('--light-blur');
const noShadow = args.includes('--no-shadow');
const journey =
  args.find((a, i) => !a.startsWith('--') && args[i - 1] !== '--lang') ??
  'kids_mode';
// The exporter always writes output/<journey>.mp4; renamed after the render.
const rendered = path.join(root, 'output', `${journey}.mp4`);
const output = path.join(
  root,
  'output',
  `${journey}_${lang}${lightBlur ? '_lightblur' : ''}${noShadow ? '_noshadow' : ''}.mp4`,
);

if (!fs.existsSync(path.join(root, 'src', `${journey}.ts`))) {
  console.error(`No project src/${journey}.ts`);
  process.exit(1);
}
if (!checkReading(journey, lang)) process.exit(1);
process.env.VITE_LANG = lang;
if (noShadow) process.env.VITE_NO_SHADOW = '1';
if (lightBlur) {
  process.env.VITE_LIGHT_BLUR = '1';
  makeBackdrop();
}

/**
 * recordings/<journey>/<lang>/backdrop.mp4: the clip at quarter size,
 * blurred, darkened and saturated like Backdrop's filters (blur(80) on screen
 * is about sigma 7.5 at this size). Remade when the clip is newer.
 */
function makeBackdrop() {
  const dir = path.join(root, 'recordings', journey, lang);
  const clip = path.join(dir, 'clip.mp4');
  const backdrop = path.join(dir, 'backdrop.mp4');
  if (
    fs.existsSync(backdrop) &&
    fs.statSync(backdrop).mtimeMs > fs.statSync(clip).mtimeMs
  ) {
    return;
  }
  console.log('Blurring the backdrop clip ...');
  const r = spawnSync('ffmpeg', [
    '-loglevel', 'error', '-y', '-i', clip, '-an',
    '-vf', 'scale=206:-2,gblur=sigma=7.5,eq=saturation=1.25,' +
      'colorchannelmixer=rr=0.55:gg=0.55:bb=0.55',
    '-c:v', 'libx264', '-crf', '20', '-pix_fmt', 'yuv420p', backdrop,
  ], {stdio: 'inherit'});
  if (r.status !== 0) process.exit(1);
}

const server = await createServer({
  root,
  configFile: path.join(root, 'vite.config.ts'),
  // No file watching: a render never reloads, and watching can hit the
  // system's inotify limit while an editor is open (ENOSPC).
  server: {port: 0, strictPort: false, watch: {ignored: ['**']}},
  logLevel: 'warn',
});
await server.listen();
const base = server.resolvedUrls.local[0];

const browser = await puppeteer.launch({
  headless: true,
  args: ['--autoplay-policy=no-user-gesture-required', '--mute-audio'],
  defaultViewport: {width: 1600, height: 1000},
  // A render takes minutes; don't let single CDP calls time out.
  protocolTimeout: 0,
});

let failed = false;
try {
  const page = await browser.newPage();
  page.on('pageerror', e => console.error('page error:', e.message));
  page.on('console', m => {
    if (m.type() === 'error') console.error('console:', m.text());
  });
  const before = fs.existsSync(rendered) ? fs.statSync(rendered).mtimeMs : 0;

  // With several projects the editor is at /src/<journey> (the project
  // file's path); with one, only at /. Never fall back to / with several
  // projects: that is the project index, not this journey.
  let response = await page.goto(`${base}src/${journey}`, {
    waitUntil: 'networkidle0',
    timeout: 120_000,
  });
  if (response?.status() === 404) {
    response = await page.goto(base, {waitUntil: 'networkidle0', timeout: 120_000});
  }
  console.log(`Opened ${page.url()}`);
  const button = await page.waitForSelector('#render', {timeout: 60_000});
  await button.click();
  await page.waitForSelector('[data-rendering]', {timeout: 30_000});
  console.log('Rendering ...');
  const started = Date.now();
  // Poll instead of one long wait, and show progress.
  for (;;) {
    await new Promise(r => setTimeout(r, 5000));
    if (!(await page.$('[data-rendering]'))) break;
    if (Date.now() - started > 60 * 60_000) throw new Error('Render took over an hour');
    const sec = Math.round((Date.now() - started) / 1000);
    if (sec % 30 < 5) console.log(`  ... ${sec} s`);
  }
  // The exporter finalizes the file after the editor reports completion.
  for (let i = 0; i < 60; i++) {
    if (fs.existsSync(rendered) && fs.statSync(rendered).mtimeMs > before) break;
    await new Promise(r => setTimeout(r, 500));
  }
  await new Promise(r => setTimeout(r, 2000));
  if (!fs.existsSync(rendered) || fs.statSync(rendered).mtimeMs <= before) {
    throw new Error('No new output file');
  }
  fs.renameSync(rendered, output);
  console.log(
    `Rendered ${path.relative(root, output)} in ${Math.round((Date.now() - started) / 1000)} s`,
  );
} catch (e) {
  console.error(e);
  failed = true;
  const [page] = (await browser.pages()).slice(-1);
  fs.mkdirSync(path.join(root, 'output'), {recursive: true});
  await page?.screenshot({path: path.join(root, 'output', 'render-failed.png')});
  console.error('Editor screenshot: output/render-failed.png');
} finally {
  await browser.close();
  await server.close();
}

if (!failed && fs.existsSync(defaultTrack)) {
  failed = !addMusic(output);
  if (!failed) fs.rmSync(output);
}

process.exit(failed ? 1 : 0);
