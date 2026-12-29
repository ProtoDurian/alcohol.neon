import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'nfc_deep_links.dart';

/// Carries a quest (`/c/`) or friend (`/f/`) invite through the install, for
/// a friend who tapped "Get the app" on argon's invite page:
/// - Android: the Play link's install referrer holds the invite link.
/// - iPhone: the page copied the invite link; the app checks the clipboard
///   for a web link without asking, and reads it (iOS asks to allow the
///   paste) only when one is there.
///
/// The OS is asked once, on the first launch. A found invite is kept in an
/// app-private file through sign-in and sign-up until it opens ([clear]),
/// and for at most 7 days, like the link itself.
class InviteHandoff {
  InviteHandoff({
    Future<Directory> Function()? directory,
    Future<Map<String, Object?>?> Function()? find,
    DateTime Function()? now,
  }) : _directory = directory ?? getApplicationSupportDirectory,
       _find = find ?? _findOnPhone,
       _now = now ?? DateTime.now;

  static final instance = InviteHandoff();

  static const ttl = Duration(days: 7);
  static const _channel = MethodChannel('neon/invite_handoff');

  final Future<Directory> Function() _directory;
  final Future<Map<String, Object?>?> Function() _find;
  final DateTime Function() _now;

  Future<File> _file() async =>
      File('${(await _directory()).path}/invite_handoff.json');

  /// The invite link this install should open, or null. [hosts] are the
  /// invite hosts the app reads links from.
  Future<Uri?> pending(Set<String> hosts) async {
    try {
      final f = await _file();
      var state = await f.exists()
          ? jsonDecode(await f.readAsString()) as Map<String, dynamic>
          : null;
      if (state == null) {
        state = {'checked': true};
        // Mark first: a failed or refused check is never repeated.
        await f.writeAsString(jsonEncode(state));
        final found = await _find().catchError((_) => null);
        final link = _inviteLink(found?['link'], hosts);
        if (link != null) {
          final clicked = found?['clickedAt'];
          state['link'] = link.toString();
          state['at'] = clicked is int && clicked > 0
              ? clicked * 1000
              : _now().millisecondsSinceEpoch;
          await f.writeAsString(jsonEncode(state));
        }
      }
      final link = state['link'], at = state['at'];
      if (link is! String || at is! int) return null;
      final saved = DateTime.fromMillisecondsSinceEpoch(at);
      if (_now().difference(saved) > ttl) {
        await clear();
        return null;
      }
      return Uri.parse(link);
    } catch (_) {
      return null;
    }
  }

  /// [pending] once the quest switch is known. [quests] true: reads the
  /// invite (asking the phone on the first launch only). false (zinc said
  /// off): marks the check done without asking, so turning quests on later
  /// never reads an old clipboard on a long-installed app. null (zinc not
  /// reached): leaves the first-launch check for a later start.
  Future<Uri?> pendingIf(bool? quests, Set<String> hosts) async {
    if (quests == true) return pending(hosts);
    if (quests == false) await clear();
    return null;
  }

  /// The invite opened (or another link replaced it): forget it.
  Future<void> clear() async {
    try {
      await (await _file()).writeAsString(jsonEncode({'checked': true}));
    } catch (_) {}
  }

  /// [raw] as an invite link on one of [hosts]; anything else is null, so an
  /// unrelated clipboard or referrer is ignored.
  static Uri? _inviteLink(Object? raw, Set<String> hosts) {
    if (raw is! String) return null;
    var s = raw.trim();
    if (s.startsWith('https%3A')) s = Uri.decodeComponent(s);
    final uri = Uri.tryParse(s);
    if (uri == null) return null;
    final ok =
        NfcDeepLinkService.questCodeFromUri(uri, hosts) != null ||
        NfcDeepLinkService.inviteCodeFromUri(uri, hosts) != null;
    return ok ? uri : null;
  }

  static Future<Map<String, Object?>?> _findOnPhone() async {
    try {
      return await _channel.invokeMapMethod<String, Object?>('find');
    } on MissingPluginException {
      return null;
    }
  }
}
