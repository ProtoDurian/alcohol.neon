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
        wisp: WispPose.puzzled,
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
