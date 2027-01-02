import { useState } from 'react';
import { Text, View } from 'react-native';
import { appColors, usePaper } from '../../theme';
import {
  GlassButton,
  GlassFooter,
  GlassPage,
  GlassPill,
  GlassTextButton,
  Pressable,
  useNavigation,
  useScreenParams,
} from '../../ui';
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
    <GlassPage title="Set your stake" modal>
      <GlassFooter text="Charged to your charity if you miss a day" />
      <Text
        style={{ color: appColors.money, fontSize: 36, fontWeight: '700', textAlign: 'center', marginVertical: 18 }}
      >
        $ {decimal}
      </Text>
      <View style={{ flexDirection: 'row', justifyContent: 'center', gap: 8 }}>
        {[1, 5, 10, 20].map(value => (
          <GlassPill key={value} label={`$${value}`} on={amount === value * 100} onTap={() => setAmount(value * 100)} />
        ))}
      </View>
      <View
        style={{
          flexDirection: 'row',
          flexWrap: 'wrap',
          justifyContent: 'space-between',
          rowGap: 8,
          marginVertical: 16,
        }}
      >
        {['1', '2', '3', '4', '5', '6', '7', '8', '9', '⌫', '0', 'C'].map(key => (
          <Pressable
            key={key}
            scale={0.94}
            onTap={() => append(key)}
            style={{
              width: '31%',
              aspectRatio: 2,
              backgroundColor: p.fill,
              borderRadius: 14,
              alignItems: 'center',
              justifyContent: 'center',
            }}
          >
            <Text style={{ fontSize: 22, color: p.ink }}>{key}</Text>
          </Pressable>
        ))}
      </View>
      <View style={{ flexDirection: 'row', justifyContent: 'space-around' }}>
        <GlassTextButton label="Cancel" scale={0.97} muted onPressed={() => nav.pop()} />
        <GlassButton label="Set stake" onPressed={() => nav.pop(decimal)} />
      </View>
    </GlassPage>
  );
}
