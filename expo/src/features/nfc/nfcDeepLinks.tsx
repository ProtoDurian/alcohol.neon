import { useEffect, useReducer, useRef } from 'react';
import { AppConfig } from '../../config/appConfig';
import { QuestsFeature } from '../../config/features';
import { useNavigation } from '../../ui';
import { receiveStravaLink } from '../strava/stravaLink';
import { NfcDeepLinks } from './deepLinks';
import { subscribeIntents } from './intents';

export { NfcDeepLinks as NfcDeepLinkService };

let shared: NfcDeepLinks | undefined;
export function useNfcDeepLinkService() {
  shared ??= new NfcDeepLinks(AppConfig.current.nfcTagBaseUrl, AppConfig.current.inviteLinkBaseUrl, QuestsFeature);
  return shared;
}

export function NfcTapListener({ ready }: { ready: boolean }) {
  const nav = useNavigation();
  const links = useNfcDeepLinkService();
  const [revision, refresh] = useReducer(n => n + 1, 0);
  const navigating = useRef(false);
  useEffect(() => {
    const unsubscribe = links.subscribe(refresh);
    const stop = subscribeIntents(url => {
      if (!receiveStravaLink(url, AppConfig.current.redirectUri.split(':')[0])) links.receive(url);
    });
    return () => {
      stop();
      unsubscribe();
    };
  }, [links]);
  useEffect(() => {
    if (!ready || navigating.current) return;
    if (!revision && !links.hasQuest && !links.pendingTagId && !links.pendingInviteCode) return;
    const quest = links.consumeQuest();
    const tagId = quest.id || quest.code ? null : links.consume();
    const inviteCode = tagId || quest.id || quest.code ? null : links.consumeInvite();
    if (inviteCode) {
      nav.push('friends', { inviteCode });
      return;
    }
    if (!tagId && !quest.id && !quest.code) return;
    navigating.current = true;
    const opened = quest.id
      ? nav.open('quest', { id: quest.id })
      : quest.code
        ? nav.open('join-quest', { code: quest.code })
        : nav.open('tap-complete', { tagId });
    opened.finally(() => {
      navigating.current = false;
      refresh();
    });
  }, [ready, nav, links, revision]);
  return null;
}
