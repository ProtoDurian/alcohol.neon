import { Text, View } from 'react-native';
import { usePaper } from '../../theme';
import { GlassPage, GlassTextButton, HabitArt, habitArt, Pressable, useNavigation, useScreenParams } from '../../ui';
import { habitPictureKeys, pictureByKey, shownPicture } from './habitPicture';

export function Picture({ keyName, size = 52 }: { keyName: string; size?: number }) {
  const asset = habitArt(keyName);
  return asset ? <HabitArt asset={asset} size={size} /> : null;
}
export function PictureButton({
  name,
  picture,
  change,
  suggested = false,
}: {
  name: string;
  picture: string | null;
  change: (key: string | null) => void;
  suggested?: boolean;
}) {
  const nav = useNavigation();
  const p = usePaper();
  const shown = shownPicture(picture, name);
  const label = pictureByKey(shown)?.label;
  const unknown = picture && !pictureByKey(picture);
  const caption =
    picture && !unknown && !suggested
      ? `Chosen: ${label}`
      : unknown || (name.trim() && shown === 'default')
        ? 'Using default picture'
        : name.trim()
          ? `Suggested: ${label}`
          : '';
  async function choose() {
    const picked = await nav.open<string | null>('habit-picture', { name, picture });
    if (picked !== undefined) change(picked);
  }
  return (
    <View style={{ gap: 4 }}>
      <Pressable label={`Change picture, ${label}`} onTap={choose} scale={0.96}>
        <Picture keyName={shown} />
      </Pressable>
      {caption && <Text style={{ fontSize: 13, color: p.muted }}>{caption}</Text>}
    </View>
  );
}
export default function HabitPicturePicker() {
  const nav = useNavigation();
  const p = usePaper();
  const { name, picture } = useScreenParams<{ name: string; picture?: string | null }>();
  const selected = shownPicture(picture, name);
  return (
    <GlassPage title="Habit picture" modal>
      <GlassTextButton label="Close" onPressed={() => nav.pop()} />
      <View style={{ flexDirection: 'row', flexWrap: 'wrap' }}>
        {habitPictureKeys.map(key => (
          <Pressable
            key={key}
            label={pictureByKey(key)?.label}
            onTap={() => nav.pop(key)}
            style={{
              width: '25%',
              alignItems: 'center',
              paddingVertical: 9,
              borderRadius: 12,
              backgroundColor: selected === key ? p.highlight : undefined,
            }}
          >
            <Picture keyName={key} />
            <Text style={{ fontWeight: '600', fontSize: 12, color: p.ink }}>{pictureByKey(key)?.label}</Text>
          </Pressable>
        ))}
      </View>
      <GlassTextButton label="Use suggestion" onPressed={() => nav.pop(null)} />
    </GlassPage>
  );
}
