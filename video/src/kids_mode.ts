import {makeProject} from '@motion-canvas/core';
import {loadFonts} from './components/theme';
import scene from './journeys/kids_mode/scene?scene';

await loadFonts();

export default makeProject({
  name: 'kids_mode',
  scenes: [scene],
});
