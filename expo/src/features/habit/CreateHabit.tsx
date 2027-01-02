import { useFocusEffect, usePreventRemove } from 'expo-router';
import { useCallback, useEffect, useReducer, useRef, useState } from 'react';
import {
  AppState,
  BackHandler,
  Keyboard,
  Linking,
  Platform,
  Share,
  Text,
  useWindowDimensions,
  View,
} from 'react-native';
import Svg, { Defs, LinearGradient, Rect, Stop } from 'react-native-svg';
import type { CharityPrincipalRes } from '../../api/zinc';
import { NoStakeWords } from '../../config/features';
import type { Problem } from '../../core/problem';
import { NotificationService } from '../../services/notificationService';
import { useFeatures, useSession } from '../../session/hooks';
import { usePaper } from '../../theme';
import {
  ErrorCard,
  Glass,
  GlassButton,
  GlassFooter,
  GlassPage,
  GlassPill,
  GlassRow,
  GlassSection,
  GlassTextButton,
  PageBack,
  Pressable,
  useNavigation,
  useSheets,
} from '../../ui';
import { CharitySearch } from '../charity/charitySearch';
import { inviteLink } from '../friends/friendRelation';
import { FriendPicker, friendsSummary } from '../friends/friendWatcherSheet';
import { useLinkTag } from '../nfc/linkTagFlow';
import { type NfcState, TagScanner } from '../nfc/tagScanner';
import { ConsentService, useConsentService } from '../payment/consentService';
import { Icon } from '../profile/icons';
import { activityLabel } from '../strava/activities';
import { loadProof } from '../strava/proof';
import { tierMeets } from '../subscription/tier';
import { showUpgradeSheet } from '../subscription/upgradeSheet';
import { CharityPanel } from './CharityPanel';
import { StickerPanel, StravaPanel } from './CheckInPanels';
import { Days, NameField } from './fields';
import { Picture } from './HabitPicturePicker';
import { cash, clock, dayDate, HabitDraft, leftToday, reminderSummary, usd, weekDays, zoneCity } from './habitDraft';
import { shownPicture } from './habitPicture';
import { type Panel, PanelHost } from './PanelHost';
import { checkLimit, createHabit, finishHabit, firstCheckIn } from './saveHabit';
import { TimePanel } from './TimePanel';

type PanelKind = 'discard' | 'time' | 'reminder' | 'sticker' | 'strava' | 'charity' | 'friends';

const scanner = new TagScanner();
function accountNow(zone: string) {
  const now = new Date();
  try {
    const parts = new Intl.DateTimeFormat('en', {
      timeZone: zone,
      year: 'numeric',
      month: 'numeric',
      day: 'numeric',
      hour: 'numeric',
      minute: 'numeric',
      second: 'numeric',
      hourCycle: 'h23',
    }).formatToParts(now);
    const value = (key: string) => Number(parts.find(part => part.type === key)?.value);
    return new Date(value('year'), value('month') - 1, value('day'), value('hour'), value('minute'), value('second'));
  } catch {
    return now;
  }
}
const presets = [
  ['Weekdays', weekDays.slice(0, 5)],
  ['Weekends', weekDays.slice(5)],
  ['Daily', weekDays],
] as const;
type Created = Awaited<ReturnType<typeof finishHabit>> & { id: string; version?: string | null };
function HabitStamp() {
  const p = usePaper();
  const { height } = useWindowDimensions();
  return (
    <View
      accessible={false}
      style={{
        alignSelf: 'center',
        alignItems: 'center',
        justifyContent: 'center',
        width: 88,
        height: 88,
        marginVertical: height < 740 ? 7 : 28,
        transform: [{ rotate: '-6deg' }],
      }}
    >
      <Svg width={88} height={88} style={{ position: 'absolute' }}>
        <Defs>
          <LinearGradient id="stamp" x1="25%" y1="0%" x2="75%" y2="100%">
            <Stop offset="0" stopColor="#34d399" stopOpacity={0.27} />
            <Stop offset="1" stopColor={p.dark ? '#1c1c1e' : '#ffffff'} stopOpacity={0.52} />
          </LinearGradient>
        </Defs>
        <Rect x={0.5} y={0.5} width={87} height={87} rx={28} fill="url(#stamp)" stroke={p.separator} />
      </Svg>
      <Icon name="taskRound" size={46} color={p.dark ? '#34d399' : '#036343'} />
    </View>
  );
}

export default function CreateHabit() {
  const card = useConsentService();
  const session = useSession();
  const uid = session.userId;
  const { stakes } = useFeatures();
  const nav = useNavigation();
  const sheets = useSheets();
  const link = useLinkTag();
  const p = usePaper();
  const [draft] = useState(() => new HabitDraft());
  const [, refresh] = useReducer(n => n + 1, 0);
  const [step, setStep] = useState(0);
  const [editing, setEditing] = useState(false);
  const previous = useRef('');
  const [notice, setNotice] = useState<string | null>(null);
  const [error, setError] = useState<{ problem: Problem; doing: string; retry: () => void }>();
  const [blocked, setBlocked] = useState(false);
  const [busy, setBusy] = useState(false);
  const submitting = useRef(false);
  const [created, setCreated] = useState<Created>();
  const [checked, setChecked] = useState(false);
  const [proof, setProof] = useState<Awaited<ReturnType<typeof loadProof>>>();
  const [nfc, setNfc] = useState<NfcState>('none');
  const [last, setLast] = useState<CharityPrincipalRes>();
  const [panel, setPanel] = useState<PanelKind | null>(null);
  const [leaving, setLeaving] = useState(false);
  const [search] = useState(
    () =>
      new CharitySearch({
        charities: session.charities,
        causeRepository: session.causes,
        savedId: session.config?.defaultCharityId,
      }),
  );
  const labels = ['Habit', 'Schedule', 'Check-in', stakes ? 'Stake' : NoStakeWords.accountability];
  const zone = session.config?.timezone ?? 'UTC';
  const now = accountNow(zone);
  const first = draft.firstDay(now);
  const today = first.toDateString() === now.toDateString();
  const time = draft.habitTime === null ? 'Anytime' : clock(draft.habitTime);
  const reminder = reminderSummary(draft.habitTime, draft.reminder, draft.reminderOffset);
  const ready = proof && !proof.problem ? proof : null;
  const allowed = ready && tierMeets(ready.tier, ready.minTier);
  const friends = friendsSummary(draft.friends.map(f => f.username ?? ''));
  const review = step === 4;
  const showStamp = (step === 0 && !editing) || created;
  const needsCard = draft.staked && !session.hasPaymentConsent;
  const load = useCallback(async () => {
    if (!uid) return null;
    const result = await loadProof(session, uid);
    setProof(result);
    if (result && !result.problem && !tierMeets(result.tier, result.minTier)) draft.strava = [];
    return result;
  }, [session, uid, draft]);
  useEffect(() => {
    void load();
    void scanner.state().then(setNfc);
    if (uid) void checkLimit(session, uid);
    const id = session.config?.defaultCharityId;
    if (id)
      void session.charities.byId(id).then(res => {
        if (res.ok) setLast(res.value.principal);
      });
    search.start();
    const sub = AppState.addEventListener('change', state => {
      if (state === 'active') void scanner.state().then(setNfc);
    });
    return () => {
      search.dispose();
      sub.remove();
    };
  }, [load, session, uid, search]);
  useEffect(() => {
    if (!review) return;
    const timer = setInterval(refresh, 20000);
    return () => clearInterval(timer);
  }, [review]);
  function change() {
    setNotice(null);
    setError(undefined);
    refresh();
  }
  function go(index: number, edit = false) {
    Keyboard.dismiss();
    setStep(index);
    setEditing(edit);
    change();
  }
  function openPanel(kind: PanelKind) {
    Keyboard.dismiss();
    setPanel(kind);
  }
  function close() {
    if (busy) return;
    if (created) return nav.pop(true);
    if (!draft.dirty) return nav.pop();
    openPanel('discard');
  }
  // On iPhone a swipe down asks first once there are answers, as Cancel does.
  usePreventRemove(Platform.OS === 'ios' && !leaving && !created && (draft.dirty || !!panel || busy), () =>
    panel ? setPanel(null) : close(),
  );
  useEffect(() => {
    if (leaving) nav.pop();
  }, [leaving, nav]);
  function back() {
    if (busy) return;
    if (panel) return setPanel(null);
    if (created || (step === 0 && !editing)) return close();
    if (editing) {
      if (!draft.name.trim()) draft.name = previous.current;
      go(4);
    } else go(step - 1);
  }
  useFocusEffect(() => {
    const sub = BackHandler.addEventListener('hardwareBackPress', () => {
      back();
      return true;
    });
    return () => sub.remove();
  });
  function timePanel(isReminder: boolean) {
    openPanel(isReminder ? 'reminder' : 'time');
  }
  function panelFor(kind: PanelKind): Panel {
    switch (kind) {
      case 'discard':
        return {
          key: kind,
          floating: true,
          children: (
            <View style={{ gap: 12 }}>
              <Text style={{ fontSize: 24, fontWeight: '600', color: p.ink }}>Discard this habit?</Text>
              <Text style={{ color: p.muted }}>
                {'Your answers will be lost.' +
                  (draft.tagWritten ? ' Your sticker stays set up. You can link it to another habit later.' : '')}
              </Text>
              <GlassButton label="Keep editing" onPressed={() => setPanel(null)} />
              <Pressable
                label="Discard"
                onTap={() => {
                  setPanel(null);
                  setLeaving(true);
                }}
              >
                <View style={{ minHeight: 48, justifyContent: 'center', alignItems: 'center' }}>
                  <Text style={{ fontSize: 17, fontWeight: '600', color: p.error }}>Discard</Text>
                </View>
              </Pressable>
            </View>
          ),
        };
      case 'time':
      case 'reminder':
        return {
          key: kind,
          children: (
            <TimePanel
              draft={draft}
              reminder={kind === 'reminder'}
              done={async (value, lead) => {
                change();
                if (kind === 'time') return setNotice(draft.setHabitTime(value));
                if (lead === null) draft.setCustomReminder(value);
                else draft.setReminderOffset(lead);
                if (value !== null) setBlocked(!(await NotificationService.instance.requestPermission()));
              }}
            />
          ),
        };
      case 'sticker':
        return { key: kind, children: <StickerPanel draft={draft} state={nfc} change={change} /> };
      case 'strava':
        return {
          key: kind,
          children: <StravaPanel draft={draft} proof={proof ?? null} load={load} change={change} />,
        };
      case 'charity':
        return { key: kind, children: <CharityPanel draft={draft} search={search} last={last} change={change} /> };
      case 'friends':
        return {
          key: kind,
          children: uid ? (
            <View style={{ padding: 16 }}>
              <FriendPicker
                load={() => session.friends.friends(uid)}
                initial={new Set(draft.friends.flatMap(f => (f.userId ? [f.userId] : [])))}
                onDone={picked => {
                  draft.friends = picked;
                  change();
                  setPanel(null);
                }}
                onCancel={() => setPanel(null)}
                onInvite={invite}
              />
            </View>
          ) : null,
        };
    }
  }
  async function invite() {
    if (!uid) return;
    const result = await session.friends.createInvite(uid);
    if (!result.ok)
      return sheets.showErrorToast({
        problem: result.problem,
        screen: 'create_habit',
        doing: 'make an invite link',
        onRetry: invite,
      });
    if (result.value.code) await Share.share({ message: `Be my LazyTax friend: ${inviteLink(result.value.code)}` });
  }
  function friendsPanel() {
    if (!uid) return;
    openPanel('friends');
  }
  async function submit() {
    if (busy || !uid || submitting.current || !card.current) return;
    submitting.current = true;
    setBusy(true);
    change();
    try {
      const { active, limit } = await checkLimit(session, uid);
      if (!card.current) return;
      if (limit) return await showUpgradeSheet(nav, limit, sheets);
      if (needsCard) {
        const result = await card.ensureConsent();
        if (card.current && !result.ok && result.problem !== ConsentService.cancelled)
          void sheets.showErrorSheet({
            problem: result.problem,
            screen: 'create_habit',
            doing: 'set up your card',
            onRetry: submit,
            actions: { changeCard: submit },
          });
        return;
      }
      const result = await createHabit(session, uid, draft, active);
      if (result.problem) {
        if (result.problem.code === 'tier_insufficient') {
          const check = await checkLimit(session, uid);
          if (check.limit) return await showUpgradeSheet(nav, check.limit, sheets);
        }
        return setError({ problem: result.problem, doing: 'create your habit', retry: submit });
      }
      const setup = await finishHabit(session, uid, result.id, draft);
      setCreated({ ...setup, id: result.id, version: result.version });
      go(5);
    } finally {
      submitting.current = false;
      if (card.current) setBusy(false);
    }
  }
  function next() {
    if (created) return nav.pop(true);
    if (review) return void submit();
    if (step === 0 && !draft.name.trim()) return setNotice('Give your habit a name.');
    if (step === 1 && !draft.days.size) return setNotice('Choose at least 1 day.');
    draft.name = draft.name.trim();
    go(editing ? 4 : step + 1);
  }
  async function checkIn(tag = false) {
    if (!uid || !created?.version || busy) return;
    setBusy(true);
    change();
    try {
      if (tag && (await scanner.read()) !== draft.tagId) return setNotice('That isn’t this habit’s sticker.');
      const problem = await firstCheckIn(session, uid, created.id, created.version);
      if (problem) setError({ problem, doing: `tick ${draft.name}`, retry: () => checkIn(tag) });
      else setChecked(true);
    } finally {
      setBusy(false);
    }
  }
  async function relink() {
    if (!created || busy) return;
    setBusy(true);
    try {
      if (await link({ habitId: created.id, habitName: draft.name })) setCreated({ ...created, link: 'linked' });
    } finally {
      setBusy(false);
    }
  }
  const proofText = [
    draft.tagId ? 'NFC tag' : null,
    draft.strava.length ? `Strava: ${draft.strava.map(activityLabel).join(', ')}` : null,
  ]
    .filter(Boolean)
    .join(' + ');
  const rows = [
    draft.name,
    `${draft.daysLabel} · ${time} · Reminder: ${reminder}`,
    proofText || 'Tick by hand',
    [
      stakes
        ? draft.staked
          ? `${usd(draft.stakeCents)} to ${draft.charityName ?? 'your charity'} per miss`
          : 'No charge'
        : null,
      draft.friends.length ? friends : 'Friends: None',
    ]
      .filter(Boolean)
      .join('\n'),
  ];
  const stravaValue =
    proof === undefined
      ? 'Loading…'
      : !ready
        ? 'Couldn’t load. Tap to try again.'
        : !allowed
          ? 'Pro or Ultimate'
          : !ready.connected
            ? 'Not connected'
            : draft.strava.length
              ? draft.strava.map(activityLabel).join(', ')
              : 'Connected · No activities';
  const stake = draft.staked ? ` Your ${cash(draft.stakeCents)} stake still applies.` : '';
  const title = [
    'What do you want to do?',
    'When will you do it?',
    'How will you check in?',
    'What happens if you miss?',
    'Review your habit',
    'Habit created',
  ][step];
  const button = created
    ? 'Done'
    : review
      ? needsCard
        ? 'Set up card'
        : 'Create habit'
      : editing
        ? 'Back to review'
        : 'Next';
  return (
    <PanelHost
      panel={panel ? panelFor(panel) : null}
      onClose={() => setPanel(null)}
      page={
        <GlassPage
          title={created ? 'Today' : 'New habit'}
          modal
          onBack={close}
          backScale={0.97}
          modalBack={created ? undefined : back}
          actions={created ? undefined : <PageBack modal onTap={close} scale={0.97} />}
          dock={
            <View style={{ gap: 8 }}>
              {error && (
                <ErrorCard
                  problem={error.problem}
                  screen="create_habit"
                  doing={error.doing}
                  onRetry={error.retry}
                  onDismiss={() => setError(undefined)}
                />
              )}
              {notice && step !== 0 && <Text style={{ color: p.ink }}>{notice}</Text>}
              {review && draft.staked && (
                <GlassFooter
                  text={
                    cash(draft.stakeCents) +
                    ' to ' +
                    (draft.charityName ?? 'your charity') +
                    ' per miss\nNothing is charged now.'
                  }
                />
              )}
              <GlassButton label={button} busy={busy} onPressed={busy ? undefined : next} />
            </View>
          }
        >
          <View key={step} style={{ gap: review ? 0 : 14 }}>
            {step < 4 && (
              <>
                {!editing && (
                  <View style={{ flexDirection: 'row', gap: 6 }}>
                    {labels.map((label, i) => (
                      <View
                        key={label}
                        style={{ height: 4, flex: 1, borderRadius: 2, backgroundColor: i <= step ? p.accent : p.track }}
                      />
                    ))}
                  </View>
                )}
                <Text style={{ color: p.flowMuted, fontWeight: '600' }}>
                  {editing
                    ? `Edit ${labels[step]}`
                    : `${step + 1} of 4 · ${labels[step]}${step === 2 ? ' · Optional extras' : ''}`}
                </Text>
              </>
            )}
            {showStamp && <HabitStamp />}
            <Text
              style={{
                fontSize: 24,
                lineHeight: 28.8,
                letterSpacing: -0.4,
                marginTop: review ? 34 : showStamp ? 0 : 8,
                fontWeight: '600',
                color: p.ink,
                textAlign: created ? 'center' : 'left',
              }}
            >
              {title}
            </Text>
            {step === 0 && <NameField draft={draft} change={change} error={notice ?? undefined} />}
            {step === 1 && (
              <>
                <View style={{ flexDirection: 'row', gap: 8 }}>
                  {presets.map(([label, days]) => (
                    <GlassPill
                      key={label}
                      label={label}
                      on={draft.daysLabel === label}
                      onTap={() => {
                        draft.days = new Set(days);
                        change();
                      }}
                    />
                  ))}
                </View>
                <Days draft={draft} change={change} />
                <GlassSection footer="Check in any time before midnight.">
                  <GlassRow title="Habit time" value={time} onTap={() => timePanel(false)} />
                </GlassSection>
                {blocked ? (
                  <>
                    <GlassRow title="Reminder time" subtitle="Reminders are off. Allow notifications in Settings." />
                    <GlassButton
                      label="Open settings"
                      onPressed={() => {
                        setBlocked(false);
                        void Linking.openSettings();
                      }}
                    />
                    <GlassTextButton
                      label="Continue without reminders"
                      onPressed={() => {
                        setBlocked(false);
                        draft.setCustomReminder(null);
                        setNotice('No reminder will be scheduled.');
                      }}
                    />
                  </>
                ) : (
                  <GlassRow title="Reminder time" value={reminder} onTap={() => timePanel(true)} />
                )}
              </>
            )}
            {step === 2 && (
              <>
                <GlassFooter text="You can always tick by hand." />
                {nfc !== 'none' && (
                  <GlassRow
                    title="NFC tag"
                    subtitle={
                      draft.tagId
                        ? draft.tagMovesFrom
                          ? `Sticker ready · Moves from “${draft.tagMovesFrom}”`
                          : 'Sticker ready'
                        : nfc === 'off'
                          ? 'NFC is off'
                          : 'Not set up'
                    }
                    onTap={() => openPanel('sticker')}
                  />
                )}
                {proof !== null && <GlassRow title="Strava" subtitle={stravaValue} onTap={() => openPanel('strava')} />}
              </>
            )}
            {step === 3 && (
              <>
                {stakes && (
                  <GlassRow
                    title="Charity"
                    value={draft.staked ? `${draft.charityName ?? 'Your charity'}, ${usd(draft.stakeCents)}` : 'None'}
                    onTap={() => openPanel('charity')}
                  />
                )}
                <GlassRow title="Friends" value={friends} onTap={friendsPanel} />
                {!draft.staked && !draft.friends.length && (
                  <GlassFooter
                    text={stakes ? 'Tap Next to leave this out. No charge.' : 'Tap Next to leave this out.'}
                  />
                )}
              </>
            )}
            {review && (
              <>
                <Text style={{ color: p.flowMuted, fontSize: 15, lineHeight: 21.3, marginTop: 20, marginBottom: 24 }}>
                  {(today ? 'Today counts' : 'Starts') +
                    ' · ' +
                    dayDate(first) +
                    '\nCheck in by midnight in ' +
                    zoneCity(zone) +
                    '.'}
                </Text>
                {today && draft.staked && <Text style={{ color: p.ink, fontWeight: '700' }}>{leftToday(now)}</Text>}
                <Glass>
                  {rows.map((value, i) => (
                    <Pressable
                      label={`Edit ${labels[i]}: ${value}`}
                      key={labels[i]}
                      style={{ borderTopWidth: i ? 1 : 0, borderColor: p.separator }}
                      onTap={() => {
                        previous.current = draft.name;
                        go(i, true);
                      }}
                    >
                      <View
                        style={{
                          minHeight: 54,
                          paddingLeft: 12,
                          paddingRight: 8,
                          paddingVertical: 11,
                          flexDirection: 'row',
                          alignItems: 'center',
                          gap: 10,
                        }}
                      >
                        {i === 0 && <Picture keyName={shownPicture(draft.picture, draft.name)} size={32} radius={8} />}
                        <View style={{ flex: 1, gap: 2 }}>
                          <Text style={{ color: p.ink, fontSize: 16, lineHeight: 23, fontWeight: '700' }}>
                            {labels[i]}
                          </Text>
                          <Text style={{ color: p.flowMuted, fontSize: 13, lineHeight: 19 }}>{value}</Text>
                        </View>
                        <Text style={{ color: p.accent, fontSize: 15, fontWeight: '700' }}>Edit</Text>
                      </View>
                    </Pressable>
                  ))}
                </Glass>
                <Text style={{ color: p.flowMuted, fontSize: 15, lineHeight: 21.3, marginTop: 20 }}>
                  {ready?.tier?.toLowerCase() === 'free'
                    ? 'A skip covers a missed day.'
                    : 'A skip or freeze covers a missed day.'}
                </Text>
              </>
            )}
            {created && (
              <>
                <Text style={{ textAlign: 'center', color: p.ink, fontSize: 16, fontWeight: '700' }}>{draft.name}</Text>
                <GlassFooter text={`${draft.daysLabel} · ${time}`} />
                {created.link === 'linked' && <GlassFooter text="✓ Tag linked" />}
                {created.link === 'failed' && (
                  <>
                    <GlassFooter text={`Your tag didn’t link. Check in by hand.${stake}`} />
                    <GlassButton label="Try linking again" onPressed={relink} />
                  </>
                )}
                {created.link === 'otherAccount' && (
                  <>
                    <GlassFooter
                      text={
                        'This sticker belongs to another account. Use another sticker in Edit. Check in by hand for now.' +
                        stake
                      }
                    />
                    <GlassButton label="Use another sticker" onPressed={relink} />
                  </>
                )}
                {created.failed.map(line => (
                  <GlassFooter key={line} text={line} />
                ))}
                {!today ? (
                  <GlassFooter text={`First check-in: ${dayDate(first)}`} />
                ) : checked ? (
                  <GlassFooter text="✓ Checked in for today" />
                ) : (
                  <>
                    {created.link === 'linked' && <GlassButton label="Scan tag" onPressed={() => checkIn(true)} />}
                    <GlassButton label="Check in" onPressed={() => checkIn()} />
                  </>
                )}
              </>
            )}
          </View>
          {card.overlay}
        </GlassPage>
      }
    />
  );
}
