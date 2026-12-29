import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/quests_feature.dart';
import '../../session/session_controller.dart';
import '../friends/friend_relation.dart';
import '../friends/friends_view.dart';
import '../quest/join_quest_view.dart';
import '../quest/quest_page_view.dart';
import 'ndef_uri.dart';
import 'tap_complete_view.dart';

/// Holds the tag id from an incoming `/t/{tagId}` Universal/App Link, or the
/// code from a `/f/{code}` friend invite link on the same host, until the
/// authed shell is ready to act on it. A cold-start tap arrives before
/// sign-in/bootstrap complete, so the link is parked here and consumed by
/// [NfcTapListener] once the session reaches `ready`.
class NfcDeepLinkService extends ChangeNotifier {
  /// Injectable for tests; defaults to the platform stream, which (app_links
  /// ≥6) also replays the link that launched the app, so cold and warm starts
  /// take the same path.
  final Stream<Uri> Function() _links;
  StreamSubscription<Uri>? _sub;
  String? _pendingTagId;
  String? _pendingInviteCode;
  String? _pendingScan;
  String? _pendingQuestCode;
  String? _pendingQuestId;

  NfcDeepLinkService({Stream<Uri> Function()? links})
    : _links = links ?? (() => AppLinks().uriLinkStream);

  String? get pendingTagId => _pendingTagId;
  String? get pendingInviteCode => _pendingInviteCode;

  /// A quest invite (`/c/{code}`) or a quest widget's tap (its quest id),
  /// ready to open: quests are on.
  bool get hasQuest =>
      _questsOn == true &&
      (_pendingQuestCode != null || _pendingQuestId != null);

  /// The habit version whose Scan tag was tapped on a home screen widget.
  String? get pendingScan => _pendingScan;

  /// [quests]: whether quest links count (null: always). A quest link that
  /// arrives before it is known (a cold-start tap) waits for it; it opens
  /// only while quests are on, and is dropped like any unknown link when
  /// they are off. Invite links (`/c/`, `/f/`) count on the tag host and on
  /// [inviteBase] (AppConfig.inviteLinkBaseUrl).
  void start(Uri nfcTagBase, {Uri? inviteBase, QuestsFeature? quests}) {
    _nfcTagBase = nfcTagBase;
    _hosts = {nfcTagBase.host, ?inviteBase?.host};
    if (quests != null && _quests == null) {
      _quests = quests..addListener(_questsChanged);
    }
    _sub ??= _links().listen(receive);
  }

  Uri? _nfcTagBase;
  Set<String> _hosts = const {};
  QuestsFeature? _quests;

  /// true: on; false: off; null: not known yet.
  bool? get _questsOn {
    final q = _quests;
    if (q == null) return true;
    return q.known ? q.value : null;
  }

  void _questsChanged() {
    if (_questsOn == false) {
      _pendingQuestCode = null;
      _pendingQuestId = null;
    }
    notifyListeners();
  }

  /// The invite hosts [start] reads links from.
  Set<String> get hosts => _hosts;

  /// Called when a quest or friend invite is taken to open (InviteHandoff
  /// forgets the invite it carried through the install).
  VoidCallback? onInviteOpened;

  /// Parks [uri] as if the OS had just opened it: a link from the platform
  /// stream, or an invite carried through the install (InviteHandoff).
  void receive(Uri uri) {
    final nfcTagBase = _nfcTagBase;
    if (nfcTagBase == null) return;
    if (scanVersionFromUri(uri) case final v?) {
      _pendingScan = v;
      notifyListeners();
      return;
    }
    if (_questsOn != false) {
      if (questIdFromUri(uri) case final id?) {
        _pendingQuestId = id;
        notifyListeners();
        return;
      }
      if (questCodeFromUri(uri, _hosts) case final code?) {
        _pendingQuestCode = code;
        notifyListeners();
        return;
      }
    }
    final tagId = tagIdFromUri(uri, nfcTagBase);
    final code = tagId == null ? inviteCodeFromUri(uri, _hosts) : null;
    if (tagId == null && code == null) return;
    if (tagId != null) _pendingTagId = tagId;
    if (code != null) _pendingInviteCode = code;
    notifyListeners();
  }

  String? consumeScan() {
    final v = _pendingScan;
    _pendingScan = null;
    return v;
  }

  /// A widget's Scan tag, `<app scheme>://scan?v={versionId}` → versionId.
  /// The OS only hands the app its own scheme, so any non-web scheme counts.
  static String? scanVersionFromUri(Uri uri) {
    if (uri.scheme == 'https' || uri.scheme == 'http') return null;
    if (uri.host != 'scan') return null;
    final v = uri.queryParameters['v'];
    return v == null || v.isEmpty ? null : v;
  }

  /// Takes the pending quest link: its invite code or its quest id. Nothing
  /// while quests are not on (a link waiting for the switch stays parked).
  ({String? code, String? id}) consumeQuest() {
    if (_questsOn != true) return (code: null, id: null);
    final r = (code: _pendingQuestCode, id: _pendingQuestId);
    if (r.code != null) onInviteOpened?.call();
    _pendingQuestCode = null;
    _pendingQuestId = null;
    return r;
  }

  /// A quest widget's tap, `<app scheme>://quest?id={questId}` → questId.
  static String? questIdFromUri(Uri uri) {
    if (uri.scheme == 'https' || uri.scheme == 'http') return null;
    if (uri.host != 'quest') return null;
    final id = uri.queryParameters['id'];
    return id == null || id.isEmpty ? null : id;
  }

  /// A quest invite → code: `https://<invite host>/c/{code}`, or
  /// `<app scheme>://quest?code={code}` from the web page's "I have the app"
  /// (Safari keeps a same-site tap on t.lazytax.club in the browser).
  static String? questCodeFromUri(Uri uri, Set<String> hosts) {
    final web = uri.scheme == 'https' || uri.scheme == 'http';
    final String? code;
    if (!web && uri.host == 'quest') {
      code = uri.queryParameters['code'];
    } else if (uri.scheme == 'https' &&
        hosts.contains(uri.host) &&
        uri.pathSegments.length >= 2 &&
        uri.pathSegments.first == 'c') {
      code = uri.pathSegments[1];
    } else {
      code = null;
    }
    return code != null && RegExp(r'^[A-Za-z0-9]{6,32}$').hasMatch(code)
        ? code
        : null;
  }

  String? consumeInvite() {
    final code = _pendingInviteCode;
    if (code != null) onInviteOpened?.call();
    _pendingInviteCode = null;
    return code;
  }

  /// `https://<invite host>/f/{code}` → code; other hosts and paths → null.
  static String? inviteCodeFromUri(Uri uri, Set<String> hosts) =>
      uri.scheme == 'https' &&
          hosts.contains(uri.host) &&
          uri.pathSegments.length >= 2 &&
          uri.pathSegments.first == 'f'
      ? inviteCodeFrom(uri.pathSegments[1])
      : null;

  String? consume() {
    final id = _pendingTagId;
    _pendingTagId = null;
    return id;
  }

  /// `https://<host>/t/{tagId}` (optionally with a trailing slash) → tagId.
  /// Delegates to the same parser used for on-tag URLs so both stay in sync.
  static String? tagIdFromUri(Uri uri, Uri base) =>
      tagIdFromUrl(uri.toString(), base);

  @override
  void dispose() {
    _sub?.cancel();
    _quests?.removeListener(_questsChanged);
    super.dispose();
  }
}

/// Wraps the ready authed shell; when a tag or invite link is pending (or
/// arrives) and the session is ready, pushes [TapCompleteView] or
/// [FriendsView] (which uses the invite) on the enclosing navigator.
class NfcTapListener extends StatefulWidget {
  final Widget child;
  const NfcTapListener({super.key, required this.child});

  @override
  State<NfcTapListener> createState() => _NfcTapListenerState();
}

class _NfcTapListenerState extends State<NfcTapListener> {
  bool _navigating = false;

  @override
  Widget build(BuildContext context) {
    final links = context.watch<NfcDeepLinkService>();
    final session = context.watch<SessionController>();

    if ((links.pendingTagId != null ||
            links.pendingInviteCode != null ||
            links.hasQuest) &&
        session.phase == SessionPhase.ready &&
        !_navigating) {
      _navigating = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final quest = links.consumeQuest();
        if (quest.code != null || quest.id != null) {
          if (mounted) {
            await Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => quest.id != null
                    ? QuestPageView(id: quest.id!)
                    : JoinQuestView(code: quest.code!),
              ),
            );
          }
          if (mounted) setState(() => _navigating = false);
          return;
        }
        final tagId = links.consume();
        final code = tagId == null ? links.consumeInvite() : null;
        if (mounted && (tagId != null || code != null)) {
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => tagId != null
                  ? TapCompleteView(tagId: tagId)
                  : FriendsView(inviteCode: code),
            ),
          );
        }
        // setState, not a bare assignment: a link that arrived *while* we were
        // navigating is parked in the service, and only a rebuild re-checks it.
        if (mounted) setState(() => _navigating = false);
      });
    }

    return widget.child;
  }
}
