import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// What this phone remembers about native sign-ins, in one small file:
///
/// - the username a new user was typing, per Apple or Google account, so it
///   comes back only when the same account signs in again;
/// - the address an unfinished email sign-in sent its code to, for an hour;
/// - which LazyTax users signed in with Apple on this phone (deleting one
///   of them asks Apple again when zinc holds no Apple token);
/// - whether the current session signed in without the browser, so its
///   sign-out can skip Logto's end-session page.
class NativeSignInStore {
  final Future<File> Function() _file;

  NativeSignInStore({Future<File> Function()? file})
    : _file = file ?? _defaultFile;

  static Future<File> _defaultFile() async => File(
    '${(await getApplicationSupportDirectory()).path}/native_sign_in.json',
  );

  Future<Map<String, dynamic>> _read() async {
    try {
      final f = await _file();
      if (!await f.exists()) return {};
      return jsonDecode(await f.readAsString()) as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  /// One write at a time, so quick keystrokes never overwrite each other.
  Future<void> _queue = Future.value();

  /// Best-effort: losing a value only costs a retype or one Apple prompt.
  Future<void> _write(String key, Object? value) =>
      _queue = _queue.then((_) => _writeNow(key, value));

  Future<void> _writeNow(String key, Object? value) async {
    try {
      final all = await _read();
      if (value == null) {
        all.remove(key);
      } else {
        all[key] = value;
      }
      final f = await _file();
      await f.parent.create(recursive: true);
      await f.writeAsString(jsonEncode(all));
    } catch (_) {}
  }

  Future<String> draft(String account) async {
    await _queue;
    return (await _read())['draft:$account'] as String? ?? '';
  }

  /// Saves [text] for [account]; empty removes it.
  Future<void> saveDraft(String account, String text) =>
      _write('draft:$account', text.isEmpty ? null : text);

  /// How long an email sign-in's address waits for the app to come back.
  static const emailDraftLife = Duration(hours: 1);

  /// The address an unfinished email sign-in sent its last code to, when
  /// that was within [emailDraftLife]; null otherwise.
  Future<String?> emailDraft({DateTime? now}) async {
    await _queue;
    final saved = (await _read())['email'];
    if (saved is! Map) return null;
    final at = DateTime.tryParse(saved['at'] as String? ?? '');
    final email = saved['email'];
    if (at == null || email is! String) return null;
    final age = (now ?? DateTime.now()).difference(at);
    return age.isNegative || age >= emailDraftLife ? null : email;
  }

  /// Keeps [email] for [emailDraft]; null forgets it.
  Future<void> saveEmailDraft(String? email, {DateTime? at}) => _write(
    'email',
    email == null
        ? null
        : {'email': email, 'at': (at ?? DateTime.now()).toIso8601String()},
  );

  /// Whether [userId] signed in with Apple on this phone.
  Future<bool> signedInWithApple(String userId) async {
    await _queue;
    return (await _read())['apple:$userId'] == true;
  }

  Future<void> markSignedInWithApple(String userId) =>
      _write('apple:$userId', true);

  /// Whether the current session signed in without the browser. False when
  /// unknown, such as a session from before this was saved.
  Future<bool> signedInInApp() async {
    await _queue;
    return (await _read())['inApp'] == true;
  }

  Future<void> saveSignedInInApp(bool inApp) =>
      _write('inApp', inApp ? true : null);
}
