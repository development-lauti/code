# Next steps (state of 2 Dec 2026)

The 4 journeys (kids_mode, kids_controls, own_audio, several_phones) have one headline-only caption per step, in en/de/es/fr. Setup and commands: [README.md](README.md).

## Done

| Video | de | en | es | fr |
|---|---|---|---|---|
| kids_mode | YouTube `q-Pw14R_DhA`, on the website | YouTube `ApNez8OJqZE`, on the website | rendered | rendered |
| kids_controls | rendered | rendered (thin client) | rendered (thin client) | rendered (thin client) |
| own_audio | YouTube `9-Rf1lLVaZI`, on the website | rendered (thin client) | rendered (thin client) | rendered (thin client) |
| several_phones | YouTube `vSvNAZx24U0`, on the website | rendering on the main machine | to do | to do |

several_phones now ends with sharing the set as a file and importing it on phone 2, so its old recordings are outdated. Recording it failed on the thin client (phone B never found phone A, likely mDNS), so it is recorded and rendered on the main machine.

"Rendered" means `output/<journey>_<lang>_lightblur_music.mp4` on the main machine (output/ is gitignored).

## 1. Render the other 9 videos overnight

`scripts/overnight.sh` does kids_controls, own_audio and several_phones in en, es, fr. It records a journey only if `recordings/<journey>/<lang>/` has no clip yet, then renders with `--light-blur` (about 20 min each, so about 3 h, plus about 3 min per recording). Progress: `output/overnight.log`.

On the thin client:

```bash
git pull
cd video && npm install && cd ..             # if package.json changed or first time
# Optional, saves the recordings: copy them from the main machine
#   rsync -a <main>:Code/lauti/video/recordings/ video/recordings/
nohup video/scripts/overnight.sh > /dev/null 2>&1 &
```

The music (`audio/music.mp3`, "Vibe Tracks - Undeniable" from the YouTube Audio Library) comes with `git pull`: it is committed to the private Gitea only, and `scripts/export_public.sh` leaves it out of the public repo. Don't push it anywhere public. A video that is already in `output/` is skipped.

Recording needs `xvfb`, `ffmpeg`, `pulseaudio-utils`, Flutter, and `../lauti-pages` next to this repo (the demo sets). own_audio needs internet (Navidrome's demo server). The script retries a failed recording 3 times; a recording that still fails, or a render that fails, is listed as FAILED in the log with its log file. Rerun just those: `video/scripts/overnight.sh own_audio:fr several_phones:es`.

In the morning: `cat video/output/overnight.log`, then watch the videos.

## 2. YouTube and the website

- Upload kids_mode en/es/fr (and later the others). For each, a title and description per language.
- Website (`../lauti-pages`, pushing deploys it): German is live with the kids_mode video. For en/es/fr, still to do once their YouTube links exist:
  - click-to-play embed on `content/<lang>/index.html` like `content/de/index.html` (poster: title-card frame at 1.8 s → `site/assets/video/kids-mode-<lang>.webp`), replacing the flow storyboard figure;
  - the YouTube section in `content/<lang>/privacy.html` (like section 14 in German, then renumber the last two);
  - review locally, commit, push. The en/es/fr guide texts and storyboards are done but not yet committed there.
- Later, embed the other journey videos on their guide pages (little-kids/older-kids, own-audio, several-phones).
