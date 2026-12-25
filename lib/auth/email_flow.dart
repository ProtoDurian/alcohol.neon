import 'package:flutter/foundation.dart';

import 'native/native_sign_in.dart';

/// Which email sign-in screen shows.
enum EmailStep { email, code }

/// Why screen A can't send a code.
enum EmailIssue {
  invalid('Check your email address.'),
  offline('You’re offline. Try again.'),
  failed('Couldn’t send the code. Try again.'),
  tooMany('Too many codes. Wait 10 minutes.'),

  /// The screen adds where to go instead (see `_locked`).
  locked('Locked for 1 hour.');

  final String message;
  const EmailIssue(this.message);
}

/// Why screen B stopped.
enum CodeIssue {
  wrong('Wrong code. Try again.'),
  expired('Code expired. Get a new one.'),
  tooManyTries('Too many tries. Get a new code.'),

  /// The screen adds where to go instead (see `_locked`).
  locked('Locked for 1 hour.'),
  offline('You’re offline. Try again.'),
  failed('Something went wrong. Try again.'),

  /// A resend hit Logto's limit; the newest code still works.
  tooManySent('Too many codes. Wait 10 minutes.');

  final String message;
  const CodeIssue(this.message);
}

/// Opens a Logto session for an email sign-in; null with the error when it
/// could not start.
typedef EmailSessionOpener =
    Future<({EmailCodeSession? session, Object? error})> Function();

/// The email sign-in screens' state: "What's your email?", then "Enter your
/// code". One Logto session serves every code until it ends; then the next
/// send opens a new one. See docs in email-signin-ux (option D).
class EmailFlow extends ChangeNotifier {
  final EmailSessionOpener _open;
  final void Function(EmailCodeSession session) _done;
  final void Function(String email)? _sent;
  final DateTime Function() _now;

  EmailFlow({
    required EmailSessionOpener open,
    required void Function(EmailCodeSession session) done,
    void Function(String email)? sent,
    String email = '',
    this.notice,
    this.linking,
    DateTime Function()? now,
  }) : _open = open,
       _done = done,
       _sent = sent,
       _now = now ?? DateTime.now,
       _email = email;

  /// Linking "Apple" or "Google" to the account of [email]: only the code
  /// screen shows, its code sent for the user, and Back ends the sign-in.
  final String? linking;

  /// The note on the email screen after the app closed mid sign-in.
  static const reopened = 'Let’s send you a new code. Use the newest email.';

  static const firstWait = Duration(seconds: 30);
  static const laterWait = Duration(seconds: 60);
  static const codeLife = Duration(minutes: 10);
  static const sendBlock = Duration(minutes: 10);

  EmailCodeSession? _session;

  EmailStep _step = EmailStep.email;
  EmailStep get step => _step;

  String _email;

  /// The email field's text; it stays when going back.
  String get email => _email;

  /// A note above the field, such as after the app was closed mid sign-in.
  String? notice;

  /// Android: "Hidden Apple emails end in …" under the field.
  bool relayHint = false;

  bool _sending = false;
  bool get sending => _sending;

  EmailIssue? _issue;
  EmailIssue? get issue => _issue;

  /// Where and when the newest code went.
  String? _sentTo;
  String? get sentTo => _sentTo;
  DateTime? _sentAt;
  int _sends = 0;

  /// When "Send a new code" turns on.
  DateTime? _nextSend;

  String? _blockedFor;
  DateTime? _blockedUntil;
  DateTime? _resendBlockedUntil;

  bool _checking = false;
  bool get checking => _checking;

  /// The code was right: the sign-in goes on, and Wisp cheers.
  bool _signedIn = false;
  bool get signedIn => _signedIn;
  bool _resending = false;
  bool get resending => _resending;

  CodeIssue? _codeIssue;

  /// The code screen's problem; an unused code older than 10 minutes counts
  /// as expired.
  CodeIssue? get codeIssue {
    if (_codeIssue != null) return _codeIssue;
    final at = _sentAt;
    if (_step == EmailStep.code &&
        !_checking &&
        at != null &&
        _now().difference(at) >= codeLife) {
      return CodeIssue.expired;
    }
    return null;
  }

  /// "New code sent." after a resend.
  bool _newCode = false;
  bool get newCode => _newCode;

  /// Counts up on every new code and every wrong one, so the code field
  /// clears itself.
  int _clears = 0;
  int get clears => _clears;

  void setEmail(String text) {
    if (text == _email) return;
    _email = text;
    _issue = null; // clears on the next key
    notifyListeners();
  }

  static final _shape = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  /// Whether Send code is on.
  bool get canSend {
    if (_sending || _email.trim().isEmpty) return false;
    final until = _blockedUntil;
    return !(until != null &&
        _now().isBefore(until) &&
        _blockedFor == _email.trim().toLowerCase());
  }

  /// Time left before "Send a new code" turns on; zero when it is on.
  Duration get resendWait {
    final at = _nextSend;
    if (at == null) return Duration.zero;
    final left = at.difference(_now());
    return left.isNegative ? Duration.zero : left;
  }

  /// Whether resending is off for 10 minutes.
  bool get resendBlocked {
    final until = _resendBlockedUntil;
    return until != null && _now().isBefore(until);
  }

  /// Screen A's Send code. The same email while its countdown runs goes
  /// back to screen B without a new email.
  Future<void> sendCode() async {
    final address = _email.trim();
    if (!canSend) return;
    if (!_shape.hasMatch(address)) {
      _issue = EmailIssue.invalid;
      notifyListeners();
      return;
    }
    final session = _session;
    if (address.toLowerCase() == _sentTo?.toLowerCase() &&
        session != null &&
        !session.gone &&
        resendWait > Duration.zero &&
        codeIssue == null) {
      _step = EmailStep.code;
      notifyListeners();
      return;
    }
    _sending = true;
    _issue = null;
    notifyListeners();
    final result = await _send(address);
    _sending = false;
    switch (result) {
      case CodeSend.sent:
        notice = null;
        _step = EmailStep.code;
      case CodeSend.invalid:
        _issue = EmailIssue.invalid;
      case CodeSend.tooMany:
        _issue = EmailIssue.tooMany;
        _blockedFor = address.toLowerCase();
        _blockedUntil = _now().add(sendBlock);
      case CodeSend.locked:
        _issue = EmailIssue.locked;
      case CodeSend.offline:
        _issue = EmailIssue.offline;
      case CodeSend.failed || CodeSend.expired:
        _issue = EmailIssue.failed;
    }
    notifyListeners();
  }

  /// Sends a code on the current session, opening a new one when there is
  /// none or Logto's ended (once).
  Future<CodeSend> _send(String address) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      var session = _session;
      if (session == null || session.gone) {
        final opened = await _open();
        session = _session = opened.session;
        if (session == null) {
          return isOffline(opened.error!) ? CodeSend.offline : CodeSend.failed;
        }
      }
      final result = await session.send(address);
      if (result == CodeSend.expired) continue;
      if (result == CodeSend.sent) {
        _sentTo = address;
        _sentAt = _now();
        _nextSend = _sentAt!.add(_sends == 0 ? firstWait : laterWait);
        _sends++;
        _codeIssue = null;
        _clears++;
        _sent?.call(address);
      }
      return result;
    }
    return CodeSend.failed;
  }

  /// Checks a full code; on success the sign-in goes on by itself.
  Future<void> check(String code) async {
    final session = _session;
    if (_checking || session == null) return;
    _checking = true;
    _newCode = false;
    final retry =
        _codeIssue == CodeIssue.offline || _codeIssue == CodeIssue.failed;
    if (!retry) _codeIssue = null;
    notifyListeners();
    final result = await session.check(code);
    _checking = result == CodeCheck.ok; // locked until the next screen
    _signedIn = result == CodeCheck.ok;
    switch (result) {
      case CodeCheck.ok:
        _codeIssue = null;
      case CodeCheck.wrong:
        _codeIssue = CodeIssue.wrong;
        _clears++;
      case CodeCheck.expired:
        _codeIssue = CodeIssue.expired;
        _clears++;
      case CodeCheck.tooManyTries:
        _codeIssue = CodeIssue.tooManyTries;
        _clears++;
      case CodeCheck.locked:
        _codeIssue = CodeIssue.locked;
        _clears++;
      case CodeCheck.offline:
        _codeIssue = CodeIssue.offline;
      case CodeCheck.failed:
        _codeIssue = CodeIssue.failed;
    }
    notifyListeners();
    if (result == CodeCheck.ok) _done(session);
  }

  /// Linking: the code screen at once, sending the first code (or again
  /// after that failed).
  Future<void> sendLinkCode() async {
    if (_resending) return;
    _step = EmailStep.code;
    _resending = true;
    _codeIssue = null;
    notifyListeners();
    final result = await _send(_email);
    _resending = false;
    _codeIssue = switch (result) {
      CodeSend.sent => null,
      CodeSend.tooMany => CodeIssue.tooManySent,
      CodeSend.locked => CodeIssue.locked,
      CodeSend.offline => CodeIssue.offline,
      _ => CodeIssue.failed,
    };
    if (result == CodeSend.tooMany) {
      _resendBlockedUntil = _now().add(sendBlock);
    }
    notifyListeners();
  }

  /// Linking, before any code went: the first send failed.
  bool get unsent => linking != null && _sentTo == null;

  /// "Send a new code": after the countdown, or at once when the code is
  /// too old or used up.
  Future<void> resend() async {
    final address = _sentTo;
    if (address == null || _resending || resendBlocked) return;
    final dead =
        codeIssue == CodeIssue.expired || codeIssue == CodeIssue.tooManyTries;
    if (!dead && resendWait > Duration.zero) return;
    _resending = true;
    _newCode = false;
    notifyListeners();
    final result = await _send(address);
    _resending = false;
    switch (result) {
      case CodeSend.sent:
        _newCode = true;
      case CodeSend.tooMany:
        _codeIssue = CodeIssue.tooManySent;
        _resendBlockedUntil = _now().add(sendBlock);
      case CodeSend.locked:
        _codeIssue = CodeIssue.locked;
      case CodeSend.offline:
        _codeIssue = CodeIssue.offline;
      case CodeSend.invalid || CodeSend.failed || CodeSend.expired:
        _codeIssue = CodeIssue.failed;
    }
    notifyListeners();
  }

  /// "Check code again" after no answer.
  bool get canRecheck =>
      _codeIssue == CodeIssue.offline || _codeIssue == CodeIssue.failed;

  /// "Change", or Back on screen B: the email screen, email kept.
  void changeEmail() {
    if (_checking) return;
    _step = EmailStep.email;
    _issue = null;
    notifyListeners();
  }

  /// "Use another email" or "Type that email": the email screen, empty,
  /// on a new session. [hint] adds the Apple hidden-email line.
  void startOver({bool hint = false}) {
    _session = null;
    _step = EmailStep.email;
    _email = '';
    _issue = null;
    _sentTo = null;
    _sentAt = null;
    _nextSend = null;
    _sends = 0;
    _codeIssue = null;
    _newCode = false;
    _checking = false;
    _signedIn = false;
    notice = null;
    relayHint = hint;
    notifyListeners();
  }

  /// The session ended outside the flow, such as a failed username step.
  void dropSession() {
    _session = null;
    _checking = false;
    _signedIn = false;
    notifyListeners();
  }
}
