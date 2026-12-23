import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../auth/auth_service.dart';
import '../../auth/native/native_sign_in.dart';
import '../../auth/native/username_rules.dart';
import '../../theme/glass.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_page.dart';
import '../../widgets/wisp.dart';
import '../habit/flow_widgets.dart';
import 'find_account_sheets.dart';

/// "Choose a username": a new user's first Apple or Google sign-in stops
/// here until a name is saved. The field starts blank (or with this
/// account's last draft) and keeps the keyboard up; Continue works only for
/// a valid name; "Use another account" goes back without saving. Email
/// sign-ins get "Already have an account?" instead, which opens "Find your
/// account". Wisp cheers once, then daydreams.
class UsernameView extends StatefulWidget {
  final UsernamePrompt prompt;
  const UsernameView({super.key, required this.prompt});

  @override
  State<UsernameView> createState() => _UsernameViewState();
}

class _UsernameViewState extends State<UsernameView> {
  late final _name = TextEditingController(text: widget.prompt.draft);
  bool _saving = false;
  WispClip _clip = WispClip.cheer;

  /// The last save's answer, until the name changes.
  UsernameSave? _answer;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String? get _error {
    final rule = usernameProblem(_name.text);
    if (rule != null) return rule;
    return switch (_answer) {
      UsernameSave.taken => 'That name is taken. Try another.',
      UsernameSave.invalid => 'Use letters, numbers or _ only.',
      UsernameSave.offline => 'Check your connection and try again.',
      _ => null,
    };
  }

  /// Off while saving, for a name that breaks the rules, and for a name
  /// Logto refused until it changes; on after an offline save, to retry.
  bool get _canSave =>
      !_saving &&
      isValidUsername(_name.text) &&
      _answer != UsernameSave.taken &&
      _answer != UsernameSave.invalid;

  void _changed(String text) {
    widget.prompt.keepDraft(text);
    setState(() => _answer = null);
  }

  Future<void> _save() async {
    if (!_canSave) return;
    setState(() => _saving = true);
    final answer = await widget.prompt.save(_name.text);
    if (!mounted) return;
    // Saved: stay busy while the sign-in finishes and the app moves on.
    if (answer == UsernameSave.saved) return;
    setState(() {
      _saving = false;
      _answer = answer;
    });
    final error = _error;
    if (error != null) _announce(error);
  }

  void _announce(String message) => unawaited(
    SemanticsService.sendAnnouncement(
      View.of(context),
      message,
      TextDirection.ltr,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = FlowInk.of(context);
    final error = _error;
    final ios = isCupertino(context);
    final prompt = widget.prompt;
    return AmbientBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const GuidedTitle('Choose a username'),
                    Text(
                      'Friends can find you by this name.',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: GlassTokens.of(context).muted,
                      ),
                    ),
                    const SizedBox(height: 20),
                    // One node for screen readers: the field, its rules and
                    // its error.
                    MergeSemantics(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          GuidedField(
                            controller: _name,
                            hint: 'Username',
                            label: 'Username',
                            autofocus: true,
                            autocorrect: false,
                            error: error != null,
                            action: TextInputAction.done,
                            onChanged: _changed,
                            onSubmitted: (_) => _save(),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
                            child: Text(
                              '3–20 letters (A–Z, a–z), numbers or _.\n'
                              'Don’t start with a number.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: ink.muted,
                              ),
                            ),
                          ),
                          if (error != null)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
                              child: Text(
                                error,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.error,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    GlassButton(
                      label: _answer == UsernameSave.offline
                          ? 'Try again'
                          : 'Continue',
                      busy: _saving,
                      onPressed: _canSave ? _save : null,
                    ),
                    const SizedBox(height: 6),
                    Center(
                      child: prompt.anotherEmail == null
                          ? GlassTextButton(
                              label: 'Use another account',
                              onPressed: _saving ? null : prompt.cancel,
                            )
                          : GlassTextButton(
                              label: 'Already have an account?',
                              onPressed: _saving
                                  ? null
                                  : () {
                                      FocusScope.of(context).unfocus();
                                      showFindAccountSheet(context, prompt);
                                    },
                            ),
                    ),
                  ],
                ),
              ),
              Positioned(
                right: ios ? 0 : 4,
                top: ios ? 16 : -2,
                width: ios ? 118 : 136,
                child: Wisp(
                  _clip,
                  semanticLabel: null,
                  onLoop: _clip == WispClip.cheer
                      ? () => setState(() => _clip = WispClip.daydream)
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
