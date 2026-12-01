import {defineConfig} from 'vite';
import motionCanvas from '@motion-canvas/vite-plugin';
import ffmpeg from '@motion-canvas/ffmpeg';

// One Motion Canvas project per journey: src/<journey>.ts
export default defineConfig({
  plugins: [
    motionCanvas({project: ['./src/kids_mode.ts', './src/settings_tour.ts', './src/kids_controls.ts', './src/card_list.ts', './src/own_audio.ts', './src/music_server.ts', './src/several_phones.ts']}),
    ffmpeg(),
  ],
  server: {fs: {allow: ['..']}},
});
