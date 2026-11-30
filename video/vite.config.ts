import {defineConfig} from 'vite';
import motionCanvas from '@motion-canvas/vite-plugin';
import ffmpeg from '@motion-canvas/ffmpeg';

// One Motion Canvas project per journey: src/<journey>.ts
export default defineConfig({
  plugins: [
    motionCanvas({project: ['./src/kids_mode.ts']}),
    ffmpeg(),
  ],
  server: {fs: {allow: ['..']}},
});
