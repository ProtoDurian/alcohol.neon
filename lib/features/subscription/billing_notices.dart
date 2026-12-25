import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../../widgets/paper_button.dart';
import 'billing_pages.dart';
import 'billing_status.dart';
import 'billing_widgets.dart';
import 'keep_habits_view.dart';
import 'subscription_controller.dart';
import 'subscription_view.dart';
import 'tier.dart';

/// What Today already showed, saved to an app-private JSON file: the day
/// the failed-payment card was closed, and the plan change the keep-habits
/// sheet was shown for.
class BillingNoticeMemory {
  BillingNoticeMemory({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationSupportDirectory;

  static final instance = BillingNoticeMemory();

  final Future<Directory> Function() _directory;
  Map<String, Object?> _m = {};
  bool _loaded = false;

  Future<File> _file() async =>
      File('${(await _directory()).path}/billing_notices.json');

  Future<void> _load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final f = await _file();
      if (await f.exists()) {
        _m = jsonDecode(await f.readAsString()) as Map<String, Object?>;
      }
    } catch (_) {
      _m = {};
    }
  }

  Future<void> _save() async {
    try {
      await (await _file()).writeAsString(jsonEncode(_m));
    } catch (_) {
      // Showing a notice twice is harmless.
    }
  }

  /// Drops what was read, so the next call reads the file again.
  @visibleForTesting
  void forget() {
    _m = {};
    _loaded = false;
  }

  static String _today() => DateTime.now().toIso8601String().substring(0, 10);

  Future<bool> paymentCardClosedToday() async {
    await _load();
    return _m['payment'] == _today();
  }

  Future<void> closePaymentCard() async {
    _m['payment'] = _today();
    await _save();
  }

  /// True the first time for [key], then false.
  Future<bool> firstKeepNotice(String key) async {
    await _load();
    if (_m['keep'] == key) return false;
    _m['keep'] = key;
    await _save();
    return true;
  }

  // Wisp's plan note, per user: the day the upgrade note first showed, the
  // day it was closed, how often "Not now" was tapped, and the plan the
  // thank-you showed for and was closed for.
  Map<String, Object?> _hint(String user) =>
      ((_m['hint'] ??= <String, Object?>{}) as Map).putIfAbsent(
            user,
            () => <String, Object?>{},
          )
          as Map<String, Object?>;

  /// Whether the Free plan's upgrade note may show today: "Not now" tapped
  /// fewer than 2 times, not closed today, and first shown today or at
  /// least 30 days ago. Showing it saves today as its day.
  Future<bool> upgradeNote(String user, DateTime today) async {
    await _load();
    final h = _hint(user), day = _day(today);
    final shown = DateTime.tryParse(h['upgradeOn'] as String? ?? '');
    final due =
        ((h['notNow'] as num?) ?? 0) < 2 &&
        h['closedOn'] != day &&
        (shown == null ||
            h['upgradeOn'] == day ||
            DateUtils.dateOnly(today).difference(shown).inDays >= 30);
    if (due && h['upgradeOn'] != day) {
      h['upgradeOn'] = day;
      await _save();
    }
    return due;
  }

  /// "Not now" on the upgrade note: gone for today; the second time, for
  /// good.
  Future<void> upgradeNotNow(String user, DateTime today) async {
    await _load();
    final h = _hint(user);
    h['notNow'] = ((h['notNow'] as num?) ?? 0) + 1;
    h['closedOn'] = _day(today);
    await _save();
  }

  /// Whether the thank-you for [tier] may show: until OK is tapped, on the
  /// day it first showed only.
  Future<bool> thanksNote(String user, String tier, DateTime today) async {
    await _load();
    final h = _hint(user), day = _day(today);
    if (h['thanksOk'] == tier) return false;
    if (h['thanks'] == tier) return h['thanksOn'] == day;
    h['thanks'] = tier;
    h['thanksOn'] = day;
    await _save();
    return true;
  }

  Future<void> thanksOk(String user, String tier) async {
    await _load();
    _hint(user)['thanksOk'] = tier;
    await _save();
  }

  static String _day(DateTime d) => d.toIso8601String().substring(0, 10);
}

/// Today's billing notices: "Payment failed" while the plan still works
/// (once a day, screen 8.1), and the keep-habits sheet the first time a
/// smaller plan is coming with too many habits (screen 7.1).
class BillingNotices extends StatefulWidget {
  /// Test seam: when provided, checks this controller instead of the
  /// session's, every time.
  @visibleForTesting
  final SubscriptionController? controller;

  const BillingNotices({super.key, this.controller});

  /// Checks once per app launch; Today rebuilds often.
  static bool _checked = false;

  @override
  State<BillingNotices> createState() => _BillingNoticesState();
}

class _BillingNoticesState extends State<BillingNotices> {
  static SubscriptionController? _c;
  static bool _show = false;

  @override
  void initState() {
    super.initState();
    if (widget.controller != null || !BillingNotices._checked) {
      BillingNotices._checked = true;
      _check();
    }
  }

  Future<void> _check() async {
    final c = widget.controller ?? subscriptionControllerFor(context);
    if (c == null) return;
    await c.loadStatus();
    _c = c;
    final s = c.status;
    if (s == null) return;
    final memory = BillingNoticeMemory.instance;
    if (s.state == BillingState.grace &&
        !await memory.paymentCardClosedToday()) {
      if (mounted) setState(() => _show = true);
    }
    final day = s.accessEndsAt ?? s.renewsAt;
    if (c.habitsOver > 0 &&
        await memory.firstKeepNotice('${c.comingTier}@$day') &&
        mounted) {
      await showKeepHabitsNotice(context, c);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final s = c?.status;
    if (!_show || c == null || s == null) return const SizedBox.shrink();
    final until = s.graceEndsAt ?? s.accessEndsAt;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: StatusCard(
        warn: true,
        title: 'Payment failed',
        body:
            'You have ${tierLabel(s.planTier ?? s.tier)}'
            '${until == null ? '' : ' until ${dayMonth(until)}'}.',
        onClose: () {
          BillingNoticeMemory.instance.closePaymentCard();
          setState(() => _show = false);
        },
        action: PaperButton(
          label: 'Fix payment',
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const SubscriptionView()),
          ),
        ),
      ),
    );
  }
}
