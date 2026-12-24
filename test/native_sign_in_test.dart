// Native Apple/Google sign-in through Logto's Experience API: the HTTP
// client (cookies, errors, redirects to the app's callback) and the steps the
// app takes for returning, linked and new users. All against fakes; the real
// tokens are proven on phones.
import 'dart:async';
import 'dart:convert';

import 'package:alcohol_neon/auth/native/experience_api.dart';
import 'package:alcohol_neon/auth/native/native_sign_in.dart';
import 'package:alcohol_neon/auth/native/social_credentials.dart';
import 'package:alcohol_neon/auth/native/username_rules.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'support/native_fakes.dart';

const _notExist = LogtoApiException(404, 'user.identity_not_exist');
const _missingUsername = LogtoApiException(422, 'user.missing_profile', {
  'missingProfile': ['username'],
});

void main() {
  final authorize = Uri.parse('https://logto.test/oidc/auth?state=s');

  (NativeSignIn, FakeApi, FakeCredentials) make({String google = 'web-id'}) {
    final api = FakeApi();
    final creds = FakeCredentials();
    return (
      NativeSignIn(
        api: () => api,
        credentials: creds,
        redirectUri: redirect,
        googleServerClientId: google,
      ),
      api,
      creds,
    );
  }

  Future<void> noUsername(UsernameRequest _) => fail('asked for a username');
  Future<void> noLinkCode(SocialMethod _, String _, EmailCodeSession _) =>
      fail('asked for a link code');

  group('returning user', () {
    test(
      'Apple: Logto nonce reaches Apple, the name but no email goes to Logto',
      () async {
        final (native, api, creds) = make();
        final out = await native.run(
          SocialMethod.apple,
          authorize,
          askLinkCode: noLinkCode,
          askUsername: noUsername,
        );

        expect(creds.nonce, 'N0NCE');
        expect(api.verified.single['id_token'], jwt('apple-sub'));
        expect(api.verified.single['verificationId'], 'v-apple');
        expect(jsonDecode(api.verified.single['user']! as String), {
          'name': {'firstName': 'Alex', 'lastName': 'Tan'},
        });
        expect(out.callback.queryParameters['code'], 'c0de');
        expect(out.appleCode, 'apple-code');
        expect(out.linked, isFalse);
        expect(api.calls, [
          'open $authorize',
          'start SignIn',
          'authorization apple-id',
          'verify apple-id',
          'identify v-apple (SignIn)',
          'submit',
        ]);
      },
    );

    test('Apple after the first sign-in sends no name', () async {
      final (native, api, creds) = make();
      creds
        ..givenName = null
        ..familyName = null;
      await native.run(
        SocialMethod.apple,
        authorize,
        askUsername: noUsername,
        askLinkCode: noLinkCode,
      );
      expect(api.verified.single.containsKey('user'), isFalse);
    });

    test('Google: the CSRF cookie matches the field; no Apple code', () async {
      final (native, api, _) = make();
      final out = await native.run(
        SocialMethod.google,
        authorize,
        askLinkCode: noLinkCode,
        askUsername: noUsername,
      );
      final data = api.verified.single;
      expect(data['credential'], jwt('google-sub'));
      expect(data['g_csrf_token'], isNotEmpty);
      expect(api.cookies['g_csrf_token'], data['g_csrf_token']);
      expect(data.containsKey('verificationId'), isFalse);
      expect(out.appleCode, isNull);
    });
  });

  test('a matching verified email links the existing account', () async {
    final (native, api, _) = make();
    api.identifyErrors.add(
      const LogtoApiException(404, 'user.identity_not_exist', {
        'relatedUser': 'a***@example.com',
      }),
    );
    final out = await native.run(
      SocialMethod.google,
      authorize,
      askLinkCode: noLinkCode,
      askUsername: noUsername,
    );
    expect(out.linked, isTrue);
    expect(api.calls.skip(3), [
      'identify v-google (SignIn)',
      'event SignIn',
      'identify v-google link (SignIn)',
      'submit',
    ]);
  });

  group('account linking', () {
    const unverified = {'email': 'alex@example.com', 'email_verified': false};

    /// The code screen, scripted: check each of [codes] on the session
    /// until one is accepted; Back after the last.
    LinkCodeAsker typing(List<String> codes, {List<String>? asked}) =>
        (method, email, session) async {
          asked?.add('${method.name} $email');
          expect(await session.send(email), CodeSend.sent);
          for (final code in codes) {
            if (await session.check(code) == CodeCheck.ok) return;
          }
          throw const SocialCancelled();
        };

    test('a verified email links at once, without a code', () async {
      final (native, api, creds) = make();
      creds.claims = {'email': 'alex@example.com', 'email_verified': true};
      api.identifyErrors.add(
        const LogtoApiException(404, 'user.identity_not_exist', {
          'relatedUser': 'a***@example.com',
        }),
      );
      final out = await native.run(
        SocialMethod.google,
        authorize,
        askUsername: noUsername,
        askLinkCode: noLinkCode,
      );
      expect(out.linked, isTrue);
      expect(out.linkedByCode, isFalse);
    });

    test('an unverified email gets a code; the right code links', () async {
      final (native, api, creds) = make();
      creds.claims = unverified;
      api.identifyErrors.add(_notExist);
      final asked = <String>[];
      final out = await native.run(
        SocialMethod.google,
        authorize,
        askUsername: noUsername,
        askLinkCode: typing(['123456'], asked: asked),
      );
      expect(asked, ['google alex@example.com']);
      expect(out.linked, isTrue);
      expect(out.linkedByCode, isTrue);
      expect(api.calls.skip(3), [
        'identify v-google (SignIn)',
        'send alex@example.com',
        'check v-email-1 123456',
        'identify v-email-1 (SignIn)',
        'add social v-google',
        'submit',
      ]);
    });

    test('a wrong code, then Back, links nothing', () async {
      final (native, api, creds) = make();
      creds.claims = {...unverified, 'email_verified': 'false'}; // Apple
      api
        ..identifyErrors.add(_notExist)
        ..checkErrors.add(
          const LogtoApiException(400, 'verification_code.code_mismatch'),
        );
      await expectLater(
        native.run(
          SocialMethod.apple,
          authorize,
          askUsername: noUsername,
          askLinkCode: typing(['000000']),
        ),
        throwsA(isA<SocialCancelled>()),
      );
      expect(api.calls, isNot(contains('add social v-apple')));
      expect(api.calls, isNot(contains('submit')));
      expect(api.calls.where((c) => c.startsWith('identify v-email')), isEmpty);
    });

    test('the right code for an email with no account makes a new one', () {
      final (native, api, creds) = make();
      creds.claims = unverified;
      api.identifyErrors.addAll([
        _notExist,
        const LogtoApiException(404, 'user.user_not_exist'),
        _missingUsername,
      ]);
      return native
          .run(
            SocialMethod.google,
            authorize,
            askUsername: (r) async =>
                expect(await r.save('alex'), UsernameSave.saved),
            askLinkCode: typing(['123456']),
          )
          .then((out) {
            expect(out.linked, isFalse);
            expect(api.calls.skip(6), [
              'identify v-email-1 (SignIn)',
              'event Register',
              'identify v-google (Register)',
              'username alex',
              'identify - (Register)',
              'submit',
            ]);
          });
    });

    test('Hide My Email makes a new account, with no code', () async {
      for (final claims in [
        {'email': 'x1@privaterelay.appleid.com', 'email_verified': 'true'},
        {
          'email': 'x2@privaterelay.appleid.com',
          'email_verified': 'false',
          'is_private_email': 'true',
        },
      ]) {
        final (native, api, creds) = make();
        creds.claims = claims;
        api.identifyErrors.addAll([_notExist, _missingUsername]);
        final out = await native.run(
          SocialMethod.apple,
          authorize,
          askUsername: (r) => r.save('alex'),
          askLinkCode: noLinkCode,
        );
        expect(out.linked, isFalse);
        expect(api.calls, contains('identify v-apple (Register)'));
      }
    });
  });

  group('new user', () {
    test('registers, waits for a username, then submits', () async {
      final (native, api, _) = make();
      api.identifyErrors.addAll([_notExist, _missingUsername]);
      api.usernameErrors.addAll([
        const LogtoApiException(422, 'user.username_already_in_use'),
        http.ClientException('offline'),
        null,
      ]);
      final answers = <UsernameSave>[];
      late String account;

      final out = await native.run(
        SocialMethod.apple,
        authorize,
        askLinkCode: noLinkCode,
        askUsername: (request) async {
          account = request.account;
          expect(api.calls.last, 'identify v-apple (Register)');
          answers.add(await request.save('sam'));
          answers.add(await request.save('sam_runs'));
          answers.add(await request.save('sam_runs'));
        },
      );

      expect(account, 'apple:apple-sub');
      expect(answers, [
        UsernameSave.taken,
        UsernameSave.offline,
        UsernameSave.saved,
      ]);
      expect(api.calls.skip(4), [
        'identify v-apple (SignIn)',
        'event Register',
        'identify v-apple (Register)',
        'username sam',
        'username sam_runs',
        'username sam_runs',
        'identify - (Register)',
        'submit',
      ]);
      expect(out.linked, isFalse);
    });

    test('an expired interaction ends the save', () async {
      final (native, api, _) = make();
      api.identifyErrors.addAll([_notExist, _missingUsername]);
      api.usernameErrors.add(const LogtoApiException(400, 'session.not_found'));
      UsernameSave? answer;
      await native.run(
        SocialMethod.google,
        authorize,
        askLinkCode: noLinkCode,
        askUsername: (r) async => answer = await r.save('sam_runs'),
      );
      expect(answer, UsernameSave.expired);
    });

    test('another missing profile field is a failure, not a prompt', () async {
      final (native, api, _) = make();
      api.identifyErrors.addAll([
        _notExist,
        const LogtoApiException(422, 'user.missing_profile', {
          'missingProfile': ['email'],
        }),
      ]);
      await expectLater(
        native.run(
          SocialMethod.apple,
          authorize,
          askUsername: noUsername,
          askLinkCode: noLinkCode,
        ),
        throwsA(isA<LogtoApiException>()),
      );
    });
  });

  test('closing the phone sheet cancels before anything is verified', () async {
    final (native, api, creds) = make();
    creds.error = const SocialCancelled();
    await expectLater(
      native.run(
        SocialMethod.apple,
        authorize,
        askUsername: noUsername,
        askLinkCode: noLinkCode,
      ),
      throwsA(isA<SocialCancelled>()),
    );
    expect(api.verified, isEmpty);
  });

  test('Google is native only with a web client ID', () {
    expect(make(google: '').$1.supports(SocialMethod.google), isFalse);
    expect(make(google: '').$1.supports(SocialMethod.apple), isTrue);
    expect(make().$1.supports(SocialMethod.google), isTrue);
  });

  group('HttpExperienceApi', () {
    http.Response json(
      Object body, {
      int status = 200,
      Map<String, String> headers = const {},
    }) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json', ...headers},
    );

    test('keeps, sends and clears Logto cookies', () async {
      final sent = <String?>[];
      final client = MockClient((r) async {
        sent.add(r.headers['Cookie']);
        if (r.url.path == '/oidc/auth') {
          return http.Response(
            '',
            303,
            headers: {
              'location': '/sign-in',
              // How IOClient joins several Set-Cookie headers.
              'set-cookie':
                  '_interaction=abc; path=/; expires=Sun, 20 Dec 2026 07:00:00 GMT; httponly,'
                  '_interaction.sig=xyz; path=/; httponly,'
                  'stale=1; path=/',
            },
          );
        }
        if (r.url.path == '/api/experience') {
          return http.Response(
            '',
            204,
            headers: {
              'set-cookie':
                  'stale=; path=/; expires=Thu, 01 Jan 1970 00:00:00 GMT',
            },
          );
        }
        return http.Response('', 204);
      });
      final api = HttpExperienceApi(
        endpoint: 'https://logto.test',
        redirectUri: redirect,
        client: client,
      );
      await api.open(Uri.parse('https://logto.test/oidc/auth?x=1'));
      api.setCookie('g_csrf_token', 'c');
      await api.start('SignIn');
      await api.changeEvent('Register');

      expect(
        sent.length,
        3,
        reason: 'the redirect to /sign-in is not followed',
      );
      expect(sent.first, isNull);
      expect(
        sent[1],
        '_interaction=abc; _interaction.sig=xyz; stale=1; g_csrf_token=c',
      );
      expect(
        sent.last,
        '_interaction=abc; _interaction.sig=xyz; g_csrf_token=c',
      );
    });

    test('email codes: send and verify bodies', () async {
      final bodies = <String, Object?>{};
      final api = HttpExperienceApi(
        endpoint: 'https://logto.test',
        redirectUri: redirect,
        client: MockClient((r) async {
          bodies[r.url.path] = jsonDecode(r.body);
          return json({'verificationId': 'v1'});
        }),
      );
      expect(await api.sendEmailCode('a@b.co'), 'v1');
      expect(await api.verifyEmailCode('a@b.co', 'v1', '123456'), 'v1');
      expect(bodies, {
        '/api/experience/verification/verification-code': {
          'identifier': {'type': 'email', 'value': 'a@b.co'},
          'interactionEvent': 'SignIn',
        },
        '/api/experience/verification/verification-code/verify': {
          'identifier': {'type': 'email', 'value': 'a@b.co'},
          'verificationId': 'v1',
          'code': '123456',
        },
      });
    });

    test('turns Logto error bodies into LogtoApiException', () async {
      final api = HttpExperienceApi(
        endpoint: 'https://logto.test/',
        redirectUri: redirect,
        client: MockClient(
          (r) async => json({
            'code': 'user.identity_not_exist',
            'message': 'no',
            'data': {'relatedUser': 'a@b'},
          }, status: 404),
        ),
      );
      await expectLater(
        api.identify(verificationId: 'v'),
        throwsA(
          isA<LogtoApiException>()
              .having((e) => e.status, 'status', 404)
              .having((e) => e.code, 'code', 'user.identity_not_exist')
              .having((e) => e.data, 'data', {'relatedUser': 'a@b'}),
        ),
      );
    });

    test('a plain-text 201 "Created" from identification is success', () async {
      final api = HttpExperienceApi(
        endpoint: 'https://logto.test/',
        redirectUri: redirect,
        client: MockClient(
          (r) async => http.Response(
            'Created',
            201,
            headers: {'content-type': 'text/plain; charset=utf-8'},
          ),
        ),
      );
      await api.identify(verificationId: 'v');
      await api.identify();
    });

    test('finds a connector by target', () async {
      final api = HttpExperienceApi(
        endpoint: 'https://logto.test/',
        redirectUri: redirect,
        client: MockClient(
          (r) async => json({
            'socialConnectors': [
              {'id': 'g1', 'target': 'google'},
              {'id': 'a1', 'target': 'apple'},
            ],
          }),
        ),
      );
      expect(await api.connectorId('apple'), 'a1');
      await expectLater(
        api.connectorId('github'),
        throwsA(isA<LogtoApiException>()),
      );
    });

    test('a configured connector ID wins: Apple is not in the sign-in '
        'experience', () async {
      final api = HttpExperienceApi(
        endpoint: 'https://logto.test/',
        redirectUri: redirect,
        connectorIds: const {'apple': 'cfg-apple'},
        client: MockClient(
          (r) async => json({
            'socialConnectors': [
              {'id': 'g1', 'target': 'google'},
            ],
          }),
        ),
      );
      expect(await api.connectorId('apple'), 'cfg-apple');
      expect(await api.connectorId('google'), 'g1');
    });

    test('submit follows redirects and consent to the app callback', () async {
      final paths = <String>[];
      final client = MockClient((r) async {
        paths.add('${r.method} ${r.url.path}');
        return switch (r.url.path) {
          '/api/experience/submit' => json({
            'redirectTo': 'https://logto.test/oidc/auth/uid1',
          }),
          '/oidc/auth/uid1' => http.Response(
            '',
            303,
            headers: {'location': '/consent'},
          ),
          '/consent' => http.Response('<html>', 200),
          '/api/interaction/consent' => json({
            'redirectTo': 'https://logto.test/oidc/auth/uid1/done',
          }),
          '/oidc/auth/uid1/done' => http.Response(
            '',
            303,
            headers: {'location': '$redirect?code=c0de&state=s'},
          ),
          _ => http.Response('', 404),
        };
      });
      final api = HttpExperienceApi(
        endpoint: 'https://logto.test/',
        redirectUri: redirect,
        client: client,
      );
      final callback = await api.submit();
      expect(callback.toString(), '$redirect?code=c0de&state=s');
      expect(paths, [
        'POST /api/experience/submit',
        'GET /oidc/auth/uid1',
        'GET /consent',
        'POST /api/interaction/consent',
        'GET /oidc/auth/uid1/done',
      ]);
    });

    test('a timeout surfaces as offline', () async {
      final api = HttpExperienceApi(
        endpoint: 'https://logto.test/',
        redirectUri: redirect,
        client: MockClient((r) => Completer<http.Response>().future),
        timeout: const Duration(milliseconds: 10),
      );
      Object? error;
      try {
        await api.start('SignIn');
      } catch (e) {
        error = e;
      }
      expect(isOffline(error!), isTrue);
    });
  });

  group('email codes', () {
    const userNotExist = LogtoApiException(404, 'user.user_not_exist');

    /// The screens, scripted: send to [email], check each of [codes] until
    /// one is accepted, and return that session.
    Future<EmailCodeSession> Function(Future<EmailCodeSession> Function())
    typing(String email, List<String> codes, {List<Object>? results}) =>
        (open) async {
          final session = await open();
          expect(await session.send(email), CodeSend.sent);
          for (final code in codes) {
            final result = await session.check(code);
            results?.add(result);
            if (result == CodeCheck.ok) return session;
          }
          throw const SocialCancelled();
        };

    test('a known email signs in with its code', () async {
      final (native, api, _) = make();
      final callback = await native.runEmail(
        authorize,
        askCode: typing('a@b.co', ['123456']),
        askUsername: noUsername,
      );
      expect(callback.queryParameters['code'], 'c0de');
      expect(api.calls, [
        'open $authorize',
        'start SignIn',
        'send a@b.co',
        'check v-email-1 123456',
        'identify v-email-1 (SignIn)',
        'submit',
      ]);
    });

    test('a wrong code can be typed again; Logto codes map to the screen '
        'states', () async {
      final (native, api, _) = make();
      api.checkErrors.addAll([
        const LogtoApiException(400, 'verification_code.code_mismatch'),
        const LogtoApiException(400, 'verification_code.exceed_max_try'),
        const LogtoApiException(
          400,
          'session.verification_blocked_too_many_attempts',
        ),
        const LogtoApiException(400, 'verification_code.expired'),
        http.ClientException('offline'),
      ]);
      final results = <Object>[];
      await native.runEmail(
        authorize,
        askCode: typing('a@b.co', [
          '111111',
          '222222',
          '333333',
          '444444',
          '555555',
          '666666',
        ], results: results),
        askUsername: noUsername,
      );
      expect(results, [
        CodeCheck.wrong,
        CodeCheck.tooManyTries,
        CodeCheck.locked,
        CodeCheck.expired,
        CodeCheck.offline,
        CodeCheck.ok,
      ]);
    });

    test(
      'after an accepted code, a retry skips the check Logto used up',
      () async {
        final (native, api, _) = make();
        api.identifyErrors.add(http.ClientException('dropped'));
        final results = <Object>[];
        await native.runEmail(
          authorize,
          askCode: typing('a@b.co', ['123456', '123456'], results: results),
          askUsername: noUsername,
        );
        expect(results, [CodeCheck.offline, CodeCheck.ok]);
        expect(api.calls.where((c) => c.startsWith('check')), hasLength(1));
      },
    );

    test('sending maps rate limits, a lockout and a bad address', () async {
      final (native, api, _) = make();
      api.sendErrors.addAll([
        const LogtoApiException(429, 'request.message_rate_limited'),
        const LogtoApiException(
          400,
          'session.verification_blocked_too_many_attempts',
        ),
        const LogtoApiException(400, 'guard.invalid_input'),
        const LogtoApiException(400, 'session.not_found'),
        http.ClientException('offline'),
      ]);
      await expectLater(
        native.runEmail(
          authorize,
          askCode: (open) async {
            final session = await open();
            final sent = [
              for (var i = 0; i < 5; i++) await session.send('a@b.co'),
            ];
            expect(sent, [
              CodeSend.tooMany,
              CodeSend.locked,
              CodeSend.invalid,
              CodeSend.expired,
              CodeSend.offline,
            ]);
            expect(session.gone, isTrue, reason: 'Logto ended the session');
            throw const SocialCancelled();
          },
          askUsername: noUsername,
        ),
        throwsA(isA<SocialCancelled>()),
      );
    });

    test('a new email registers once a username is saved', () async {
      final (native, api, _) = make();
      api.identifyErrors.addAll([userNotExist, _missingUsername]);
      String? account;
      await native.runEmail(
        authorize,
        askCode: typing('new@b.co', ['123456']),
        askUsername: (request) async {
          account = request.account;
          expect(await request.save('alex_runs'), UsernameSave.saved);
        },
      );
      expect(account, 'email:new@b.co');
      expect(api.calls, [
        'open $authorize',
        'start SignIn',
        'send new@b.co',
        'check v-email-1 123456',
        'identify v-email-1 (SignIn)',
        'event Register',
        'identify v-email-1 (Register)',
        'username alex_runs',
        'identify - (Register)',
        'submit',
      ]);
    });

    test('"Use another email" on the username screen starts a new Logto '
        'session and makes no account', () async {
      final (native, api, _) = make();
      api.identifyErrors.addAll([userNotExist, _missingUsername]);
      final emails = ['typo@b.co', 'real@b.co'];
      var asked = 0;
      await native.runEmail(
        authorize,
        askCode: (open) => typing(emails[asked++], ['123456'])(open),
        askUsername: (_) async => throw const EmailStartOver(),
      );
      expect(asked, 2);
      expect(api.calls.where((c) => c.startsWith('open')), hasLength(2));
      expect(api.calls, isNot(contains(startsWith('username'))));
      expect(api.calls.last, 'submit');
      expect(api.calls, contains('send real@b.co'));
    });
  });

  group('username rules', () {
    for (final (name, problem) in [
      ('', null),
      ('sa', 'Use at least 3 characters.'),
      ('sam', null),
      ('Sam_1', null),
      ('_sam', null),
      ('1sam', 'Start with a letter or _.'),
      ('sam runs', 'Use letters, numbers or _ only.'),
      ('sám', 'Use letters, numbers or _ only.'),
      ('a' * 20, null),
      ('a' * 21, 'Use 20 characters or fewer.'),
    ]) {
      test('"$name" → ${problem ?? 'valid'}', () {
        expect(usernameProblem(name), problem);
        expect(isValidUsername(name), name.isNotEmpty && problem == null);
      });
    }
  });
}
