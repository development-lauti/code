import {makeProject} from '@motion-canvas/core';
import {loadFonts} from './components/theme';
import scene from './journeys/kids_controls/scene?scene';

await loadFonts();

export default makeProject({
  name: 'kids_controls',
  scenes: [scene],
});
