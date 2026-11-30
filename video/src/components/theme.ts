import '@fontsource/inter/400.css';
import '@fontsource/inter/600.css';
import '@fontsource/inter/800.css';

/** Shared look of all journey videos. */
export const theme = {
  width: 1920,
  height: 1080,
  font: 'Inter',
  // Lauti's coral (tour bubbles, store graphics) plus soft neutrals.
  accent: '#FF5A5F',
  accentSoft: '#FFB3A7',
  ink: '#FFFFFF',
  inkMuted: 'rgba(255,255,255,0.78)',
  shade: '#0E0B12',
  phoneHeight: 940,
  /** Horizontal distance of phone and caption centres from the middle. */
  sideOffset: 430,
  ease: 0.6,
};

/** Canvas text needs the web fonts loaded before the first frame. */
export async function loadFonts() {
  await Promise.all(
    ['400', '600', '800'].map(w => document.fonts.load(`${w} 48px Inter`)),
  );
}
