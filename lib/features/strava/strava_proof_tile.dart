import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../widgets/glass_modal.dart';

import '../../theme/glass.dart';
import '../../widgets/error_card.dart';
import '../../widgets/glass_list.dart';

import 'package:provider/provider.dart';

import '../../core/error_words.dart';
import '../../core/problem.dart';
import '../../data/proof_repository.dart';
import '../../data/strava_repository.dart';
import '../../generated/zinc/models/plugin_manifest_res.dart';
import '../../generated/zinc/models/proof_binding_res.dart';
import '../../session/session_controller.dart';
import '../subscription/upgrade_sheet.dart';
import '../subscription/tier.dart';
import '../habit/flow_widgets.dart';
import 'activity_chooser.dart';
import 'strava_settings.dart';
import 'strava_view.dart';

/// Habit editor card: complete this habit from Strava. Saves on its own (not
/// with "Save changes"). Hidden where zinc has no Strava (plugin missing or
/// the Strava routes answer 404).
///
/// [StravaProofTile.draft] is for a habit not created yet: the picked sport
/// types go to [onDraftChanged], and the editor binds them after Create.
class StravaProofTile extends StatefulWidget {
  final String? habitId;
  final List<String> draft;
  final ValueChanged<List<String>>? onDraftChanged;

  const StravaProofTile({super.key, required String this.habitId})
    : draft = const [],
      onDraftChanged = null;

  const StravaProofTile.draft({
    super.key,
    required this.draft,
    required ValueChanged<List<String>> this.onDraftChanged,
  }) : habitId = null;

  @override
  State<StravaProofTile> createState() => _StravaProofTileState();
}

enum _Phase { loading, hidden, ready, error }

class _StravaProofTileState extends State<StravaProofTile> {
  late final SessionController _session;
  late final ProofRepository _proof;
  late final StravaRepository _strava;

  _Phase _phase = _Phase.loading;
  Problem? _error;
  PluginManifestRes? _manifest;
  String? _tier;
  bool _connected = false;
  List<String> _bound = const []; // sport types; empty = not on Strava
  bool _saving = false;
  // One at a time: our own "connect first" line, or the card of a failed
  // save with the sport types it was saving.
  String? _saveError;
  Problem? _saveProblem;
  List<String> _saveTried = const [];

  @override
  void initState() {
    super.initState();
    _session = context.read<SessionController>();
    final api = _session.auth.makeApiClient();
    _proof = ProofRepository(api);
    _strava = StravaRepository(api);
    _load();
  }

  Future<void> _load() async {
    final uid = _session.userId;
    if (uid == null) return;
    setState(() {
      _phase = _Phase.loading;
      _error = null;
    });
    final pluginsCall = _proof.plugins();
    final statusCall = _strava.status(uid);
    final id = widget.habitId;
    final bindingCall = id == null
        ? Future.value(
            Ok(
              ProofBindingRes(
                habitId: '',
                pluginVersion: 0,
                pluginKey: widget.draft.isEmpty ? null : stravaPluginKey,
                settings: encodeStravaSettings(widget.draft),
              ),
            ),
          )
        : _proof.binding(uid, id);
    final tierCall = _session.subscriptions.current(uid);
    final plugins = await pluginsCall;
    final status = await statusCall;
    final binding = await bindingCall;
    final tier = await tierCall;
    if (!mounted) return;
    setState(() {
      if (tier case Ok(:final value)) _tier = value.tier;
      switch ((plugins, status, binding)) {
        case (Ok(value: final ps), Ok(value: final st), Ok(value: final b)):
          _manifest = ps.where((p) => p.key == stravaPluginKey).firstOrNull;
          _connected = st.connected;
          _bound = b.pluginKey == stravaPluginKey
              ? sportTypesFromSettings(b.settings)
              : const [];
          _phase = _manifest == null ? _Phase.hidden : _Phase.ready;
        case (_, Err(:final problem), _) when problem.status == 404:
          _phase = _Phase.hidden; // Strava is off on this landscape.
        case (Err(:final problem), _, _) ||
            (_, Err(:final problem), _) ||
            (_, _, Err(:final problem)):
          _phase = _Phase.error;
          _error = problem;
      }
    });
  }

  Future<void> _openStrava() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const StravaView()));
    if (mounted) _load();
  }

  Future<void> _openPlans() async {
    await showUpgradeSheet(
      context,
      limit: PlanLimit.strava,
      title: 'Strava proof needs a paid plan',
      message: 'Strava can tick off your runs and rides for you.',
    );
    if (mounted) _load();
  }

  Future<void> _pick() async {
    final options = sportTypesFromSchema(_manifest?.settingsSchema);
    final picked = await showGlassSheet<List<String>>(
      context,
      (_) => _SportTypeSheet(options: options, initial: _bound, onRetry: _load),
      radius: 24,
    );
    if (picked == null || !mounted) return;
    await _save(picked);
  }

  /// Binds with [sportTypes], or puts the habit back on manual when empty.
  Future<void> _save(List<String> sportTypes) async {
    final uid = _session.userId;
    if (uid == null) return;
    final habitId = widget.habitId;
    if (habitId == null) {
      widget.onDraftChanged!(sportTypes);
      setState(() => _bound = sportTypes);
      return;
    }
    setState(() {
      _saving = true;
      _saveError = null;
      _saveProblem = null;
    });
    final Result<Object?> res = sportTypes.isEmpty
        ? await _proof.unbind(uid, habitId)
        : await _proof.bind(
            uid,
            habitId,
            pluginKey: stravaPluginKey,
            settings: encodeStravaSettings(sportTypes),
          );
    if (!mounted) return;
    switch (res) {
      case Ok():
        setState(() {
          _saving = false;
          _bound = sportTypes;
        });
      case Err(:final problem):
        final tier =
            problem.code == 'tier_insufficient' ||
            problem.code == 'strava_not_allowed';
        // A 400 here is almost always "connect Strava first" (the picker
        // only offers allowed sport types), so re-read the connection.
        if (problem.status == 400 && !tier) {
          final st = await _strava.status(uid);
          if (st case Ok(:final value)) _connected = value.connected;
        }
        if (!mounted) return;
        setState(() {
          _saving = false;
          if (problem.status == 400 && !tier && !_connected) {
            _saveError = 'Connect Strava first, then choose it for this habit.';
          } else {
            _saveProblem = problem;
            _saveTried = sportTypes;
          }
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const leading = Icon(Icons.directions_run_rounded, color: stravaOrange);
    switch (_phase) {
      case _Phase.hidden:
        return const SizedBox.shrink();
      case _Phase.loading:
        return const Glass(
          child: GlassRow(
            leading: leading,
            title: 'Complete with Strava',
            subtitle: 'Loading…',
            trailing: _Spinner(),
          ),
        );
      case _Phase.error:
        return ErrorCard(
          problem: _error!,
          screen: 'strava_proof',
          doing: 'load Strava',
          thing: 'Strava',
          onRetry: _load,
        );
      case _Phase.ready:
        break;
    }

    final allowed = tierMeets(_tier, _manifest?.minTier);
    final bound = _bound.isNotEmpty;
    final String subtitle;
    final VoidCallback? onTap;
    Widget? trailing;
    if (bound) {
      subtitle =
          'Checks off when you record: '
          '${_bound.map(sportTypeLabel).join(', ')}';
      onTap = _saving ? null : _pick;
      trailing = Semantics(
        button: true,
        label: 'Stop using Strava',
        excludeSemantics: true,
        child: Pressable(
          onTap: _saving ? null : () => _save(const []),
          scale: 0.9,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Icon(
              Icons.close_rounded,
              size: 20,
              color: GlassTokens.of(context).muted,
            ),
          ),
        ),
      );
    } else if (!allowed) {
      subtitle =
          'Part of ${tierLabel(_manifest?.minTier ?? 'pro')} and Ultimate. '
          'Tap to see plans.';
      onTap = _openPlans;
    } else if (!_connected) {
      subtitle = 'Connect Strava to check this habit off from your activities';
      onTap = _openStrava;
    } else {
      subtitle = 'Off. Tap to pick the activities that count.';
      onTap = _saving ? null : _pick;
    }

    return Glass(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GlassRow(
            leading: Icon(
              allowed ? Icons.directions_run_rounded : Icons.lock_outline,
              color: stravaOrange,
            ),
            title: 'Complete with Strava',
            subtitle: subtitle,
            trailing: _saving ? const _Spinner() : trailing,
            chevron: trailing == null && !_saving,
            onTap: onTap,
          ),
          if (_saveError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(54, 0, 4, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _saveError!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                  GlassTextButton(label: 'Connect', onPressed: _openStrava),
                ],
              ),
            ),
          if (_saveProblem case final p?)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              child: ErrorCard(
                problem: p,
                screen: 'strava_proof',
                doing: 'save Strava',
                thing: 'Strava',
                onRetry: () => _save(_saveTried),
                onDismiss: () => setState(() => _saveProblem = null),
                actions: {ErrorAction.seePlans: _openPlans},
              ),
            ),
        ],
      ),
    );
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 18,
    child: CircularProgressIndicator(
      strokeWidth: 2,
      color: GlassTokens.of(context).muted,
    ),
  );
}

/// Edit's Strava sheet: the activities list with search and the count
/// pinned above it and Use Strava below. It fits its rows, up to 80% of the
/// screen and never taller than the space above the keyboard. Use Strava pops the
/// picks (in [options] order); Cancel or a swipe pops null.
class _SportTypeSheet extends StatefulWidget {
  final List<String> options;
  final List<String> initial;
  final VoidCallback onRetry;
  const _SportTypeSheet({
    required this.options,
    required this.initial,
    required this.onRetry,
  });

  @override
  State<_SportTypeSheet> createState() => _SportTypeSheetState();
}

class _SportTypeSheetState extends State<_SportTypeSheet> {
  late Set<String> _picked = {...widget.initial};

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final keyboard = mq.viewInsets.bottom;
    // The sheet's grabber takes 48 above this.
    final height =
        math.min(
          mq.size.height * 0.8,
          mq.size.height - keyboard - mq.padding.top,
        ) -
        48;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: math.max(height, 160)),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            14,
            0,
            14,
            12 + (keyboard > 0 ? 0 : mq.padding.bottom),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Activities that count',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  ChooserLink(
                    'Cancel',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Flexible(
                child: ActivityChooser(
                  expand: true,
                  options: widget.options,
                  selected: _picked,
                  onRetry: () {
                    Navigator.of(context).pop();
                    widget.onRetry();
                  },
                  onChanged: (picked) => setState(() => _picked = picked),
                  // Lets the keyboard go without clearing the search.
                  action: keyboard > 0
                      ? ChooserLink(
                          'Hide keys',
                          onTap: () =>
                              FocusManager.instance.primaryFocus?.unfocus(),
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 8),
              GlassButton(
                label: 'Use Strava',
                onPressed: _picked.isEmpty
                    ? null
                    : () => Navigator.of(context).pop([
                        for (final t in widget.options)
                          if (_picked.contains(t)) t,
                      ]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
