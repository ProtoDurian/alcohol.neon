import type { ApiClient } from '../api/client';
import { flag, integer, list, object, text } from '../api/decode';
import * as z from '../api/zinc';
import { formatStandardDate, tryParseStandardDate } from '../core/dateFormat';
import { Ok } from '../core/problem';
import type * as contracts from './contracts';
import { candidate, friend, optionalDate, requests, watchers } from './friend';

const base = '/api/v1.0';
const habit = `${base}/Habit`;
const challenge = `${base}/Challenge`;
const subscription = `${base}/Subscription`;
const publicCall = { requiresAuth: false };
const empty = () => {};
function habitBody(req: z.CreateHabitReq | z.UpdateHabitReq) {
  const data = 'enabled' in req ? z.decodeUpdateHabitReq(req) : z.decodeCreateHabitReq(req);
  delete data.deadlineTime;
  return data;
}
function configurationUpdate(value: unknown): contracts.ConfigurationUpdate {
  const raw = object(value).settledChecks;
  const settledChecks: contracts.TimezoneSettledCheck[] = [];
  if (Array.isArray(raw)) {
    for (const item of raw) {
      if (!item || typeof item !== 'object' || Array.isArray(item)) continue;
      const { habitId, date, status } = object(item);
      const parsed = tryParseStandardDate(typeof date === 'string' ? date : null);
      if (typeof habitId === 'string' && parsed && typeof status === 'string')
        settledChecks.push({ habitId, date: parsed, status });
    }
  }
  return { principal: z.decodeConfigurationPrincipalRes(value), settledChecks };
}
function inboxItem(value: unknown) {
  const data = object(value);
  const readAtUtc = optionalDate(data.readAtUtc);
  return {
    id: text(data.id),
    kind: text(data.kind ?? ''),
    title: text(data.title ?? ''),
    body: text(data.body ?? ''),
    actorUserId: data.actorUserId == null ? null : text(data.actorUserId),
    data: data.data == null ? null : text(data.data),
    createdAtUtc: optionalDate(data.createdAtUtc),
    readAtUtc,
    read: readAtUtc !== null,
  };
}
function tag(value: unknown) {
  const data = object(value);
  return { ...z.decodeNfcTagRes(value), id: text(data.id), userId: text(data.userId) };
}
function resolution(value: unknown) {
  const data = object(value);
  return { ...z.decodeNfcTagResolutionRes(value), tag: tag(data.tag), today: text(data.today) };
}

export function repositories(api: ApiClient) {
  const users: contracts.UserRepository = {
    create: options => api.post(`${base}/User`, options, z.decodeUserPrincipalRes),
    me: () => api.get(`${base}/User/Me/All`, z.decodeUserRes),
    saveAppleCode: authorizationCode => api.put(`${base}/User/Me/Apple`, { authorizationCode }, empty),
    hasAppleToken: () => api.get(`${base}/User/Me/Apple`, j => object(j).hasToken === true),
    deleteMe: ({ appleCode } = {}) =>
      api.delete(`${base}/User/Me`, {
        extraHeaders: appleCode == null ? {} : { 'X-Apple-Authorization-Code': appleCode },
      }),
  };
  const configs: contracts.ConfigRepository = {
    mine: () => api.get(`${base}/Configuration/me`, z.decodeConfigurationRes),
    create: options =>
      api.post(`${base}/Configuration`, z.decodeCreateConfigurationReq(options), z.decodeConfigurationPrincipalRes),
    update: (id, req) =>
      api.put(`${base}/Configuration/${id}`, z.decodeUpdateConfigurationReq(req), configurationUpdate),
  };
  const charities: contracts.CharityRepository = {
    list: ({ name, country, causeKey, limit, skip } = {}) =>
      api.get(`${base}/Charity`, list(z.decodeCharityPrincipalRes), {
        ...publicCall,
        query: { Name: name, Country: country, CauseKey: causeKey, Limit: limit, Skip: skip },
      }),
    supportedCountries: () => api.get(`${base}/Charity/supported-countries`, list(text), publicCall),
    byId: id => api.get(`${base}/Charity/${id}`, z.decodeCharityRes, publicCall),
  };
  const causes: contracts.CauseRepository = {
    list: ({ key, name, limit, skip } = {}) =>
      api.get(`${base}/Causes`, list(z.decodeCausePrincipalRes), {
        ...publicCall,
        query: { Key: key, Name: name, Limit: limit, Skip: skip },
      }),
    byId: id => api.get(`${base}/Causes/${id}`, z.decodeCauseRes, publicCall),
  };
  const habits: contracts.HabitRepository = {
    async overview(userId) {
      const seen = new Set<string | null | undefined>();
      const items: z.HabitOverviewHabitRes[] = [];
      let first: z.HabitOverviewResponse | undefined;
      for (let skip = 0; ; skip += 100) {
        const result = await api.get(`${habit}/${userId}/overview`, z.decodeHabitOverviewResponse, {
          query: { Limit: 100, Skip: skip },
        });
        if (!result.ok) return result;
        first ??= result.value;
        const page = result.value.habits ?? [];
        const before = items.length;
        for (const item of page) {
          if (seen.has(item.id)) continue;
          seen.add(item.id);
          items.push(item);
        }
        if (page.length < 100 || items.length === before) return new Ok({ ...first, habits: items });
      }
    },
    list: (uid, { task, enabled, limit, skip } = {}) =>
      api.get(`${habit}/${uid}`, list(z.decodeHabitVersionRes), {
        query: { Task: task, Enabled: enabled, Limit: limit, Skip: skip },
      }),
    byId: (uid, id) => api.get(`${habit}/${uid}/${id}`, z.decodeHabitVersionRes),
    create: (uid, req) => api.post(`${habit}/${uid}`, habitBody(req), z.decodeHabitVersionRes),
    update: (uid, id, req) => api.put(`${habit}/${uid}/${id}`, habitBody(req), z.decodeHabitVersionRes),
    reorder: (uid, habitIds) => api.put(`${habit}/${uid}/order`, { habitIds }, z.decodeReorderHabitsRes),
    remove: (uid, id) => api.delete(`${habit}/${uid}/${id}`),
  };
  const executions: contracts.ExecutionRepository = {
    complete: (uid, id, { req } = {}) =>
      api.post(`${habit}/${uid}/${id}/executions`, req && z.decodeCompleteHabitReq(req), z.decodeHabitExecutionRes),
    skip: (uid, id, { req } = {}) =>
      api.post(`${habit}/${uid}/${id}/executions/skip`, req && z.decodeSkipHabitReq(req), z.decodeHabitExecutionRes),
    undoComplete: (uid, id) => api.delete(`${habit}/${uid}/${id}/executions`),
    onDate: (uid, { date, limit, skip } = {}) =>
      api.get(`${habit}/${uid}/executions`, list(z.decodeHabitExecutionRes), {
        query: { Date: date, Limit: limit, Skip: skip },
      }),
  };
  const vacations: contracts.VacationRepository = {
    create: (uid, req) => api.post(`${base}/Vacation/${uid}`, z.decodeCreateVacationReq(req), z.decodeVacationRes),
    list: (uid, { year, limit, skip } = {}) =>
      api.get(`${base}/Vacation/${uid}`, list(z.decodeVacationRes), {
        query: { Year: year, Limit: limit, Skip: skip },
      }),
    remove: (uid, id) => api.delete(`${base}/Vacation/${uid}/${id}`),
    endToday: (uid, id) => api.patch(`${base}/Vacation/${uid}/${id}/end-today`, null, z.decodeVacationRes),
  };
  const payments: contracts.PaymentRepository = {
    ensureCustomer: uid => api.put(`${base}/Payment/${uid}/customers`, null, z.decodeCreateCustomerRes),
    clientSecret: uid => api.get(`${base}/Payment/${uid}/client-secret`, z.decodeClientSecretRes),
    consent: uid => api.get(`${base}/Payment/${uid}/consent`, z.decodePaymentConsentRes),
    revokeConsent: uid => api.delete(`${base}/Payment/${uid}/consent`),
    createIntent: (uid, req) =>
      api.post(`${base}/Payment/${uid}/intent`, z.decodeCreatePaymentIntentReq(req), z.decodeCreatePaymentIntentRes),
    confirmIntent: (uid, id, req) =>
      api.post(
        `${base}/Payment/${uid}/intent/${id}`,
        z.decodeConfirmPaymentIntentReq(req),
        z.decodeConfirmPaymentIntentRes,
      ),
  };
  const subscriptions: contracts.SubscriptionRepository = {
    cta: (uid, options) =>
      api.get(`${subscription}/${uid}/cta`, z.decodeSubscriptionCtaRes, {
        query: { ...options, storeBilling: 'true' },
      }),
    checkout: (uid, options) =>
      api.post(`${subscription}/${uid}/checkout`, z.decodeCheckoutReq(options), z.decodeCheckoutRes),
    updateCheckout: (uid, id, result) =>
      api.post(`${subscription}/${uid}/checkout/${id}`, { result }, z.decodeSubscriptionRes),
    sync: uid => api.post(`${subscription}/${uid}/sync`, null, z.decodeSubscriptionRes),
    cancel: uid => api.post(`${subscription}/${uid}/cancel`, null, z.decodeSubscriptionRes),
    downgradePreview: (uid, tier) =>
      api.get(`${subscription}/${uid}/downgrade-preview`, z.decodeDowngradePreviewRes, { query: { tier } }),
    keepHabits: (uid, habitIds) => api.put(`${subscription}/${uid}/keep-habits`, { habitIds }, z.decodeKeepHabitsRes),
    plans: () => api.get(`${subscription}/plans`, list(z.decodePlanRes)),
    current: uid => api.get(`${subscription}/${uid}`, z.decodeSubscriptionRes),
    webHandoff: ({ platform, storefront }) =>
      api.post(`${base}/Auth/web-handoff`, z.decodeWebHandoffReq({ platform, storefront }), z.decodeWebHandoffRes),
  };
  const quests: contracts.QuestRepository = {
    list: uid => api.get(`${challenge}/${uid}`, j => z.decodeChallengeListRes(j).quests ?? []),
    get: (uid, id) => api.get(`${challenge}/${uid}/${id}`, z.decodeChallengeRes),
    create: (uid, req) => api.post(`${challenge}/${uid}`, z.decodeCreateChallengeReq(req), z.decodeChallengeRes),
    update: (uid, id, req) =>
      api.put(`${challenge}/${uid}/${id}`, z.decodeUpdateChallengeReq(req), z.decodeChallengeRes),
    updateMe: (uid, id, req) => api.put(`${challenge}/${uid}/${id}/me`, z.decodeUpdateMeReq(req), z.decodeChallengeRes),
    history: (uid, id) => api.get(`${challenge}/${uid}/${id}/history`, z.decodeHistoryRes),
    link: (uid, id) => api.get(`${challenge}/${uid}/${id}/link`, z.decodeLinkRes),
    letIn: (uid, id, asker) =>
      api.post(`${challenge}/${uid}/${id}/requests/${asker}/let-in`, null, z.decodeChallengeRes),
    notNow: (uid, id, asker) =>
      api.post(`${challenge}/${uid}/${id}/requests/${asker}/not-now`, null, z.decodeChallengeRes),
    leave: (uid, id) => api.post(`${challenge}/${uid}/${id}/leave`, null, empty),
    cancel: (uid, id) => api.post(`${challenge}/${uid}/${id}/cancel`, null, empty),
    goAgain: (uid, id) => api.post(`${challenge}/${uid}/${id}/again`, null, z.decodeGoAgainRes),
    nudge: (uid, id, targetUserId) => api.post(`${challenge}/${uid}/${id}/nudge`, { targetUserId }, z.decodeNudgeRes),
    preview: (uid, code) => api.get(`${challenge}/${uid}/link/${code}`, z.decodeJoinPreviewRes),
    join: (uid, req) => api.post(`${challenge}/${uid}/join`, z.decodeJoinReq(req), z.decodeJoinRes),
    askFriends: (uid, id, userIds) =>
      api.post(`${challenge}/${uid}/${id}/ask`, { userIds }, j => z.decodeAskFriendsRes(j).asked),
    asks: uid => api.get(`${challenge}/${uid}/asks`, j => z.decodeQuestAsksRes(j).asks ?? []),
    notNowAsk: (uid, id) => api.post(`${challenge}/${uid}/asks/${id}/not-now`, null, empty),
  };
  const friends: contracts.FriendRepository = {
    search: (uid, q, { limit = 20 } = {}) =>
      api.get(`${base}/Friend/${uid}/search`, list(candidate), { query: { q, limit } }),
    friends: uid =>
      api.get(
        `${base}/Friend/${uid}`,
        list(j => ({ ...friend(j), sinceUtc: optionalDate(object(j).sinceUtc) })),
      ),
    remove: (uid, id) => api.delete(`${base}/Friend/${uid}/${id}`),
    requests: uid => api.get(`${base}/Friend/${uid}/requests`, requests),
    sendRequest: (uid, toUserId) =>
      api.post(`${base}/Friend/${uid}/requests`, { toUserId }, j => text(object(j).relation ?? 'outgoing')),
    resolve: (uid, id, decision) => api.post(`${base}/Friend/${uid}/requests/${id}/resolve`, { decision }, empty),
    createInvite: uid => api.post(`${base}/Friend/${uid}/invites`, null, j => ({ code: text(object(j).code) })),
    acceptInvite: (uid, code) =>
      api.post(`${base}/Friend/${uid}/invites/${encodeURIComponent(code)}/accept`, null, j =>
        text(object(j ?? {}).relation ?? 'friend'),
      ),
  };
  const friendStakes: contracts.FriendStakeRepository = {
    get: (uid, id) => api.get(`${base}/FriendStake/${uid}/${id}`, watchers),
    set: (uid, id, friendUserIds) => api.put(`${base}/FriendStake/${uid}/${id}`, { friendUserIds }, watchers),
  };
  const inbox: contracts.InboxRepository = {
    list: (uid, query = {}) => api.get(`${base}/Inbox/${uid}`, list(inboxItem), { query }),
    unreadCount: uid => api.get(`${base}/Inbox/${uid}/unread-count`, j => integer(object(j).count ?? 0)),
    markRead: (uid, id) => api.post(`${base}/Inbox/${uid}/${id}/read`, null, empty),
    markAllRead: uid => api.post(`${base}/Inbox/${uid}/read-all`, null, j => integer(object(j ?? {}).count ?? 0)),
  };
  const proofs: contracts.ProofRepository = {
    plugins: () => api.get(`${base}/Proof/plugins`, list(z.decodePluginManifestRes)),
    binding: (uid, id) => api.get(`${base}/Proof/${uid}/${id}`, z.decodeProofBindingRes),
    bind: (uid, id, options) => api.put(`${base}/Proof/${uid}/${id}`, options, z.decodeProofBindingRes),
    unbind: (uid, id) => api.delete(`${base}/Proof/${uid}/${id}`),
  };
  const devices: contracts.DeviceRepository = {
    register: (uid, token, platform) => api.put(`${base}/Device/${uid}`, { token, platform }, empty),
  };
  const visits: contracts.VisitRepository = {
    record: (uid, date) => api.post(`${base}/Visit/${uid}`, { date: formatStandardDate(date) }, z.decodeVisitStreakRes),
    streak: uid => api.get(`${base}/Visit/${uid}/streak`, z.decodeVisitStreakRes),
  };
  const penalties: contracts.PenaltyRepository = {
    owed: uid => api.get(`${base}/Penalty/${uid}/owed`, z.decodeOwedRes),
  };
  const protections: contracts.ProtectionRepository = {
    balance: uid => api.get(`${base}/Protection/${uid}`, z.decodeProtectionBalanceRes),
  };
  const nfcTags: contracts.NfcTagRepository = {
    link: (uid, id, habitId) => api.put(`${base}/NfcTag/${uid}/${id}`, { habitId }, tag),
    resolve: (uid, id) => api.get(`${base}/NfcTag/${uid}/${id}`, resolution),
    unlink: (uid, id) => api.delete(`${base}/NfcTag/${uid}/${id}`),
  };
  const strava: contracts.StravaRepository = {
    connectUrl: uid =>
      api.get(`${base}/Strava/connect-url/${uid}`, j => ({
        url: text(object(j).url ?? ''),
        appUrl: text(object(j).appUrl ?? ''),
      })),
    status: uid =>
      api.get(`${base}/Strava/${uid}`, j => ({
        connected: flag(object(j).connected ?? false),
        connectedAtUtc: optionalDate(object(j).connectedAtUtc),
      })),
    disconnect: uid => api.delete(`${base}/Strava/${uid}`),
  };
  return {
    users,
    configs,
    charities,
    causes,
    habits,
    executions,
    vacations,
    payments,
    subscriptions,
    quests,
    friends,
    friendStakes,
    inbox,
    proofs,
    devices,
    visits,
    penalties,
    protections,
    nfcTags,
    strava,
  };
}
