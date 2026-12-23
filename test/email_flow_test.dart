// The in-app email sign-in screens' state: sending, the resend countdown,
// Logto's limits and sessions, and checking a code. Against FakeApi.
import 'package:alcohol_neon/auth/email_flow.dart';
import 'package:alcohol_neon/auth/native/experience_api.dart';
import 'package:alcohol_neon/auth/native/native_sign_in.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'support/native_fakes.dart';

void main() {
  late FakeApi api;
  late DateTime now;
  late int opened;
  late List<EmailCodeSession> done;

  EmailFlow make({String email = ''}) {
    api = FakeApi();
    now = DateTime(2026, 12, 23, 9);
    opened = 0;
    done = [];
    return EmailFlow(
      open: () async {
        opened++;
        return (session: EmailCodeSession(api), error: null);
      },
      done: done.add,
      email: email,
      now: () => now,
    );
  }

  test(
    'a bad address never reaches Logto, and clears on the next key',
    () async {
      final flow = make(email: '  alex@email ');
      await flow.sendCode();
      expect(flow.issue, EmailIssue.invalid);
      expect(api.calls, isEmpty);
      flow.setEmail('alex@email.');
      expect(flow.issue, isNull);
    },
  );

  test(
    'spaces at the ends go; the code screen waits 30 s, then 60 s',
    () async {
      final flow = make(email: ' alex@email.com ');
      await flow.sendCode();
      expect(flow.step, EmailStep.code);
      expect(flow.sentTo, 'alex@email.com');
      expect(api.calls, ['send alex@email.com']);
      expect(flow.resendWait, const Duration(seconds: 30));

      await flow.resend();
      expect(api.calls, hasLength(1), reason: 'still counting down');

      now = now.add(const Duration(seconds: 30));
      final clears = flow.clears;
      await flow.resend();
      expect(api.calls.last, 'send alex@email.com');
      expect(flow.newCode, isTrue);
      expect(flow.clears, clears + 1, reason: 'the boxes clear');
      expect(flow.resendWait, const Duration(seconds: 60));
      expect(opened, 1, reason: 'one Logto session serves every code');
    },
  );

  test('Change, then Send code with the same email while counting down, '
      'sends nothing', () async {
    final flow = make(email: 'alex@email.com');
    await flow.sendCode();
    flow.changeEmail();
    expect(flow.step, EmailStep.email);
    expect(flow.email, 'alex@email.com');
    now = now.add(const Duration(seconds: 10));
    await flow.sendCode();
    expect(flow.step, EmailStep.code);
    expect(api.calls, hasLength(1));

    flow.changeEmail();
    flow.setEmail('sam@email.com');
    await flow.sendCode();
    expect(api.calls.last, 'send sam@email.com');
  });

  test(
    'a wrong code names itself and clears; the right one signs in',
    () async {
      final flow = make(email: 'alex@email.com');
      await flow.sendCode();
      api.checkErrors.add(
        const LogtoApiException(400, 'verification_code.code_mismatch'),
      );
      final clears = flow.clears;
      await flow.check('482691');
      expect(flow.codeIssue, CodeIssue.wrong);
      expect(flow.wrongCode, '482691');
      expect(flow.clears, clears + 1);
      expect(done, isEmpty);

      await flow.check('123456');
      expect(flow.codeIssue, isNull);
      expect(flow.checking, isTrue, reason: 'locked until the next screen');
      expect(done, hasLength(1));
    },
  );

  test('offline keeps the digits and offers Check code again', () async {
    final flow = make(email: 'alex@email.com');
    await flow.sendCode();
    api.checkErrors.add(http.ClientException('offline'));
    final clears = flow.clears;
    await flow.check('482913');
    expect(flow.codeIssue, CodeIssue.offline);
    expect(flow.canRecheck, isTrue);
    expect(flow.clears, clears, reason: 'digits stay');
  });

  test('a code older than 10 minutes counts as too old; Send a new code '
      'needs no wait', () async {
    final flow = make(email: 'alex@email.com');
    await flow.sendCode();
    now = now.add(EmailFlow.codeLife);
    expect(flow.codeIssue, CodeIssue.expired);
    await flow.resend();
    expect(api.calls, ['send alex@email.com', 'send alex@email.com']);
    expect(flow.codeIssue, isNull);
  });

  test(
    'too many codes: Send code is off 10 minutes for that email only',
    () async {
      final flow = make(email: 'alex@email.com');
      api.sendErrors.add(
        const LogtoApiException(429, 'request.message_rate_limited'),
      );
      await flow.sendCode();
      expect(flow.issue, EmailIssue.tooMany);
      expect(flow.canSend, isFalse);
      flow.setEmail('sam@email.com');
      expect(flow.canSend, isTrue);
      flow.setEmail('alex@email.com');
      now = now.add(EmailFlow.sendBlock);
      expect(flow.canSend, isTrue);
    },
  );

  test('when Logto ends the session, the send opens a new one', () async {
    final flow = make(email: 'alex@email.com');
    api.sendErrors.add(const LogtoApiException(400, 'session.not_found'));
    await flow.sendCode();
    expect(flow.step, EmailStep.code);
    expect(opened, 2);
  });

  test('"Type that email" empties the screen on a new session with the '
      'Apple hint', () async {
    final flow = make(email: 'alex@email.com');
    await flow.sendCode();
    flow.startOver(hint: true);
    expect(flow.step, EmailStep.email);
    expect(flow.email, isEmpty);
    expect(flow.relayHint, isTrue);
    flow.setEmail('x@privaterelay.appleid.com');
    await flow.sendCode();
    expect(opened, 2);
  });
}
