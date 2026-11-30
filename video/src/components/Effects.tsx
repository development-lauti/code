import {Circle, Gradient, Layout, Node, Rect, Txt} from '@motion-canvas/2d';
import {
  all,
  createRef,
  createSignal,
  delay,
  easeInCubic,
  easeOutBack,
  easeOutCubic,
  linear,
  sequence,
  Vector2,
  waitFor,
} from '@motion-canvas/core';
import {theme} from './theme';

/** A finger tap: a soft dot that presses in, and a ring that spreads out. */
export function* tapAt(layer: Node, at: Vector2) {
  const dot = createRef<Circle>();
  const ring = createRef<Circle>();
  layer.add(
    <>
      <Circle
        ref={ring}
        position={at}
        size={70}
        stroke={theme.ink}
        lineWidth={6}
        opacity={0}
      />
      <Circle
        ref={dot}
        position={at}
        size={84}
        fill={'rgba(255,255,255,0.55)'}
        stroke={'rgba(255,255,255,0.9)'}
        lineWidth={3}
        scale={1.5}
        opacity={0}
      />
    </>,
  );
  yield* all(dot().opacity(1, 0.18), dot().scale(1, 0.25, easeOutCubic));
  ring().opacity(0.9);
  yield* all(
    ring().size(230, 0.6, easeOutCubic),
    ring().opacity(0, 0.6, easeInCubic),
    delay(0.15, dot().opacity(0, 0.35)),
  );
  dot().remove();
  ring().remove();
}

/**
 * An NFC card swoops in, touches the phone at [spot], sends out pulses and
 * stays there for [hold] seconds before it leaves again.
 */
export function* nfcTap(
  layer: Node,
  spot: Vector2,
  label: string,
  colors: [string, string],
  glyph = '♪',
  hold = 2.6,
) {
  const card = createRef<Rect>();
  const pulses: Circle[] = [];
  const from = spot.add([520, 380]);
  const contact = spot.add([150, -20]);
  for (let i = 0; i < 3; i++) {
    const c = new Circle({
      position: spot,
      size: 80,
      stroke: theme.accent,
      lineWidth: 5,
      opacity: 0,
    });
    pulses.push(c);
    layer.add(c);
  }
  layer.add(
    <Rect
      ref={card}
      position={from}
      width={330}
      height={208}
      radius={26}
      rotation={24}
      opacity={0}
      fill={
        new Gradient({
          type: 'linear',
          from: [-165, -104],
          to: [165, 104],
          stops: [
            {offset: 0, color: colors[0]},
            {offset: 1, color: colors[1]},
          ],
        })
      }
      shadowColor={'rgba(0,0,0,0.5)'}
      shadowBlur={50}
      shadowOffset={[0, 22]}
      layout
      direction={'column'}
      justifyContent={'space-between'}
      padding={26}
    >
      <Txt
        text={glyph}
        fontSize={64}
        fontWeight={800}
        fill={'rgba(255,255,255,0.95)'}
      />
      <Txt
        text={label}
        fontFamily={theme.font}
        fontWeight={800}
        fontSize={24}
        lineHeight={30}
        fill={theme.ink}
        textWrap
        width={330 - 2 * 26}
      />
    </Rect>,
  );

  yield* all(
    card().opacity(1, 0.3),
    card().position(contact, 0.85, easeOutCubic),
    card().rotation(-10, 0.85, easeOutCubic),
  );
  yield sequence(
    0.35,
    ...pulses.map(p =>
      all(
        p.opacity(0.9, 0).to(0, 1.2, easeInCubic),
        p.size(80, 0).to(420, 1.2, easeOutCubic),
      ),
    ),
  );
  yield* waitFor(hold);
  yield* all(
    card().position(contact.add([420, 240]), 0.7, easeInCubic),
    card().rotation(20, 0.7, easeInCubic),
    card().opacity(0, 0.7, easeInCubic),
  );
  card().remove();
  pulses.forEach(p => p.remove());
}

/** "Now playing" pill with an animated equalizer. */
export class NowPlaying extends Rect {
  private readonly title = createRef<Txt>();
  private readonly phase = createSignal(0);

  public constructor(props: ConstructorParameters<typeof Rect>[0]) {
    super({
      layout: true,
      direction: 'row',
      alignItems: 'center',
      gap: 28,
      padding: [26, 40, 26, 34],
      radius: 999,
      fill: 'rgba(255,255,255,0.12)',
      stroke: 'rgba(255,255,255,0.22)',
      lineWidth: 2,
      opacity: 0,
      ...props,
    });
    const bars = [0, 1, 2, 3, 4].map(i => (
      <Rect
        width={10}
        radius={5}
        fill={theme.accent}
        height={() =>
          14 +
          48 *
            Math.abs(
              Math.sin(this.phase() * (1.7 + i * 0.37) + i * 1.3) *
                Math.cos(this.phase() * 0.6 + i),
            )
        }
      />
    ));
    this.add(
      <>
        <Layout direction={'row'} alignItems={'center'} gap={8} height={64}>
          {bars}
        </Layout>
        <Layout direction={'column'} gap={4}>
          <Txt
            text={'NOW PLAYING'}
            fontFamily={theme.font}
            fontWeight={600}
            fontSize={22}
            letterSpacing={4}
            fill={theme.accentSoft}
          />
          <Txt
            ref={this.title}
            fontFamily={theme.font}
            fontWeight={800}
            fontSize={40}
            fill={theme.ink}
          />
        </Layout>
      </>,
    );
  }

  /** Starts the equalizer; spawn it with `yield np.animate()`. */
  public *animate(seconds = 120) {
    yield* this.phase(seconds * 2.2, seconds, linear);
  }

  public *show(title: string) {
    if (this.opacity() > 0) {
      yield* this.opacity(0, 0.25);
    }
    this.title().text(title);
    this.scale(0.9);
    yield* all(this.opacity(1, 0.4), this.scale(1, 0.5, easeOutBack));
  }

  public *hide() {
    yield* this.opacity(0, 0.4);
  }
}
