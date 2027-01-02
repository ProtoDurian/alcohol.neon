import { useEffect, useReducer, useRef, useState } from 'react';
import { Linking } from 'react-native';
import { AppConfig } from '../../config/appConfig';
import { QuestsFeature } from '../../config/features';
import { useSession } from '../../session/hooks';
import { useNavigation } from '../../ui';
import { receiveStravaLink } from '../strava/stravaLink';
import { NfcDeepLinks } from './deepLinks';

export function NfcTapListener() {
  const session = useSession();
  const nav = useNavigation();
  const [links] = useState(
    () => new NfcDeepLinks(AppConfig.current.nfcTagBaseUrl, AppConfig.current.inviteLinkBaseUrl, QuestsFeature),
  );
  const [_revision, refresh] = useReducer(n => n + 1, 0);
  const navigating = useRef(false);
  useEffect(() => {
    let active = true;
    const unsubscribe = links.subscribe(refresh);
    const receive = (url: string) => {
      if (!active) return;
      if (!receiveStravaLink(url, AppConfig.current.redirectUri.split(':')[0])) links.receive(url);
    };
    const subscription = Linking.addEventListener('url', ({ url }) => receive(url));
    Linking.getInitialURL().then(
      url => {
        if (url) receive(url);
      },
      () => {},
    );
    return () => {
      active = false;
      subscription.remove();
      unsubscribe();
      links.dispose();
    };
  }, [links]);
  useEffect(() => {
    if (session.phase !== 'ready' || navigating.current) return;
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
  }, [session.phase, nav, links]);
  return null;
}
