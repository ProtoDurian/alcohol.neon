import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/problem.dart';
import '../../data/nfc_tag_repository.dart';
import '../../session/session_controller.dart';
import '../../theme/glass.dart';
import '../../widgets/error_card.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_page.dart';
import 'habit_schedule.dart';

/// Landing screen for a tag tap (plan Flow 2): resolve the tag, then either
/// complete the habit or explain today's state. Repeat taps are idempotent —
/// "already done" is a friendly state, never an error.
class TapCompleteView extends StatefulWidget {
  final String tagId;
  const TapCompleteView({super.key, required this.tagId});

  @override
  State<TapCompleteView> createState() => _TapCompleteViewState();
}

enum _Phase { working, done, alreadyDone, notScheduled, otherStatus, error }

class _TapCompleteViewState extends State<TapCompleteView> {
  _Phase _phase = _Phase.working;
  String? _habitName;
  String? _statusLabel;
  Problem? _problem;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _run();
    });
  }

  Future<void> _run() async {
    setState(() {
      _phase = _Phase.working;
      _problem = null;
    });

    final session = context.read<SessionController>();
    final uid = session.userId;
    if (uid == null) {
      // Shouldn't happen inside the authed shell — but never leave a spinner.
      setState(() {
        _phase = _Phase.error;
        _problem = Problem.unauthenticated;
      });
      return;
    }

    final resolved = await session.nfcTags.resolve(uid, widget.tagId);
    if (!mounted) return;

    final NfcTagResolutionRes resolution;
    switch (resolved) {
      case Ok(:final value):
        resolution = value;
      case Err(:final problem):
        // A 404: the tag isn't linked to any of your habits.
        setState(() {
          _phase = _Phase.error;
          _problem = problem;
        });
        return;
    }

    final version = resolution.habitVersion;
    setState(() => _habitName = version.task);

    // Something already happened today → report it, don't double-act.
    final today = resolution.todayExecution;
    if (today != null) {
      setState(() {
        switch (today.status) {
          case 'succeeded':
            _phase = _Phase.alreadyDone;
          case 'skip':
            _phase = _Phase.otherStatus;
            _statusLabel = 'Skipped today. No action needed.';
          case 'vacation':
            _phase = _Phase.otherStatus;
            _statusLabel = "You're on vacation. The habit is paused.";
          case 'frozen':
            _phase = _Phase.otherStatus;
            _statusLabel = 'A freeze already covered today.';
          default:
            _phase = _Phase.otherStatus;
            _statusLabel = 'Today is already settled (${today.status}).';
        }
      });
      return;
    }

    // Not on today's schedule → friendly status instead of a rogue completion.
    // "Today" is the server-resolved date in the habit's timezone — the device
    // clock may sit on a different calendar day (travel, around midnight).
    final days = version.daysOfWeek ?? const [];
    if (!scheduledOnDate(days, resolution.today)) {
      setState(() => _phase = _Phase.notScheduled);
      return;
    }

    final completed = await session.executions.complete(uid, version.id);
    if (!mounted) return;
    switch (completed) {
      case Ok():
        setState(() => _phase = _Phase.done);
      case Err(:final problem):
        // A racing double-tap can land here (409/conflict) — treat as done.
        if (problem.status == 409) {
          setState(() => _phase = _Phase.alreadyDone);
        } else if (await _tickedToday(uid)) {
          // This tap's tick landed despite the error: the normal result.
          if (!mounted) return;
          setState(() => _phase = _Phase.done);
        } else if (mounted) {
          setState(() {
            _phase = _Phase.error;
            _problem = problem;
          });
        }
    }
  }

  /// After a failed tick: it may have landed, so look again.
  Future<bool> _tickedToday(String uid) async {
    final again = await context.read<SessionController>().nfcTags.resolve(
      uid,
      widget.tagId,
    );
    if (again case Ok(:final value)) {
      return value.todayExecution?.status == 'succeeded';
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    if (_phase == _Phase.error) {
      return GlassPage(
        title: 'NFC tag',
        children: [
          ErrorPage(
            problem: _problem!,
            screen: 'tap_complete',
            doing: _habitName == null ? 'check the tag' : 'tick $_habitName',
            thing: 'tag',
            onRetry: _run,
          ),
        ],
      );
    }
    final t = GlassTokens.of(context);
    final name = _habitName ?? 'your habit';

    final (
      IconData icon,
      Color? tint,
      String title,
      String? body,
    ) = switch (_phase) {
      _Phase.working => (
        Icons.nfc_rounded,
        t.accent,
        'Checking your tag…',
        null,
      ),
      _Phase.done => (
        Icons.check_rounded,
        t.accent,
        'Done!',
        '"$name" is completed for today. See you tomorrow 👋',
      ),
      _Phase.alreadyDone => (
        Icons.thumb_up_rounded,
        t.accent,
        'Already done today',
        '"$name" was already completed. Nothing more to do.',
      ),
      _Phase.notScheduled => (
        Icons.event_available_rounded,
        null,
        'Rest day',
        '"$name" isn\'t scheduled today. Enjoy the break!',
      ),
      _Phase.otherStatus => (
        Icons.info_outline_rounded,
        null,
        'Nothing to do',
        _statusLabel,
      ),
      _Phase.error => throw StateError('shown by ErrorPage'),
    };

    return GlassPage(
      title: 'NFC tag',
      children: [
        const SizedBox(height: 16),
        GlassMessage(
          icon: icon,
          tint: tint,
          visual: _phase == _Phase.working
              ? SizedBox.square(
                  dimension: 30,
                  child: CircularProgressIndicator(
                    strokeWidth: 3,
                    color: t.accent,
                  ),
                )
              : null,
          title: title,
          body: body,
          actions: [
            if (_phase != _Phase.working)
              GlassButton(
                label: 'Back to dashboard',
                onPressed: () => Navigator.of(context).pop(),
              ),
          ],
        ),
      ],
    );
  }
}
