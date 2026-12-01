import {cardLooks, cardTaps, journeyScene} from '../../lib/journeyScene';
import {MarksFile} from '../../lib/marks';
import type English from './text.en.json';

const files = {
  clips: import.meta.glob<string>('../../../recordings/own_audio/*/clip.mp4', {eager: true, import: 'default'}),
  backdrops: import.meta.glob<string>('../../../recordings/own_audio/*/backdrop.mp4', {eager: true, import: 'default'}),
  marks: import.meta.glob<MarksFile>('../../../recordings/own_audio/*/marks.json', {eager: true, import: 'default'}),
  texts: import.meta.glob<typeof English>('./text.*.json', {eager: true, import: 'default'}),
};

export default journeyScene(files, function* (ctx) {
  yield* cardTaps(ctx, [
    {mark: 'scan_card', card: {label: ctx.text.cards.a, colors: cardLooks.warm}},
  ]);
});
