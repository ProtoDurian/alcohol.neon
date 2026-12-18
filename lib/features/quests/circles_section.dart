import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/circle_repository.dart';
import '../../theme/glass.dart';
import '../../theme/habit_icons.dart';
import '../../widgets/glass_list.dart';
import 'circle_view.dart';
import 'circles_controller.dart';
import 'create_circle_view.dart';
import 'join_view.dart';
import 'quest_widgets.dart';

/// Opens a page and reloads the circles when it closes.
Future<void> _open(BuildContext context, Widget page) async {
  final c = context.read<CirclesController>();
  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  c.load();
}

/// Friends → Circles: pending invites first, then each circle with its
/// challenges. Shown below friend requests.
class CirclesSection extends StatelessWidget {
  const CirclesSection({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.watch<CirclesController>();
    final t = GlassTokens.of(context);
    final colors = QuestColors.of(context);
    final mine = c.mine;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 0, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Circles',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: t.muted,
                  ),
                ),
              ),
              Semantics(
                button: true,
                label: 'Create circle',
                excludeSemantics: true,
                child: Pressable(
                  onTap: () => _open(context, const CreateCircleView()),
                  child: SizedBox(
                    height: 44,
                    child: Row(
                      children: [
                        Icon(Icons.add_rounded, size: 17, color: t.accent),
                        const SizedBox(width: 6),
                        Text(
                          'Create circle',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: t.accent,
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (mine == null && c.error != null)
          GlassBanner(
            icon: Icons.cloud_off_rounded,
            title: 'Could not load circles',
            error: true,
            action: GlassTextButton(
              large: true,
              label: 'Retry',
              onPressed: c.load,
            ),
          )
        else if (mine == null)
          const SizedBox(
            height: 80,
            child: Center(child: CircularProgressIndicator()),
          )
        else if (mine.circles.isEmpty && mine.invites.isEmpty)
          MascotCard(
            mascot: 78,
            title: 'Start a habit together',
            body: 'Invite people you know. Build a streak together.',
            actions: [
              primaryButton(
                'Create circle',
                () => _open(context, const CreateCircleView()),
              ),
            ],
          )
        else ...[
          for (final i in mine.invites)
            QuestCard([
              GlassRow(
                leading: IconTile(Icons.mail_outline_rounded, colors.blue),
                title: i.circleName,
                subtitle: '${i.inviter.username} invited you · Review invite',
                large: true,
                onTap: () => _open(context, JoinView(inviteId: i.id)),
                chevron: true,
              ),
            ]),
          for (final circle in mine.circles) _CircleCard(circle),
        ],
      ],
    );
  }
}

/// A circle in the list: name, members and each challenge I take part in.
class _CircleCard extends StatelessWidget {
  final CircleCardRes circle;
  const _CircleCard(this.circle);

  @override
  Widget build(BuildContext context) {
    final t = GlassTokens.of(context);
    final faces = circle.members.isNotEmpty
        ? circle.members.map((m) => m.username).toList()
        : [circle.owner.username];
    final mine = [
      for (final ch in circle.challenges)
        if (ch.today != null) ch,
    ];
    void open() => _open(context, CircleView(circleId: circle.id));
    if (mine.isEmpty) {
      return QuestCard([
        GlassRow(
          leading: AvatarStack(faces.take(2).toList(), size: 30),
          title: circle.name,
          subtitle: circle.isOwner ? 'You own this circle' : 'Circle member',
          large: true,
          onTap: open,
          chevron: true,
        ),
      ]);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Semantics(
        button: true,
        child: Pressable(
          onTap: open,
          scale: 0.98,
          child: Glass(
            padding: const EdgeInsets.all(17),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          QuestHeadline(circle.name, padding: EdgeInsets.zero),
                          const SizedBox(height: 3),
                          Text(
                            '${circle.memberCount} members',
                            style: TextStyle(fontSize: 15, color: t.muted),
                          ),
                        ],
                      ),
                    ),
                    AvatarStack(faces),
                  ],
                ),
                for (final ch in mine) ...[
                  const SizedBox(height: 17),
                  Row(
                    children: [
                      Icon(habitIcon(ch.task, null), size: 19),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          ch.task,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        '${ch.today!.done} of ${ch.today!.taking} done',
                        style: TextStyle(fontSize: 15, color: t.accent),
                      ),
                    ],
                  ),
                  QuestMeter(
                    ch.today!.taking == 0
                        ? 0
                        : ch.today!.done / ch.today!.taking,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
