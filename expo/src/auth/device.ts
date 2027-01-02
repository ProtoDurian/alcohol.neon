import '../config/native';
import { fromByteArray } from 'base64-js';
import { requireNativeModule } from 'expo';
import * as Apple from 'expo-apple-authentication';
import * as Crypto from 'expo-crypto';
import * as SecureStore from 'expo-secure-store';
import * as Browser from 'expo-web-browser';
import { Platform } from 'react-native';
import { AppConfig } from '../config/appConfig';
import { type Device, googleClient, redirect } from './logto';

const native = requireNativeModule<Pick<Device, 'request'> & { google(client: string): Promise<string | null> }>(
  'PichuAuth',
);
const base64url = (value: string) => value.replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '');
export const device: Device = {
  request: native.request,
  random: async () => base64url(fromByteArray(await Crypto.getRandomBytesAsync(32))),
  challenge: async verifier =>
    base64url(
      await Crypto.digestStringAsync(Crypto.CryptoDigestAlgorithm.SHA256, verifier, {
        encoding: Crypto.CryptoEncoding.BASE64,
      }),
    ),
  browser: async url => {
    const result = await Browser.openAuthSessionAsync(url, redirect);
    return result.type === 'success' ? result.url : null;
  },
  google: googleClient ? () => native.google(googleClient) : undefined,
  apple:
    Platform.OS === 'ios'
      ? async (nonce, state, scopes = true) => {
          try {
            const result = await Apple.signInAsync({
              nonce,
              state,
              requestedScopes: scopes
                ? [Apple.AppleAuthenticationScope.FULL_NAME, Apple.AppleAuthenticationScope.EMAIL]
                : [],
            });
            if (!result.identityToken || !result.authorizationCode) throw new Error('Incomplete Apple response');
            return {
              token: result.identityToken,
              code: result.authorizationCode,
              state: result.state,
              firstName: result.fullName?.givenName ?? undefined,
              lastName: result.fullName?.familyName ?? undefined,
            };
          } catch (error) {
            if (error instanceof Error && 'code' in error && error.code === 'ERR_REQUEST_CANCELED') return null;
            throw error;
          }
        }
      : undefined,
};
const key = `${AppConfig.current.landscape}.logto.session`;
const options = { keychainAccessible: SecureStore.WHEN_UNLOCKED_THIS_DEVICE_ONLY };
export const store = {
  read: () => SecureStore.getItemAsync(key, options),
  save: (value: string) => SecureStore.setItemAsync(key, value, options),
  clear: () => SecureStore.deleteItemAsync(key, options),
};
