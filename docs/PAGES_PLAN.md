# Plan: Public GitHub Pages site for Lauti (overview, tour, privacy; en/de/es/fr)

> Resumable: this plan is copied to `docs/PAGES_PLAN.md` in step 0. After each step, tick its box there and commit-free continue; after `/clear`, tell Claude "continue docs/PAGES_PLAN.md" and it picks the first unchecked step.

## Context
Public website for the store listing (Play Store needs a public privacy URL): overview, product tour, Datenschutzerklärung in en, de, es, fr (matches `lib/l10n/`). Target: `github.com/development-lauti/lauti` (only remote now is a local Gitea `origin`).
Sources: `store_entry.txt` (overview en+de), `data_protection.md` (privacy, German only), `assets/icon/*`, `assets/images/*`, tour strings in `lib/l10n/app_*.arb`.

## Approach
Hand-written static HTML/CSS in `site/` (no build tool, no external fonts/CDNs), deployed by a GitHub Actions workflow (`actions/deploy-pages`). `docs/` stays untouched except for this plan file.

```
site/ index.html (lang redirect) · style.css · assets/
      {en,de,es,fr}/ index.html tour.html privacy.html
.github/workflows/pages.yml   (upload-pages-artifact path: site)
```
Every page: nav (Overview/Tour/Privacy), language switcher to the same page, `<html lang>`, `hreflang`, footer with development.lauti@gmail.com. German privacy text is authoritative; other languages are translations with a note.

## Decisions to confirm (step 1)
- Push whole repo to GitHub (public source) vs. separate site-only repo/branch?
- Impressum wanted (needs name/address)?
- Translations (es/fr, en privacy) written by Claude; should be reviewed before legal reliance.

## Steps
- [x] 0. Copy this plan to `docs/PAGES_PLAN.md`; create branch `github-pages`.
- [x] 1. Decisions: GitHub gets site-only content (app source stays on Gitea; push only `site/` + workflow + README, e.g. via an orphan/separate clone); NO Impressum for now (user's choice; note: likely legally expected in DE for a store-promoting site — revisit); translations by Claude, to be reviewed.
- [x] 2. Check real history limit (`lib/datamodel/lauti.dart` `_maxEntries`; privacy text says 50, CLAUDE.md says 200) and fix `data_protection.md`. (Done: real limit is 200, data_protection.md fixed.)
- [x] 3. Skeleton: `site/style.css` (responsive, light/dark), `site/index.html` redirect, optimised copies of icon/images in `site/assets/`.
- [x] 4. English pages: overview, tour, privacy (+ shared nav/switcher pattern).
- [x] 5. German pages (reuse `store_entry.txt` and `data_protection.md`).
- [x] 6. Spanish pages.
- [x] 7. French pages.
- [x] 8. `.github/workflows/pages.yml`.
- [x] 9. Local verification: `python3 -m http.server -d site`; all 12 pages, links, switcher, mobile width, relative paths work under `/lauti/`. (Done: all 15 URLs return 200, 0 broken relative links; no visual/mobile screenshot check possible here — eyeball once in a browser.)
- [x] 10. Add GitHub remote and push (only after explicit confirmation); enable Pages → Source "GitHub Actions".
- [ ] 11. Confirm live URLs (`https://development-lauti.github.io/lauti/{lang}/privacy.html`), link from README, put privacy URL into Play Console.
