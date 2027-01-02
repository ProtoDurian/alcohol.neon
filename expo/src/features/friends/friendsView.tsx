import * as Clipboard from 'expo-clipboard';
import { useRouter } from 'expo-router';
import { type ReactNode, useEffect, useReducer, useState } from 'react';
import { ActivityIndicator, KeyboardAvoidingView, Share, Text, TextInput, View } from 'react-native';
import Svg, { Circle, Path } from 'react-native-svg';
import { ErrorWords } from '../../core/errorWords';
import type { Result } from '../../core/problem';
import type { Friend } from '../../data/contracts';
import { useSession } from '../../session/hooks';
import { textTheme, usePaper } from '../../theme';
import {
  AppLoader,
  ErrorCard,
  ErrorPage,
  Glass,
  GlassButton,
  GlassHeading,
  GlassPage,
  GlassRow,
  GlassSearchField,
  GlassSection,
  GlassTextButton,
  isCupertino,
  Pressable,
  useSheets,
} from '../../ui';
import { friendActionFor, inviteCodeFrom, inviteLink } from './friendRelation';
import { FriendsController, friendSince, inviteResultMessage } from './friendsController';

export function FriendsView({ inviteCode, tab = false }: { inviteCode?: string; tab?: boolean }) {
  const session = useSession();
  const sheets = useSheets();
  const router = useRouter();
  const [c] = useState(() => new FriendsController(session.friends, session.userId ?? ''));
  const [, redraw] = useReducer((n: number) => n + 1, 0);
  useEffect(() => {
    const unsubscribe = c.subscribe(redraw);
    void c.load();
    return () => {
      unsubscribe();
      c.dispose();
    };
  }, [c]);

  function showInviteResult(res: Result<string>, onRetry: () => void) {
    const message = inviteResultMessage(res);
    if (message) return sheets.showGlassToast(message);
    if (res.ok) return;
    const gone = ErrorWords.of(res.problem).scenario === 'gone';
    const close = () => sheets.close();
    void sheets.showErrorSheet({
      problem: res.problem,
      screen: 'friends',
      doing: 'use the invite',
      thing: 'invite link',
      onRetry: () => {
        close();
        onRetry();
      },
      actionLabel: gone ? 'OK' : undefined,
      actions: { goBack: close },
    });
  }

  async function accept(code: string) {
    const res = await c.acceptInvite(code);
    showInviteResult(res, () => void accept(code));
  }

  // biome-ignore lint/correctness/useExhaustiveDependencies: each arriving code is used once.
  useEffect(() => {
    if (!inviteCode) return;
    router.setParams({ inviteCode: undefined });
    void accept(inviteCode);
  }, [inviteCode]);

  return (
    <GlassPage title="Friends" tab={tab} onRefresh={c.phase === 'ready' ? () => c.load() : undefined}>
      {c.phase === 'loading' && (
        <View style={{ height: 320, alignItems: 'center', justifyContent: 'center' }}>
          <AppLoader />
        </View>
      )}
      {c.phase === 'error' && c.error && (
        <ErrorPage problem={c.error} screen="friends" doing="open Friends" onRetry={() => void c.load()} />
      )}
      {c.phase === 'ready' && <Content c={c} accept={accept} />}
    </GlassPage>
  );
}

function Content({ c, accept }: { c: FriendsController; accept: (code: string) => Promise<void> }) {
  const { incoming, outgoing } = c.requests;
  const retry = c.retry;
  return (
    <View>
      <View style={{ height: 4 }} />
      <GlassSearchField hint="Find people by username" onChanged={q => c.search(q)} />
      {c.actionError && (
        <ErrorCard
          problem={c.actionError}
          screen="friends"
          doing={c.actionDoing ?? undefined}
          thing="request"
          onRetry={retry ? () => void retry() : undefined}
          onDismiss={() => c.clearActionError()}
        />
      )}
      {c.query ? (
        <SearchResults c={c} />
      ) : (
        <>
          {incoming.length > 0 && (
            <GlassSection title="Requests" dividerIndent={66}>
              {incoming.map(r => (
                <Person key={r.userId} username={r.username} subtitle="Wants to be friends" busy={c.isBusy(r.userId)}>
                  <GlassButton label="Accept" compact onPressed={() => void c.accept(r.userId)} />
                  <GlassButton label="Decline" compact secondary onPressed={() => void c.decline(r.userId)} />
                </Person>
              ))}
            </GlassSection>
          )}
          <GlassHeading text="Invite" />
          <InviteCard c={c} accept={accept} />
          {c.friends.length === 0 ? (
            <View style={{ paddingTop: 16 }}>
              <NoFriends />
            </View>
          ) : (
            <GlassSection title={`Friends (${c.friends.length})`} dividerIndent={66}>
              {c.friends.map(f => (
                <Person
                  key={f.userId}
                  username={f.username}
                  subtitle={f.sinceUtc ? friendSince(f.sinceUtc) : undefined}
                  busy={c.isBusy(f.userId)}
                >
                  <More friend={f} c={c} />
                </Person>
              ))}
            </GlassSection>
          )}
          {outgoing.length > 0 && (
            <GlassSection title="Sent" dividerIndent={66}>
              {outgoing.map(r => (
                <Person key={r.userId} username={r.username} subtitle="Request sent" busy={c.isBusy(r.userId)}>
                  <GlassButton label="Cancel" compact secondary onPressed={() => void c.cancel(r.userId)} />
                </Person>
              ))}
            </GlassSection>
          )}
        </>
      )}
    </View>
  );
}

// An action sheet on iOS goes straight to the question; Android shows the menu first.
function More({ friend, c }: { friend: Friend; c: FriendsController }) {
  const sheets = useSheets();
  const p = usePaper();
  const ios = isCupertino();
  async function remove() {
    const ok = await sheets.showGlassConfirm({
      title: `Remove ${friend.username}?`,
      message: 'You stop being friends. They won’t be told when you miss a habit any more.',
      confirmLabel: 'Remove friend',
    });
    if (ok) await c.remove(friend.userId);
  }
  function menu() {
    if (ios) return void remove();
    void sheets.showGlassSheet(
      <View style={{ paddingBottom: 16 }}>
        <GlassRow
          title="Remove friend"
          onTap={() => {
            sheets.close();
            void remove();
          }}
        />
      </View>,
    );
  }
  return (
    <Pressable label={`More for ${friend.username}`} onTap={menu}>
      <View style={{ width: 44, height: 44, alignItems: 'center', justifyContent: 'center' }}>
        <Svg width={24} height={24} fill={p.muted}>
          {[5, 12, 19].map(at => (
            <Circle key={at} cx={ios ? at : 12} cy={ios ? 12 : at} r={2} />
          ))}
        </Svg>
      </View>
    </Pressable>
  );
}

function SearchResults({ c }: { c: FriendsController }) {
  const p = usePaper();
  const note = (text: string) => (
    <Text style={[textTheme.bodyMedium, { color: p.muted, paddingHorizontal: 20, paddingTop: 20 }]}>{text}</Text>
  );
  if (c.query.length < 2) return note('Type at least 2 characters.');
  if (c.searching) return <ActivityIndicator size="large" color={p.accent} style={{ paddingTop: 32 }} />;
  if (c.searchError) {
    return (
      <View style={{ paddingTop: 16 }}>
        <ErrorCard problem={c.searchError} screen="friends_search" doing="search" onRetry={() => c.retrySearch()} />
      </View>
    );
  }
  if (!c.results.length) return note(`No one with a username starting “${c.query}”.`);
  return (
    <GlassSection title="People" dividerIndent={66}>
      {c.results.map(r => {
        const id = r.userId ?? '';
        const action = friendActionFor(r.relation ?? 'none');
        return (
          <Person
            key={id}
            username={r.username ?? ''}
            subtitle={
              { friend: 'Friends', outgoing: 'Request sent', incoming: 'Wants to be friends' }[r.relation ?? '']
            }
            busy={c.isBusy(id)}
          >
            {action === 'add' && <GlassButton label="Add" compact onPressed={() => void c.sendRequest(id)} />}
            {action === 'cancel' && (
              <GlassButton label="Cancel" compact secondary onPressed={() => void c.cancel(id)} />
            )}
            {action === 'accept' && <GlassButton label="Accept" compact onPressed={() => void c.accept(id)} />}
          </Person>
        );
      })}
    </GlassSection>
  );
}

function InviteCard({ c, accept }: { c: FriendsController; accept: (code: string) => Promise<void> }) {
  const sheets = useSheets();
  const p = usePaper();
  const code = c.invite?.code;
  const link = code ? inviteLink(code) : null;
  const share = (url: string) => void Share.share({ message: `Be my LazyTax friend: ${url}` });
  async function create() {
    const res = await c.createInvite();
    if (res.ok) return share(inviteLink(res.value.code ?? ''));
    const words = ErrorWords.of(res.problem);
    if (words.silent) return;
    const why = ['offline', 'down', 'unknown'].includes(words.scenario);
    sheets.showToast(why ? `No invite link made. ${words.reason}` : words.headline, {
      action: words.action === 'retry' ? () => void create() : undefined,
    });
  }
  async function copy(url: string) {
    await Clipboard.setStringAsync(url);
    sheets.showGlassToast('Invite link copied. Send it to a friend.');
  }
  async function enterCode() {
    const entered = await sheets.showGlassSheet<string>(<InviteCodeSheet />);
    if (entered) await accept(entered);
  }
  return (
    <Glass>
      <View style={{ paddingHorizontal: 18, paddingTop: 16, paddingBottom: 8 }}>
        <Text style={[textTheme.titleMedium, { color: p.ink, fontWeight: '600', paddingBottom: 4 }]}>
          Invite a friend
        </Text>
        <Text style={[textTheme.bodyMedium, { color: p.muted }]}>
          Send your link, or a code they can enter here. Using it sends you a friend request to accept.
        </Text>
        {link && (
          <View style={{ paddingTop: 14, gap: 2 }}>
            <Text selectable style={[textTheme.titleMedium, { color: p.accent, fontWeight: '600' }]}>
              {link}
            </Text>
            <Text style={[textTheme.bodySmall, { color: p.muted }]}>{`Code ${code}`}</Text>
          </View>
        )}
        <View style={{ paddingTop: 16, paddingBottom: 4 }}>
          {link ? (
            <View style={{ flexDirection: 'row', gap: 10 }}>
              <View style={{ flex: 1 }}>
                <GlassButton label="Share" onPressed={() => share(link)} />
              </View>
              <View style={{ flex: 1 }}>
                <GlassButton label="Copy link" secondary onPressed={() => void copy(link)} />
              </View>
            </View>
          ) : (
            <GlassButton label="Share invite link" busy={c.inviting} onPressed={() => void create()} />
          )}
        </View>
        <View style={{ alignItems: 'center' }}>
          <GlassTextButton label="Have a code? Enter it" onPressed={() => void enterCode()} />
        </View>
      </View>
    </Glass>
  );
}

function InviteCodeSheet() {
  const sheets = useSheets();
  const p = usePaper();
  const [text, setText] = useState('');
  const [error, setError] = useState(false);
  async function paste() {
    const copied = await Clipboard.getStringAsync();
    if (copied) setText(copied.trim());
  }
  function submit() {
    const code = inviteCodeFrom(text);
    if (code) sheets.close(code);
    else setError(true);
  }
  return (
    <KeyboardAvoidingView behavior={isCupertino() ? 'padding' : undefined}>
      <View style={{ paddingHorizontal: 20, paddingBottom: 16 }}>
        <Text style={[textTheme.titleLarge, { color: p.ink, fontWeight: '700', paddingBottom: 4 }]}>
          Enter an invite
        </Text>
        <Text style={[textTheme.bodyMedium, { color: p.muted, paddingBottom: 14 }]}>
          Paste the link or type the code a friend sent you.
        </Text>
        <Glass radius={14}>
          <View style={{ flexDirection: 'row', alignItems: 'center', paddingLeft: 14 }}>
            <TextInput
              accessibilityLabel="Code or invite link"
              placeholder="Code or invite link"
              placeholderTextColor={p.muted}
              value={text}
              onChangeText={setText}
              onSubmitEditing={submit}
              autoFocus
              autoCorrect={false}
              autoCapitalize="none"
              style={{ flex: 1, color: p.ink, fontSize: 16, paddingVertical: 14 }}
            />
            <GlassTextButton label="Paste" onPressed={() => void paste()} />
          </View>
        </Glass>
        {error && (
          <Text style={[textTheme.bodySmall, { color: p.error, paddingHorizontal: 4, paddingTop: 8 }]}>
            Enter the code or paste the invite link
          </Text>
        )}
        <View style={{ paddingTop: 18 }}>
          <GlassButton label="Add friend" onPressed={submit} />
        </View>
      </View>
    </KeyboardAvoidingView>
  );
}

function Person({
  username,
  subtitle,
  busy,
  children,
}: {
  username: string;
  subtitle?: string;
  busy: boolean;
  children?: ReactNode;
}) {
  const p = usePaper();
  return (
    <GlassRow
      leading={<FriendAvatar username={username} />}
      title={username || 'Someone'}
      subtitle={subtitle}
      trailing={
        busy ? (
          <ActivityIndicator size="small" color={p.accent} />
        ) : (
          <View style={{ flexDirection: 'row', alignItems: 'center', gap: 6 }}>{children}</View>
        )
      }
    />
  );
}

const avatarColors = ['#0EA5E9', '#8B5CF6', '#F59E0B', '#10B981', '#EC4899', '#6366F1', '#EF4444', '#14B8A6'];

export function FriendAvatar({ username, size = 38 }: { username: string; size?: number }) {
  const name = username || '?';
  let sum = 0;
  for (let i = 0; i < name.length; i++) sum += name.charCodeAt(i);
  return (
    <View
      style={{
        width: size,
        height: size,
        borderRadius: size / 2,
        backgroundColor: avatarColors[sum % avatarColors.length],
        alignItems: 'center',
        justifyContent: 'center',
      }}
    >
      <Text style={{ color: '#ffffff', fontWeight: '700', fontSize: size * 0.42 }}>{name[0].toUpperCase()}</Text>
    </View>
  );
}

function NoFriends() {
  const p = usePaper();
  return (
    <Glass>
      <View style={{ alignItems: 'center', paddingHorizontal: 20, paddingTop: 22, paddingBottom: 20 }}>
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
          <Svg width={26} height={26} viewBox="0 0 24 24" fill="none" stroke={p.ink} strokeWidth={2}>
            <Circle cx={9} cy={8} r={3.5} />
            <Path d="M2.5 19c0-3 3-4.5 6.5-4.5s6.5 1.5 6.5 4.5z M15.5 4.8a3.5 3.5 0 010 6.4 M18 15c2.2.6 3.5 2 3.5 4" />
          </Svg>
        </View>
        <Text style={[textTheme.titleMedium, { color: p.ink, fontWeight: '600', paddingTop: 12, paddingBottom: 4 }]}>
          No friends yet
        </Text>
        <Text style={[textTheme.bodyMedium, { color: p.muted, textAlign: 'center' }]}>
          Friends you pick hear when you miss a habit. Find them by username, or send an invite.
        </Text>
      </View>
    </Glass>
  );
}
