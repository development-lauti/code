import {cardLooks, cardTaps, journeyScene} from '../../lib/journeyScene';
import {MarksFile} from '../../lib/marks';
import type English from './text.en.json';

const files = {
  clips: import.meta.glob<string>('../../../recordings/kids_controls/*/clip.mp4', {eager: true, import: 'default'}),
  backdrops: import.meta.glob<string>('../../../recordings/kids_controls/*/backdrop.mp4', {eager: true, import: 'default'}),
  marks: import.meta.glob<MarksFile>('../../../recordings/kids_controls/*/marks.json', {eager: true, import: 'default'}),
  texts: import.meta.glob<typeof English>('./text.*.json', {eager: true, import: 'default'}),
};

export default journeyScene(files, function* (ctx) {
  const {tl, nowPlaying, text} = ctx;
  // Part 1: audio buttons, NFC cards.
  const card = {label: text.cards.a, colors: cardLooks.night, glyph: '☾'};
  yield* cardTaps(ctx, [
    {mark: 'tap_card', card, plays: true},
    {mark: 'again', card},
  ], 'unlock');

  // Part 2: card list, no NFC; the child taps cards on the screen.
  for (const [mark, label] of [
    ['pick_first', text.cards.b],
    ['pick_second', text.cards.c],
  ]) {
    yield* tl.until(mark);
    yield nowPlaying.show(label);
    if (mark === 'pick_first') yield nowPlaying.animate(60);
  }
  // Keep the equalizer running until the scene hides the pill at `end`.
  yield* tl.until('end');
});
