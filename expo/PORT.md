## Core

Paths below start in `expo/src/`. Use `import type` for types.

- `session/hooks` exports `useSession(): SessionController`. Call in a screen below `SessionProvider`. Changes redraw the screen.
- `session/hooks` exports `SessionProvider` with props `{login: ReturnType<typeof useAuth>, children: ReactNode}`. Wrap the app once with the same login as `SignIn`. It starts the session on sign-in.
- `session/hooks` exports `useFeatures(): {stakes:boolean, quests:boolean, stakesKnown:boolean, questsKnown:boolean}`.
- `auth/SignIn` exports `useAuth()` and `SignIn({login})`. Use one login at the root.
- `session/controller` exports `SessionController`. The fields and methods below are on the object returned by `useSession()`.
- `session.phase` is `'idle' | 'bootstrapping' | 'ready' | 'error'`. A cached launch can be ready while refreshing.
- `session.userId: string | null`, `session.config: ConfigurationPrincipalRes | null`, `session.error: Problem | null`.
- `session.consent: PaymentConsentRes | null`, `session.hasPaymentConsent: boolean`, `session.followPhoneTimezone: boolean`.
- `login.state` from `useAuth()` is `{status:'signedIn', name:string}` or `{status:'loading'|'signedOut'|'busy'|'retry'|'failed', offline?:boolean}`.
- Show the signed-in shell when `login.state.status === 'signedIn'` and `session.phase === 'ready'`. For `error`, use `session.error` and retry with `session.bootstrap()`.
- `core/problem` exports `Result<T> = Ok<T> | Err`. Check `r.ok` for `r.value`, otherwise `r.problem`. Construct with `new Ok(value)` or `new Err(problem)`.
- `core/problem` exports `Problem.local(title, {status?,type?,detail?,data?})`, `Problem.unauthenticated`, `Problem.network(error)`, `Problem.decoding(error)`. Fields match Dart. `retryAfter` is in seconds.
- `core/errorWords` exports `ErrorWords.of(problem, {doing?,thing?,name?,planName?}?)`, `ErrorWords.label(action)`, `ErrorWords.face(scenario)`, `ErrorWords.pose(scenario)` and string types `ErrorAction`, `ErrorScenario`, `ErrorLevel`.
- `core/errorLog` exports `ErrorLog.entries`, `ErrorLog.of(problem)`, `ErrorLog.record(problem, ms?, tries?)`, `ErrorEntry.safeData(data)`.
- `Problem` has `type:string`, `title:string`, `status:number`, `code:string`, `codeLabel:string|null`, `noAnswer:boolean`, `reference:string|null`, `detail`, `instance`, `traceId`, `request` (each string or null), `at:Date|null`, `retryAfter:number|null`, `data:Record<string,unknown>|null`, `errors:Record<string,string[]>|null`.
- `ErrorWords.of` returns `{scenario, headline, line, reason, action, second, silent, level}`. Use `headline` and `line` for display, `ErrorWords.label(action)` for buttons. `second` can be null. Hide the card when `silent` is true.
- `session.auth` is `Auth` from `auth/session`. `auth.signOut(): Promise<void>`, `auth.claims(): {sub:string, name?:string, email?:string} | null`, `auth.confirmApple(): Promise<string|null>`.
- `auth.takeLinkNotice(): string|null` returns the account link message once.
- `auth.signedOutNotice = 'Account deleted.'` before sign-out shows this once. `auth.nativeStore.signedInWithApple(userId)` returns `Promise<boolean>`.
- `auth/usernameRules` exports `usernameProblem(name:string): string|null` and `isValidUsername(name:string): boolean`.
- `session.api: ApiClient` from `api/client`. `get(path, decode, {query, requiresAuth}?)`, `post/put/patch(path, body, decode)`, `delete(path, {body, extraHeaders}?)`.
- `session.bootstrap(): Promise<void>` retries startup.
- `session.refreshConfig(): Promise<Result<ConfigurationPrincipalRes>>`.
- `session.refreshConsent(): Promise<Result<PaymentConsentRes>>`.
- `session.rememberCharity(charityId:string): Promise<void>`.
- `session.syncDeviceTimezone(): Promise<boolean>`.
- `session.setFollowPhoneTimezone(follow:boolean): Promise<Result<void>>`.
- `session.takeTimezoneNotice(): string | null`.
- `session.cachedOverviewStale: boolean`, `session.takeCachedOverview(): HabitOverviewResponse | null`.
- `session.takeOverviewPrefetch(): Promise<Result<HabitOverviewResponse>> | null`.
- `session.cache.saveOverview(userId:string, overview:HabitOverviewResponse): Promise<void>`.
- `session.generation: number`, `session.syncDevice(generation:number, action:()=>Promise<void>): Promise<void>`.
- `session.registerDeviceCleanup(action:()=>Promise<void>): ()=>void` registers sign-out work and returns an unsubscribe.
- `session/timezone` exports `deviceTimezone(): Promise<string|null>`, `shouldSyncTimezone({followPhone,deviceTimezone,configuredTimezone}): boolean`, `timezoneSettledMessage(timezone:string, settled:TimezoneSettledCheck[]): string|null`.
- `config/appConfig` exports `AppConfig.current` with `landscape` (lapras, pichu, pikachu, raichu), `zincBaseUrl`, `logtoEndpoint`, `logtoAppId`, `zincResource`, `airwallexEnv`, `nfcTagBaseUrl`, `inviteLinkBaseUrl`, `redirectUri`, `revenueCatAppleKey`, `revenueCatGoogleKey`, `googleServerClientId` as strings.
- `AppConfig.current` also has `socialSignIn:boolean`, `scopes:string[]`, `apiResources:string[]`, `socialConnectorIds:Record<string,string>`, `firebase:FirebaseConfig|null`.
- `config/devOverrides` exports `DevOverrides` with `new DevOverrides(landscape?:string|null, fields?:Record<string,string>)`, `isEmpty`, `save()`, static `load()` and `clear()`. Changes apply at next launch.
- `config/features` exports `StakesFeature` and `QuestsFeature` with `value`, `known`, `answer(on:boolean)`, `load()` and `refresh(api:ApiClient)`. Also exports `NoStakeWords` with the Flutter keys.
- `core/dateFormat` exports `formatStandardDate(date:Date): string`, `tryParseStandardDate(value?:string|null): Date|null`.
- `core/iso3166` exports `iso3166Alpha3ToAlpha2`.
- `core/launchTimeline` exports `LaunchTimeline.start()`, `mark(label)`, `todayShown(how)`, `elapsedMs`.
- `api/zinc` exports the Swagger model types and `decode<ModelName>(json:unknown)` functions. Dates with format date-time are Date. Other dates stay strings. Optional fields can be null or omitted.
- `data/contracts` exports `TimezoneSettledCheck`, `ConfigurationUpdate`, `FriendDecision` ('accept', 'decline', 'cancel'), `InboxItem` (InboxNotificationRes fields with nullable dates and read:boolean).
- `data/execution` exports `isNoOpenDay(problem:Problem): boolean`, `settledByOtherProof(r:HabitExecutionRes): string|null`.
- `data/friend` exports `isRequestResolved(problem:Problem): boolean`.

- Import `Friend`, `FriendRequest` and `FriendRequests` from `data/contracts` for nullable timestamps.
- `data/friend` exports `maxWatchers = 20`.

### Repositories

Use these calls on the session. Each returns a promise of Result with the value type shown. Pass Dart named parameters as the final options object.

- `session.causes.list(options?: { key?: string | null, name?: string | null, limit?: number | null, skip?: number | null })` → `CausePrincipalRes[]`
- `session.causes.byId(id: string)` → `CauseRes`
- `session.charities.list(options?: { name?: string | null, country?: string | null, causeKey?: string | null, limit?: number | null, skip?: number | null })` → `CharityPrincipalRes[]`
- `session.charities.supportedCountries()` → `string[]`
- `session.charities.byId(id: string)` → `CharityRes`
- `session.configs.mine()` → `ConfigurationRes`
- `session.configs.create(options: { timezone: string, defaultCharityId?: string | null })` → `ConfigurationPrincipalRes`
- `session.configs.update(id: string, req: UpdateConfigurationReq)` → `ConfigurationUpdate`
- `session.devices.register(userId: string, token: string, platform: string)` → `void`
- `session.executions.complete(userId: string, habitVersionId: string, options?: { req?: CompleteHabitReq | null })` → `HabitExecutionRes`
- `session.executions.skip(userId: string, habitVersionId: string, options?: { req?: SkipHabitReq | null })` → `HabitExecutionRes`
- `session.executions.undoComplete(userId: string, habitVersionId: string)` → `void`
- `session.executions.onDate(userId: string, options?: { date?: string | null, limit?: number | null, skip?: number | null })` → `HabitExecutionRes[]`
- `session.friends.search(userId: string, q: string, options?: { limit?: number })` → `FriendCandidateRes[]`
- `session.friends.friends(userId: string)` → `Friend[]`
- `session.friends.remove(userId: string, friendUserId: string)` → `void`
- `session.friends.requests(userId: string)` → `FriendRequests`
- `session.friends.sendRequest(userId: string, toUserId: string)` → `string`
- `session.friends.resolve(userId: string, requestId: string, decision: FriendDecision)` → `void`
- `session.friends.createInvite(userId: string)` → `FriendInviteRes`
- `session.friends.acceptInvite(userId: string, code: string)` → `string`
- `session.friendStakes.get(userId: string, habitId: string)` → `FriendStakeRes`
- `session.friendStakes.set(userId: string, habitId: string, friendUserIds: string[])` → `FriendStakeRes`
- `session.habits.overview(userId: string)` → `HabitOverviewResponse`
- `session.habits.list(userId: string, options?: { task?: string | null, enabled?: boolean | null, limit?: number | null, skip?: number | null })` → `HabitVersionRes[]`
- `session.habits.byId(userId: string, id: string)` → `HabitVersionRes`
- `session.habits.create(userId: string, req: CreateHabitReq)` → `HabitVersionRes`
- `session.habits.update(userId: string, id: string, req: UpdateHabitReq)` → `HabitVersionRes`
- `session.habits.reorder(userId: string, habitIds: string[])` → `ReorderHabitsRes`
- `session.habits.remove(userId: string, id: string)` → `void`
- `session.inbox.list(userId: string, options?: { unreadOnly?: boolean | null, limit?: number | null, skip?: number | null })` → `InboxItem[]`
- `session.inbox.unreadCount(userId: string)` → `number`
- `session.inbox.markRead(userId: string, id: string)` → `void`
- `session.inbox.markAllRead(userId: string)` → `number`
- `session.nfcTags.link(userId: string, tagId: string, habitId: string)` → `NfcTagRes`
- `session.nfcTags.resolve(userId: string, tagId: string)` → `NfcTagResolutionRes`
- `session.nfcTags.unlink(userId: string, tagId: string)` → `void`
- `session.payments.ensureCustomer(userId: string)` → `CreateCustomerRes`
- `session.payments.clientSecret(userId: string)` → `ClientSecretRes`
- `session.payments.consent(userId: string)` → `PaymentConsentRes`
- `session.payments.revokeConsent(userId: string)` → `void`
- `session.payments.createIntent(userId: string, req: CreatePaymentIntentReq)` → `CreatePaymentIntentRes`
- `session.payments.confirmIntent(userId: string, intentId: string, req: ConfirmPaymentIntentReq)` → `ConfirmPaymentIntentRes`
- `session.penalties.owed(userId: string)` → `OwedRes`
- `session.proofs.plugins()` → `PluginManifestRes[]`
- `session.proofs.binding(userId: string, habitId: string)` → `ProofBindingRes`
- `session.proofs.bind(userId: string, habitId: string, options: { pluginKey: string, settings: string })` → `ProofBindingRes`
- `session.proofs.unbind(userId: string, habitId: string)` → `void`
- `session.protections.balance(userId: string)` → `ProtectionBalanceRes`
- `session.quests.list(userId: string)` → `ChallengeRes[]`
- `session.quests.get(userId: string, id: string)` → `ChallengeRes`
- `session.quests.create(userId: string, req: CreateChallengeReq)` → `ChallengeRes`
- `session.quests.update(userId: string, id: string, req: UpdateChallengeReq)` → `ChallengeRes`
- `session.quests.updateMe(userId: string, id: string, req: UpdateMeReq)` → `ChallengeRes`
- `session.quests.history(userId: string, id: string)` → `HistoryRes`
- `session.quests.link(userId: string, id: string)` → `LinkRes`
- `session.quests.letIn(userId: string, id: string, asker: string)` → `ChallengeRes`
- `session.quests.notNow(userId: string, id: string, asker: string)` → `ChallengeRes`
- `session.quests.leave(userId: string, id: string)` → `void`
- `session.quests.cancel(userId: string, id: string)` → `void`
- `session.quests.goAgain(userId: string, id: string)` → `GoAgainRes`
- `session.quests.nudge(userId: string, id: string, target: string)` → `NudgeRes`
- `session.quests.preview(userId: string, code: string)` → `JoinPreviewRes`
- `session.quests.join(userId: string, req: JoinReq)` → `JoinRes`
- `session.quests.askFriends(userId: string, id: string, ids: string[])` → `number`
- `session.quests.asks(userId: string)` → `QuestAskRes[]`
- `session.quests.notNowAsk(userId: string, askId: string)` → `void`
- `session.strava.connectUrl(userId: string)` → `StravaConnectUrlRes`
- `session.strava.status(userId: string)` → `StravaConnectionRes`
- `session.strava.disconnect(userId: string)` → `void`
- `session.subscriptions.cta(userId: string, options: { platform: string, storefront?: string | null })` → `SubscriptionCtaRes`
- `session.subscriptions.checkout(userId: string, options: { tier: string, platform: string, storefront?: string | null })` → `CheckoutRes`
- `session.subscriptions.updateCheckout(userId: string, attemptId: string, result: string)` → `SubscriptionRes`
- `session.subscriptions.sync(userId: string)` → `SubscriptionRes`
- `session.subscriptions.cancel(userId: string)` → `SubscriptionRes`
- `session.subscriptions.downgradePreview(userId: string, tier: string)` → `DowngradePreviewRes`
- `session.subscriptions.keepHabits(userId: string, habitIds: string[])` → `KeepHabitsRes`
- `session.subscriptions.plans()` → `PlanRes[]`
- `session.subscriptions.current(userId: string)` → `SubscriptionRes`
- `session.subscriptions.webHandoff(options: { platform: string, storefront?: string | null })` → `WebHandoffRes`
- `session.users.create(options: { idToken: string, accessToken: string })` → `UserPrincipalRes`
- `session.users.me()` → `UserRes`
- `session.users.saveAppleCode(authorizationCode: string)` → `void`
- `session.users.hasAppleToken()` → `boolean`
- `session.users.deleteMe(options?: { appleCode?: string | null })` → `void`
- `session.vacations.create(userId: string, req: CreateVacationReq)` → `VacationRes`
- `session.vacations.list(userId: string, options?: { year?: number | null, limit?: number | null, skip?: number | null })` → `VacationRes[]`
- `session.vacations.remove(userId: string, id: string)` → `void`
- `session.vacations.endToday(userId: string, id: string)` → `VacationRes`
- `session.visits.record(userId: string, date: Date)` → `VisitStreakRes`
- `session.visits.streak(userId: string)` → `VisitStreakRes`

## Look

Import from `src/theme` and `src/ui` under `expo/`. Node means ReactNode, Tap means () => void. Pass a rendered icon as a node. Each component exports its props as NameProps.

### Theme

- `useAppearance()` returns `{mode: 'system' | 'light' | 'dark', set(mode): Promise<void>}` for device preferences.
- `usePaper()` and `useGlass()` return dark, background, glass, ink, muted, text, pop, link, flame, accent, onAccent, fill, strongFill, highlight, edge, separator, track, sheet, warmGlow, coolGlow, dash, raisedError, environment, rim and the Material colour scheme.
- `appColour` is Sky. `appColors` supplies brandTeal, money, moneyDark, freeze, freezeDark, streak, best, vacation, fail.
- `textTheme` has display, headline, title, body and label styles in Large, Medium and Small. `hand` is Gaegu Bold.
- `alpha(hex, opacity)`, `gradientFor(id?)`, `habitPalette`, `paperTints` and `glassMotion` supply the shared theme values.
- `useReducedMotion()` and `isCupertino()` return booleans.

### Widgets

- `AmbientBackdrop({ children:Node; accent?:string; glows?:Glow[] })`
- `Paper({ children?:Node })`
- `Glass({ children:Node; radius?:number; padding?:number; blur?:boolean; strong?:boolean; soft?:boolean; style?:StyleProp<ViewStyle> })`
- `PaperCard({ children:Node; radius?:number; padding?:number; gradient?:string[]; color?:string; style?:StyleProp<ViewStyle> })`
- `PaperTile({ icon:Node; tint:keyof typeof paperTints })`
- `ProgressRing({ value:number; size?:number; stroke?:number; track?:string; child?:Node; children?:Node })`
- `Appear({ index?:number; sliver?:boolean; children:Node })`
- `Pressable({ children:Node; onTap?:Tap; scale?:number; label?:string; onLongPress?:Tap; style?:StyleProp<ViewStyle> })`
- `GlassPage({ title:string; children:Node; modal?:boolean; tab?:boolean; dock?:Node; floatingActionButton?:Node; actions?:Node; footer?:Node; onRefresh?:()=>Promise<void>; onBack?:Tap; onTitleLongPress?:Tap })`
- `GlassIconButton({ icon:Node; label:string; onTap:Tap; size?:number; dimension?:number })`
- `GlassTabBar({ tabs:GlassTab[]; index:number; onTap:(index:number)=>void })`
- `GlassSection({ title?:string; children:Node; footer?:string; dividerIndent?:number; raised?:boolean; card?:(card:Node)=>Node })`
- `PaperRows({ children:Node })`
- `GlassHeading({ text:string; link?:boolean })`
- `GlassFooter({ text:string; large?:boolean })`
- `GlassRow({ title:string; leading?:Node; subtitle?:string; value?:string; trailing?:Node; onTap?:Tap; destructive?:boolean; accent?:boolean; valueOwed?:boolean; centered?:boolean; chevron?:boolean; badgeLabel?:string })`
- `BadgeDot({ label?:string })`
- `GlassCard({ children:Node })`
- `IconTile({ icon:Node; color:string })`
- `GlassSwitch({ value:boolean; onChanged?:(value:boolean)=>void })`
- `GlassButton({ label:string; onPressed?:Tap; busy?:boolean; compact?:boolean; secondary?:boolean })`
- `GlassTextButton({ label:string; onPressed?:Tap; muted?:boolean; destructive?:boolean })`
- `GlassMessage({ icon?:Node; tint?:string; visual?:Node; title:string; body?:string; actions?:Node })`
- `GlassMessageScreen({ message:Node })`
- `GlassBanner({ icon?:Node; title:string; body?:string; action?:Node; error?:boolean })`
- `GlassSearchField({ hint:string; onChanged:(value:string)=>void; autofocus?:boolean; value?:string })`
- `GlassPill({ label:string; on:boolean; icon?:Node; onTap:Tap })`
- `PaperButton({ label:string; onPressed?:Tap; busy?:boolean; kind?:PaperButtonKind; small?:boolean; external?:boolean; icon?:Node; leading?:Node; semanticLabel?:string; expand?:boolean; offInk?:string })`
- `ErrorCard({ problem:Problem; screen:string; doing?:string; thing?:string; name?:string; onRetry?:Tap; onDismiss?:Tap; actions?:Record<string,Tap>; actionLabel?:string })`
- `ErrorPage({ problem:Problem; screen:string; doing?:string; thing?:string; name?:string; onRetry?:Tap; actions?:Record<string,Tap>; actionLabel?:string })`
- `BrandMark({ wisp?:number; wordmark?:number })`
- `AppLoader({ size?:number })`
- `GlassLoadingScreen({ launch?:boolean })`
- `Wisp({ clip:WispClip; width?:number; onLoop?:Tap; semanticLabel?:string; hide?:readonly string[]; still?:boolean })`
- `WispBranch({ wispLeft:number; wispWidth:number })`
- `Landing({ width:number; still:boolean })`
- `SheetFlight({ clock:SharedValue<number>; width:number; x:number; y:number })`
- `PencilTick({ name:string; done:boolean; still:boolean; dark:boolean; onPress:Tap })`
- `DaySheet({ page:'day'|'circle'|'visit'; done:number; total:number; still:boolean; close:Tap; target:RefObject<ComponentRef<typeof View>|null> })`
- `Faces({ open:Tap })`
- `HabitArt({ asset:number; size?:number })`
- `Glow` is {at: [x,y], size: [width,height], color}. `GlassTab` is {icon, label, badge?, badgeLabel?}.
- `PaperButtonKind` is primary, secondary, danger, apple, google or email. `PaperTile` tints are sky, amber, rose, sand and strava.
- `WispClip` is daydream, butterflyFlight, wave, sway, cheer, sleepy, crawl, lookAround, crawlNap, climb, swing or hangNap.
- `habitArt(name)` and `sportArt(name)` return an asset number or undefined.

### Navigation and sheets

- `useNavigation()` returns `push(screen, params?)`, `open<T>(screen, params?): Promise<T | undefined>`, `pop(value?)` and `selectTab('today' | 'friends' | 'me')`.
- `useScreenParams<T>()` reads the parameters for the current screen. Use the screen names below. Pass objects in memory, including callbacks, through the shared hook.
- `useSheets()` returns `showGlassModal<T>(child)`, `showGlassSheet<T>(child, {dismissible?, radius?}?)` and `close(value?)`. Both show methods return Promise<T | undefined>.
- `showGlassConfirm({title, message, confirmLabel, cancelLabel?, destructive?})` returns Promise<boolean>.
- `showGlassToast(text, duration?)` takes milliseconds. `showToast(text, {action?, actionLabel?, scenario?}?)` supports an action.
- `showErrorSheet(options)` and `showErrorToast(options)` take ErrorCardProps.

### Screens

Each unit fills the default export in its assigned files. G2 owns the layouts, routes and gate. The home tabs are Today, Friends and Me. Long press Today to open Measure.

- S1 `today` → `app/(home)/index.tsx` (DashboardView)
- S1 `owed` → `app/owed.tsx` (OwedView)
- S1 `day` → `app/day.tsx` (DaySheet)
- S1 `visit` → `app/visit.tsx` (VisitSheet)
- S1 `tag-check-in` → `app/tag-check-in.tsx` (TagCheckInSheet)
- S1 `vacations` → `app/vacations.tsx` (VacationListView)
- S1 `new-vacation` → `app/new-vacation.tsx` (VacationCreateView)
- S2 `new-habit` → `app/new-habit.tsx` (CreateHabitView)
- S2 `edit-habit` → `app/edit-habit.tsx` (HabitEditorView)
- S2 `habit-picture` → `app/habit-picture.tsx` (HabitPicturePicker)
- S2 `stake` → `app/stake.tsx` (StakeSheet)
- S2 `tap-complete` → `app/tap-complete.tsx` (TapCompleteView)
- S2 `tag-inspector` → `app/tag-inspector.tsx` (TagInspectorView)
- S2 `strava` → `app/strava.tsx` (StravaView)
- S2 `strava-consent` → `app/strava-consent.tsx` (StravaConsentView)
- S2 `activity-chooser` → `app/activity-chooser.tsx` (ActivityChooser)
- S3 `friends` → `app/(home)/friends.tsx` (FriendsView)
- S3 `friend-watchers` → `app/friend-watchers.tsx` (FriendPicker)
- S3 `quests` → `app/quests.tsx` (QuestHomeView)
- S3 `all-quests` → `app/all-quests.tsx` (AllQuestsView)
- S3 `quest` → `app/quest.tsx` (QuestPageView)
- S3 `quest-settings` → `app/quest-settings.tsx` (QuestSettingsView)
- S3 `start-quest` → `app/start-quest.tsx` (StartQuestView)
- S3 `type-habit` → `app/type-habit.tsx` (TypeHabitView)
- S3 `quest-draft` → `app/quest-draft.tsx` (QuestDraftView)
- S3 `quest-ready` → `app/quest-ready.tsx` (QuestReadyView)
- S3 `join-quest` → `app/join-quest.tsx` (JoinQuestView)
- S3 `invite` → `app/invite.tsx` (InviteSheet)
- S3 `invite-code` → `app/invite-code.tsx` (InviteCodeSheet)
- S4 `charity` → `app/charity.tsx` (CharityDetailView)
- S4 `charity-picker` → `app/charity-picker.tsx` (CharityPicker)
- S4 `charity-finder` → `app/charity-finder.tsx` (CharityFinder)
- S4 `subscription` → `app/subscription.tsx` (SubscriptionView)
- S4 `change-plan` → `app/change-plan.tsx` (ChangePlanView)
- S4 `plan-picker` → `app/plan-picker.tsx` (PlanPickerView)
- S4 `web-plans` → `app/web-plans.tsx` (WebPlansView)
- S4 `keep-habits` → `app/keep-habits.tsx` (KeepHabitsView)
- S4 `delete-warning` → `app/delete-warning.tsx` (DeleteWarningView)
- S4 `upgrade` → `app/upgrade.tsx` (UpgradeSheet)
- S4 `billing-success` → `app/billing-success.tsx` (SuccessPage)
- S4 `checking-purchase` → `app/checking-purchase.tsx` (CheckingPurchasePage)
- S4 `status-check` → `app/status-check.tsx` (StatusCheckPage)
- S4 `other-account` → `app/other-account.tsx` (OtherAccountPage)
- S4 `restore` → `app/restore.tsx` (RestorePage)
- S5 `me` → `app/(home)/me.tsx` (ProfileView)
- S5 `settings` → `app/settings.tsx` (SettingsView)
- S5 `timezone` → `app/timezone.tsx` (TimezonePicker)
- S5 `inbox` → `app/inbox.tsx` (InboxView)
- S5 `dev-config` → `app/dev-config.tsx` (DevConfigView)
- S5 `flight-demo` → `app/flight-demo.tsx` (FlightDemoView)
- S5 `wisp-gallery` → `app/wisp-gallery.tsx` (WispGalleryView)
