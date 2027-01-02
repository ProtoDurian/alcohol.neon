import { useState } from 'react';
import { useWindowDimensions, View } from 'react-native';
import { GlassHeading, GlassPage, GlassPill, Wisp, type WispClip } from '../../ui';

const poses: [string, WispClip[]][] = [
  ['sitting', ['daydream', 'butterflyFlight', 'wave', 'sway', 'cheer', 'sleepy']],
  ['crawling', ['crawl', 'lookAround', 'crawlNap']],
  ['hanging', ['climb', 'swing', 'hangNap']],
];

/** Every Wisp animation, to see on a real phone. In the hidden dev menu. */
export function WispGalleryView() {
  const [clip, setClip] = useState<WispClip>('wave');
  // As large as fits: a sitting Wisp is square, the others are wider than high.
  const room = useWindowDimensions().width - 32;
  const width = poses[0][1].includes(clip) ? Math.min(300, room) : room;
  return (
    <GlassPage title="Wisp">
      <View style={{ height: 300, alignItems: 'center', justifyContent: 'center' }}>
        <Wisp clip={clip} width={width} />
      </View>
      {poses.map(([pose, clips]) => (
        <View key={pose}>
          <GlassHeading text={pose} />
          <View style={{ flexDirection: 'row', flexWrap: 'wrap', columnGap: 8, rowGap: 4 }}>
            {clips.map(c => (
              <GlassPill key={c} label={c} on={c === clip} onTap={() => setClip(c)} />
            ))}
          </View>
        </View>
      ))}
    </GlassPage>
  );
}
