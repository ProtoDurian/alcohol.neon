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
