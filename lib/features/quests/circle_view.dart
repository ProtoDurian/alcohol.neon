import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/problem.dart';
import '../../data/circle_repository.dart';
import '../../data/friend_repository.dart';
import '../../theme/glass.dart';
import '../../theme/habit_icons.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_modal.dart';
import '../../widgets/glass_page.dart';
import 'challenge_view.dart';
import 'create_challenge_view.dart';
import 'quest_api.dart';
import 'quest_copy.dart';
import 'quest_widgets.dart';
import 'results_view.dart';
import 'waiting_view.dart';

/// A circle: its owner and members, and its upcoming, active and past
/// challenges. Any member can host a challenge; only the owner invites,
/// removes and renames.
class CircleView extends StatefulWidget {
  final String circleId;

  /// A notice at the top, such as "Circle saved."
  final String? notice;
  const CircleView({super.key, required this.circleId, this.notice});

  @override
  State<CircleView> createState() => _CircleViewState();
}

class _CircleViewState extends State<CircleView> {
  late final QuestApi _api = QuestApi.of(context);
  String? _notice;

  @override
  void initState() {
    super.initState();
    _notice = widget.notice;
  }

  Future<void> _push(Widget page, Future<void> Function() reload) async {
    final msg = await Navigator.of(
      context,
    ).push<String>(MaterialPageRoute(builder: (_) => page));
    if (!mounted) return;
    if (msg != null) setState(() => _notice = msg);
    await reload();
  }

  @override
  Widget build(BuildContext context) {
    return QuestLoad<CircleRes>(
      load: () => _api.circles.get(_api.userId, widget.circleId),
      page: (children) =>
          GlassPage(title: 'Circle', plain: true, children: children),
      builder: (context, circle, reload) {
        final colors = QuestColors.of(context);
        Widget challengeRow(ChallengeSummaryRes ch, String section) {
          final (icon, tint) = switch (section) {
            'past' => (Icons.event_available_rounded, colors.amber),
            'upcoming' => (Icons.menu_book_rounded, colors.blue),
            _ => (habitIcon(ch.task, null), colors.green),
          };
          final sub = switch (section) {
            'past' when ch.together != null =>
              '${ch.together} of ${ch.scheduledDays} together',
            'past' => ch.status == 'cancelled' ? 'Cancelled' : 'Ended',
            'upcoming' =>
              'Starts ${ch.startDate == null ? '' : shortDate(ch.startDate!)}'
                  ' · ${ch.joinedCount} joined',
            _ when ch.today != null =>
              '${circle.name} · ${ch.today!.done} of ${ch.today!.taking} done',
            _ => '${ch.joinedCount} taking part',
          };
          return GlassRow(
            leading: IconTile(icon, tint),
            title: ch.task,
            subtitle: sub,
            large: true,
            chevron: true,
            onTap: () => _push(switch (section) {
              'past' => ResultsView(challengeId: ch.id),
              'upcoming' => WaitingView(challengeId: ch.id),
              _ => ChallengeView(challengeId: ch.id),
            }, reload),
          );
        }

        // The faces are the people I share the circle with.
        final names = [
          for (final m in circle.members)
            if (m.user.userId != _api.userId) m.user.username,
        ];
        final solo = circle.members.length <= 1;
        final noChallenges =
            circle.active.isEmpty &&
            circle.upcoming.isEmpty &&
            circle.past.isEmpty;
        void members() => _push(CircleMembersView(circleId: circle.id), reload);
        void host() => _push(
          CreateChallengeView(circleId: circle.id, circleName: circle.name),
          reload,
        );
        return GlassPage(
          title: 'Circle',
          plain: true,
          actions: [
            GlassIconButton(
              icon: Icons.more_horiz_rounded,
              label: 'Circle options',
              onTap: () => _options(context, circle, reload),
            ),
          ],
          onRefresh: reload,
          children: [
            if (_notice case final n?) QuestNotice(text: n),
            QuestTitle(circle.name),
            if (solo && noChallenges) ...[
              QuestCard([
                personRow(
                  circle.owner,
                  me: true,
                  subtitle: circle.isOwner ? 'Owner' : 'Member',
                ),
              ]),
              const QuestText(
                'No challenges yet. Invite someone to start together.',
              ),
              if (circle.isOwner)
                primaryButton(
                  'Invite people',
                  () => _push(InviteView(circle: circle), reload),
                ),
              secondaryButton('Create challenge', host),
              if (circle.isOwner)
                textButton(
                  'Pending invites',
                  () => _push(PendingInvitesView(circleId: circle.id), reload),
                ),
            ] else ...[
              QuestCard([
                GlassRow(
                  leading: AvatarStack(names.take(4).toList(), size: 30),
                  title: '${circle.members.length} members',
                  subtitle: circle.isOwner
                      ? 'You own this circle'
                      : 'Owner · ${circle.owner.username}',
                  large: true,
                  chevron: true,
                  onTap: members,
                ),
              ]),
              primaryButton('Create challenge', host, icon: Icons.add_rounded),
              if (circle.active.isNotEmpty) ...[
                const GlassHeading('Active', large: true),
                QuestCard([
                  for (final ch in circle.active) challengeRow(ch, 'active'),
                ]),
              ],
              if (circle.upcoming.isNotEmpty) ...[
                const GlassHeading('Upcoming', large: true),
                QuestCard([
                  for (final ch in circle.upcoming)
                    challengeRow(ch, 'upcoming'),
                ]),
              ],
              if (circle.past.isNotEmpty) ...[
                const GlassHeading('Past', large: true),
                QuestCard([
                  for (final ch in circle.past) challengeRow(ch, 'past'),
                ]),
              ],
              if (circle.isOwner)
                textButton(
                  'Invite people',
                  () => _push(InviteView(circle: circle), reload),
                ),
            ],
          ],
        );
      },
    );
  }

  Future<void> _options(
    BuildContext context,
    CircleRes circle,
    Future<void> Function() reload,
  ) async {
    final pick = await showGlassSheet<String>(
      context,
      (ctx) => QuestSheet(
        title: circle.name,
        children: [
          secondaryButton(
            'Manage members',
            () => Navigator.pop(ctx, 'members'),
          ),
          secondaryButton('Leave circle', () => Navigator.pop(ctx, 'leave')),
        ],
      ),
    );
    if (!context.mounted) return;
    if (pick == 'members') {
      await _push(CircleMembersView(circleId: circle.id), reload);
    } else if (pick == 'leave') {
      final left = await leaveCircle(context, _api, circle);
      if (left && context.mounted) Navigator.of(context).pop();
    }
  }
}

/// "Leave Lunch crew?": lists the challenges it ends for me and, for the
/// owner, who takes over. Returns true once left.
Future<bool> leaveCircle(
  BuildContext context,
  QuestApi api,
  CircleRes circle, {
  String? successor,
}) async {
  final preview = await api.circles.leavePreview(api.userId, circle.id);
  if (!context.mounted) return false;
  final tasks = switch (preview) {
    Ok(:final value) => [for (final c in value.challenges) c.task],
    Err() => const <String>[],
  };
  final others = [
    for (final m in circle.members)
      if (m.user.userId != api.userId) m.user,
  ];
  var next = successor ?? (others.isEmpty ? null : others.first.userId);
  final nextName = others
      .where((u) => u.userId == next)
      .map((u) => u.username)
      .firstOrNull;
  final message = [
    if (tasks.isNotEmpty)
      'You’ll leave ${nameList(tasks)}. Your open check stays private and is '
          'still due. Your slot opens when it’s final.',
    if (tasks.isEmpty) 'You’ll stop seeing this circle and its challenges.',
    if (circle.isOwner && nextName != null)
      '$nextName will become the owner when you leave.',
  ].join(' ');
  final pick = await showGlassSheet<String>(
    context,
    (ctx) => QuestSheet(
      title: 'Leave ${circle.name}?',
      children: [
        QuestText(message),
        DangerButton('Leave circle', () => Navigator.pop(ctx, 'leave')),
        if (circle.isOwner && others.length > 1)
          textButton(
            'Choose another owner',
            () => Navigator.pop(ctx, 'choose'),
          ),
      ],
    ),
  );
  if (!context.mounted) return false;
  if (pick == 'choose') {
    final chosen = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => HandoverView(
          circleName: circle.name,
          people: others,
          selected: next,
        ),
      ),
    );
    if (chosen == null || !context.mounted) return false;
    return leaveCircle(context, api, circle, successor: chosen);
  }
  if (pick != 'leave') return false;
  final res = await api.circles.leave(
    api.userId,
    circle.id,
    newOwnerUserId: circle.isOwner ? next : null,
  );
  if (!context.mounted) return false;
  if (res case Err(:final problem)) {
    showGlassToast(context, problem.displayMessage);
    return false;
  }
  showGlassToast(context, 'Sharing stopped. No new checks will start.');
  return true;
}

/// "Who takes over?": the owner picks the next owner before leaving. Pops
/// the chosen user id.
class HandoverView extends StatefulWidget {
  final String circleName;
  final List<UserRef> people;
  final String? selected;
  const HandoverView({
    super.key,
    required this.circleName,
    required this.people,
    this.selected,
  });

  @override
  State<HandoverView> createState() => _HandoverViewState();
}

class _HandoverViewState extends State<HandoverView> {
  late String? _pick = widget.selected ?? widget.people.firstOrNull?.userId;

  @override
  Widget build(BuildContext context) => GlassPage(
    title: 'New owner',
    plain: true,
    dock: GlassButton(
      label: 'Review and leave',
      onPressed: _pick == null ? null : () => Navigator.pop(context, _pick),
    ),
    children: [
      const QuestTitle('Who takes over?'),
      QuestText(
        'Choose who will manage ${widget.circleName} when you leave. '
        'They can invite or remove people.',
      ),
      QuestCard([
        for (final u in widget.people)
          personRow(
            u,
            trailing: QuestCheck(_pick == u.userId),
            onTap: () => setState(() => _pick = u.userId),
          ),
      ]),
      const QuestText('Nothing changes until you confirm you’re leaving.'),
    ],
  );
}

/// Members: owner first, then by join time. The owner can rename, make
/// someone owner or remove them; anyone can leave.
class CircleMembersView extends StatefulWidget {
  final String circleId;
  const CircleMembersView({super.key, required this.circleId});

  @override
  State<CircleMembersView> createState() => _CircleMembersViewState();
}

class _CircleMembersViewState extends State<CircleMembersView> {
  late final QuestApi _api = QuestApi.of(context);

  @override
  Widget build(BuildContext context) => QuestLoad<CircleRes>(
    load: () => _api.circles.get(_api.userId, widget.circleId),
    page: (c) => GlassPage(title: 'Members', plain: true, children: c),
    builder: (context, circle, reload) => GlassPage(
      title: 'Members',
      plain: true,
      children: [
        QuestTitle(circle.name),
        QuestCard([
          for (final m in circle.members)
            personRow(
              m.user,
              me: m.user.userId == _api.userId,
              subtitle: m.isOwner ? 'Owner' : 'Member',
              onTap: circle.isOwner && m.user.userId != _api.userId
                  ? () => _manage(context, circle, m.user, reload)
                  : null,
            ),
        ]),
        if (circle.isOwner) ...[
          secondaryButton(
            'Rename circle',
            () => _rename(context, circle, reload),
          ),
          textButton(
            'Invite people',
            () => Navigator.of(context)
                .push(
                  MaterialPageRoute(builder: (_) => InviteView(circle: circle)),
                )
                .then((_) => reload()),
          ),
        ],
        textButton('Leave circle', () async {
          final left = await leaveCircle(context, _api, circle);
          if (left && context.mounted) {
            Navigator.of(context).popUntil((r) => r.isFirst);
          }
        }),
      ],
    ),
  );

  Future<void> _manage(
    BuildContext context,
    CircleRes circle,
    UserRef u,
    Future<void> Function() reload,
  ) async {
    final pick = await showGlassSheet<String>(
      context,
      (ctx) => QuestSheet(
        title: u.username,
        children: [
          secondaryButton('Make owner', () => Navigator.pop(ctx, 'owner')),
          secondaryButton(
            'Remove from circle',
            () => Navigator.pop(ctx, 'remove'),
          ),
        ],
      ),
    );
    if (!context.mounted || pick == null) return;
    if (pick == 'remove') {
      final ok = await showGlassSheet<bool>(
        context,
        (ctx) => QuestSheet(
          title: 'Remove ${u.username}?',
          children: [
            const QuestText(
              'They leave the circle and its challenges. Open checks still '
              'count privately.',
            ),
            DangerButton('Remove', () => Navigator.pop(ctx, true)),
          ],
        ),
      );
      if (ok != true || !context.mounted) return;
    }
    final Result<void> res = pick == 'owner'
        ? await _api.circles.transfer(_api.userId, circle.id, u.userId)
        : await _api.circles.removeMember(_api.userId, circle.id, u.userId);
    if (!context.mounted) return;
    showGlassToast(context, switch (res) {
      Err(:final problem) => problem.displayMessage,
      Ok() when pick == 'owner' => '${u.username} is the new owner.',
      Ok() => '${u.username} left the circle.',
    });
    await reload();
  }

  Future<void> _rename(
    BuildContext context,
    CircleRes circle,
    Future<void> Function() reload,
  ) async {
    final text = TextEditingController(text: circle.name);
    final name = await showGlassSheet<String>(
      context,
      (ctx) => QuestSheet(
        title: 'Rename circle',
        children: [
          QuestField(controller: text, label: 'Circle name', autofocus: true),
          primaryButton('Save', () => Navigator.pop(ctx, text.text.trim())),
        ],
      ),
    );
    text.dispose();
    if (name == null || name.isEmpty || !context.mounted) return;
    final res = await _api.circles.rename(_api.userId, circle.id, name);
    if (!context.mounted) return;
    if (res case Err(:final problem)) {
      showGlassToast(context, problem.displayMessage);
    }
    await reload();
  }
}

/// Invite people: friends directly, or share the owner link with others.
/// "Add a challenge" sends 1 invite for both.
class InviteView extends StatefulWidget {
  final CircleRes circle;
  const InviteView({super.key, required this.circle});

  @override
  State<InviteView> createState() => _InviteViewState();
}

class _InviteViewState extends State<InviteView> {
  late final QuestApi _api = QuestApi.of(context);
  final _picked = <String>{};
  bool _busy = false;

  Future<void> _send() async {
    if (_picked.isEmpty) {
      showGlassToast(context, 'Pick a friend or share your invite link.');
      return;
    }
    setState(() => _busy = true);
    final res = await _api.circles.invite(
      _api.userId,
      widget.circle.id,
      _picked.toList(),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    switch (res) {
      case Ok():
        await Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => PendingInvitesView(
              circleId: widget.circle.id,
              notice: 'Invites sent.',
            ),
          ),
        );
      case Err(:final problem):
        showGlassToast(
          context,
          problemId(problem) == 'circle_full'
              ? 'This circle already has 10 people.'
              : problem.displayMessage,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = QuestColors.of(context);
    return GlassPage(
      title: 'Invite people',
      plain: true,
      dock: GlassButton(label: 'Send invites', busy: _busy, onPressed: _send),
      children: [
        QuestTitle(widget.circle.name),
        const GlassHeading('Direct invites', large: true),
        FriendPicker(
          picked: _picked,
          exclude: {for (final m in widget.circle.members) m.user.userId},
          onToggle: (id) => setState(
            () => _picked.contains(id) ? _picked.remove(id) : _picked.add(id),
          ),
        ),
        secondaryButton(
          'Add a challenge',
          () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => CreateChallengeView(
                circleId: widget.circle.id,
                circleName: widget.circle.name,
                team: _picked.toList(),
              ),
            ),
          ),
        ),
        const QuestText('Send 1 invite for the circle and the challenge.'),
        const GlassHeading('Not friends yet?', large: true),
        QuestCard([
          GlassRow(
            leading: IconTile(Icons.link_rounded, colors.green),
            title: 'Share invite link',
            subtitle: 'Anyone with the link can open it.',
            large: true,
            chevron: true,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => OwnerLinkView(circle: widget.circle),
              ),
            ),
          ),
        ]),
      ],
    );
  }
}

/// The owner's 7-day link, optionally combined with a challenge.
class OwnerLinkView extends StatefulWidget {
  final CircleRes circle;
  final String? challengeId;
  final String? task;
  const OwnerLinkView({
    super.key,
    required this.circle,
    this.challengeId,
    this.task,
  });

  @override
  State<OwnerLinkView> createState() => _OwnerLinkViewState();
}

class _OwnerLinkViewState extends State<OwnerLinkView> {
  late final QuestApi _api = QuestApi.of(context);
  String? _notice;

  Future<void> _share(BuildContext context, CircleLinkRes link) async {
    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        text: 'Join ${widget.circle.name} on LazyTax: ${link.url}',
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => QuestLoad<CircleLinkRes>(
    load: () => _api.circles.link(
      _api.userId,
      widget.circle.id,
      challengeId: widget.challengeId,
    ),
    page: (c) => GlassPage(title: 'Owner link', plain: true, children: c),
    builder: (context, link, reload) {
      final colors = QuestColors.of(context);
      final days = link.expiresAt == null
          ? 7
          : (link.expiresAt!.difference(DateTime.now()).inHours / 24).ceil();
      return GlassPage(
        title: 'Owner link',
        plain: true,
        children: [
          if (_notice case final n?) QuestNotice(text: n),
          QuestHero(
            tile: IconTile(Icons.link_rounded, colors.green),
            faces: [for (final m in widget.circle.members) m.user.username],
            title: widget.circle.name,
            subtitle: widget.task != null
                ? '${widget.task} · Join both or just the circle'
                : 'Circle invite · Up to 10 members',
          ),
          const QuestNotice(
            text:
                'Anyone with this link can see member names and join, even '
                'if someone forwards it.',
          ),
          QuestCard([
            GlassRow(
              leading: IconTile(Icons.schedule_rounded, colors.green),
              title: 'Expires in $days ${days == 1 ? 'day' : 'days'}',
              subtitle: 'Your friend link never expires.',
              large: true,
            ),
            GlassRow(
              leading: IconTile(Icons.link_rounded, colors.green),
              title: link.url.replaceFirst('https://', ''),
              subtitle: 'Tap to copy',
              large: true,
              onTap: () async {
                await Clipboard.setData(ClipboardData(text: link.url));
                if (context.mounted) showGlassToast(context, 'Link copied.');
              },
            ),
          ]),
          Builder(
            builder: (ctx) =>
                primaryButton('Share invite link', () => _share(ctx, link)),
          ),
          textButton('Reset link', () async {
            final ok = await showGlassSheet<bool>(
              context,
              (ctx) => QuestSheet(
                title: 'Reset link?',
                children: [
                  const QuestText(
                    'The old link will stop working now. Current members stay.',
                  ),
                  DangerButton('Reset link', () => Navigator.pop(ctx, true)),
                ],
              ),
            );
            if (ok != true) return;
            final res = await _api.circles.resetLink(
              _api.userId,
              widget.circle.id,
            );
            if (!mounted) return;
            if (res case Err(:final problem)) {
              showGlassToast(this.context, problem.displayMessage);
              return;
            }
            setState(
              () => _notice = 'New link ready. The old link no longer works.',
            );
            await reload();
          }),
          const QuestText('Resetting stops the old link working right away.'),
        ],
      );
    },
  );
}

/// Pending invites, each with Cancel invite.
class PendingInvitesView extends StatefulWidget {
  final String circleId;
  final String? notice;
  const PendingInvitesView({super.key, required this.circleId, this.notice});

  @override
  State<PendingInvitesView> createState() => _PendingInvitesViewState();
}

class _PendingInvitesViewState extends State<PendingInvitesView> {
  late final QuestApi _api = QuestApi.of(context);
  late String? _notice = widget.notice;

  @override
  Widget build(BuildContext context) => QuestLoad<CircleRes>(
    load: () => _api.circles.get(_api.userId, widget.circleId),
    page: (c) => GlassPage(title: 'Invites', plain: true, children: c),
    builder: (context, circle, reload) {
      final red = QuestColors.of(context).red;
      return GlassPage(
        title: 'Invites',
        plain: true,
        children: [
          if (_notice case final n?) QuestNotice(text: n),
          QuestTitle(circle.name),
          const GlassHeading('Pending', large: true),
          if (circle.pendingInvites.isEmpty)
            const QuestText('No pending invites.')
          else
            QuestCard([
              for (final i in circle.pendingInvites)
                personRow(
                  i.invitee,
                  subtitle: 'Pending',
                  trailing: Text(
                    'Cancel invite',
                    style: TextStyle(color: red, fontSize: 15),
                  ),
                  onTap: () async {
                    final res = await _api.circles.cancelInvite(
                      _api.userId,
                      circle.id,
                      i.id,
                    );
                    if (!mounted) return;
                    setState(
                      () => _notice = res is Ok
                          ? 'Invite cancelled.'
                          : (res as Err).problem.displayMessage,
                    );
                    await reload();
                  },
                ),
            ]),
          secondaryButton(
            'Invite more people',
            () => Navigator.of(context)
                .push(
                  MaterialPageRoute(builder: (_) => InviteView(circle: circle)),
                )
                .then((_) => reload()),
          ),
          textButton('Open circle', () => Navigator.of(context).maybePop()),
        ],
      );
    },
  );
}

/// The user's friends as pickable rows, for invites and teams. Loads the
/// list once; ticking a row only redraws.
class FriendPicker extends StatefulWidget {
  final Set<String> picked;
  final Set<String> exclude;
  final ValueChanged<String> onToggle;
  const FriendPicker({
    super.key,
    required this.picked,
    required this.onToggle,
    this.exclude = const {},
  });

  @override
  State<FriendPicker> createState() => _FriendPickerState();
}

class _FriendPickerState extends State<FriendPicker> {
  late final Future<Result<List<FriendRes>>> _friends = () {
    final api = QuestApi.of(context);
    return api.friends.friends(api.userId);
  }();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _friends,
      builder: (context, snap) {
        final res = snap.data;
        if (res == null) {
          return const SizedBox(
            height: 80,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (res case Err(:final problem)) {
          return QuestText(problem.displayMessage);
        }
        final friends = [
          for (final f in (res as Ok<List<FriendRes>>).value)
            if (!widget.exclude.contains(f.userId))
              UserRef(f.userId, f.username),
        ];
        if (friends.isEmpty) {
          return const QuestText(
            'No friends to invite yet. Share your invite link instead.',
          );
        }
        return QuestCard([
          for (final f in friends)
            personRow(
              f,
              subtitle: 'Friend',
              trailing: QuestCheck(widget.picked.contains(f.userId)),
              onTap: () => widget.onToggle(f.userId),
            ),
        ]);
      },
    );
  }
}

/// A glass text field.
class QuestField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final bool autofocus;
  final int maxLength;
  final ValueChanged<String>? onChanged;
  const QuestField({
    super.key,
    required this.controller,
    required this.label,
    this.autofocus = false,
    this.maxLength = 64,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Glass(
        radius: BorderRadius.circular(14),
        padding: const EdgeInsets.symmetric(horizontal: 13),
        child: TextField(
          controller: controller,
          autofocus: autofocus,
          onChanged: onChanged,
          inputFormatters: [LengthLimitingTextInputFormatter(maxLength)],
          style: const TextStyle(fontSize: 16),
          decoration: InputDecoration(
            hintText: label,
            hintStyle: TextStyle(color: t.muted),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
            contentPadding: const EdgeInsets.symmetric(vertical: 13),
          ),
        ),
      ),
    );
  }
}
