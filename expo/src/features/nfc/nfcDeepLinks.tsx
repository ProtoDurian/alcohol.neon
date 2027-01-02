import { useEffect, useReducer, useRef } from 'react';
import { AppConfig } from '../../config/appConfig';
import { useNavigation } from '../../ui';
import { receiveStravaLink } from '../strava/stravaLink';
import { NfcDeepLinkService } from './deepLinks';
import { subscribeIntents } from './intents';

let shared: NfcDeepLinkService | undefined;
export function useNfcDeepLinkService() {
  shared ??= new NfcDeepLinkService(AppConfig.current.nfcTagBaseUrl, AppConfig.current.inviteLinkBaseUrl);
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
    if (!revision && !links.pendingToday && !links.pendingTagId && !links.pendingInviteCode) return;
    const target = links.consumeDestination();
    if (!target) return;
    if (target.screen === 'today') {
      nav.selectTab('today');
      refresh();
      return;
    }
    if (target.screen === 'friends') {
      nav.push('friends', { inviteCode: target.inviteCode });
      refresh();
      return;
    }
    navigating.current = true;
    nav.open('tap-complete', { tagId: target.tagId }).finally(() => {
      navigating.current = false;
      refresh();
    });
  }, [ready, nav, links, revision]);
  return null;
}
