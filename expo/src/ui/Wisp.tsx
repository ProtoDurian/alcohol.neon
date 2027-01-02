import {
  Canvas,
  Group,
  ImageShader,
  LinearGradient,
  Rect,
  Skia,
  useImage,
  Vertices,
  vec,
} from '@shopify/react-native-skia';
import { requireNativeView } from 'expo';
import { memo, type ReactNode, useEffect, useMemo, useRef } from 'react';
import { Platform, View, type ViewProps } from 'react-native';
import Animated, {
  Easing,
  FadeIn,
  FadeOut,
  useAnimatedReaction,
  useAnimatedStyle,
  useFrameCallback,
  useSharedValue,
  withTiming,
} from 'react-native-reanimated';
import { scheduleOnRN } from 'react-native-worklets';
import { advance, buffers, type FileData, load, sample, update } from '../puppet';

import { wakePose } from './hillMotion';
import { useMotionEnabled } from './motion';

const poses = {
  sitting: {
    file: require('../../assets/wisp-sitting.puppet.json') as FileData,
    image: require('../../assets/wisp-sitting.webp'),
    clips: ['dream', 'flight', 'wave', 'sway', 'cheer', 'sleepy'],
  },
  crawling: {
    file: require('../../assets/wisp-crawling.puppet.json') as FileData,
    image: require('../../assets/wisp-crawling.webp'),
    clips: ['crawl', 'rest', 'nap'],
  },
  hanging: {
    file: require('../../assets/wisp-hanging.puppet.json') as FileData,
    image: require('../../assets/wisp-hanging.webp'),
    clips: ['climb', 'swing', 'nap'],
  },
} as const;
type Pose = keyof typeof poses;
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
const hanging = poses.hanging.file;
const tile = 748;
const branchRig = load(
  hanging,
  hanging.parts.filter(p => !branch.includes(p.name)).map(p => p.name),
);
const twig = buffers(branchRig);
sample(branchRig, twig, 'swing', 0);
update(branchRig, twig);

export const Branch = memo(function Branch({
  width,
  left,
  stageWidth,
}: {
  width: number;
  left: number;
  stageWidth: number;
}) {
  const image = useImage(poses.hanging.image);
  const stage = hanging.stage,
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
  const { pose, clip, width, still, decorative, separateBranch, hide, onLoop } = props;
  const stage = poses[pose].file.stage;
  const previous = useRef(pose);
  const switching = pose !== previous.current;
  useEffect(() => {
    previous.current = pose;
  }, [pose]);
  const hidden = useMemo(() => (separateBranch ? [...branch, ...butterfly] : (hide ?? [])), [separateBranch, hide]);
  return (
    <View
      accessible={!decorative}
      accessibilityRole="image"
      accessibilityLabel={decorative ? undefined : (props.semanticLabel ?? 'Wisp the sloth')}
      importantForAccessibility={decorative ? 'no-hide-descendants' : 'yes'}
    >
      <Animated.View
        key={pose}
        entering={!still && switching ? FadeIn.duration(300).easing(Easing.linear) : undefined}
        exiting={still ? undefined : FadeOut.duration(300).easing(Easing.linear)}
      >
        {NativePlayer ? (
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
        )}
      </Animated.View>
    </View>
  );
}

function Player(props: Props & { paused: boolean }) {
  const { pose, clip, width, still, hide, onLoop } = props;
  const awake = props.hill?.awake;
  const error = !!props.hill?.error;
  const care = useSharedValue(Number(!!awake));
  const woke = useSharedValue(0);
  const { file, image: asset } = poses[pose];
  const image = useImage(asset);
  const rig = useMemo(() => load(file, [...(hide ?? [])]), [file, hide]);
  const mesh = useSharedValue(() => {
    const out = buffers(rig);
    advance(rig, out, clip, 0, still);
    return out;
  });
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
  const frame = useFrameCallback(({ timeSincePreviousFrame }) => {
    mesh.modify(out => {
      'worklet';
      if (awake !== undefined) {
        out.time += (timeSincePreviousFrame ?? 0) / 1000;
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
      advance(rig, out, clip, (timeSincePreviousFrame ?? 0) / 1000, false);
      if (onLoop && Math.floor(out.time / duration) > before) scheduleOnRN(onLoop);
      return out;
    });
  }, false);
  useEffect(() => {
    if (still) {
      mesh.modify(out => {
        'worklet';
        if (awake !== undefined) {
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
    frame.setActive(!still && !props.paused);
    return () => frame.setActive(false);
  }, [awake, clip, error, frame, mesh, rig, still, props.paused]);
  const vertices = useSharedValue<ReturnType<typeof buffers>['vertices']>([]);
  const textures = useSharedValue<ReturnType<typeof buffers>['textures']>([]);
  const colors = useSharedValue<string[]>([]);
  const indices = useSharedValue<number[]>([]);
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
