# Sloth scenes, as in Flutter

Each scene was drawn twice, by Flutter and by Expo, at the same moments, with the same made-up data.
Goal: the sloth within 2 points, the same clip, the same moment within one frame, nothing missing.

Places are `x, y, width × height` in points, on a phone of 412 × 915 with 40 above and 24 below.

## What was wrong, and now

| #   | Scene                     | Flutter's file and values                                                                                                                                                                                                                  | Wrong before                                                                                                                          | Now    |
| --- | ------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------- | ------ |
| 1   | Day sheet                 | `dashboard/day_sheet.dart`: Wisp 184 wide, right 6, top 84 + 22 − height; butterfly 38 wide, lands on today's card at (22, −17) done, (19, 18) not done. The sheet is as high as its content, 85% at most: sloth at y 311.5, loading 329.5 | The butterfly landed on the sloth: the week's own offset was missing. The sheet was always 85% high: sloth at y 145.7                 | Open   |
| 1   | Day sheet, "See all"      | `day_sheet.dart` `_fullList`: Wisp 190 wide, right 30, top 26 − height, in front of the note                                                                                                                                               | No sloth                                                                                                                              | Open   |
| 2   | Username page             | Sitting, 136 × 136 at 272, 38 (Android: right 4, top −2; iPhone: 118 wide, right 0, top 16), cheer once, then daydream; cream paper; buttons at the bottom                                                                                 | Crawling, 130 wide, bottom middle, on glass                                                                                           | lindsy |
| 3   | Today without habits      | `visit/visit_card.dart`, `dashboard/`: Wisp 138 wide at 252, 222, wave and daydream in turn; butterfly mark 152.5, 137.5                                                                                                                   | Sloth at 227, 236; mark at 162, 151                                                                                                   | Open   |
| 4   | Plan page                 | `subscription/subscription_view.dart`: "Checking your plan…" first; then the note, sloth 220 wide at 60, 126.9                                                                                                                             | No checking picture, so the clip was 2 s ahead                                                                                        | Open   |
| 5   | Visit sheet               | `visit/visit_sheet.dart`: sloth at y 630; the butterfly starts behind the head at 311–333, 676–679                                                                                                                                         | Sloth at y 602; the butterfly started in front of the hand at 240, 663                                                                | Open   |
| 6   | Sign-in: email, then code | The old step leaves left, the new one comes from the right, 280 ms; the sky glows behind the hill; the crest moves with the keyboard (496.9 at 300 ms)                                                                                     | The new step stood still, the old one slid to −359 over it; no sky; crest at 430.9; error frame, Back arrow and back tufts differ     | lindsy |
| 7   | Loaders                   | `widgets/app_loader.dart` 140 wide, in a box of 320 (Inbox, Strava: y 255.9) or 240 (owed, habit: y 215.9)                                                                                                                                 | Inbox y 397.4 and no page head; owed 255.9; habit 166; Strava 165.9                                                                   | lindsy |
| 7   | Tag page                  | `nfc/tap_complete_view.dart`: a turning ring                                                                                                                                                                                               | A sloth of 24 × 27                                                                                                                    | lindsy |
| 8   | Gallery                   | Box 300 high, Wisp as big as fits: sitting 300 × 300 at 56, 156; crawling 380 × 238.6 at 16, 186.7; hanging 380 × 237 at 16, 187.5; a new pose fades over the old one in 300 ms                                                            | 280 wide for all                                                                                                                      | Open   |
| 9   | Every scene               | `Wisp.preload` keeps each picture; Today stands on its first frame                                                                                                                                                                         | 2 to 4 frames late at each open; Today faded in from nothing; with no visit sign the swing started 1.5 s late (moment 0.07, not 1.60) | lindsy |
| 10  | Sign-in page              | Tagline: two brown parts, one blue; lower sky; Google's own mark                                                                                                                                                                           | One brown part; no lower sky; a red mark                                                                                              | lindsy |
| 11  | Today, round the sloth    | `dashboard/today_top.dart`: the butterfly is a part of the sign (34 wide, left −9, top −19, turned 1.5° with it); win signs 60% blue; with no streak two long ropes                                                                        | Butterfly beside the sign, 1.8 off; list narrower; safety tiles and tab icons differ                                                  | Open   |
| 11  | Today, the landing        | `visit/visit_card.dart` `VisitLanding`: flies round the branch block, 16 in from both sides, −6 above; lands at 96% of 2.5 s, then "Day 40"                                                                                                | Path up to 198 off; "Day 40" from the start                                                                                           | Open   |
| 11  | Last tick of the day      | `today_top.dart`: the nap starts at the tap; 28 pieces, 1.4 s, from the small sign                                                                                                                                                         | Nap up to 6 frames late, one more with each redraw                                                                                    | Open   |

Flutter's files are in `lib/features/` unless the path says more.

Right from the start, within 2 points: the branch with swing and nap, the perfect week's flight, the hill after the step, plan cards, loaders of charity, friends, settings and vacations.

Left alone: quests, and the dev menu's demo pages.

## The renderer

`tools/sloth/run.sh` draws both sides and compares them:

```sh
export SLOTH=<a scratch folder>
tools/sloth/run.sh flutter today-nap light   # Flutter's pictures; once, lib/ stays as it is
tools/sloth/run.sh build                     # the Expo app as it is now
tools/sloth/run.sh expo today-nap            # its pictures
tools/sloth/run.sh compare today-nap -v      # the numbers
tools/sloth/run.sh sheet today-nap-light     # one picture to look at
```

Scenes, data and times are in `tools/sloth/scenes.ts`; both sides play that one list.
Flutter runs as a widget test, its clock moved by hand.
Expo runs the app's own components in Chrome with CanvasKit, its clock moved by hand too.

It cannot show:

- the native players (Kotlin on Android, Metal on iPhone): it draws with the Skia player; their points are tested in `expo/modules/puppet/test`;
- the phone's own sheet: how it slides in, its corners, and that it cuts what flies above its edge;
- real blur, the real keyboard, haptics and speed.
