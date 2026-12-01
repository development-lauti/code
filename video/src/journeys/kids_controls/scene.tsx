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
  const card = {label: ctx.text.cards.a, colors: cardLooks.night, glyph: '☾'};
  yield* cardTaps(ctx, [
    {mark: 'tap_card', card, plays: true},
    {mark: 'again', card},
  ], 'unlock');
});
