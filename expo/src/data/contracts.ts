import type {
  CausePrincipalRes,
  CauseRes,
  ChallengeRes,
  CharityPrincipalRes,
  CharityRes,
  CheckoutRes,
  ClientSecretRes,
  CompleteHabitReq,
  ConfigurationPrincipalRes,
  ConfigurationRes,
  ConfirmPaymentIntentReq,
  ConfirmPaymentIntentRes,
  CreateChallengeReq,
  CreateCustomerRes,
  CreateHabitReq,
  CreatePaymentIntentReq,
  CreatePaymentIntentRes,
  CreateVacationReq,
  DowngradePreviewRes,
  FriendCandidateRes,
  FriendInviteRes,
  FriendStakeRes,
  GoAgainRes,
  HabitExecutionRes,
  HabitOverviewResponse,
  HabitVersionRes,
  HistoryRes,
  JoinPreviewRes,
  JoinReq,
  JoinRes,
  KeepHabitsRes,
  LinkRes,
  NfcTagRes,
  NfcTagResolutionRes,
  NudgeRes,
  OwedRes,
  PaymentConsentRes,
  PlanRes,
  PluginManifestRes,
  ProofBindingRes,
  ProtectionBalanceRes,
  QuestAskRes,
  ReorderHabitsRes,
  SkipHabitReq,
  StravaConnectionRes,
  StravaConnectUrlRes,
  SubscriptionCtaRes,
  SubscriptionRes,
  UpdateChallengeReq,
  UpdateConfigurationReq,
  UpdateHabitReq,
  UpdateMeReq,
  UserPrincipalRes,
  UserRes,
  VacationRes,
  VisitStreakRes,
  WebHandoffRes,
} from '../api/zinc';
import type { Result } from '../core/problem';
export type TimezoneSettledCheck = { habitId: string; date: Date; status: string };
export type ConfigurationUpdate = { principal: ConfigurationPrincipalRes; settledChecks: TimezoneSettledCheck[] };
// fallow-ignore-next-line unused-type
export type FriendDecision = 'accept' | 'decline' | 'cancel';
// These repositories accept missing dates from older Zinc responses.
// fallow-ignore-next-line unused-type
export type Friend = { userId: string; username: string; sinceUtc: Date | null };
// fallow-ignore-next-line unused-type
export type FriendRequest = { userId: string; username: string; requestId: string; createdAtUtc: Date | null };
// fallow-ignore-next-line unused-type
export type FriendRequests = { incoming: FriendRequest[]; outgoing: FriendRequest[] };
// fallow-ignore-next-line unused-type
export type InboxItem = {
  id: string;
  kind: string;
  title: string;
  body: string;
  actorUserId: string | null;
  data: string | null;
  createdAtUtc: Date | null;
  readAtUtc: Date | null;
  read: boolean;
};
export interface CauseRepository {
  list(options?: {
    key?: string | null;
    name?: string | null;
    limit?: number | null;
    skip?: number | null;
  }): Promise<Result<CausePrincipalRes[]>>;
  byId(id: string): Promise<Result<CauseRes>>;
}
export interface CharityRepository {
  list(options?: {
    name?: string | null;
    country?: string | null;
    causeKey?: string | null;
    limit?: number | null;
    skip?: number | null;
  }): Promise<Result<CharityPrincipalRes[]>>;
  supportedCountries(): Promise<Result<string[]>>;
  byId(id: string): Promise<Result<CharityRes>>;
}
export interface ConfigRepository {
  mine(): Promise<Result<ConfigurationRes>>;
  create(options: { timezone: string; defaultCharityId?: string | null }): Promise<Result<ConfigurationPrincipalRes>>;
  update(id: string, req: UpdateConfigurationReq): Promise<Result<ConfigurationUpdate>>;
}
export interface DeviceRepository {
  register(userId: string, token: string, platform: string): Promise<Result<void>>;
}
export interface ExecutionRepository {
  complete(
    userId: string,
    habitVersionId: string,
    options?: { req?: CompleteHabitReq | null },
  ): Promise<Result<HabitExecutionRes>>;
  skip(
    userId: string,
    habitVersionId: string,
    options?: { req?: SkipHabitReq | null },
  ): Promise<Result<HabitExecutionRes>>;
  undoComplete(userId: string, habitVersionId: string): Promise<Result<void>>;
  onDate(
    userId: string,
    options?: { date?: string | null; limit?: number | null; skip?: number | null },
  ): Promise<Result<HabitExecutionRes[]>>;
}
export interface FriendRepository {
  search(userId: string, q: string, options?: { limit?: number }): Promise<Result<FriendCandidateRes[]>>;
  friends(userId: string): Promise<Result<Friend[]>>;
  remove(userId: string, friendUserId: string): Promise<Result<void>>;
  requests(userId: string): Promise<Result<FriendRequests>>;
  sendRequest(userId: string, toUserId: string): Promise<Result<string>>;
  resolve(userId: string, requestId: string, decision: FriendDecision): Promise<Result<void>>;
  createInvite(userId: string): Promise<Result<FriendInviteRes>>;
  acceptInvite(userId: string, code: string): Promise<Result<string>>;
}
export interface FriendStakeRepository {
  get(userId: string, habitId: string): Promise<Result<FriendStakeRes>>;
  set(userId: string, habitId: string, friendUserIds: string[]): Promise<Result<FriendStakeRes>>;
}
export interface HabitRepository {
  overview(userId: string): Promise<Result<HabitOverviewResponse>>;
  list(
    userId: string,
    options?: { task?: string | null; enabled?: boolean | null; limit?: number | null; skip?: number | null },
  ): Promise<Result<HabitVersionRes[]>>;
  byId(userId: string, id: string): Promise<Result<HabitVersionRes>>;
  create(userId: string, req: CreateHabitReq): Promise<Result<HabitVersionRes>>;
  update(userId: string, id: string, req: UpdateHabitReq): Promise<Result<HabitVersionRes>>;
  reorder(userId: string, habitIds: string[]): Promise<Result<ReorderHabitsRes>>;
  remove(userId: string, id: string): Promise<Result<void>>;
}
export interface InboxRepository {
  list(
    userId: string,
    options?: { unreadOnly?: boolean | null; limit?: number | null; skip?: number | null },
  ): Promise<Result<InboxItem[]>>;
  unreadCount(userId: string): Promise<Result<number>>;
  markRead(userId: string, id: string): Promise<Result<void>>;
  markAllRead(userId: string): Promise<Result<number>>;
}
export interface NfcTagRepository {
  link(userId: string, tagId: string, habitId: string): Promise<Result<NfcTagRes>>;
  resolve(userId: string, tagId: string): Promise<Result<NfcTagResolutionRes>>;
  unlink(userId: string, tagId: string): Promise<Result<void>>;
}
export interface PaymentRepository {
  ensureCustomer(userId: string): Promise<Result<CreateCustomerRes>>;
  clientSecret(userId: string): Promise<Result<ClientSecretRes>>;
  consent(userId: string): Promise<Result<PaymentConsentRes>>;
  revokeConsent(userId: string): Promise<Result<void>>;
  createIntent(userId: string, req: CreatePaymentIntentReq): Promise<Result<CreatePaymentIntentRes>>;
  confirmIntent(
    userId: string,
    intentId: string,
    req: ConfirmPaymentIntentReq,
  ): Promise<Result<ConfirmPaymentIntentRes>>;
}
export interface PenaltyRepository {
  owed(userId: string): Promise<Result<OwedRes>>;
}
export interface ProofRepository {
  plugins(): Promise<Result<PluginManifestRes[]>>;
  binding(userId: string, habitId: string): Promise<Result<ProofBindingRes>>;
  bind(
    userId: string,
    habitId: string,
    options: { pluginKey: string; settings: string },
  ): Promise<Result<ProofBindingRes>>;
  unbind(userId: string, habitId: string): Promise<Result<void>>;
}
export interface ProtectionRepository {
  balance(userId: string): Promise<Result<ProtectionBalanceRes>>;
}
export interface QuestRepository {
  list(userId: string): Promise<Result<ChallengeRes[]>>;
  get(userId: string, id: string): Promise<Result<ChallengeRes>>;
  create(userId: string, req: CreateChallengeReq): Promise<Result<ChallengeRes>>;
  update(userId: string, id: string, req: UpdateChallengeReq): Promise<Result<ChallengeRes>>;
  updateMe(userId: string, id: string, req: UpdateMeReq): Promise<Result<ChallengeRes>>;
  history(userId: string, id: string): Promise<Result<HistoryRes>>;
  link(userId: string, id: string): Promise<Result<LinkRes>>;
  letIn(userId: string, id: string, asker: string): Promise<Result<ChallengeRes>>;
  notNow(userId: string, id: string, asker: string): Promise<Result<ChallengeRes>>;
  leave(userId: string, id: string): Promise<Result<void>>;
  cancel(userId: string, id: string): Promise<Result<void>>;
  goAgain(userId: string, id: string): Promise<Result<GoAgainRes>>;
  nudge(userId: string, id: string, target: string): Promise<Result<NudgeRes>>;
  preview(userId: string, code: string): Promise<Result<JoinPreviewRes>>;
  join(userId: string, req: JoinReq): Promise<Result<JoinRes>>;
  askFriends(userId: string, id: string, ids: string[]): Promise<Result<number>>;
  asks(userId: string): Promise<Result<QuestAskRes[]>>;
  notNowAsk(userId: string, askId: string): Promise<Result<void>>;
}
export interface StravaRepository {
  connectUrl(userId: string): Promise<Result<StravaConnectUrlRes>>;
  status(userId: string): Promise<Result<StravaConnectionRes>>;
  disconnect(userId: string): Promise<Result<void>>;
}
export interface SubscriptionRepository {
  cta(userId: string, options: { platform: string; storefront?: string | null }): Promise<Result<SubscriptionCtaRes>>;
  checkout(
    userId: string,
    options: { tier: string; platform: string; storefront?: string | null },
  ): Promise<Result<CheckoutRes>>;
  updateCheckout(userId: string, attemptId: string, result: string): Promise<Result<SubscriptionRes>>;
  sync(userId: string): Promise<Result<SubscriptionRes>>;
  cancel(userId: string): Promise<Result<SubscriptionRes>>;
  downgradePreview(userId: string, tier: string): Promise<Result<DowngradePreviewRes>>;
  keepHabits(userId: string, habitIds: string[]): Promise<Result<KeepHabitsRes>>;
  plans(): Promise<Result<PlanRes[]>>;
  current(userId: string): Promise<Result<SubscriptionRes>>;
  webHandoff(options: { platform: string; storefront?: string | null }): Promise<Result<WebHandoffRes>>;
}
export interface UserRepository {
  create(options: { idToken: string; accessToken: string }): Promise<Result<UserPrincipalRes>>;
  me(): Promise<Result<UserRes>>;
  saveAppleCode(authorizationCode: string): Promise<Result<void>>;
  hasAppleToken(): Promise<Result<boolean>>;
  deleteMe(options?: { appleCode?: string | null }): Promise<Result<void>>;
}
export interface VacationRepository {
  create(userId: string, req: CreateVacationReq): Promise<Result<VacationRes>>;
  list(
    userId: string,
    options?: { year?: number | null; limit?: number | null; skip?: number | null },
  ): Promise<Result<VacationRes[]>>;
  remove(userId: string, id: string): Promise<Result<void>>;
  endToday(userId: string, id: string): Promise<Result<VacationRes>>;
}
export interface VisitRepository {
  record(userId: string, date: Date): Promise<Result<VisitStreakRes>>;
  streak(userId: string): Promise<Result<VisitStreakRes>>;
}
