import {Img, Layout, LayoutProps, Txt} from '@motion-canvas/2d';
import {all, createRef, easeInCubic, easeOutCubic} from '@motion-canvas/core';
import icon from '../../../assets/icon/lauti-hand-icon-1024.png';
import {theme} from './theme';

/** App icon, a title and a subtitle, centred. For intros and outros. */
export class TitleCard extends Layout {
  private readonly items: Layout[] = [];

  public constructor(
    props: LayoutProps & {title: string; subtitle: string; footer?: string},
  ) {
    const {title, subtitle, footer, ...rest} = props;
    super({
      layout: true,
      direction: 'column',
      alignItems: 'center',
      gap: 26,
      ...rest,
    });
    const iconRef = createRef<Img>();
    const titleRef = createRef<Txt>();
    const subRef = createRef<Txt>();
    const footRef = createRef<Txt>();
    this.add(
      <>
        <Img ref={iconRef} src={icon} size={180} radius={44} marginBottom={10} />
        <Txt
          ref={titleRef}
          text={title}
          fontFamily={theme.font}
          fontWeight={800}
          fontSize={96}
          letterSpacing={-2}
          fill={theme.ink}
        />
        <Txt
          ref={subRef}
          text={subtitle}
          fontFamily={theme.font}
          fontWeight={400}
          fontSize={42}
          fill={theme.inkMuted}
        />
        {footer ? (
          <Txt
            ref={footRef}
            text={footer}
            fontFamily={theme.font}
            fontWeight={600}
            fontSize={30}
            letterSpacing={2}
            fill={theme.accentSoft}
            marginTop={30}
          />
        ) : null}
      </>,
    );
    this.items.push(
      ...[iconRef, titleRef, subRef, footRef]
        .filter(r => r() !== undefined)
        .map(r => r() as unknown as Layout),
    );
    this.items.forEach(i => i.opacity(0));
  }

  public *enter() {
    for (const [i, item] of this.items.entries()) {
      item.margin.top(item.margin.top() + 30);
      yield item.opacity(1, 0.5 + i * 0.1, easeOutCubic);
    }
    yield* all(
      ...this.items.map((item, i) =>
        item.margin.top(item.margin.top() - 30, 0.6 + i * 0.12, easeOutCubic),
      ),
    );
  }

  public *exit() {
    yield* all(
      ...this.items.map(item => item.opacity(0, 0.4, easeInCubic)),
    );
  }
}
