import {Rect, RectProps, Video, blur, brightness, saturate} from '@motion-canvas/2d';
import {Gradient} from '@motion-canvas/2d';
import {createRef, Vector2} from '@motion-canvas/core';
import {theme} from './theme';

export interface StageProps extends RectProps {
  /** The recorded clip. */
  src: string;
  /** Width / height of the clip. */
  aspect?: number;
  /** Clip time (s) shown until the video starts playing. */
  time?: number;
}

export interface BackdropProps extends StageProps {
  /**
   * [src] is already blurred and darkened (backdrop.mp4, made by render.mjs
   * with ffmpeg), so no filter runs per frame. Much faster to render.
   */
  preblurred?: boolean;
}

/**
 * The full-frame background: the same clip as the phone, scaled to cover the
 * frame, heavily blurred and darkened, with a soft vignette on top.
 */
export class Backdrop extends Rect {
  public readonly video = createRef<Video>();

  public constructor(props: BackdropProps) {
    const {src, aspect = 1080 / 2400, time = 0, preblurred, ...rest} = props;
    super({width: theme.width, height: theme.height, clip: true, ...rest});
    this.add(
      <Video
        ref={this.video}
        src={src}
        time={time}
        width={theme.width * 1.15}
        height={(theme.width * 1.15) / aspect}
        filters={preblurred ? [] : [blur(80), brightness(0.55), saturate(1.25)]}
      />,
    );
    this.add(
      <Rect
        width={theme.width}
        height={theme.height}
        fill={
          new Gradient({
            type: 'radial',
            from: [0, 0],
            to: [0, 0],
            fromRadius: 200,
            toRadius: 1150,
            stops: [
              {offset: 0, color: 'rgba(14,11,18,0.15)'},
              {offset: 1, color: 'rgba(14,11,18,0.85)'},
            ],
          })
        }
      />,
    );
  }
}

export interface PhoneProps extends StageProps {
  /** Soft drop shadow under the phone (default on). */
  shadow?: boolean;
}

/**
 * The sharp portrait clip in a minimal phone body with rounded corners and,
 * with [shadow], a soft drop shadow. [overlay] is a layer in screen coordinates for taps and pulses;
 * [screenPoint] converts marks (fractions of the screen) into it.
 */
export class Phone extends Rect {
  public readonly video = createRef<Video>();
  public readonly overlay = createRef<Rect>();
  public readonly screenWidth: number;
  public readonly screenHeight: number;

  public constructor(props: PhoneProps) {
    const {src, aspect = 1080 / 2400, time = 0, shadow = true, ...rest} = props;
    const h = theme.phoneHeight;
    const w = h * aspect;
    const bezel = 14;
    super({
      width: w + bezel * 2,
      height: h + bezel * 2,
      radius: 62,
      fill: '#141217',
      stroke: 'rgba(255,255,255,0.16)',
      lineWidth: 2,
      ...(shadow
        ? {shadowColor: 'rgba(0,0,0,0.6)', shadowBlur: 90, shadowOffset: [0, 36]}
        : {}),
      ...rest,
    });
    this.screenWidth = w;
    this.screenHeight = h;
    this.add(
      <Rect width={w} height={h} radius={50} clip>
        <Video ref={this.video} src={src} time={time} width={w} height={h} />
        <Rect ref={this.overlay} width={w} height={h} />
      </Rect>,
    );
  }

  /** A point given as screen fractions (0..1), in [overlay] coordinates. */
  public screenPoint(x: number, y: number): Vector2 {
    return new Vector2(
      (x - 0.5) * this.screenWidth,
      (y - 0.5) * this.screenHeight,
    );
  }

  /** Top edge of the phone (where the NFC antenna sits), in parent coordinates. */
  public nfcSpot(): Vector2 {
    return this.position().add([0, -this.height() / 2 + 150]);
  }
}
