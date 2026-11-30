import {Layout, LayoutProps, Txt} from '@motion-canvas/2d';
import {all, createRef, easeInCubic, easeOutCubic} from '@motion-canvas/core';
import {theme} from './theme';

export interface CaptionText {
  kicker?: string;
  headline: string;
  body?: string;
}

/**
 * Kicker, headline and one or two lines of text beside the phone. [show]
 * swaps the text with a short slide and fade.
 */
export class Caption extends Layout {
  private readonly kicker = createRef<Txt>();
  private readonly headline = createRef<Txt>();
  private readonly body = createRef<Txt>();
  private readonly restY: number;

  public constructor(props: LayoutProps) {
    const width = 700;
    super({
      layout: true,
      direction: 'column',
      gap: 22,
      width,
      opacity: 0,
      ...props,
    });
    this.restY = this.position.y();
    this.add(
      <>
        <Txt
          ref={this.kicker}
          fontFamily={theme.font}
          fontWeight={600}
          fontSize={28}
          letterSpacing={5}
          fill={theme.accentSoft}
          width={width}
        />
        <Txt
          ref={this.headline}
          fontFamily={theme.font}
          fontWeight={800}
          fontSize={74}
          lineHeight={84}
          letterSpacing={-1.5}
          fill={theme.ink}
          textWrap
          width={width}
        />
        <Txt
          ref={this.body}
          fontFamily={theme.font}
          fontWeight={400}
          fontSize={36}
          lineHeight={52}
          fill={theme.inkMuted}
          textWrap
          width={width}
        />
      </>,
    );
  }

  public *show(text: CaptionText) {
    if (this.opacity() > 0) yield* this.hide();
    this.kicker().text((text.kicker ?? '').toUpperCase());
    this.headline().text(text.headline);
    this.body().text(text.body ?? '');
    this.position.y(this.restY + 40);
    yield* all(
      this.opacity(1, 0.55, easeOutCubic),
      this.position.y(this.restY, 0.65, easeOutCubic),
    );
  }

  public *hide() {
    if (this.opacity() === 0) return;
    yield* all(
      this.opacity(0, 0.3, easeInCubic),
      this.position.y(this.restY - 24, 0.3, easeInCubic),
    );
  }
}
