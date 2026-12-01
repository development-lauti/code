import {journeyScene} from '../../lib/journeyScene';
import {MarksFile} from '../../lib/marks';
import type English from './text.en.json';

// Only captions and tap ripples: the standard journey video.
export default journeyScene({
  clips: import.meta.glob<string>('../../../recordings/settings_tour/*/clip.mp4', {eager: true, import: 'default'}),
  backdrops: import.meta.glob<string>('../../../recordings/settings_tour/*/backdrop.mp4', {eager: true, import: 'default'}),
  marks: import.meta.glob<MarksFile>('../../../recordings/settings_tour/*/marks.json', {eager: true, import: 'default'}),
  texts: import.meta.glob<typeof English>('./text.*.json', {eager: true, import: 'default'}),
});
