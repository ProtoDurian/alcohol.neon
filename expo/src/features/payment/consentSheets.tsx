import { ActivityIndicator, Modal, Text, View } from 'react-native';
import { textTheme, usePaper } from '../../theme';
import { Glass, GlassButton, GlassTextButton, type Sheets, useSheets } from '../../ui';

function ConsentExplainer() {
  const p = usePaper();
  const sheets = useSheets();
  return (
    <View style={{ paddingHorizontal: 24, paddingBottom: 12, gap: 8 }}>
      <Text style={[textTheme.titleLarge, { color: p.ink }]}>Add a card to stake</Text>
      <Text style={[textTheme.bodyMedium, { color: p.muted }]}>
        A money stake needs a card on file. You add it with our payment partner Airwallex.
      </Text>
      {[
        ['Charged only when you miss', 'Your stake goes to your charity for each missed day. Nothing is charged now.'],
        ['Kept by Airwallex', 'Airwallex holds your card details securely. LazyTax never sees them.'],
        ['Remove it any time', 'In Settings. Staked habits stop charging until you add a card again.'],
      ].map(([title, body]) => (
        <View key={title} style={{ marginTop: 8 }}>
          <Text style={[textTheme.bodyLarge, { fontWeight: '600', color: p.ink }]}>{title}</Text>
          <Text style={[textTheme.bodyMedium, { color: p.muted }]}>{body}</Text>
        </View>
      ))}
      <View style={{ marginTop: 16 }}>
        <GlassButton label="Continue" onPressed={() => sheets.close(true)} />
      </View>
      <GlassTextButton label="Not now" muted onPressed={() => sheets.close(false)} />
    </View>
  );
}
export function ConsentConfirming() {
  const p = usePaper();
  return (
    <Modal transparent visible animationType="fade" onRequestClose={() => {}}>
      <View style={{ flex: 1, justifyContent: 'center', paddingHorizontal: 40, backgroundColor: '#0000008a' }}>
        <Glass blur strong padding={24}>
          <ActivityIndicator size="large" color={p.accent} />
          <Text style={[textTheme.titleMedium, { color: p.ink, textAlign: 'center', marginTop: 18 }]}>
            Confirming your card…
          </Text>
          <Text style={[textTheme.bodyMedium, { color: p.muted, textAlign: 'center', marginTop: 6 }]}>
            Please stay on this screen. This can take up to two minutes.
          </Text>
        </Glass>
      </View>
    </Modal>
  );
}
export function consentSheets(sheets?: Sheets) {
  if (!sheets) throw new Error('Payment setup needs the consent sheet.');
  return () => sheets.showGlassSheet<boolean>(<ConsentExplainer />);
}
