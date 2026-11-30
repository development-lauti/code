/**
 * Render options, set by `npm run render -- <journey> [--lang xx]
 * [--light-blur] [--no-shadow]` through Vite env variables (render.mjs).
 * In the editor (`npm start`) they are the defaults.
 */
export function renderOptions() {
  const env = import.meta.env;
  return {
    /** Language of the recording and the texts. */
    lang: (env.VITE_LANG as string | undefined) || 'en',
    /** Background blurred once by ffmpeg instead of every frame. */
    lightBlur: env.VITE_LIGHT_BLUR === '1',
    /** Soft shadow under the phone. */
    phoneShadow: env.VITE_NO_SHADOW !== '1',
  };
}

/**
 * Picks [lang]'s entry from an eager `import.meta.glob` whose paths hold the
 * language as `/<lang>/` folder or `.<lang>.` part (recordings/<journey>/<lang>/,
 * text.<lang>.json).
 */
export function forLanguage<T>(
  files: Record<string, T>,
  lang: string,
  what: string,
): T {
  const hit = Object.entries(files).find(
    ([p]) => p.includes(`/${lang}/`) || p.includes(`.${lang}.`),
  );
  if (!hit) {
    throw new Error(
      `No ${what} for language "${lang}". Record it with ` +
        `LAUTI_VIDEO_LANG=${lang} scripts/record_journey.sh <journey>.`,
    );
  }
  return hit[1];
}
