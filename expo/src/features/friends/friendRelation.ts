import { AppConfig } from '../../config/appConfig';

export type FriendAction = 'add' | 'cancel' | 'accept' | 'none';

export function friendActionFor(relation: string): FriendAction {
  if (relation === 'none') return 'add';
  if (relation === 'outgoing') return 'cancel';
  return relation === 'incoming' ? 'accept' : 'none';
}

export function inviteLink(code: string, { base }: { base?: string } = {}) {
  return `${base ?? AppConfig.current.inviteLinkBaseUrl}f/${code}`;
}

export function inviteCodeFrom(input: string): string | null {
  let text = input.trim();
  const at = text.toLowerCase().lastIndexOf('/f/');
  if (at >= 0) text = text.substring(at + 3);
  const code = text.split(/[/?#\s]/)[0].toLowerCase();
  return /^[a-z0-9]{4,32}$/.test(code) ? code : null;
}
