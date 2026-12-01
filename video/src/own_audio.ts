import {makeProject} from '@motion-canvas/core';
import {loadFonts} from './components/theme';
import scene from './journeys/own_audio/scene?scene';

await loadFonts();

export default makeProject({
  name: 'own_audio',
  scenes: [scene],
});
