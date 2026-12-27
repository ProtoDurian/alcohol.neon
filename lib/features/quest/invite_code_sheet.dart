import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'quest_glyph.dart';
import 'quest_scaffold.dart';
import 'quest_style.dart';

final _code = RegExp(r'^[A-Za-z0-9]{6,32}$');

/// The invite code in a pasted link (t.lazytax.club/c/CODE) or a typed code.
/// Null when it holds neither.
String? inviteCodeFrom(String text) {
  final t = text.trim();
  final link = RegExp(r'/c/([A-Za-z0-9]{6,32})').firstMatch(t);
  if (link != null) return link.group(1);
  return _code.hasMatch(t) ? t : null;
}

/// "I have an invite": paste the link or type the code. Pops the code.
Future<String?> showInviteCodeSheet(BuildContext context) {
  final field = TextEditingController();
  return showQuestSheet<String>(
    context,
    title: 'I have an invite',
    children: (ctx) {
      final k = QuestInk.of(ctx);
      final ring = OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: BorderSide(color: k.acc, width: 2),
      );
      return [
        const SizedBox(height: 16),
        StatefulBuilder(
          builder: (ctx, set) {
            final code = inviteCodeFrom(field.text);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                QuestButton(
                  'Paste my invite',
                  icon: Icons.content_paste_rounded,
                  secondary: true,
                  onPressed: () async {
                    final clip = await Clipboard.getData(Clipboard.kTextPlain);
                    final c = inviteCodeFrom(clip?.text ?? '');
                    if (c != null && ctx.mounted) Navigator.of(ctx).pop(c);
                    if (c == null) set(() => field.text = clip?.text ?? '');
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: field,
                  autocorrect: false,
                  onChanged: (_) => set(() {}),
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: k.ink,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Type the code',
                    filled: true,
                    fillColor: k.glass,
                    border: ring,
                    enabledBorder: ring,
                    focusedBorder: ring,
                    suffixIcon: const Padding(
                      padding: EdgeInsets.all(12),
                      child: QuestGlyph(QuestGlyphKind.link, size: 20),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                QuestButton(
                  'Join',
                  onPressed: code == null
                      ? null
                      : () => Navigator.of(ctx).pop(code),
                ),
              ],
            );
          },
        ),
      ];
    },
  );
}
