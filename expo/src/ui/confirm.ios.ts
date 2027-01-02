import { ActionSheetIOS } from 'react-native';
import type { Confirm } from './types';

export function confirm({ title, message, confirmLabel, cancelLabel = 'Cancel', destructive = true }: Confirm) {
  return new Promise<boolean>(resolve => {
    ActionSheetIOS.showActionSheetWithOptions(
      {
        title,
        message,
        options: [confirmLabel, cancelLabel],
        cancelButtonIndex: 1,
        destructiveButtonIndex: destructive ? 0 : undefined,
      },
      index => resolve(index === 0),
    );
  });
}
