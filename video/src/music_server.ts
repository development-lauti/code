import {makeProject} from '@motion-canvas/core';
import {loadFonts} from './components/theme';
import scene from './journeys/music_server/scene?scene';

await loadFonts();

export default makeProject({
  name: 'music_server',
  scenes: [scene],
});
