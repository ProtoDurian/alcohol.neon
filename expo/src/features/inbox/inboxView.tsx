import { useEffect, useMemo, useSyncExternalStore } from 'react';
import { ActivityIndicator, Text, View } from 'react-native';
import type { InboxItem } from '../../data/contracts';
import { useSession } from '../../session/hooks';
import { textTheme, usePaper } from '../../theme';
import { appColors } from '../../theme/tokens';
import {
  AppLoader,
  ErrorCard,
  ErrorPage,
  Glass,
  GlassButton,
  GlassPage,
  GlassSection,
  GlassTextButton,
  HabitArt,
  Pressable,
  sportArt,
  useNavigation,
} from '../../ui';
import { Icon, type IconName } from '../profile/icons';
import { activityFamily } from '../strava/activities';
import { InboxController } from './inboxController';
import { inboxKindOf } from './inboxKind';
import { ago } from './inboxTime';

/** The in-app inbox: what zinc has when opened, newest first, grouped into Today and Earlier. */
export function InboxView() {
  const session = useSession();
  const p = usePaper();
  const c = useMemo(
    () => new InboxController(session.inbox, session.friends, session.userId ?? ''),
    [session, session.userId],
  );
  useSyncExternalStore(c.subscribe, c.snapshot);
  useEffect(() => void c.load(), [c]);

  const ready = c.phase === 'ready';
  const now = new Date();
  const isToday = (n: InboxItem) => n.createdAtUtc?.toDateString() === now.toDateString();
  const groups = [
    ['Today', c.items.filter(isToday)],
    ['Earlier', c.items.filter(n => !isToday(n))],
  ] as const;
  return (
    <GlassPage
      title="Inbox"
      onRefresh={ready ? c.load : undefined}
      actions={
        ready && c.hasUnread ? (
          <GlassTextButton label="Mark all read" onPressed={() => void c.markAllRead()} />
        ) : undefined
      }
    >
      {c.phase === 'loading' && (
        <View style={{ height: 320 }}>
          <AppLoader />
        </View>
      )}
      {c.error && <ErrorPage problem={c.error} screen="inbox" doing="open your inbox" onRetry={() => void c.load()} />}
      {ready && c.actionError && (
        <ErrorCard
          problem={c.actionError}
          screen="inbox"
          doing={c.actionDoing ?? undefined}
          thing="request"
          onRetry={() => void c.retry?.()}
          onDismiss={() => c.clearActionError()}
        />
      )}
      {ready && c.items.length === 0 && <Empty />}
      {ready &&
        groups.map(
          ([title, items]) =>
            items.length > 0 && (
              <GlassSection key={title} title={title} dividerIndent={66}>
                {items.map(n => (
                  <Item key={n.id} n={n} c={c} />
                ))}
              </GlassSection>
            ),
        )}
      {ready && c.hasMore && (
        <View style={{ paddingTop: 12, alignItems: 'center' }}>
          {c.loadingMore ? (
            <ActivityIndicator color={p.accent} style={{ padding: 12 }} />
          ) : (
            <GlassTextButton label="Load more" onPressed={() => void c.loadMore()} />
          )}
        </View>
      )}
    </GlassPage>
  );
}

function Empty() {
  const p = usePaper();
  return (
    <View style={{ paddingTop: 8 }}>
      <Glass padding={0}>
        <View style={{ paddingHorizontal: 20, paddingTop: 24, paddingBottom: 22, alignItems: 'center' }}>
          <View
            style={{
              width: 52,
              height: 52,
              borderRadius: 26,
              backgroundColor: p.track,
              alignItems: 'center',
              justifyContent: 'center',
            }}
          >
            <Icon name="inbox" size={26} />
          </View>
          <Text style={[textTheme.titleMedium, { marginTop: 12, fontWeight: '600', color: p.ink }]}>
            Nothing here yet
          </Text>
          <Text style={[textTheme.bodyMedium, { marginTop: 4, textAlign: 'center', color: p.muted }]}>
            Friend requests and news from friends show up here.
          </Text>
        </View>
      </Glass>
    </View>
  );
}

function Item({ n, c }: { n: InboxItem; c: InboxController }) {
  const p = usePaper();
  const nav = useNavigation();
  const kind = inboxKindOf(n);
  const looks: Record<typeof kind.type, [IconName, string]> = {
    friendRequest: ['personAdd', p.accent],
    friendAccepted: ['friends', '#0ea5e9'],
    friendMissed: ['campaign', '#f59e0b'],
    freezePolicy: ['snow', p.dark ? appColors.freezeDark : appColors.freeze],
    stravaDone: ['bell', p.muted],
    plain: ['bell', p.muted],
  };
  const [icon, tint] = looks[kind.type];
  const answer = c.answerFor(n.id);
  // The sport's picture, as on the Strava activity list.
  const art = kind.type === 'stravaDone' ? sportArt(activityFamily(kind.sportType ?? '') ?? '') : undefined;

  function open() {
    void c.markRead(n);
    if (kind.type === 'friendAccepted') nav.push('friends');
    // Today shows the tick and the streak.
    else if (kind.type === 'stravaDone') nav.selectTab('today');
  }

  return (
    <Pressable scale={0.98} onTap={open}>
      <View
        style={{ paddingHorizontal: 16, paddingVertical: 12, flexDirection: 'row', alignItems: 'flex-start', gap: 12 }}
      >
        {art ? (
          <HabitArt asset={art} size={38} />
        ) : (
          <View style={{ width: 38, height: 38, alignItems: 'center', justifyContent: 'center' }}>
            <View
              style={{
                position: 'absolute',
                width: 38,
                height: 38,
                borderRadius: 19,
                backgroundColor: tint,
                opacity: 0.15,
              }}
            />
            <Icon name={icon} color={tint} />
          </View>
        )}
        <View style={{ flex: 1 }}>
          <Text style={[textTheme.bodyLarge, { color: p.ink, fontWeight: n.read ? '400' : '600' }]}>{n.title}</Text>
          {!!n.body && <Text style={[textTheme.bodyMedium, { marginTop: 2, color: p.muted }]}>{n.body}</Text>}
          {n.createdAtUtc && (
            <Text style={[textTheme.bodySmall, { marginTop: 4, color: p.muted }]}>
              {ago(n.createdAtUtc, new Date())}
            </Text>
          )}
          {kind.type === 'friendRequest' && (
            <View style={{ marginTop: 10, alignItems: 'flex-start' }}>
              {answer ? (
                <Text style={[textTheme.labelLarge, { color: p.ink }]}>
                  {answer === 'accepted' ? 'You’re now friends' : 'Declined'}
                </Text>
              ) : c.isBusy(n.id) ? (
                <ActivityIndicator size="small" color={p.accent} />
              ) : (
                <View style={{ flexDirection: 'row', gap: 8 }}>
                  <GlassButton
                    label="Accept"
                    compact
                    onPressed={() => void c.answer(n, kind.requestId, { accept: true })}
                  />
                  <GlassButton
                    label="Decline"
                    compact
                    secondary
                    onPressed={() => void c.answer(n, kind.requestId, { accept: false })}
                  />
                </View>
              )}
            </View>
          )}
        </View>
        {!n.read && (
          <View
            accessibilityLabel="Unread"
            style={{ marginTop: 6, width: 9, height: 9, borderRadius: 5, backgroundColor: p.accent }}
          />
        )}
      </View>
    </Pressable>
  );
}
