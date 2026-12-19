# Android E2E tests on GitHub's emulator

Run a Flutter integration test on an Android emulator against **pichu**, signed in as a QA account, and get back screenshots, a screen recording and logs. It replaces Firebase Test Lab.

- Workflow: [`.github/workflows/android-e2e.yaml`](../.github/workflows/android-e2e.yaml), manual only (`workflow_dispatch`).
- Device: emulator, API 35, x86_64, `google_apis` image, on a standard `ubuntu-latest` runner (free: the repo is public).
- Accounts: `qa1` (Free), `qa2` (Pro), `qa3` (Ultimate) on pichu. Nothing else.

## Run a test

From an orb or a laptop with `gh` signed in, push your branch, then:

```bash
scripts/e2e/run-android.sh integration_test/smoke_test.dart --account qa1
```

- `--account none` runs a test that never signs in (for example one with a fake zinc); it needs no secrets.
- `--peer qa3` adds a second account for friend tests (`QaAccount.peer`).
- `--ref <branch>` tests another branch. The default is your current branch; the runner tests what is pushed.
- It prints the run link, each step's time and the downloaded files, and exits non-zero when the test fails.
- Files land in `build/e2e-runs/<run id>/`: `screenshots/<name>.png`, `video/e2e-*.mp4` (3-minute parts), and `logs/` (`drive.log`, `build.log`, `logcat.txt`).
- Artifacts are kept for 1 day.

A warm run takes about 8 minutes. The first run on a cache miss also creates the emulator snapshot and takes longer.

## Write a test

Put it in `integration_test/<name>_test.dart`. Start from [`smoke_test.dart`](../integration_test/smoke_test.dart):

```dart
void main() {
  final binding = initQaBinding();

  testWidgets('signs in and shows Today and Me', (tester) async {
    await launchSignedIn(tester);                 // signs in, opens Today
    await screenshot(binding, tester, 'today');

    await openTab(tester, 'Me');
    await waitFor(tester, find.text(QaAccount.primary.email));
    await screenshot(binding, tester, 'me');
  });
}
```

Helpers in [`integration_test/support/qa.dart`](../integration_test/support/qa.dart):

| Helper                                    | What it does                                                                                                                       |
| ----------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------- |
| `launchSignedIn(tester, account:)`        | Signs the account in, starts the app, waits for Today and checks the zinc user ID.                                                 |
| `waitFor(tester, finder)` / `waitForGone` | Pumps frames until a widget shows (or goes), failing after a timeout. Use these, not `pumpAndSettle`: the loaders animate forever. |
| `waitForLoaders(tester)`                  | Waits until no `AppLoader` is on screen.                                                                                           |
| `openTab(tester, 'Me')`                   | Taps a home tab (`Today`, `Friends`, `Me`).                                                                                        |
| `screenshot(binding, tester, 'name')`     | Saves `screenshots/name.png`.                                                                                                      |
| `QaAccount.primary` / `.peer`             | The accounts picked when the run started (`name`, `email`, `userId`).                                                              |

Tips:

- One test per file keeps runs short; each run builds and installs once.
- The app keeps the QA account's data between runs. Clean up what a test creates (for example habits named `QA …`), and remember the app moves the account to the emulator's timezone (UTC).
- Notification permission is granted at install, so no system dialog appears.

## How sign-in works

The test never opens the Logto page. Chrome Custom Tabs hide their fields from Flutter, and driving them by screen position is fragile. Instead, [`logto_password_sign_in.dart`](../integration_test/support/logto_password_sign_in.dart) does over HTTP what Logto's sign-in page does:

1. `GET /oidc/auth` with the app's own client ID, redirect URI, scopes, zinc resource and PKCE.
2. Logto's Experience API: start a sign-in, verify the email and password, identify, submit.
3. Follow the redirects (granting consent) to the app's redirect URI and take the `code`.
4. `POST /oidc/token` swaps the code for an ID token and a refresh token.

`launchSignedIn` saves both tokens under the Logto SDK's own storage keys before starting the app. The SDK then fetches the zinc access token itself, as after a normal sign-in. So everything after the sign-in page is real, but the sign-in page itself is not tested.

## Secrets and safety

The repo and its run logs are public.

- Emails and passwords live only in Actions secrets: `LAZYTAX_QA1_EMAIL`, `LAZYTAX_QA1_PASSWORD`, and the same for `QA2` and `QA3`. Only `workflow_dispatch` reads them; no `pull_request` run can.
- The workflow passes the chosen account to the build through a defines file only the runner user can read, and deletes it after the build. The password is in the debug APK, which is never uploaded, and Gradle's build cache is off for this build.
- Before uploading, the workflow searches every output file for the password and uploads nothing if it finds it.
- Never print a token or a password in a test. Failures name the account (`qa1`), never its email or password.

To set or rotate a secret from an orb, pipe it from the environment so it never appears in a command line:

```bash
printf '%s' "$LAZYTAX_QA1_PASSWORD" | gh secret set LAZYTAX_QA1_PASSWORD -R ProtoDurian/alcohol.neon
```

## Speed

- The AVD snapshot is cached (`~/.android/avd`, key `avd-35-x86_64-google_apis-pixel_6`), so the emulator boots from it in about 20 seconds. Delete the cache in the Actions tab to rebuild it.
- Flutter, pub and Gradle are cached.
- The APK builds in the background while the emulator starts.
