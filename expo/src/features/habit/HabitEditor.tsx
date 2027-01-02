import { useCallback, useEffect, useReducer, useState } from 'react';
import { View } from 'react-native';
import type { FriendWatcherRes } from '../../api/zinc';
import type { Problem } from '../../core/problem';
import { useFeatures, useSession } from '../../session/hooks';
import { usePaper } from '../../theme';
import {
  AppLoader,
  ErrorCard,
  Glass,
  GlassBanner,
  GlassButton,
  GlassFooter,
  GlassHeading,
  GlassPage,
  GlassRow,
  GlassSection,
  GlassSwitch,
  GlassTextButton,
  useNavigation,
  useScreenParams,
  useSheets,
} from '../../ui';
import { useLinkTag } from '../nfc/linkTagFlow';
import { ConsentService, useConsentService } from '../payment/consentService';
import { Icon } from '../profile/icons';
import { ProofTile } from '../strava/ProofTile';
import { Days, NameField, usePickers } from './fields';
import { clock, HabitDraft, leadFromClocks, parseTime, reminderSummary } from './habitDraft';
import { suggestPicture } from './habitPicture';
import { fieldLine, requestFor, updateHabit } from './saveHabit';
import { TimePanel } from './TimePanel';

export default function HabitEditor() {
  const p = usePaper();
  const { habitId, initialEnabled = true } = useScreenParams<{ habitId: string; initialEnabled?: boolean }>();
  const card = useConsentService();
  const session = useSession();
  const uid = session.userId;
  const nav = useNavigation();
  const sheets = useSheets();
  const { stakes } = useFeatures();
  const { pickFriends, pickCharity, chooseStake } = usePickers();
  const link = useLinkTag();
  const [draft] = useState(() => new HabitDraft());
  const [, refresh] = useReducer(n => n + 1, 0);
  const [timezone, setZone] = useState<string | null>();
  const [enabled, setEnabled] = useState(initialEnabled);
  const [stake, setStake] = useState('0');
  const [suggested, setSuggested] = useState(false);
  const [saving, setSaving] = useState(false);
  const [friendsSaving, setFriendsSaving] = useState(false);
  const [friendsError, setFriendsError] = useState<Problem>();
  const [available, setAvailable] = useState(true);
  const [invalid, setInvalid] = useState<string>();
  const [notice, setNotice] = useState<string | null>();
  const [error, setError] = useState<{ problem: Problem; doing: string; retry: () => void }>();
  const [loading, setLoading] = useState(true);
  const load = useCallback(async () => {
    if (!uid || !habitId) return;
    setLoading(true);
    setError(undefined);
    const res = await session.habits.byId(uid, habitId);
    setLoading(false);
    if (!res.ok) return setError({ problem: res.problem, doing: 'open this habit', retry: load });
    const h = res.value;
    draft.name = h.task ?? '';
    draft.days = new Set(h.daysOfWeek ?? []);
    draft.picture = h.pictureKey || suggestPicture(draft.name);
    setSuggested(!h.pictureKey);
    draft.habitTime = parseTime(h.habitTime);
    draft.reminder = parseTime(h.notificationTime);
    draft.reminderOffset = leadFromClocks(draft.habitTime, draft.reminder);
    setZone(h.timezone);
    setStake(h.stake ?? '0');
    draft.charityId = h.charityId || session.config?.defaultCharityId || null;
    if (draft.charityId) {
      const id = draft.charityId;
      const charity = await session.charities.byId(id);
      if (charity.ok && draft.charityId === id) {
        draft.charityName = charity.value.principal.name ?? null;
        refresh();
      }
    }
  }, [uid, habitId, draft, session]);
  const loadFriends = useCallback(async () => {
    if (!uid || !habitId) return;
    setFriendsError(undefined);
    const result = await session.friendStakes.get(uid, habitId);
    if (result.ok) {
      draft.friends = result.value.friends ?? [];
      refresh();
    } else if (result.problem.status === 404) setAvailable(false);
    else setFriendsError(result.problem);
  }, [uid, habitId, draft, session]);
  useEffect(() => {
    void load();
    void loadFriends();
  }, [load, loadFriends]);
  const money = Number(stake) > 0;
  const name = draft.name.trim();
  const time = draft.habitTime ?? draft.reminder;
  const friends = draft.friends;
  const canAddFriends = available && !friendsError && !friends.length;
  const days = draft.daysLabel === 'Daily' ? 'Every day' : draft.daysLabel || 'No days yet';
  const stakeLabel = `USD ${Number(stake).toFixed(2)}`;
  const effects = [
    ...(money && stakes ? [`${stakeLabel} to ${draft.charityName ?? 'a charity you choose'}`] : []),
    ...(friends.length ? ['friends told'] : []),
  ];
  const summary = [
    days,
    time !== null ? `at ${clock(time)}` : null,
    effects.length ? `${effects.join(' and ')} if you miss` : stakes ? 'nothing at stake' : 'no one told',
  ]
    .filter(Boolean)
    .join(' · ');
  function change() {
    setInvalid(undefined);
    refresh();
  }
  function timePanel(reminder: boolean) {
    void sheets.showGlassSheet(
      <TimePanel
        draft={draft}
        reminder={reminder}
        done={(time, lead) => {
          if (reminder) {
            if (lead !== null) draft.setReminderOffset(lead);
            else draft.setCustomReminder(time);
            setNotice(null);
          } else setNotice(draft.setHabitTime(time));
          change();
        }}
      />,
    );
  }
  async function editMoney() {
    const value = await nav.open<string>('stake', { cents: Math.round(Number(stake) * 100) });
    if (value !== undefined) setStake(value);
  }
  async function charity() {
    const selected = await pickCharity(draft.charityId);
    if (selected) {
      draft.charityId = selected.id ?? null;
      draft.charityName = selected.name ?? null;
      change();
    }
  }
  async function saveFriends(selected: FriendWatcherRes[]) {
    if (!uid || friendsSaving) return;
    setFriendsSaving(true);
    const result = await session.friendStakes.set(
      uid,
      habitId,
      selected.flatMap(f => (f.userId ? [f.userId] : [])),
    );
    setFriendsSaving(false);
    if (result.ok) {
      draft.friends = selected;
      change();
    } else setError({ problem: result.problem, doing: 'save your friends', retry: () => saveFriends(selected) });
  }
  async function editFriends() {
    const selected = await pickFriends(friends);
    if (selected) void saveFriends(selected);
  }
  async function addStake() {
    const selected = stakes ? await chooseStake(!money, canAddFriends) : 'friends';
    if (selected === 'money') void editMoney();
    if (selected === 'friends') void editFriends();
  }
  async function save() {
    if (!uid || saving || !card.current) return;
    if (!name) return setInvalid('Give the habit a name');
    if (!draft.days.size) return setInvalid('Choose at least one day');
    if (money && !draft.charityId) return setInvalid('Choose a charity');
    if (!Number.isFinite(Number(stake))) return setInvalid('Stake must be a number');
    if (!timezone) return setInvalid('Reload the habit before saving.');
    setSaving(true);
    setInvalid(undefined);
    setError(undefined);
    if (stakes && money && !session.hasPaymentConsent) {
      const consent = await card.ensureConsent();
      if (!card.current) return;
      if (!consent.ok) {
        if (consent.problem !== ConsentService.cancelled)
          setError({ problem: consent.problem, doing: 'set up your card', retry: save });
        setSaving(false);
        return;
      }
    }
    const req = { ...requestFor(draft, timezone, stake), enabled };
    const result = await updateHabit(session, uid, habitId, req);
    if (!card.current) return;
    setSaving(false);
    if (result.ok) {
      if (req.charityId) await session.rememberCharity(req.charityId);
      if (card.current) nav.pop(true);
    } else {
      const line = fieldLine(result.problem);
      if (line) setInvalid(line);
      else setError({ problem: result.problem, doing: `save ${name}`, retry: save });
    }
  }
  async function remove() {
    if (!uid || saving) return;
    if (
      !(await sheets.showGlassConfirm({
        title: 'Delete habit?',
        message: `This removes ${name || 'the habit'} and its history. It can’t be undone.`,
        confirmLabel: 'Delete habit',
      }))
    )
      return;
    setSaving(true);
    const result = await session.habits.remove(uid, habitId);
    setSaving(false);
    if (result.ok) nav.pop(true);
    else setError({ problem: result.problem, doing: `delete ${name || 'the habit'}`, retry: remove });
  }
  const footer = [
    !money && stakes && !friends.length ? 'Nothing happens yet when you miss a day. Add money, friends or both.' : null,
    !stakes && !friends.length ? 'Nothing happens yet when you miss a day. Add friends to tell.' : null,
    stakes && money && !session.config?.defaultCharityId
      ? 'A charity is only needed because there’s money at stake. The last one you use is filled in next time.'
      : null,
    available ? 'Friends save as soon as you change them.' : null,
  ]
    .filter(Boolean)
    .join(' ');
  return (
    <GlassPage
      title="Edit habit"
      dock={
        !loading && (
          <GlassButton label="Save changes" busy={saving} onPressed={saving || friendsSaving ? undefined : save} />
        )
      }
    >
      {loading ? (
        <View style={{ height: 240 }}>
          <AppLoader />
        </View>
      ) : (
        <>
          {invalid && <GlassBanner title={invalid} error />}
          {error && (
            <View style={{ paddingTop: 8 }}>
              <ErrorCard
                problem={error.problem}
                screen="habit_editor"
                doing={error.doing}
                thing="habit"
                name={name}
                onRetry={error.retry}
                onDismiss={() => setError(undefined)}
              />
            </View>
          )}
          <NameField
            draft={draft}
            change={change}
            editing
            summary={summary}
            suggested={suggested}
            onPictureChange={() => setSuggested(false)}
          />
          <GlassHeading text="Days" />
          <Glass padding={10}>
            <Days draft={draft} change={change} />
          </Glass>
          <GlassSection
            title="Time"
            footer={
              notice ??
              'Habit time places it in Morning, Afternoon or Evening on Today. The day still ends at midnight.'
            }
          >
            <GlassRow
              leading={<Icon name="clockRound" size={22} color={p.muted} />}
              title="Habit time"
              subtitle={draft.habitTime === null ? 'Anytime' : clock(draft.habitTime)}
              onTap={() => timePanel(false)}
            />
            <GlassRow
              leading={<Icon name="bellRound" size={22} color={p.muted} />}
              title="Reminder time"
              subtitle={reminderSummary(draft.habitTime, draft.reminder, draft.reminderOffset)}
              onTap={() => timePanel(true)}
            />
          </GlassSection>
          <GlassSection title="If you miss" footer={footer}>
            {money && stakes && (
              <GlassRow
                leading={<Icon name="owed" size={22} color={p.accent} />}
                title="Money"
                value={stakeLabel}
                onTap={editMoney}
                trailing={<GlassTextButton label="Remove money stake" onPressed={() => setStake('0')} />}
              />
            )}
            {money && stakes && (
              <GlassRow
                leading={<Icon name="heart" size={22} color={p.muted} />}
                title={draft.charityName ?? 'Choose a charity'}
                onTap={charity}
              />
            )}
            {friendsError && (
              <ErrorCard problem={friendsError} screen="habit_editor" doing="load your friends" onRetry={loadFriends} />
            )}
            {!!friends.length && (
              <GlassRow
                leading={<Icon name="campaign" size={22} color={p.accent} />}
                title="Tell my friends"
                value={friends.length === 1 ? (friends[0].username ?? '') : `${friends.length} friends`}
                onTap={friendsSaving ? undefined : editFriends}
                trailing={<GlassTextButton label="Remove friends" onPressed={() => saveFriends([])} />}
              />
            )}
            {((stakes && !money) || canAddFriends) && (
              <GlassRow
                leading={<Icon name="addRound" size={22} color={p.accent} />}
                accent
                title={stakes ? 'Add a stake' : 'Add friends'}
                onTap={addStake}
              />
            )}
          </GlassSection>
          <GlassHeading text="Proof" />
          <ProofTile habitId={habitId} />
          <Glass>
            <GlassRow
              leading={<Icon name="nfc" size={22} color={p.muted} />}
              title="Link NFC tag"
              subtitle="Tap a sticker to complete this habit"
              onTap={() => link({ habitId, habitName: name || 'this habit' })}
            />
          </Glass>
          <GlassFooter text="Proof saves as soon as you change it." />
          <GlassSection title="Status">
            <GlassRow
              leading={<Icon name="pauseRound" size={22} color={p.muted} />}
              title="Pause this habit"
              subtitle={stakes ? 'No checks or charges while paused' : 'No checks while paused'}
              trailing={<GlassSwitch value={!enabled} onChanged={paused => setEnabled(!paused)} />}
            />
          </GlassSection>
          <GlassSection>
            <GlassRow title="Delete habit" destructive centered chevron={false} onTap={saving ? undefined : remove} />
          </GlassSection>
        </>
      )}
      {card.overlay}
    </GlassPage>
  );
}
