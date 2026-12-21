import 'package:flutter/material.dart';

import '../../core/problem.dart';
import '../../data/challenge_repository.dart';
import '../../data/circle_repository.dart';
import '../../theme/habit_icons.dart';
import '../../widgets/app_loader.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_modal.dart';
import '../../widgets/glass_page.dart';
import '../subscription/tier.dart';
import 'circle_view.dart';
import 'habit_settings.dart';
import 'quest_api.dart';
import 'quest_copy.dart';
import 'quest_widgets.dart';
import 'slots_view.dart';
import 'waiting_view.dart';

/// The 1-screen join: from a direct invite, the owner's link, or a challenge
/// in a circle I'm already in. Offers Join both, Join circle only and
/// Decline; joining both never leaves me in just the circle.
class JoinView extends StatefulWidget {
  final String? inviteId;
  final String? code;
  final String? challengeId;
  const JoinView({super.key, this.inviteId, this.code, this.challengeId});

  @override
  State<JoinView> createState() => _JoinViewState();
}

/// The screen an unusable invite or link shows, by zinc problem id.
({String title, String body})? deadInvite(Problem p) => switch (problemId(p)) {
  'invite_expired' => (
    title: 'This link expired',
    body: 'Ask the owner for a new link.',
  ),
  'invite_link_revoked' => (
    title: 'This link is no longer active',
    body: 'Ask the owner for a new link.',
  ),
  'invite_cancelled' => (
    title: 'This invite is no longer open',
    body: 'Ask the owner for a new invite.',
  ),
  'circle_full' => (
    title: 'This circle is full',
    body: 'This circle already has 10 people.',
  ),
  _ => null,
};

class _JoinViewState extends State<JoinView> {
  late final QuestApi _api = QuestApi.of(context);
  late final HabitDraft _draft = newHabitDraft(context);
  JoinPreviewRes? _preview;
  Problem? _error;
  bool _failed = false;
  String? _busy;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final res = await _fetch();
    if (!mounted) return;
    setState(() {
      switch (res) {
        case Ok(:final value):
          _preview = value;
          _error = null;
        case Err(:final problem):
          _error = problem;
      }
    });
  }

  Future<Result<JoinPreviewRes>> _fetch() async {
    final uid = _api.userId;
    if (widget.inviteId case final id?) {
      return _api.circles.previewInvite(uid, id);
    }
    if (widget.code case final code?) {
      return _api.circles.previewLink(uid, code);
    }
    // Already a member: build the preview from the challenge and circle.
    final ch = await _api.challenges.get(uid, widget.challengeId!);
    if (ch case Err(:final problem)) return Err(problem);
    final challenge = (ch as Ok<ChallengeRes>).value;
    final (circle, slots) = await (
      _api.circles.get(uid, challenge.circleId),
      _api.challenges.slots(uid),
    ).wait;
    if (circle case Err(:final problem)) return Err(problem);
    final c = (circle as Ok<CircleRes>).value;
    return Ok(
      JoinPreviewRes(
        circleId: c.id,
        circleName: c.name,
        owner: c.owner,
        members: [for (final m in c.members) m.user],
        memberCount: c.members.length,
        inviter: challenge.host,
        isMember: true,
        challenge: challenge,
        slots: slots is Ok<SlotsRes> ? slots.value : null,
      ),
    );
  }

  Future<void> _join({required bool withChallenge}) async {
    final p = _preview!;
    final ch = p.challenge;
    setState(() => _busy = withChallenge ? 'both' : 'circle');
    final uid = _api.userId;
    final Result<JoinRes> res = p.isMember && withChallenge
        ? await _api.challenges.join(uid, ch!.id, _draft.toReq())
        : await _api.circles.join(
            uid,
            inviteId: p.inviteId ?? widget.inviteId,
            code: p.inviteId == null ? (p.code ?? widget.code) : null,
            challengeId: withChallenge ? ch?.id : null,
            habit: withChallenge ? _draft.toReq() : null,
          );
    if (!mounted) return;
    setState(() => _busy = null);
    switch (res) {
      case Ok(:final value):
        final nav = Navigator.of(context);
        if (withChallenge && ch != null) {
          if (value.habitId case final habitId?) {
            await finishHabitSetup(context, _draft, habitId, ch.task);
          }
          if (!mounted) return;
          await nav.pushReplacement(
            MaterialPageRoute(
              builder: (_) => WaitingView(
                challengeId: ch.id,
                notice: p.isMember
                    ? 'You joined ${ch.task}.'
                    : 'You joined ${p.circleName} and ${ch.task}.',
              ),
            ),
          );
        } else {
          await nav.pushReplacement(
            MaterialPageRoute(
              builder: (_) => CircleView(
                circleId: value.circleId.isEmpty ? p.circleId : value.circleId,
                notice: 'You joined the circle. No habit or charge.',
              ),
            ),
          );
        }
      case Err(:final problem):
        if (deadInvite(problem) != null) {
          setState(() => _error = problem);
        } else if (isProblem(problem, 'challenge_slots_full')) {
          await _load();
        } else if (isProblem(problem, 'challenge_join_closed')) {
          showGlassToast(
            context,
            'Joining has closed for ${ch?.task ?? 'this challenge'}.',
          );
        } else {
          setState(() => _failed = true);
        }
    }
  }

  Future<void> _decline() async {
    final p = _preview;
    setState(() => _busy = 'decline');
    final id = p?.inviteId ?? widget.inviteId;
    if (id != null) {
      await _api.circles.decline(_api.userId, id);
    } else if (p?.isMember == true && p?.challenge != null) {
      await _api.challenges.decline(_api.userId, p!.challenge!.id);
    }
    if (!mounted) return;
    showGlassToast(context, 'Invitation declined.');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = _preview;
    if (_error case final e?) {
      final dead = deadInvite(e);
      return GlassPage(
        title: 'Invitation',
        plain: true,
        children: [
          if (dead == null)
            GlassBanner(
              icon: Icons.cloud_off_rounded,
              title: e.displayMessage,
              error: true,
              action: GlassTextButton(
                large: true,
                label: 'Retry',
                onPressed: _load,
              ),
            )
          else
            MascotCard(
              title: dead.title,
              body: dead.body,
              actions: [
                primaryButton(
                  'Back to Friends',
                  () => Navigator.of(context).popUntil((r) => r.isFirst),
                ),
              ],
            ),
        ],
      );
    }
    if (p == null) {
      return const GlassPage(
        title: 'Invitation',
        plain: true,
        children: [SizedBox(height: 320, child: AppLoader())],
      );
    }
    return _content(context, p);
  }

  Widget _content(BuildContext context, JoinPreviewRes p) {
    final c = QuestColors.of(context);
    final ch = p.challenge;
    final slots = p.slots;
    final full = ch != null && slots != null && slots.full;
    final others = [
      for (final m in p.members)
        if (m.userId != _api.userId) m.username,
    ];
    final people = '${nameList(others)} · ${p.owner.username} owns this circle';
    final inviter = p.inviter.username.isEmpty
        ? p.owner.username
        : p.inviter.username;

    Widget dock() => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!full)
          GlassButton(
            label: _failed
                ? 'Retry'
                : ch == null
                ? 'Join circle'
                : p.isMember
                ? 'Join challenge'
                : 'Join both',
            busy: _busy == 'both' || (ch == null && _busy == 'circle'),
            onPressed: _busy != null
                ? null
                : () => _join(withChallenge: ch != null),
          ),
        if (ch != null && !p.isMember) ...[
          const SizedBox(height: 9),
          SizedBox(
            width: double.infinity,
            child: GlassButton(
              label: 'Join circle only',
              secondary: true,
              busy: _busy == 'circle',
              onPressed: _busy != null
                  ? null
                  : () => _join(withChallenge: false),
            ),
          ),
        ],
        GlassTextButton(
          large: true,
          label: 'Decline',
          onPressed: _busy != null ? null : _decline,
        ),
      ],
    );

    return GlassPage(
      title: 'Invitation',
      plain: true,
      dock: dock(),
      children: [
        GlassHeading('$inviter invited you', large: true),
        QuestTitle(p.circleName, trailing: AvatarStack(others)),
        if (full)
          QuestNotice(
            child: Text.rich(
              TextSpan(
                children: [
                  const TextSpan(
                    text: 'Your challenge slots are full.\n',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(
                    text:
                        '${tierLabel(slots.tier)} · ${slots.limit} of '
                        '${slots.limit} in use.'
                        '${slots.nextOpensOn == null ? '' : ' Next slot opens ${shortDate(slots.nextOpensOn!)}.'}',
                  ),
                ],
              ),
            ),
          ),
        QuestText(people),
        if (_failed)
          const QuestNotice(text: 'Couldn’t join. Nothing changed. Try again.'),
        if (ch == null)
          const QuestText(
            'Members see your name. Choose which challenges to join. No '
            'habit or charge today.',
          )
        else ...[
          QuestCard([
            GlassRow(
              leading: IconTile(habitIcon(ch.task, null), c.green),
              title: ch.task,
              subtitle:
                  '${dateRange(ch.startDate, ch.lastCheck)} · '
                  '${scheduleSummary(ch.days, ch.checks)}',
              large: true,
            ),
            GlassRow(
              leading: IconTile(Icons.group_outlined, c.blue),
              title: ch.joined.isEmpty
                  ? 'Be the first to join'
                  : '${nameList([for (final u in ch.joined) u.username])} joined',
              subtitle: ch.joinDeadline == null
                  ? null
                  : joinBy(ch.joinDeadline!, _draft.timezone),
              large: true,
            ),
          ]),
          const QuestText(
            'Teammates see your daily status. Proof and stakes stay private. '
            'Everyone gets 1 grace day.',
          ),
          if (full)
            secondaryButton(
              'View challenges',
              () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const SlotsView())),
            )
          else
            HabitSettingsSection(draft: _draft, tier: slots?.tier),
        ],
      ],
    );
  }
}
