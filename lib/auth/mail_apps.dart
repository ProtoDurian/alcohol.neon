import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// A mail app the phone has, for "Open email app".
class MailApp {
  final String name;
  final Uri open;
  const MailApp(this.name, this.open);
}

/// The phone's mail apps: open one to read a code, or write to support.
///
/// iPhone asks for each app's link (listed in Info.plist
/// LSApplicationQueriesSchemes). Android asks for the phone's mail app
/// (AndroidManifest `<queries>` CATEGORY_APP_EMAIL) on `neon/settings`.
class MailApps {
  const MailApps();

  /// The one the screens use; tests swap in their own.
  static MailApps current = const MailApps();

  static const support = 'support@lazytax.club';

  static const _channel = MethodChannel('neon/settings');

  /// iPhone mail apps, in the order the "Choose your email app" list shows.
  static final iosApps = [
    MailApp('Mail', Uri.parse('message://')),
    MailApp('Gmail', Uri.parse('googlegmail://')),
    MailApp('Outlook', Uri.parse('ms-outlook://')),
    MailApp('Yahoo Mail', Uri.parse('ymail://')),
    MailApp('Spark', Uri.parse('readdle-spark://')),
  ];

  /// The mail apps to offer; empty hides "Open email app". On Android the
  /// one entry opens the phone's mail app, or its own list of them.
  Future<List<MailApp>> find() async {
    try {
      if (Platform.isAndroid) {
        final has = await _channel.invokeMethod<bool>('hasMailApp') ?? false;
        return has ? [MailApp('Mail', Uri())] : const [];
      }
      final found = <MailApp>[];
      for (final app in iosApps) {
        if (await canLaunchUrl(app.open)) found.add(app);
      }
      return found;
    } catch (_) {
      return const [];
    }
  }

  /// Opens [app]; false when it did not open.
  Future<bool> open(MailApp app) async {
    try {
      if (Platform.isAndroid) {
        return await _channel.invokeMethod<bool>('openMailApp') ?? false;
      }
      return await launchUrl(app.open, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  /// "Get help": a new email to support; false when no mail app opened.
  Future<bool> writeForHelp() async {
    // Spaces as %20: Uri(queryParameters:) writes +, which some mail apps
    // show in the subject.
    final subject = Uri.encodeComponent('Can’t find my Apple account');
    try {
      return await launchUrl(
        Uri.parse('mailto:$support?subject=$subject'),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      return false;
    }
  }
}
