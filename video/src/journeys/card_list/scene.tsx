import {journeyScene} from '../../lib/journeyScene';
import {MarksFile} from '../../lib/marks';
import type English from './text.en.json';

const files = {
  clips: import.meta.glob<string>('../../../recordings/card_list/*/clip.mp4', {eager: true, import: 'default'}),
  backdrops: import.meta.glob<string>('../../../recordings/card_list/*/backdrop.mp4', {eager: true, import: 'default'}),
  marks: import.meta.glob<MarksFile>('../../../recordings/card_list/*/marks.json', {eager: true, import: 'default'}),
  texts: import.meta.glob<typeof English>('./text.*.json', {eager: true, import: 'default'}),
};

// No NFC here: the child taps cards on the screen.
export default journeyScene(files, function* ({tl, nowPlaying, text}) {
  for (const [mark, label] of [
    ['pick_first', text.cards.a],
    ['pick_second', text.cards.b],
  ]) {
    yield* tl.until(mark);
    yield nowPlaying.show(label);
    if (mark === 'pick_first') yield nowPlaying.animate(60);
  }
  yield* tl.until('unlock');
  yield* nowPlaying.hide();
});
