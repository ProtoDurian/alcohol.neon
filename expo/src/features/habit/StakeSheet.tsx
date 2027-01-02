import { useState } from 'react';
import { ScrollView, Text, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { appColors, textTheme, usePaper } from '../../theme';
import { GlassButton, GlassPill, GlassTextButton, Pressable, useNavigation, useScreenParams } from '../../ui';
export default function StakeSheet() {
  const { cents = 0 } = useScreenParams<{ cents?: number }>();
  const [amount, setAmount] = useState(cents);
  const p = usePaper();
  const nav = useNavigation();
  const decimal = (amount / 100).toFixed(2);
  function append(key: string) {
    if (key === 'C') setAmount(0);
    else if (key === '⌫') setAmount(Math.floor(amount / 10));
    else if (amount * 10 + Number(key) <= 9999999) setAmount(amount * 10 + Number(key));
  }
  return (
    <SafeAreaView edges={['bottom']}>
      <ScrollView contentContainerStyle={{ paddingHorizontal: 20, paddingBottom: 20 }}>
        <Text style={[textTheme.titleMedium, { textAlign: 'center', color: p.ink }]}>Set your stake</Text>
        <Text style={[textTheme.bodySmall, { color: p.muted, textAlign: 'center', marginTop: 4 }]}>
          Charged to your charity if you miss a day
        </Text>
        <Text
          style={[
            textTheme.displaySmall,
            { color: appColors.money, fontWeight: '700', textAlign: 'center', marginTop: 18, marginBottom: 16 },
          ]}
        >
          ${decimal}
          <Text style={[textTheme.labelMedium, { color: p.muted }]}>{'  USD'}</Text>
        </Text>
        <View style={{ flexDirection: 'row', justifyContent: 'center', gap: 8 }}>
          {[1, 5, 10, 20].map(value => (
            <GlassPill
              key={value}
              label={`$${value}`}
              on={amount === value * 100}
              onTap={() => setAmount(value * 100)}
            />
          ))}
        </View>
        <View
          style={{
            flexDirection: 'row',
            flexWrap: 'wrap',
            justifyContent: 'space-between',
            rowGap: 8,
            marginTop: 16,
            marginBottom: 14,
          }}
        >
          {['1', '2', '3', '4', '5', '6', '7', '8', '9', '⌫', '0', 'C'].map(key => (
            <Pressable
              key={key}
              scale={0.94}
              onTap={() => append(key)}
              style={{
                width: '31.9%',
                aspectRatio: 2,
                backgroundColor: p.fill,
                borderRadius: 14,
                alignItems: 'center',
                justifyContent: 'center',
              }}
            >
              <Text style={[textTheme.titleLarge, { fontWeight: '500', color: p.ink }]}>{key}</Text>
            </Pressable>
          ))}
        </View>
        <View style={{ flexDirection: 'row', gap: 12 }}>
          <View style={{ flex: 1 }}>
            <GlassTextButton label="Cancel" scale={0.97} muted onPressed={() => nav.pop()} />
          </View>
          <View style={{ flex: 1 }}>
            <GlassButton label="Set stake" onPressed={() => nav.pop(decimal)} />
          </View>
        </View>
      </ScrollView>
    </SafeAreaView>
  );
}
