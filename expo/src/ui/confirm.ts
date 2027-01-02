import { Alert } from 'react-native';
import type { Confirm } from './types';

export function confirm({ title, message, confirmLabel, cancelLabel = 'Cancel', destructive = true }: Confirm) {
  return new Promise<boolean>(resolve => {
    Alert.alert(
      title,
      message,
      [
        { text: cancelLabel, style: 'cancel', onPress: () => resolve(false) },
        { text: confirmLabel, style: destructive ? 'destructive' : 'default', onPress: () => resolve(true) },
      ],
      { cancelable: true, onDismiss: () => resolve(false) },
    );
  });
}
