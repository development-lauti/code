// Lays a music track under finished videos, without rendering again:
//
//   npm run music                              # every output/*.mp4
//   npm run music -- output/kids_mode_de.mp4   # just these
//   npm run music -- --track other.ogg         # another track than audio/music.mp3
//
// Writes <video>_music.mp4 next to each video. The picture is copied as is,
// so this takes seconds. The track fades in and out and loops if it is
// shorter than the video. render.mjs calls this after each render when
// audio/music.mp3 exists.
import {spawnSync} from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
export const defaultTrack = path.join(root, 'audio', 'music.mp3');

/** Writes [video] with [track] under it as <video>_music.mp4. */
export function addMusic(video, track = defaultTrack) {
  const probe = spawnSync('ffprobe', [
    '-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', video,
  ]);
  const duration = parseFloat(probe.stdout.toString());
  if (!(duration > 0)) {
    console.error(`Can't read the length of ${video}`);
    return false;
  }
  const withMusic = video.replace(/\.mp4$/, '_music.mp4');
  const fadeOut = Math.max(0, duration - 3);
  const r = spawnSync('ffmpeg', [
    '-loglevel', 'error', '-y', '-i', video, '-stream_loop', '-1', '-i', track,
    '-filter_complex',
    `[1:a]atrim=0:${duration},afade=t=in:d=1.5,afade=t=out:st=${fadeOut}:d=3,volume=0.8[a]`,
    '-map', '0:v', '-map', '[a]', '-c:v', 'copy', '-c:a', 'aac', '-b:a', '192k',
    '-t', String(duration), withMusic,
  ], {stdio: 'inherit'});
  if (r.status !== 0) return false;
  console.log(`With music: ${path.relative(root, withMusic)}`);
  return true;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const args = process.argv.slice(2);
  const t = args.indexOf('--track');
  const track = t >= 0 ? path.resolve(args[t + 1]) : defaultTrack;
  let videos = t < 0 ? args : args.filter((_, i) => i !== t && i !== t + 1);
  if (!videos.length) {
    const out = path.join(root, 'output');
    videos = fs
      .readdirSync(out)
      .filter(f => f.endsWith('.mp4') && !f.endsWith('_music.mp4'))
      // output/<journey>.mp4 is the exporter's file while a render runs.
      .filter(f => f.includes('_'))
      .map(f => path.join(out, f));
  }
  if (!fs.existsSync(track)) {
    console.error(`No music track at ${path.relative(process.cwd(), track)}`);
    process.exit(1);
  }
  let ok = true;
  for (const v of videos) ok = addMusic(path.resolve(v), track) && ok;
  process.exit(ok ? 0 : 1);
}
