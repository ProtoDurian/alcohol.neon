import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/problem.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_modal.dart';
import '../../widgets/glass_page.dart';
import 'circle_view.dart';
import 'quest_api.dart';
import 'quest_widgets.dart';

/// Create circle: a name and optional friends to invite. The creator owns
/// it. An empty circle can be saved too.
class CreateCircleView extends StatefulWidget {
  const CreateCircleView({super.key});

  @override
  State<CreateCircleView> createState() => _CreateCircleViewState();
}

class _CreateCircleViewState extends State<CreateCircleView> {
  late final QuestApi _api = QuestApi.of(context);
  final _name = TextEditingController();
  final _picked = <String>{};
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save({required bool invites}) async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      showGlassToast(context, 'Name your circle first.');
      return;
    }
    setState(() => _busy = true);
    final res = await _api.circles.create(
      _api.userId,
      name,
      invites ? _picked.toList() : const [],
    );
    if (!mounted) return;
    setState(() => _busy = false);
    switch (res) {
      case Ok(:final value):
        final sent = invites && _picked.isNotEmpty;
        final nav = Navigator.of(context);
        // The circle goes under the invites, so Open circle and Back land on it.
        unawaited(
          nav.pushReplacement(
            MaterialPageRoute(
              builder: (_) => CircleView(
                circleId: value.id,
                notice: sent ? null : 'Circle saved.',
              ),
            ),
          ),
        );
        if (sent) {
          await nav.push(
            MaterialPageRoute(
              builder: (_) => PendingInvitesView(
                circleId: value.id,
                notice: 'Circle saved.',
              ),
            ),
          );
        }
      case Err(:final problem):
        showGlassToast(context, problem.displayMessage);
    }
  }

  @override
  Widget build(BuildContext context) => GlassPage(
    title: 'Create circle',
    plain: true,
    dock: GlassButton(
      label: 'Continue',
      busy: _busy,
      onPressed: () => _save(invites: true),
    ),
    children: [
      const QuestTitle('Who’s in?'),
      const GlassHeading('Circle name', large: true),
      QuestField(controller: _name, label: 'Circle name'),
      const QuestText('Up to 10 people, including you.'),
      const GlassHeading('Invite friends', large: true),
      FriendPicker(
        picked: _picked,
        onToggle: (id) => setState(
          () => _picked.contains(id) ? _picked.remove(id) : _picked.add(id),
        ),
      ),
      const QuestText(
        'You can invite people later. They don’t have to be friends.',
      ),
      secondaryButton(
        'Save without invites',
        _busy ? null : () => _save(invites: false),
      ),
    ],
  );
}
