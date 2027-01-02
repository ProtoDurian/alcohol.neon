import { useEffect } from 'react';
import { Modal, Text, View } from 'react-native';
import Animated, { Easing, useAnimatedStyle, useSharedValue, withTiming } from 'react-native-reanimated';
import { textTheme, usePaper } from '../../theme';
import { Glass, GlassButton, GlassTextButton, LoadingRing, type Sheets, useSheets } from '../../ui';
import { Icon } from '../profile/icons';

function ConsentExplainer() {
  const p = usePaper();
  const sheets = useSheets();
  return (
    <View style={{ paddingHorizontal: 24 }}>
      <View
        style={{
          width: 48,
          height: 48,
          borderRadius: 24,
          backgroundColor: p.track,
          alignItems: 'center',
          justifyContent: 'center',
        }}
      >
        <Icon name="card" size={24} />
      </View>
      <Text style={[textTheme.titleLarge, { color: p.ink, fontWeight: '700', marginTop: 12 }]}>
        Add a card to stake
      </Text>
      <Text style={[textTheme.bodyMedium, { color: p.muted, marginTop: 6 }]}>
        A money stake needs a card on file. You add it with our payment partner Airwallex.
      </Text>
      {(
        [
          [
            'payments',
            'Charged only when you miss',
            'Your stake goes to your charity for each missed day. Nothing is charged now.',
          ],
          ['shield', 'Kept by Airwallex', 'Airwallex holds your card details securely. LazyTax never sees them.'],
          [
            'deleteOutline',
            'Remove it any time',
            'In Settings. Staked habits stop charging until you add a card again.',
          ],
        ] as const
      ).map(([icon, title, body]) => (
        <View key={title} style={{ marginTop: 14, flexDirection: 'row', gap: 14 }}>
          <Icon name={icon} size={22} color={icon === 'payments' ? p.accent : p.muted} />
          <View style={{ flex: 1, gap: 2 }}>
            <Text style={[textTheme.bodyLarge, { fontWeight: '600', color: p.ink }]}>{title}</Text>
            <Text style={[textTheme.bodyMedium, { color: p.muted }]}>{body}</Text>
          </View>
        </View>
      ))}
      <View style={{ marginTop: 24, marginBottom: 4 }}>
        <GlassButton label="Continue" onPressed={() => sheets.close(true)} />
      </View>
      <GlassTextButton label="Not now" muted onPressed={() => sheets.close(false)} />
    </View>
  );
}
export function ConsentConfirming() {
  const p = usePaper();
  // The route's own 150 ms transition: scrim and card fade in together.
  const fade = useSharedValue(0);
  useEffect(() => {
    fade.value = withTiming(1, { duration: 150, easing: Easing.linear });
  }, [fade]);
  const style = useAnimatedStyle(() => ({ opacity: fade.value }));
  return (
    <Modal transparent visible animationType="none" onRequestClose={() => {}}>
      <Animated.View
        style={[{ flex: 1, justifyContent: 'center', paddingHorizontal: 40, backgroundColor: '#0000008a' }, style]}
      >
        <Glass blur strong padding={24}>
          <LoadingRing stroke={3} color={p.accent} />
          <Text style={[textTheme.titleMedium, { color: p.ink, textAlign: 'center', marginTop: 18 }]}>
            Confirming your card…
          </Text>
          <Text style={[textTheme.bodyMedium, { color: p.muted, textAlign: 'center', marginTop: 6 }]}>
            Please stay on this screen. This can take up to two minutes.
          </Text>
        </Glass>
      </Animated.View>
    </Modal>
  );
}
export function consentSheets(sheets?: Sheets) {
  if (!sheets) throw new Error('Payment setup needs the consent sheet.');
  return () => sheets.showGlassSheet<boolean>(<ConsentExplainer />);
}
