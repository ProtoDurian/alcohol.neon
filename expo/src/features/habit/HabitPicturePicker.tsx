import { selectionAsync } from 'expo-haptics';
import { type ComponentRef, type ReactNode, useContext, useEffect, useRef, useState } from 'react';
import { AccessibilityInfo, Keyboard, Text, useWindowDimensions, View } from 'react-native';
import { Pressable as NativePressable } from 'react-native-gesture-handler';
import Animated from 'react-native-reanimated';
import { usePaper } from '../../theme';
import { HabitArt, habitArt, Reveal, usePressScale } from '../../ui';
import { Icon } from '../profile/icons';
import { habitPictureKeys, pictureByKey, shownPicture } from './habitPicture';

export function Picture({ keyName, size = 52, radius }: { keyName: string; size?: number; radius?: number }) {
  const asset = habitArt(keyName);
  return asset ? <HabitArt asset={asset} size={size} radius={radius} /> : null;
}

function Badge({ name, size, icon, at }: { name: 'editRound' | 'checkRound'; size: number; icon: number; at: object }) {
  const p = usePaper();
  return (
    <View
      style={{
        position: 'absolute',
        width: size,
        height: size,
        borderRadius: size / 2,
        backgroundColor: p.accent,
        borderWidth: 1,
        borderColor: p.dark ? '#0a0a0a' : '#f2f2f7',
        alignItems: 'center',
        justifyContent: 'center',
        ...at,
      }}
    >
      <Icon name={name} size={icon} color={p.onAccent} />
    </View>
  );
}

function TextLink({ label, onTap }: { label: string; onTap: () => void }) {
  const p = usePaper();
  return (
    <NativePressable
      accessibilityRole="button"
      onPress={onTap}
      style={{ minWidth: 48, minHeight: 48, justifyContent: 'center' }}
    >
      <Text style={{ fontSize: 14, fontWeight: '700', color: p.accent, textDecorationLine: 'underline' }}>{label}</Text>
    </NativePressable>
  );
}

/** The 17 pictures in 4 columns, 3 on narrow screens and with large text. */
function Grid({ selected, onPick }: { selected: string; onPick: (key: string) => void }) {
  const p = usePaper();
  const { fontScale } = useWindowDimensions();
  const [width, setWidth] = useState(0);
  const columns = width < 306 || fontScale > 1.3 ? 3 : 4;
  return (
    <View
      onLayout={e => setWidth(e.nativeEvent.layout.width)}
      style={{ flexDirection: 'row', flexWrap: 'wrap', columnGap: 4, rowGap: 12, paddingTop: 6, paddingBottom: 10 }}
    >
      {width > 0 &&
        habitPictureKeys.map(key => {
          const label = pictureByKey(key)?.label;
          const on = key === selected;
          return (
            <NativePressable
              key={key}
              accessibilityRole="button"
              accessibilityLabel={label}
              accessibilityState={{ selected: on }}
              onPress={() => onPick(key)}
              style={{ width: Math.floor((width - 4 * (columns - 1)) / columns), alignItems: 'center', gap: 2 }}
            >
              <View style={{ width: 56, height: 56, alignItems: 'center', justifyContent: 'center' }}>
                {on && (
                  <View
                    style={{
                      position: 'absolute',
                      width: 56,
                      height: 56,
                      borderRadius: 13,
                      borderWidth: 2,
                      borderColor: p.accent,
                    }}
                  />
                )}
                <Picture keyName={key} size={48} radius={11} />
                {on && <Badge name="checkRound" size={19} icon={14} at={{ right: -2, bottom: -1 }} />}
              </View>
              <Text style={{ fontWeight: '600', fontSize: 12, color: p.ink, textAlign: 'center' }}>{label}</Text>
            </NativePressable>
          );
        })}
    </View>
  );
}

/**
 * A habit's name row: the picture with a pencil left of the field, then the lines under the name.
 * A tap on the picture opens the 17 pictures below it; picking one or Close folds them again.
 */
export function HabitPicturePicker({
  name,
  picture,
  change,
  suggested = false,
  error,
  summary,
  children,
}: {
  name: string;
  picture: string | null;
  change: (key: string | null) => void;
  suggested?: boolean;
  error?: string;
  summary?: string;
  children: ReactNode;
}) {
  const p = usePaper();
  const reveal = useContext(Reveal);
  const { motion, ...press } = usePressScale(0.96);
  const [open, setOpen] = useState(false);
  const button = useRef<ComponentRef<typeof View>>(null),
    grid = useRef<ComponentRef<typeof View>>(null);
  const opened = useRef(false);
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
  useEffect(() => {
    if (open || !opened.current) return;
    if (button.current) AccessibilityInfo.sendAccessibilityEvent(button.current, 'focus');
    reveal(button.current, 'start');
  }, [open, reveal]);
  function toggle() {
    Keyboard.dismiss();
    void selectionAsync();
    opened.current = true;
    setOpen(!open);
  }
  function pick(key: string | null) {
    change(key);
    setOpen(false);
  }
  const line = { fontSize: 13, lineHeight: 18 } as const;
  return (
    <View>
      <View style={{ flexDirection: 'row', alignItems: 'center', gap: 12 }}>
        <NativePressable
          ref={button}
          accessibilityRole="button"
          accessibilityLabel={`Change picture, ${label}`}
          accessibilityState={{ expanded: open }}
          onPress={toggle}
          {...press}
        >
          <Animated.View style={[{ width: 52, height: 52 }, motion]}>
            <Picture keyName={shown} />
            <Badge name="editRound" size={20} icon={12} at={{ right: -3, bottom: -3 }} />
          </Animated.View>
        </NativePressable>
        {children}
      </View>
      {(error || caption || summary) && (
        <View style={{ paddingLeft: 64, paddingTop: 5 }}>
          {error && (
            <Text style={[line, { color: p.dark ? '#fda4af' : '#b91c1c' }]} accessibilityLiveRegion="polite">
              {error}
            </Text>
          )}
          {caption && (
            <Text style={[line, { color: p.muted }]} accessibilityLiveRegion="polite">
              {caption}
            </Text>
          )}
          {summary && <Text style={[line, { color: p.muted }]}>{summary}</Text>}
        </View>
      )}
      {open && (
        <View style={{ marginTop: 10 }}>
          <View style={{ flexDirection: 'row', alignItems: 'center' }}>
            <Text style={{ flex: 1, fontSize: 15, fontWeight: '700', color: p.ink }}>Habit picture</Text>
            <TextLink label="Close" onTap={() => setOpen(false)} />
          </View>
          <View
            ref={grid}
            collapsable={false}
            onLayout={e => {
              // Its first layout has no pictures yet: they need its width.
              if (e.nativeEvent.layout.height > 20) reveal(grid.current, 'end');
            }}
          >
            <Grid
              selected={shown}
              onPick={key => {
                void selectionAsync();
                pick(key);
              }}
            />
          </View>
          <View style={{ alignItems: 'center' }}>
            <TextLink label="Use suggestion" onTap={() => pick(null)} />
          </View>
        </View>
      )}
    </View>
  );
}
