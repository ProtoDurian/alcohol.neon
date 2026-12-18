import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/push_service.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_modal.dart';
import '../../widgets/glass_page.dart';
import 'quest_widgets.dart';

/// Team reminders: what phone alerts do, then Enable notifications (or Open
/// settings when the phone blocks them) and Not now. Inbox works either way.
class PushPermissionView extends StatefulWidget {
  const PushPermissionView({super.key});

  @override
  State<PushPermissionView> createState() => _PushPermissionViewState();
}

class _PushPermissionViewState extends State<PushPermissionView> {
  PushPermission? _state;

  @override
  void initState() {
    super.initState();
    PushService.instance.permission().then((p) {
      if (mounted) setState(() => _state = p);
    });
  }

  Future<void> _enable() async {
    final p = await PushService.instance.request();
    if (!mounted) return;
    setState(() => _state = p);
    if (p == PushPermission.allowed) {
      showGlassToast(context, 'Phone notifications enabled.');
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _settings() => launchUrl(
    Uri.parse('app-settings:'),
    mode: LaunchMode.externalApplication,
  );

  @override
  Widget build(BuildContext context) {
    final c = QuestColors.of(context);
    final blocked = _state == PushPermission.blocked;
    return GlassPage(
      title: 'Notifications',
      plain: true,
      children: [
        QuestHero(
          tile: IconTile(Icons.notifications_none_rounded, c.green),
          title: 'Team reminders',
          subtitle: 'See when friends finish, even when LazyTax is closed.',
        ),
        const QuestText(
          'Up to 3 buzzes per challenge day. At least 2 hours apart. Never '
          'before 8 am. Nudges count too.',
        ),
        const QuestText('Your Inbox updates right away.'),
        if (blocked) ...[
          const QuestNotice(
            text:
                'Phone notifications are off. Allow notifications in your '
                'phone settings.',
          ),
          primaryButton('Open settings', _settings),
        ] else if (_state == PushPermission.allowed)
          const QuestNotice(text: 'Phone notifications are on.')
        else
          primaryButton(
            'Enable notifications',
            _state == PushPermission.unavailable ? null : _enable,
          ),
        textButton('Not now', () => Navigator.of(context).maybePop()),
      ],
    );
  }
}
