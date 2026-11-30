import {makeScene2D} from '@motion-canvas/2d';
import {all, createRef, easeInCubic, easeOutCubic, waitFor} from '@motion-canvas/core';
import {Caption} from '../../components/Caption';
import {NowPlaying, nfcTap} from '../../components/Effects';
import {Backdrop, Phone} from '../../components/Stage';
import {TitleCard} from '../../components/TitleCard';
import {theme} from '../../components/theme';
import {captions, tapRipples} from '../../lib/drivers';
import {forLanguage, renderOptions} from '../../lib/language';
import {MarksFile, Timeline} from '../../lib/marks';
import type English from './text.en.json';

// Every language's recording (recordings/kids_mode/<lang>/) and texts; the
// render picks one with `--lang` (render.mjs → VITE_LANG).
const {lang, lightBlur, phoneShadow} = renderOptions();
const clip = forLanguage(
  import.meta.glob<string>('../../../recordings/kids_mode/*/clip.mp4', {eager: true, import: 'default'}),
  lang, 'recording',
);
const blurredClip = lightBlur
  ? forLanguage(
      import.meta.glob<string>('../../../recordings/kids_mode/*/backdrop.mp4', {eager: true, import: 'default'}),
      lang, 'backdrop.mp4',
    )
  : clip;
const marks = forLanguage(
  import.meta.glob<MarksFile>('../../../recordings/kids_mode/*/marks.json', {eager: true, import: 'default'}),
  lang, 'marks.json',
);
const text = forLanguage(
  import.meta.glob<typeof English>('./text.*.json', {eager: true, import: 'default'}),
  lang, 'text.<lang>.json',
);

/** Logical window size of the Linux recording (record_journey.sh). */
const aspect = 412 / 915;
const phoneX = 480;
const captionX = -380;

/** The two NFC cards look the same when scanned and when played. */
const cardA = {
  label: text.cards.a,
  colors: [theme.accent, '#FF9F6B'] as [string, string],
  glyph: '♪',
};
const cardB = {
  label: text.cards.b,
  colors: ['#F7A93B', '#E2563B'] as [string, string],
  glyph: '♫',
};

/** nfcTap's swoop time: the card arrives when the app sees it (the mark). */
const swoop = 0.85;

export default makeScene2D(function* (view) {
  const tl = new Timeline(marks);
  const start = tl.t('start');
  const backdrop = createRef<Backdrop>();
  const phone = createRef<Phone>();
  const caption = createRef<Caption>();
  const nowPlaying = createRef<NowPlaying>();
  const intro = createRef<TitleCard>();
  const outro = createRef<TitleCard>();

  view.fill(theme.shade);
  view.add(
    <>
      <Backdrop
        ref={backdrop}
        src={blurredClip}
        preblurred={lightBlur}
        aspect={aspect}
        time={start}
        opacity={0}
      />
      <Phone
        ref={phone}
        src={clip}
        aspect={aspect}
        time={start}
        shadow={phoneShadow}
        x={phoneX + 160}
        opacity={0}
      />
      <Caption ref={caption} x={captionX} y={-70} />
      <NowPlaying ref={nowPlaying} offset={[-1, 0]} x={captionX - 350} y={300} />
      <TitleCard ref={intro} {...text.intro} />
      <TitleCard ref={outro} {...text.outro} />
    </>,
  );

  // ---- Intro
  yield* backdrop().opacity(1, 0.8);
  yield* intro().enter();
  yield* waitFor(1.4);
  yield* intro().exit();

  // ---- The recording plays; everything below waits for its marks.
  yield* all(
    phone().opacity(1, 0.7, easeOutCubic),
    phone().x(phoneX, 0.8, easeOutCubic),
  );
  tl.start('start');
  backdrop().video().play();
  phone().video().play();

  yield tapRipples(tl, phone());
  yield captions(tl, caption(), text.captions);

  // Setting up: each new card is held to the phone once.
  for (const [mark, card] of [
    ['scan_card_a', cardA],
    ['scan_card_b', cardB],
  ] as const) {
    yield* tl.until(mark, swoop);
    yield nfcTap(view, phone().nfcSpot(), card.label, card.colors, card.glyph, 1.6);
  }

  // Kids Mode: the same cards play.
  const eqSeconds = tl.t('end') - tl.t('tap_card_a') + 3;
  for (const [mark, card] of [
    ['tap_card_a', cardA],
    ['tap_card_b', cardB],
  ] as const) {
    yield* tl.until(mark, swoop);
    yield nfcTap(view, phone().nfcSpot(), card.label, card.colors, card.glyph);
    yield* tl.until(mark);
    yield nowPlaying().show(card.label);
    if (card === cardA) yield nowPlaying().animate(eqSeconds);
  }

  // Back to the parent area.
  yield* tl.until('unlock');
  yield nowPlaying().hide();

  // ---- Outro
  yield* tl.until('end');
  yield* all(
    caption().hide(),
    phone().opacity(0, 0.6, easeInCubic),
    phone().x(phoneX + 160, 0.6, easeInCubic),
  );
  yield* outro().enter();
  yield* waitFor(3);
  yield* all(outro().exit(), backdrop().opacity(0, 1));
});
