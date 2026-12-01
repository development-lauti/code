import {makeProject} from '@motion-canvas/core';
import {loadFonts} from './components/theme';
import scene from './journeys/several_phones/scene?scene';

await loadFonts();

export default makeProject({
  name: 'several_phones',
  scenes: [scene],
});
