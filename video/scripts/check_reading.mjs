// Checks that every caption of a journey stays on screen long enough to read:
//
//   npm run check -- kids_mode [lang]
//
// A caption is shown from its mark until the next caption's mark (the last
// one until `end`). It needs MIN_SECONDS plus SECONDS_PER_WORD for each word
// of headline and body. Exits 1 and prints the table if one is too short.
// render.mjs runs this first, so a short caption fails before the render.
import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';

const MIN_SECONDS = 2;
const SECONDS_PER_WORD = 0.4;

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');

/** Returns true if all captions of [journey] in [lang] are readable. */
export function checkReading(journey, lang = 'en') {
  const marksFile = path.join(root, 'recordings', journey, lang, 'marks.json');
  const textFile = path.join(root, 'src', 'journeys', journey, `text.${lang}.json`);
  for (const f of [marksFile, textFile]) {
    if (!fs.existsSync(f)) {
      console.error(`Missing ${path.relative(root, f)}`);
      return false;
    }
  }
  const {marks} = JSON.parse(fs.readFileSync(marksFile, 'utf8'));
  const {captions} = JSON.parse(fs.readFileSync(textFile, 'utf8'));

  const missing = [...Object.keys(captions), 'end'].filter(k => !marks[k]);
  if (missing.length) {
    console.error(`Marks missing in marks.json: ${missing.join(', ')}. Re-record.`);
    return false;
  }

  const keys = Object.keys(captions).sort((a, b) => marks[a].t - marks[b].t);
  const words = s => (s ?? '').split(/\s+/).filter(Boolean).length;
  let ok = true;
  const rows = keys.map((key, i) => {
    const c = captions[key];
    const w = words(c.headline) + words(c.body);
    const needs = MIN_SECONDS + SECONDS_PER_WORD * w;
    const next = i + 1 < keys.length ? keys[i + 1] : 'end';
    const shown = marks[next].t - marks[key].t;
    const good = shown >= needs;
    ok &&= good;
    return {key, w, needs, shown, good};
  });

  const pad = Math.max(...keys.map(k => k.length));
  console.log(`Reading time, ${journey} (${lang}):`);
  for (const r of rows) {
    console.log(
      `  ${r.key.padEnd(pad)}  ${String(r.w).padStart(2)} words  ` +
        `needs ${r.needs.toFixed(1).padStart(4)} s  shown ${r.shown.toFixed(1).padStart(4)} s  ` +
        (r.good ? 'ok' : 'TOO SHORT'),
    );
  }
  if (!ok) {
    console.error(
      'Lengthen the holds in the journey test before the short captions\' next mark, then re-record.',
    );
  }
  return ok;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const [journey = 'kids_mode', lang = 'en'] = process.argv.slice(2);
  process.exit(checkReading(journey, lang) ? 0 : 1);
}
