#!/usr/bin/env bash
# Exports the committed HEAD of this (private) repo into the public repo as
# ONE new commit, so the public history never contains the private history
# (old commits, other author emails) or the files listed in EXCLUDE.
#
# Usage: scripts/export_public.sh <public-repo-dir> [tag]
#   <public-repo-dir>  a clone of github.com/development-lauti/code (created
#                      with `git init -b main` on first use)
#   [tag]              e.g. v1.0.0; tags the new public commit
# Nothing is pushed: review, then `git -C <dir> push origin main --tags`.
set -euo pipefail
cd "$(dirname "$0")/.."

dest=${1:?usage: scripts/export_public.sh <public-repo-dir> [tag]}
tag=${2:-}
author='Peter Schuch <limonaturan@gmail.com>'
EXCLUDE=(
  reddit.md                                            # tester-recruiting notes
  third_party/nfc_manager/example/android/local.properties  # local SDK path
  video/audio/music.mp3                                # YouTube Audio Library track
  secrets/podcast_index.json                           # Podcast Index API key + secret
)

if [[ -n $(git status --porcelain) ]]; then
  echo "export_public: commit or stash your changes first" >&2; exit 1
fi
version=$(sed -n 's/^version: //p' pubspec.yaml)

mkdir -p "$dest"
[[ -d $dest/.git ]] || git -C "$dest" init -q -b main
# Replace the public tree with HEAD's tree (removed files disappear too).
git -C "$dest" rm -rq --ignore-unmatch . >/dev/null
git archive HEAD | tar -x -C "$dest"
for f in "${EXCLUDE[@]}"; do rm -f "$dest/$f"; done

# Safety net: no value from a private secrets file may reach the public tree.
for secrets in secrets/*.json; do
  [[ $secrets == *.example.json ]] && continue
  while IFS= read -r value; do
    if grep -rqF --exclude-dir=.git -- "$value" "$dest"; then
      echo "export_public: a value from $secrets is in $dest, aborting." >&2
      echo "  Nothing was committed there; don't commit or push it." >&2
      exit 1
    fi
  done < <(python3 -I -c 'import json,sys; [print(v) for v in json.load(open(sys.argv[1])).values() if v]' "$secrets")
done

git -C "$dest" add -A
if git -C "$dest" diff --cached --quiet; then
  echo "export_public: nothing changed since the last export"; exit 0
fi
GIT_AUTHOR_NAME=${author% <*} GIT_AUTHOR_EMAIL=$(sed 's/.*<\(.*\)>/\1/' <<<"$author") \
GIT_COMMITTER_NAME=${author% <*} GIT_COMMITTER_EMAIL=$(sed 's/.*<\(.*\)>/\1/' <<<"$author") \
  git -C "$dest" commit -q -m "Lauti $version"
[[ -n $tag ]] && git -C "$dest" tag -a "$tag" -m "Lauti $version"
git -C "$dest" log --oneline -1
echo "export_public: review $dest, then: git -C $dest push origin main --tags"
