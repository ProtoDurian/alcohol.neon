import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../auth/auth_service.dart';
import '../../auth/mail_apps.dart';
import '../../theme/glass.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_modal.dart';
import '../../widgets/glass_page.dart';
import '../../widgets/paper_button.dart';
import 'provider_buttons.dart';

/// "Already have an account?" on an email sign-in's username screen:
/// Apple (iPhone), Google, "I used Apple" (Android) or another email.
Future<void> showFindAccountSheet(
  BuildContext context,
  UsernamePrompt prompt,
) => showGlassSheet<void>(context, (_) => _FindAccount(prompt));

/// "Find your Apple email" (Android): how to look up a hidden Apple email.
/// [typeIt] runs after "Type that email" closes the sheet.
Future<void> showAppleEmailSheet(
  BuildContext context, {
  required VoidCallback typeIt,
}) => showGlassSheet<void>(context, (_) => _AppleEmail(typeIt: typeIt));

/// "Open email app" with more than one mail app on an iPhone.
Future<void> showMailAppSheet(BuildContext context, List<MailApp> apps) =>
    showGlassSheet<void>(
      context,
      (sheet) => _SheetBody(
        children: [
          const _SheetTitle('Choose your email app'),
          for (final app in apps) ...[
            const SizedBox(height: 16),
            PaperButton(
              label: app.name,
              kind: PaperButtonKind.secondary,
              onPressed: () {
                Navigator.of(sheet).pop();
                unawaited(MailApps.current.open(app));
              },
            ),
          ],
        ],
      ),
    );

class _SheetBody extends StatelessWidget {
  final List<Widget> children;
  const _SheetBody({required this.children});

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(
      24,
      0,
      24,
      MediaQuery.paddingOf(context).bottom + 6,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}

class _SheetTitle extends StatelessWidget {
  final String text;
  const _SheetTitle(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.4,
          height: 1.2,
        ),
      ),
    ),
  );
}

TextStyle _subStyle(BuildContext context) => TextStyle(
  fontSize: 16,
  height: 1.5,
  letterSpacing: -0.2,
  color: GlassTokens.of(context).muted,
);

/// A centred text button, 44 high: "Use another email", "Get help".
class _Link extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _Link(this.label, this.onTap);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Center(
      child: GlassTextButton(label: label, onPressed: onTap),
    ),
  );
}

class _FindAccount extends StatefulWidget {
  final UsernamePrompt prompt;
  const _FindAccount(this.prompt);

  @override
  State<_FindAccount> createState() => _FindAccountState();
}

class _FindAccountState extends State<_FindAccount> {
  /// "I used Apple": the Apple email sheet takes this one's place.
  bool _apple = false;

  void _switch(SignInMethod method) {
    final auth = context.read<AuthService>();
    Navigator.of(context).pop();
    unawaited(auth.switchTo(method));
  }

  @override
  Widget build(BuildContext context) {
    final prompt = widget.prompt;
    if (_apple) {
      return _AppleEmail(typeIt: () => prompt.anotherEmail?.call(hint: true));
    }
    final ios = isCupertino(context);
    return _SheetBody(
      children: [
        const _SheetTitle('Find your account'),
        Text('How did you join LazyTax?', style: _subStyle(context)),
        const SizedBox(height: 20),
        if (ios) ...[
          AppleSignInButton(onPressed: () => _switch(SignInMethod.apple)),
          const SizedBox(height: 16),
        ],
        if (context.read<AuthService>().offersGoogle)
          GoogleSignInButton(onPressed: () => _switch(SignInMethod.google)),
        if (!ios) ...[
          const SizedBox(height: 16),
          PaperButton(
            label: 'I used Apple',
            kind: PaperButtonKind.secondary,
            onPressed: () => setState(() => _apple = true),
          ),
        ],
        _Link('Use another email', () {
          Navigator.of(context).pop();
          prompt.anotherEmail?.call();
        }),
      ],
    );
  }
}

class _AppleEmail extends StatefulWidget {
  final VoidCallback typeIt;
  const _AppleEmail({required this.typeIt});

  @override
  State<_AppleEmail> createState() => _AppleEmailState();
}

class _AppleEmailState extends State<_AppleEmail> {
  /// "Get help" found no mail app: show the address to copy.
  bool _write = false;
  bool _copied = false;
  Timer? _copiedTimer;

  @override
  void dispose() {
    _copiedTimer?.cancel();
    super.dispose();
  }

  Future<void> _help() async {
    final opened = await MailApps.current.writeForHelp();
    if (!opened && mounted) setState(() => _write = true);
  }

  Future<void> _copy() async {
    await Clipboard.setData(const ClipboardData(text: MailApps.support));
    _copiedTimer?.cancel();
    setState(() => _copied = true);
    _copiedTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = GlassTokens.of(context);
    final sub = _subStyle(context);
    if (_write) {
      return _SheetBody(
        children: [
          const _SheetTitle('Email us'),
          Text('We couldn’t find a mail app. Write to us at:', style: sub),
          const SizedBox(height: 18),
          Container(
            height: 60,
            padding: const EdgeInsets.symmetric(horizontal: 17),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: theme.brightness == Brightness.dark
                  ? const Color(0xB81C1C1E)
                  : const Color(0xC7FFFFFF),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: theme.brightness == Brightness.dark
                    ? const Color(0x20FFFFFF)
                    : const Color(0x243C3C43),
              ),
            ),
            child: const SelectableText(
              MailApps.support,
              maxLines: 1,
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 16),
          Semantics(
            liveRegion: true,
            child: PaperButton(
              label: _copied ? 'Copied' : 'Copy email',
              onPressed: _copy,
            ),
          ),
        ],
      );
    }
    final dark = theme.brightness == Brightness.dark;
    final note = dark ? const Color(0x99215078) : const Color(0x66B3E3FF);
    final step = TextStyle(
      fontSize: 16,
      height: 1.4,
      letterSpacing: -0.2,
      color: theme.colorScheme.onSurface,
    );
    const b = TextStyle(fontWeight: FontWeight.w600);
    Widget item(int n, List<TextSpan> words) => Padding(
      padding: EdgeInsets.only(top: n == 1 ? 0 : 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: note,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Text(
              '$n',
              style: step.copyWith(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text.rich(TextSpan(children: words), style: step),
            ),
          ),
        ],
      ),
    );
    final apple = Uri.parse('https://account.apple.com');
    return _SheetBody(
      children: [
        const _SheetTitle('Find your Apple email'),
        Text('Apple may have hidden your real email.', style: sub),
        const SizedBox(height: 18),
        item(1, const [
          TextSpan(text: 'On your iPhone, open '),
          TextSpan(text: 'Settings', style: b),
          TextSpan(text: '.'),
        ]),
        item(2, const [
          TextSpan(text: 'Tap your name. Then tap '),
          TextSpan(text: 'Sign in with Apple', style: b),
          TextSpan(text: '.'),
        ]),
        item(3, const [
          TextSpan(text: 'Tap '),
          TextSpan(text: 'LazyTax', style: b),
          TextSpan(text: '. Copy the email.'),
        ]),
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerLeft,
          child: Semantics(
            link: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => unawaited(
                launchUrl(
                  apple,
                  mode: LaunchMode.externalApplication,
                ).then((_) {}, onError: (_) {}),
              ),
              child: Text.rich(
                TextSpan(
                  text: 'No iPhone? Look on ',
                  children: [
                    TextSpan(
                      text: 'account.apple.com',
                      style: TextStyle(
                        color: t.accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                style: sub,
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        PaperButton(
          label: 'Type that email',
          onPressed: () {
            Navigator.of(context).pop();
            widget.typeIt();
          },
        ),
        _Link('Get help', _help),
      ],
    );
  }
}
