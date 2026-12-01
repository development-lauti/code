import {useTime, waitFor} from '@motion-canvas/core';

/** One entry of recordings/<journey>/marks.json (written by record_journey.sh). */
export interface Mark {
  /** Seconds from the start of clip.mp4. */
  t: number;
  /** Tapped widget centre as screen fractions, for taps. */
  x?: number;
  y?: number;
}

export interface MarksFile {
  clip: string;
  recordedAt: string;
  marks: Record<string, Mark>;
}

/**
 * Maps the recording's marks onto scene time. Call [start] at the moment the
 * clip begins playing at [from]; then `yield* timeline.until('mark')` waits
 * until the clip reaches that mark.
 */
export class Timeline {
  private sceneStart = 0;
  private clipStart = 0;

  public constructor(private readonly file: MarksFile) {}

  public mark(name: string): Mark {
    const m = this.file.marks[name];
    if (!m) {
      throw new Error(
        `Mark "${name}" missing in marks.json. Re-record the journey.`,
      );
    }
    return m;
  }

  /** All marks, in clip order. */
  public entries(): [string, Mark][] {
    return Object.entries(this.file.marks).sort((a, b) => a[1].t - b[1].t);
  }

  /** Clip time (s) of mark [name]. */
  public t(name: string): number {
    return this.mark(name).t;
  }

  /**
   * Call when the clip starts playing at [fromMark]. A second phone's
   * timeline, recorded on the same clock, starts at the first phone's mark
   * time: pass it as [clipTime].
   */
  public start(fromMark: string, clipTime = this.t(fromMark)) {
    this.sceneStart = useTime();
    this.clipStart = clipTime;
  }

  /** Waits until the clip reaches [name], minus [lead] seconds. */
  public *until(name: string, lead = 0) {
    const target = this.sceneStart + (this.t(name) - this.clipStart) - lead;
    yield* waitFor(Math.max(0, target - useTime()));
  }
}
