import {makeProject} from '@motion-canvas/core';
import {loadFonts} from './components/theme';
import scene from './journeys/settings_tour/scene?scene';

await loadFonts();

export default makeProject({
  name: 'settings_tour',
  scenes: [scene],
});
