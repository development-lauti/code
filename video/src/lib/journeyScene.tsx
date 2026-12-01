import {makeScene2D} from '@motion-canvas/2d';
import {
  all,
  createRef,
  easeInCubic,
  easeOutCubic,
  ThreadGenerator,
  waitFor,
} from '@motion-canvas/core';
import {Caption, CaptionText} from '../components/Caption';
import {NowPlaying, nfcTap} from '../components/Effects';
import {Backdrop, Phone} from '../components/Stage';
import {TitleCard} from '../components/TitleCard';
import {theme} from '../components/theme';
import {captions, tapRipples} from './drivers';
import {forLanguage, renderOptions} from './language';
import {MarksFile, Timeline} from './marks';

/** What a journey's text.<lang>.json holds (kids_mode adds `cards`). */
export interface JourneyText {
  intro: {title: string; subtitle: string};
  outro: {title: string; subtitle: string};
  captions: Record<string, CaptionText>;
}

/**
 * The eager `import.meta.glob`s of one journey. Vite needs literal glob
 * paths, so each scene writes them out:
 *
 *   clips: import.meta.glob<string>('../../../recordings/<journey>/*\/clip.mp4', ...)
 */
export interface JourneyFiles<T extends JourneyText> {
  clips: Record<string, string>;
  backdrops: Record<string, string>;
  marks: Record<string, MarksFile>;
  texts: Record<string, T>;
}

/** Everything a journey's special beats can use. */
export interface JourneyContext<T extends JourneyText> {
  view: Parameters<Parameters<typeof makeScene2D>[0]>[0];
  tl: Timeline;
  phone: Phone;
  caption: Caption;
  nowPlaying: NowPlaying;
  text: T;
}

/** Logical window size of the Linux recording (record_journey.sh). */
const aspect = 412 / 915;
const phoneX = 480;
const captionX = -380;

/** nfcTap's swoop time: the card arrives when the app sees it (the mark). */
export const swoop = 0.85;

/**
 * The standard journey video: intro title, the phone with the recording
 * beside captions (tap ripples and captions follow the marks), outro title.
 * [beats] runs in parallel for anything special (NFC cards, now playing);
 * it starts when the clip starts.
 */
export function journeyScene<T extends JourneyText>(
  files: JourneyFiles<T>,
  beats?: (ctx: JourneyContext<T>) => ThreadGenerator,
) {
  const {lang, lightBlur, phoneShadow} = renderOptions();
  const clip = forLanguage(files.clips, lang, 'recording');
  const blurredClip = lightBlur
    ? forLanguage(files.backdrops, lang, 'backdrop.mp4')
    : clip;
  const marks = forLanguage(files.marks, lang, 'marks.json');
  const text = forLanguage(files.texts, lang, 'text.<lang>.json');

  return makeScene2D(function* (view) {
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

    yield* backdrop().opacity(1, 0.8);
    yield* intro().enter();
    yield* waitFor(1.4);
    yield* intro().exit();

    yield* all(
      phone().opacity(1, 0.7, easeOutCubic),
      phone().x(phoneX, 0.8, easeOutCubic),
    );
    tl.start('start');
    backdrop().video().play();
    phone().video().play();

    yield tapRipples(tl, phone());
    yield captions(tl, caption(), text.captions);
    if (beats) {
      yield beats({
        view,
        tl,
        phone: phone(),
        caption: caption(),
        nowPlaying: nowPlaying(),
        text,
      });
    }

    yield* tl.until('end');
    yield nowPlaying().hide();
    yield* all(
      caption().hide(),
      phone().opacity(0, 0.6, easeInCubic),
      phone().x(phoneX + 160, 0.6, easeInCubic),
    );
    yield* outro().enter();
    yield* waitFor(3);
    yield* all(outro().exit(), backdrop().opacity(0, 1));
  });
}

/** How long a card rests on the phone, and nfcTap's whole run (swoop in,
 * rest, 0.7 s exit). */
const nfcTapHold = 1.6;
const nfcTapSeconds = swoop + nfcTapHold + 0.7;

/** How an NFC card looks when it is held to the phone. */
export interface CardLook {
  label: string;
  colors: [string, string];
  glyph?: string;
}

export const cardLooks = {
  warm: ['#E2563B', '#FF9F6B'] as [string, string],
  amber: ['#F7A93B', '#E2563B'] as [string, string],
  night: ['#3B4A9C', '#7B6BD6'] as [string, string],
  sea: ['#2A7FA8', '#5CC6C9'] as [string, string],
};

/**
 * A card held to the phone at each mark (the card arrives at the mark).
 * With `plays`, the "now playing" pill shows the card's label from then
 * until the next mark in [taps] or [stopAt].
 */
export function* cardTaps<T extends JourneyText>(
  ctx: JourneyContext<T>,
  taps: {mark: string; card: CardLook; plays?: boolean}[],
  stopAt?: string,
): ThreadGenerator {
  const {tl, phone, view, nowPlaying} = ctx;
  for (const {mark, card, plays} of taps) {
    yield* tl.until(mark, swoop);
    yield nfcTap(view, phone.nfcSpot(), card.label, card.colors, card.glyph ?? '♪', nfcTapHold);
    if (plays) {
      yield* tl.until(mark);
      yield nowPlaying.show(card.label);
      yield nowPlaying.animate(60);
    }
  }
  if (stopAt) {
    yield* tl.until(stopAt);
    yield* nowPlaying.hide();
  }
  // Spawned tasks die with this thread: let the last card leave first.
  yield* waitFor(nfcTapSeconds + 0.5);
}
