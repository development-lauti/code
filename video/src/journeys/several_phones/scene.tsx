import {Node, Txt, makeScene2D} from '@motion-canvas/2d';
import {all, createRef, easeInCubic, easeOutCubic, waitFor} from '@motion-canvas/core';
import {Caption} from '../../components/Caption';
import {nfcTap} from '../../components/Effects';
import {Backdrop, Phone} from '../../components/Stage';
import {TitleCard} from '../../components/TitleCard';
import {theme} from '../../components/theme';
import {captions, tapRipples} from '../../lib/drivers';
import {cardLooks, swoop} from '../../lib/journeyScene';
import {forLanguage, renderOptions} from '../../lib/language';
import {MarksFile, Timeline} from '../../lib/marks';
import type English from './text.en.json';

// Two phones recorded side by side (record_journey.sh with
// several_phones_b_journey_test.dart): clip_b.mp4 is aligned to clip.mp4 and
// marks_b.json uses the same timeline. Captions follow phone A's marks.
const {lang, lightBlur, phoneShadow} = renderOptions();
const glob = <T,>(files: Record<string, T>, what: string) => forLanguage(files, lang, what);
const clipA = glob(import.meta.glob<string>('../../../recordings/several_phones/*/clip.mp4', {eager: true, import: 'default'}), 'recording');
const clipB = glob(import.meta.glob<string>('../../../recordings/several_phones/*/clip_b.mp4', {eager: true, import: 'default'}), 'clip_b.mp4');
const blurred = lightBlur
  ? glob(import.meta.glob<string>('../../../recordings/several_phones/*/backdrop.mp4', {eager: true, import: 'default'}), 'backdrop.mp4')
  : clipA;
const marksA = glob(import.meta.glob<MarksFile>('../../../recordings/several_phones/*/marks.json', {eager: true, import: 'default'}), 'marks.json');
const marksB = glob(import.meta.glob<MarksFile>('../../../recordings/several_phones/*/marks_b.json', {eager: true, import: 'default'}), 'marks_b.json');
const text = glob(import.meta.glob<typeof English>('./text.*.json', {eager: true, import: 'default'}), 'text.<lang>.json');

const aspect = 412 / 915;
const scale = 0.86;
const phoneAX = 210;
const phoneBX = 690;
const captionX = -560;
const labelY = 480;

export default makeScene2D(function* (view) {
  const tlA = new Timeline(marksA);
  const tlB = new Timeline(marksB);
  const start = tlA.t('start');
  const backdrop = createRef<Backdrop>();
  const phoneA = createRef<Phone>();
  const phoneB = createRef<Phone>();
  const labels = createRef<Node>();
  const caption = createRef<Caption>();
  const intro = createRef<TitleCard>();
  const outro = createRef<TitleCard>();
  const labelStyle = {fontFamily: theme.font, fontSize: 30, fontWeight: 600, fill: theme.inkMuted};

  view.fill(theme.shade);
  view.add(
    <>
      <Backdrop ref={backdrop} src={blurred} preblurred={lightBlur} aspect={aspect} time={start} opacity={0} />
      <Phone ref={phoneA} src={clipA} aspect={aspect} time={start} shadow={phoneShadow}
        scale={scale} x={phoneAX + 120} y={-30} opacity={0} />
      <Phone ref={phoneB} src={clipB} aspect={aspect} time={start} shadow={phoneShadow}
        scale={scale} x={phoneBX + 120} y={-30} opacity={0} />
      <Node ref={labels} opacity={0}>
        <Txt {...labelStyle} x={phoneAX} y={labelY} text={text.phones.a} />
        <Txt {...labelStyle} x={phoneBX} y={labelY} text={text.phones.b} />
      </Node>
      <Caption ref={caption} x={captionX} y={-70} />
      <TitleCard ref={intro} {...text.intro} />
      <TitleCard ref={outro} {...text.outro} />
    </>,
  );

  yield* backdrop().opacity(1, 0.8);
  yield* intro().enter();
  yield* waitFor(1.4);
  yield* intro().exit();

  yield* all(
    phoneA().opacity(1, 0.7, easeOutCubic),
    phoneA().x(phoneAX, 0.8, easeOutCubic),
    phoneB().opacity(1, 0.7, easeOutCubic),
    phoneB().x(phoneBX, 0.8, easeOutCubic),
    labels().opacity(1, 0.8),
  );
  tlA.start('start');
  tlB.start('start', start);
  backdrop().video().play();
  phoneA().video().play();
  phoneB().video().play();

  yield tapRipples(tlA, phoneA());
  yield tapRipples(tlB, phoneB());
  yield captions(tlA, caption(), text.captions);

  // Phone 1 scans a new card (the phone is scaled down, so is its NFC spot).
  yield* tlA.until('scan_card', swoop);
  const spot = phoneA().position().add([0, (-phoneA().height() / 2 + 150) * scale]);
  yield nfcTap(view, spot, text.cards.a, cardLooks.sea, '♪', 1.6);

  yield* tlA.until('end');
  yield* all(
    caption().hide(),
    labels().opacity(0, 0.5),
    phoneA().opacity(0, 0.6, easeInCubic),
    phoneA().x(phoneAX + 120, 0.6, easeInCubic),
    phoneB().opacity(0, 0.6, easeInCubic),
    phoneB().x(phoneBX + 120, 0.6, easeInCubic),
  );
  yield* outro().enter();
  yield* waitFor(3);
  yield* all(outro().exit(), backdrop().opacity(0, 1));
});
