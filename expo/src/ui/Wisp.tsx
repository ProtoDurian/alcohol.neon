import {
  Canvas,
  Group,
  ImageShader,
  LinearGradient,
  loadData,
  Rect,
  type SkImage,
  Skia,
  Vertices,
  vec,
} from '@shopify/react-native-skia';
import { requireNativeView } from 'expo';
import { memo, type ReactNode, useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react';
import { Platform, View, type ViewProps } from 'react-native';
import Animated, {
  Easing,
  type FrameInfo,
  useAnimatedReaction,
  useAnimatedStyle,
  useFrameCallback,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated';
import { scheduleOnRN } from 'react-native-worklets';
import { advance, buffers, type FileData, frameSeconds, load, sample, update } from '../puppet';

import { wakePose } from './hillMotion';
import { useMotionEnabled } from './motion';

const poses = {
  sitting: {
    file: () => require('../../assets/wisp-sitting.puppet.json') as FileData,
    image: require('../../assets/wisp-sitting.webp'),
    clips: ['dream', 'flight', 'wave', 'sway', 'cheer', 'sleepy'],
  },
  crawling: {
    file: () => require('../../assets/wisp-crawling.puppet.json') as FileData,
    image: require('../../assets/wisp-crawling.webp'),
    clips: ['crawl', 'rest', 'nap'],
  },
  hanging: {
    file: () => require('../../assets/wisp-hanging.puppet.json') as FileData,
    image: require('../../assets/wisp-hanging.webp'),
    clips: ['climb', 'swing', 'nap'],
  },
} as const;
type Pose = keyof typeof poses;
// A branch and its player share one decoded picture. A remount can draw it
// immediately, and a failed read can be retried on the next mount.
const artwork = new Map<Pose, SkImage>();
const loading = new Map<Pose, Promise<SkImage | null>>();
function useArtwork(pose: Pose) {
  const [image, setImage] = useState(() => artwork.get(pose) ?? null);
  useEffect(() => {
    if (image) return;
    let pending = loading.get(pose);
    if (!pending) {
      pending = loadData(poses[pose].image, data => Skia.Image.MakeImageFromEncoded(data))
        .then(decoded => {
          if (decoded) artwork.set(pose, decoded);
          return decoded;
        })
        .catch(() => null)
        .finally(() => loading.delete(pose));
      loading.set(pose, pending);
    }
    let mounted = true;
    void pending.then(decoded => {
      if (mounted) setImage(decoded);
    });
    return () => {
      mounted = false;
    };
  }, [pose, image]);
  return image;
}

export function useWispReady() {
  return !!useArtwork('hanging');
}
type Props = { [K in Pose]: { pose: K; clip: (typeof poses)[K]['clips'][number] } }[Pose] & {
  width: number;
  still: boolean;
  paused?: boolean;
  decorative?: boolean;
  separateBranch?: boolean;
  semanticLabel?: string;
  hide?: readonly string[];
  onLoop?: () => void;
  hill?: { awake: boolean; error: boolean };
  bubble?: ReactNode;
  headRight?: number;
};
// Vertices gives its blendMode to the paint too, where "modulate" on an empty canvas
// draws nothing. A paint of its own keeps the mesh on top of what is there.
const over = Skia.Paint();
const branch = ['branch0', 'branch1', 'branch2'];
const butterfly = ['wingFar', 'bug', 'wingNear'];
const tile = 748;
let cachedTwig: ReturnType<typeof buffers> | undefined;
function branchMesh() {
  if (cachedTwig) return cachedTwig;
  const hanging = poses.hanging.file();
  const rig = load(
    hanging,
    hanging.parts.filter(p => !branch.includes(p.name)).map(p => p.name),
  );
  const twig = buffers(rig);
  sample(rig, twig, 'swing', 0);
  update(rig, twig);
  cachedTwig = twig;
  return twig;
}

export const Branch = memo(function Branch({
  width,
  left,
  stageWidth,
}: {
  width: number;
  left: number;
  stageWidth: number;
}) {
  const image = useArtwork('hanging');
  const twig = branchMesh();
  const stage = poses.hanging.file().stage,
    scale = stageWidth / stage.w,
    step = tile * scale,
    height = stage.h * scale;
  const first = Math.floor(-left / step);
  const tiles = Math.ceil((width - left) / step) - first;
  return (
    <Canvas
      style={{ width, height }}
      renderToHardwareTextureAndroid
      shouldRasterizeIOS
      importantForAccessibility="no-hide-descendants"
    >
      {Array.from({ length: tiles }, (_, i) => {
        const x = left + (first + i) * step;
        return (
          <Group key={x} clip={{ x, y: 0, width: step, height }}>
            <Group transform={[{ translateX: x }, { scale }, { translateX: -stage.x }, { translateY: -stage.y }]}>
              <Vertices
                vertices={twig.vertices}
                textures={twig.textures}
                colors={twig.colors}
                indices={twig.indices}
                blendMode="modulate"
                paint={over}
              >
                <ImageShader image={image} sampling={{ B: 0, C: 0.5 }} fit="none" tx="clamp" ty="clamp" />
              </Vertices>
            </Group>
          </Group>
        );
      })}
    </Canvas>
  );
});

// Hardware Canvas only supports drawVertices from Android 10 onwards.
const NativePlayer =
  (Platform.OS === 'android' && Platform.Version >= 29) ||
  (Platform.OS === 'ios' && require('expo').requireOptionalNativeModule('Puppet')?.metal === true)
    ? requireNativeView<
        ViewProps & {
          pose: Pose;
          clip: Props['clip'];
          hide: readonly string[];
          still: boolean;
          awake?: boolean;
          error: boolean;
          notifyLoop: boolean;
          paused: boolean;
          headRight: number;
          onLoop?: () => void;
        }
      >('Puppet')
    : null;

export function Puppet(props: Props) {
  const enabled = useMotionEnabled();
  const paused = !enabled || !!props.paused;
  const { pose, still, decorative } = props;
  const [previous, setPrevious] = useState(props);
  const [leaving, setLeaving] = useState<Props>();
  // Keep the old keyed drawing mounted across the switch, including its clock.
  if (props !== previous) {
    setPrevious(props);
    if (pose !== previous.pose) setLeaving(still ? undefined : previous);
  }
  const finish = useCallback((old: Pose) => {
    setLeaving(current => (current?.pose === old ? undefined : current));
  }, []);
  return (
    <View
      accessible={!decorative}
      accessibilityRole="image"
      accessibilityLabel={decorative ? undefined : (props.semanticLabel ?? 'Wisp the sloth')}
      importantForAccessibility={decorative ? 'no-hide-descendants' : 'yes'}
    >
      {leaving && leaving.pose !== pose && (
        <PoseLayer key={leaving.pose} drawing={leaving} paused={paused} leaving finish={finish} />
      )}
      <PoseLayer key={pose} drawing={props} paused={paused} entering={!!leaving} finish={finish} />
    </View>
  );
}

// The old pose fades out in the middle of the new one's place, as Flutter's switcher stacks them.
const leavingPlace = {
  position: 'absolute',
  top: 0,
  right: 0,
  bottom: 0,
  left: 0,
  alignItems: 'center',
  justifyContent: 'center',
} as const;
function PoseLayer({
  drawing,
  paused,
  leaving,
  entering,
  finish,
}: {
  drawing: Props;
  paused: boolean;
  leaving?: boolean;
  entering?: boolean;
  finish: (pose: Pose) => void;
}) {
  const opacity = useSharedValue(entering ? 0 : 1);
  const fade = useAnimatedStyle(() => ({ opacity: opacity.value }));
  const pose = drawing.pose;
  useLayoutEffect(() => {
    if (!entering && !leaving) return;
    opacity.value = withTiming(leaving ? 0 : 1, { duration: 300, easing: Easing.linear }, done => {
      if (done && leaving) scheduleOnRN(finish, pose);
    });
  }, [entering, leaving, opacity, finish, pose]);
  return (
    <Animated.View style={[leaving && leavingPlace, fade]}>
      <Drawing {...drawing} paused={paused} onLoop={leaving ? undefined : drawing.onLoop} />
    </Animated.View>
  );
}

function Drawing(props: Props & { paused: boolean }) {
  const { pose, clip, width, still, separateBranch, hide, onLoop, paused } = props;
  const stage = poses[pose].file().stage;
  const hidden = useMemo(() => (separateBranch ? [...branch, ...butterfly] : (hide ?? [])), [separateBranch, hide]);
  return NativePlayer ? (
    <NativePlayer
      style={{ width, height: (stage.h * width) / stage.w }}
      pose={pose}
      clip={clip}
      hide={hidden}
      still={still}
      awake={props.hill?.awake}
      error={!!props.hill?.error}
      notifyLoop={!!onLoop}
      paused={paused}
      headRight={props.headRight ?? 0}
      onLoop={onLoop}
    >
      {props.bubble}
    </NativePlayer>
  ) : (
    <Player {...props} hide={hidden} paused={paused} />
  );
}

function Player(props: Props & { paused: boolean }) {
  const { pose, clip, width, still, hide, onLoop } = props;
  const awake = props.hill?.awake;
  const error = !!props.hill?.error;
  const care = useSharedValue(Number(!!awake));
  const woke = useSharedValue(0);
  const file = poses[pose].file();
  const image = useArtwork(pose);
  const rig = useMemo(() => load(file, [...(hide ?? [])]), [file, hide]);
  const [initial] = useState(() => {
    const out = buffers(rig);
    advance(rig, out, clip, 0, still);
    return out;
  });
  const mesh = useSharedValue(initial);
  const last = useSharedValue<number | null>(() => performance.now());
  const resting = useRef(false);
  const loop = useRef(onLoop);
  const notify = useCallback(() => loop.current?.(), []);
  const notifyLoop = !!onLoop;
  const playback = useSharedValue({ clip, awake, error, notifyLoop });
  useEffect(() => {
    loop.current = onLoop;
  }, [onLoop]);
  useEffect(() => {
    if (awake === undefined) return;
    if (awake) woke.value = mesh.value.time;
    care.value = still
      ? Number(awake)
      : withTiming(Number(awake), {
          duration: awake ? 420 : 600,
          easing: Easing.bezier(1 / 3, 0, 2 / 3, 1),
        });
  }, [awake, care, mesh, still, woke]);
  const tick = useCallback(
    ({ timestamp }: FrameInfo) => {
      'worklet';
      const { clip, awake, error, notifyLoop } = playback.value;
      const delta = frameSeconds(last.value, timestamp);
      last.value = timestamp;
      mesh.modify(out => {
        'worklet';
        if (awake !== undefined) {
          out.time += delta;
          out.clip = '';
          sample(rig, out, 'rest', out.time * 0.8);
          wakePose(out.pose, care.value, out.time, out.time - woke.value, error, false);
          update(rig, out);
          return out;
        }
        const duration = rig.clips[clip].duration;
        const before = Math.floor(
          (out.clip === clip ? out.time : out.clip && rig.resume ? (out.stopped[clip] ?? 0) : 0) / duration,
        );
        advance(rig, out, clip, delta, false);
        if (notifyLoop && Math.floor(out.time / duration) > before) scheduleOnRN(notify);
        return out;
      });
    },
    [care, last, mesh, notify, playback, rig, woke],
  );
  const frame = useFrameCallback(tick, false);
  useEffect(() => {
    playback.value = { clip, awake, error, notifyLoop };
    if (still || awake === undefined) {
      mesh.modify(out => {
        'worklet';
        if (!still) {
          // Start the new clip at the last frame, before the next tick.
          if (out.clip !== clip) advance(rig, out, clip, 0, false);
        } else if (awake !== undefined) {
          sample(rig, out, 'rest', 3);
          wakePose(out.pose, Number(awake), 0, 0, error, true);
          update(rig, out);
        } else if (clip === 'cheer') {
          sample(rig, out, clip, 1.1);
          update(rig, out);
        } else advance(rig, out, clip, 0, true);
        return out;
      });
    }
    const active = !still && !props.paused;
    // Start the clock again only now: a last tick can still come after the pause.
    if (active && resting.current) last.value = null;
    resting.current = !active;
    frame.setActive(active);
  }, [awake, clip, error, frame, last, mesh, notifyLoop, playback, rig, still, props.paused]);
  const vertices = useSharedValue(initial.vertices);
  const textures = useSharedValue(initial.textures);
  const colors = useSharedValue(initial.colors);
  const indices = useSharedValue(initial.indices);
  // Force notifications for arrays that keep their identity across frames.
  useAnimatedReaction(
    () => mesh.value,
    out => {
      vertices.modify(() => out.vertices);
      textures.modify(() => out.textures);
      colors.modify(() => out.colors);
      indices.modify(() => out.indices);
    },
  );
  const stage = rig.stage,
    scale = width / stage.w;
  const fadeEnds = pose === 'hanging' && !hide?.includes('branch0');
  const bubbleWidth = useSharedValue(0);
  const headRight = props.headRight ?? 0;
  const position = useAnimatedStyle(() => {
    if (!headRight) return {};
    const head = mesh.value.matrices.head;
    if (!head) return {};
    const x = head[0] * 676 + head[2] * 190 + head[4];
    const y = head[1] * 676 + head[3] * 190 + head[5];
    return {
      transform: [
        { translateX: Math.min((x - stage.x) * scale + 12, headRight - bubbleWidth.value) },
        { translateY: (y - stage.y) * scale - 20 },
      ],
    };
  });
  return (
    <>
      <Canvas style={{ width, height: stage.h * scale }}>
        <Group layer={fadeEnds}>
          <Group transform={[{ scale }, { translateX: -stage.x }, { translateY: -stage.y }]}>
            <Vertices
              vertices={vertices}
              textures={textures}
              colors={colors}
              indices={indices}
              blendMode="modulate"
              paint={over}
            >
              <ImageShader image={image} sampling={{ B: 0, C: 0.5 }} fit="none" tx="clamp" ty="clamp" />
            </Vertices>
          </Group>
          {fadeEnds && (
            <Rect x={0} y={0} width={width} height={stage.h * scale} blendMode="dstIn">
              <LinearGradient
                start={vec(0, 0)}
                end={vec(width, 0)}
                colors={['transparent', 'white', 'white', 'transparent']}
                positions={[0, 0.07, 0.93, 1]}
              />
            </Rect>
          )}
        </Group>
      </Canvas>
      {props.bubble && (
        <Animated.View
          style={[{ position: 'absolute', top: 0, left: 0 }, position]}
          onLayout={event => {
            bubbleWidth.value = event.nativeEvent.layout.width;
          }}
        >
          {props.bubble}
        </Animated.View>
      )}
    </>
  );
}
