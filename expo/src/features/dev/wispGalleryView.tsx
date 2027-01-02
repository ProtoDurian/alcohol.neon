import { useState } from 'react';
import { View } from 'react-native';
import { GlassHeading, GlassPage, GlassPill, Wisp, type WispClip } from '../../ui';

const poses: [string, WispClip[]][] = [
  ['sitting', ['daydream', 'butterflyFlight', 'wave', 'sway', 'cheer', 'sleepy']],
  ['crawling', ['crawl', 'lookAround', 'crawlNap']],
  ['hanging', ['climb', 'swing', 'hangNap']],
];

/** Every Wisp animation, to see on a real phone. In the hidden dev menu. */
export function WispGalleryView() {
  const [clip, setClip] = useState<WispClip>('wave');
  return (
    <GlassPage title="Wisp">
      <View style={{ height: 300, alignItems: 'center', justifyContent: 'center' }}>
        <Wisp key={clip} clip={clip} width={280} />
      </View>
      {poses.map(([pose, clips]) => (
        <View key={pose}>
          <GlassHeading text={pose} />
          <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 8, paddingHorizontal: 16 }}>
            {clips.map(c => (
              <GlassPill key={c} label={c} on={c === clip} onTap={() => setClip(c)} />
            ))}
          </View>
        </View>
      ))}
    </GlassPage>
  );
}
