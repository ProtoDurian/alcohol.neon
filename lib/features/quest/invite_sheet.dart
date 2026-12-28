import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/problem.dart';
import '../../data/friend_repository.dart';
import '../../data/quest_repository.dart';
import '../../generated/zinc/models/challenge_res.dart';
import '../../generated/zinc/models/update_challenge_req.dart';
import '../../session/session_controller.dart';
import 'quest_glyph.dart';
import 'quest_scaffold.dart';
import 'quest_style.dart';
import 'wisp_board.dart';

/// [q] with one setting changed, as zinc's update takes the whole quest.
UpdateChallengeReq questUpdate(
  ChallengeRes q, {
  bool? autoLetIn,
  String? name,
  String? cover,
}) => UpdateChallengeReq(
  name: name ?? q.name,
  cover: cover ?? q.cover,
  habit: q.habit,
  goalAmount: q.goalAmount,
  goalUnit: q.goalUnit,
  activity: q.activity,
  daysOfWeek: q.daysOfWeek,
  lengthDays: q.lengthDays,
  allowNfc: q.allowNfc,
  allowStrava: q.allowStrava,
  allowGrace: q.allowGrace,
  autoLetIn: autoLetIn ?? q.autoLetIn,
);

/// A quest's invite link and what to do with it: send it in Messages, share
/// it, copy it, or ask friends in the app. The invite sheet and the quest
/// ready screen both use it.
class QuestInvite extends ChangeNotifier {
  final SessionController session;
  ChallengeRes quest;
  QuestInvite(this.session, this.quest);

  late final QuestRepository _repo = QuestRepository(
    session.auth.makeApiClient(),
  );
  String? url;
  List<FriendRes> friends = const [];
  final asked = <String>{};

  String get _me => session.userId ?? '';

  String get myName =>
      quest.members
          ?.where((m) => m.user.userId == _me)
          .map((m) => m.user.username)
          .firstOrNull ??
      '';

  /// Friends not in the quest and not asked yet.
  List<FriendRes> get open => [
    for (final f in friends)
      if (!asked.contains(f.userId)) f,
  ];

  Future<void> load() async {
    final link = _repo.link(_me, quest.id);
    final f = FriendRepository(session.auth.makeApiClient()).friends(_me);
    if (await link case Ok(:final value)) url = value.url;
    if (await f case Ok(:final value)) {
      final inQuest = {
        for (final m in quest.members ?? const []) m.user.userId,
      };
      friends = [
        for (final x in value)
          if (!inQuest.contains(x.userId)) x,
      ];
    }
    notifyListeners();
  }

  String get message =>
      'Join my quest\n${quest.task ?? quest.name ?? ''}\n$url';

  Future<void> messages(BuildContext context) async {
    if (url == null) return;
    final body = Uri.encodeComponent(message);
    // iOS reads the body after "&", Android after "?".
    final sms = Uri.parse(
      Platform.isIOS ? 'sms:&body=$body' : 'sms:?body=$body',
    );
    if (!await launchUrl(sms) && context.mounted) await share(context);
  }

  Future<void> share(BuildContext context) async {
    if (url == null) return;
    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        text: message,
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  Future<void> copy(BuildContext context) async {
    if (url == null) return;
    await Clipboard.setData(ClipboardData(text: url!));
    HapticFeedback.lightImpact();
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Link copied')));
  }

  Future<void> setAutoLetIn(bool on) async {
    final res = await _repo.update(
      _me,
      quest.id,
      questUpdate(quest, autoLetIn: on),
    );
    if (res case Ok(:final value)) quest = value;
    notifyListeners();
  }

  Future<void> ask(BuildContext context) async {
    final picked = await showQuestSheet<Set<String>>(
      context,
      title: 'Ask friends',
      children: (ctx) => [_AskList(friends: friends, asked: asked)],
    );
    if (picked == null || picked.isEmpty) return;
    final res = await _repo.askFriends(_me, quest.id, picked.toList());
    if (res is Ok<int>) {
      asked.addAll(picked);
      notifyListeners();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(picked.length == 1 ? 'Asked' : 'Asked them')),
      );
    }
  }
}

/// The invite sheet: one link for the group chat. Every member can share
/// it; only the host sees "Auto let people in".
Future<void> showInviteSheet(BuildContext context, ChallengeRes quest) {
  final session = context.read<SessionController>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x61141423),
    builder: (_) => ChangeNotifierProvider<SessionController>.value(
      value: session,
      child: _InviteSheet(quest: quest),
    ),
  );
}

class _InviteSheet extends StatefulWidget {
  final ChallengeRes quest;
  const _InviteSheet({required this.quest});

  @override
  State<_InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends State<_InviteSheet> {
  late final QuestInvite invite = QuestInvite(
    context.read<SessionController>(),
    widget.quest,
  )..addListener(_changed);
  late bool autoLetIn = widget.quest.autoLetIn;

  ChallengeRes get q => invite.quest;
  String? get url => invite.url;

  void _changed() => setState(() {});

  @override
  void initState() {
    super.initState();
    invite.load();
  }

  @override
  void dispose() {
    invite.dispose();
    super.dispose();
  }

  Future<void> _messages() => invite.messages(context);
  Future<void> _share() => invite.share(context);
  Future<void> _copy() => invite.copy(context);
  Future<void> _ask() => invite.ask(context);

  Future<void> _autoLetIn(bool on) async {
    setState(() => autoLetIn = on);
    await invite.setAutoLetIn(on);
    if (mounted) setState(() => autoLetIn = q.autoLetIn);
  }

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final host = q.me.isHost;
    final open = invite.open;
    return Container(
      decoration: BoxDecoration(
        color: k.glass,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        10,
        20,
        12 + MediaQuery.paddingOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 5,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: k.dash.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            InvitePoster(name: invite.myName, task: q.task ?? q.name ?? ''),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _Action(
                    'Messages',
                    QuestGlyphKind.chat,
                    primary: true,
                    onTap: url == null ? null : _messages,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _Action(
                    'Share',
                    QuestGlyphKind.share,
                    onTap: url == null ? null : _share,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _Action(
                    'Copy link',
                    QuestGlyphKind.link,
                    onTap: url == null ? null : _copy,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (host)
              QuestSetRow(
                label: const Text('Auto let people in'),
                trailing: QuestSwitch(
                  label: 'Auto let people in',
                  value: autoLetIn,
                  onChanged: _autoLetIn,
                ),
              ),
            if (open.isNotEmpty)
              QuestSetRow(
                divider: host,
                onTap: _ask,
                label: const Text('Ask friends'),
                trailing: FaceRow([
                  for (final f in open) Face(f.username),
                ], max: 3),
              ),
            QuestTextButton(
              'Later',
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}

/// The invite poster: Wisp's blackboard, the inviter and the task. It holds
/// still so the screen keeps one moving Wisp.
class InvitePoster extends StatelessWidget {
  final String name;
  final String task;
  const InvitePoster({super.key, required this.name, required this.task});

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: k.shadow,
        color: k.bg,
        gradient: RadialGradient(
          center: const Alignment(0.8, -1),
          radius: 1.3,
          colors: [
            k.dark ? const Color(0xFF2B3A55) : const Color(0xFFDDEEFB),
            k.bg,
          ],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(6, 6, 10, 8),
      child: Row(
        children: [
          const WispBoard(width: 160, still: true),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (name.isNotEmpty)
                  Text(
                    name,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: k.ink,
                    ),
                  ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(0, 2, 0, 6),
                  child: HandText('Join my quest', size: 29),
                ),
                Text(task, style: QuestText.body(k).copyWith(fontSize: 15)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The mockup's `.act3` buttons: 78 tall, icon over a word.
class _Action extends StatelessWidget {
  final String label;
  final QuestGlyphKind icon;
  final bool primary;
  final VoidCallback? onTap;
  const _Action(this.label, this.icon, {this.primary = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final ink = primary ? k.on : k.ink;
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      child: ExcludeSemantics(
        child: GestureDetector(
          onTap: onTap,
          child: Opacity(
            opacity: onTap == null ? 0.5 : 1,
            child: Container(
              constraints: const BoxConstraints(minHeight: 78),
              decoration: BoxDecoration(
                color: primary ? k.acc : k.button2,
                borderRadius: BorderRadius.circular(14),
                border: Border(
                  top: BorderSide(
                    color: primary ? const Color(0x47FFFFFF) : k.rim,
                  ),
                ),
                boxShadow: [
                  BoxShadow(
                    color: primary ? k.edge : k.button2Edge,
                    offset: const Offset(0, 1.5),
                  ),
                  const BoxShadow(
                    color: Color(0x2414304A),
                    offset: Offset(0, 2),
                    blurRadius: 4,
                  ),
                  const BoxShadow(
                    color: Color(0x5214304A),
                    offset: Offset(0, 5),
                    blurRadius: 12,
                    spreadRadius: -5,
                  ),
                ],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  QuestGlyph(icon, size: 26, color: primary ? k.on : k.acc),
                  const SizedBox(height: 5),
                  FittedBox(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.3,
                        color: ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pick friends to ask. Pops the chosen user IDs.
class _AskList extends StatefulWidget {
  final List<FriendRes> friends;
  final Set<String> asked;
  const _AskList({required this.friends, required this.asked});

  @override
  State<_AskList> createState() => _AskListState();
}

class _AskListState extends State<_AskList> {
  final picked = <String>{};

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.5,
          ),
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final (i, f) in widget.friends.indexed)
                QuestSetRow(
                  divider: i > 0,
                  onTap: widget.asked.contains(f.userId)
                      ? null
                      : () => setState(
                          () => picked.contains(f.userId)
                              ? picked.remove(f.userId)
                              : picked.add(f.userId),
                        ),
                  leading: FaceRing(f.username, size: 36),
                  label: Text(f.username),
                  trailing: widget.asked.contains(f.userId)
                      ? Text('Asked', style: QuestText.body(k))
                      : Icon(
                          picked.contains(f.userId)
                              ? Icons.check_circle_rounded
                              : Icons.circle_outlined,
                          color: picked.contains(f.userId) ? k.acc : k.dash,
                          size: 26,
                        ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        QuestButton(
          picked.isEmpty ? 'Ask' : 'Ask ${picked.length}',
          onPressed: picked.isEmpty
              ? null
              : () => Navigator.of(context).pop(picked),
        ),
      ],
    );
  }
}
