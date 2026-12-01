import {makeProject} from '@motion-canvas/core';
import {loadFonts} from './components/theme';
import scene from './journeys/card_list/scene?scene';

await loadFonts();

export default makeProject({
  name: 'card_list',
  scenes: [scene],
});
