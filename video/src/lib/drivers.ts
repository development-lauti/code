import {waitFor} from '@motion-canvas/core';
import {Caption, CaptionText} from '../components/Caption';
import {tapAt} from '../components/Effects';
import {Phone} from '../components/Stage';
import {Timeline} from './marks';

// A thread's spawned tasks are cancelled when the thread finishes, so both
// drivers stay alive until their last animation is done.

/**
 * A tap ripple on the phone for every mark that carries a position (all
 * `tap`/`type`/`back` steps of the journey). Spawn it: `yield tapRipples(...)`.
 */
export function* tapRipples(tl: Timeline, phone: Phone, lead = 0.08) {
  for (const [name, m] of tl.entries()) {
    if (m.x === undefined || m.y === undefined) continue;
    yield* tl.until(name, lead);
    yield tapAt(phone.overlay(), phone.screenPoint(m.x, m.y));
  }
  yield* waitFor(1);
}

/**
 * Shows each caption when the clip reaches the mark it is keyed by
 * (text.<lang>.json → "captions"). Spawn it: `yield captions(...)`.
 */
export function* captions(
  tl: Timeline,
  caption: Caption,
  texts: Record<string, CaptionText>,
  lead = 0,
) {
  const ordered = Object.keys(texts).sort((a, b) => tl.t(a) - tl.t(b));
  for (const name of ordered) {
    yield* tl.until(name, lead);
    // In sequence: a caption due during the previous swap waits for it.
    yield* caption.show(texts[name]);
  }
}
