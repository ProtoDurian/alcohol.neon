import 'package:flutter/material.dart';

import '../../core/problem.dart';
import '../../data/friend_repository.dart';
import '../../data/friend_stake_repository.dart';
import '../../theme/glass.dart';
import '../../widgets/glass_list.dart';
import '../../widgets/glass_modal.dart';
import '../habit/flow_widgets.dart';
import 'friends_view.dart';

/// The "tell these friends if I miss" summary for Stake, Review and Edit:
/// None, Tell Sam, Tell Sam and 1 more, Tell Sam and 2 more, then Tell 4
/// friends and up. Names keep the order given.
String friendsSummary(List<String> usernames) => switch (usernames.length) {
  0 => 'None',
  1 => 'Tell ${usernames.first}',
  2 || 3 => 'Tell ${usernames.first} and ${usernames.length - 1} more',
  final n => 'Tell $n friends',
};

/// The Friends picker in a glass sheet, for Edit: up to
/// [FriendStakeRepository.maxWatchers] of [load]'s friends, starting from
/// the ids in [initial]. Returns the picked friends (empty turns it off), or
/// null when cancelled or dismissed.
Future<List<FriendRes>?> pickFriendWatchers(
  BuildContext context, {
  required Future<Result<List<FriendRes>>> Function() load,
  required Set<String> initial,
}) => showGlassSheet<List<FriendRes>>(
  context,
  (ctx) => SafeArea(
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(ctx).height * 0.85,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
        child: FriendPicker(
          load: load,
          initial: initial,
          onDone: (picked) => Navigator.of(ctx).pop(picked),
          onCancel: () => Navigator.of(ctx).pop(),
          onInvite: () {
            final navigator = Navigator.of(ctx)..pop();
            navigator.push(
              MaterialPageRoute<void>(builder: (_) => const FriendsView()),
            );
          },
        ),
      ),
    ),
  ),
);

/// The one Friends picker, for New habit's panel and Edit's sheet: who gets
/// a message if the habit is missed. Plain content with no background or
/// outer padding; the list scrolls inside a bounded height while the line,
/// count, search and tools stay put.
class FriendPicker extends StatefulWidget {
  const FriendPicker({
    super.key,
    required this.load,
    required this.initial,
    required this.onDone,
    required this.onCancel,
    this.onInvite,
  });

  final Future<Result<List<FriendRes>>> Function() load;

  /// The userIds already picked.
  final Set<String> initial;

  /// The full picked list; [] turns it off (also used by Remove).
  final ValueChanged<List<FriendRes>> onDone;
  final VoidCallback onCancel;

  /// The empty state's Invite.
  final VoidCallback? onInvite;

  @override
  State<FriendPicker> createState() => _FriendPickerState();
}

class _FriendPickerState extends State<FriendPicker> {
  static const _max = FriendStakeRepository.maxWatchers;

  /// Picked userIds in the order they were picked.
  late List<String> _picked = [...widget.initial];
  Result<List<FriendRes>>? _friends;
  final _search = TextEditingController();
  bool _onlyPicked = false;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _fetch() async {
    setState(() => _friends = null);
    final res = await widget.load();
    if (!mounted) return;
    setState(() {
      _friends = res;
      // A pick of someone who is no longer a friend can't be told.
      if (res case Ok(:final value)) {
        final ids = {for (final f in value) f.userId};
        _picked = [..._picked.where(ids.contains)];
      }
    });
  }

  /// The rows in view: the search and the Selected shortlist applied.
  List<FriendRes> _rows(List<FriendRes> all) {
    final q = _search.text.trim().toLowerCase();
    return [
      for (final f in all)
        if ((!_onlyPicked || _picked.contains(f.userId)) &&
            f.username.toLowerCase().contains(q))
          f,
    ];
  }

  void _toggle(String id) => setState(() {
    if (_picked.contains(id)) {
      _picked.remove(id);
    } else if (_picked.length < _max) {
      _picked.add(id);
    }
  });

  void _done(List<FriendRes> all) {
    final byId = {for (final f in all) f.userId: f};
    widget.onDone([for (final id in _picked) ?byId[id]]);
  }

  @override
  Widget build(BuildContext context) {
    final ink = FlowInk.of(context);
    final friends = _friends;
    final all = switch (friends) {
      Ok(:final value) => value,
      _ => const <FriendRes>[],
    };
    final hasList = all.isNotEmpty;
    final rows = _rows(all);
    final count = _picked.length;
    final full = count >= _max;
    final extra = rows.where((f) => !_picked.contains(f.userId)).length;
    final searching = _search.text.trim().isNotEmpty;
    final small = TextStyle(fontSize: 13, height: 1.35, color: ink.muted);

    final top = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Picked friends get a message if you miss this habit.',
          style: small,
        ),
        if (hasList) ...[
          const SizedBox(height: 6),
          Semantics(
            liveRegion: true,
            child: Text(
              '$count of $_max selected',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: ink.accent,
              ),
            ),
          ),
          const SizedBox(height: 10),
          ChooserSearch(
            controller: _search,
            hint: 'Search friends',
            onChanged: (_) => setState(() {}),
          ),
          Row(
            children: [
              ChooserLink(
                _onlyPicked ? 'All friends' : 'Selected',
                onTap: () => setState(() {
                  _onlyPicked = !_onlyPicked;
                  _search.clear();
                }),
              ),
              const SizedBox(width: 16),
              // Wraps under large text instead of overflowing.
              Expanded(
                child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 16,
                  children: [
                    if (extra > 0 && extra + count <= _max)
                      ChooserLink(
                        searching ? 'Select results' : 'Select all',
                        onTap: () => setState(() {
                          for (final f in rows) {
                            if (!_picked.contains(f.userId)) {
                              _picked.add(f.userId);
                            }
                          }
                        }),
                      ),
                    if (count > 0)
                      ChooserLink(
                        'Clear all',
                        onTap: () => setState(() {
                          _picked = [];
                          _onlyPicked = false;
                        }),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (full || extra + count > _max)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  full
                      ? '$_max is the limit. Deselect someone to add another.'
                      : 'Pick up to $_max. Search to select a smaller group.',
                  style: small,
                ),
              ),
            ),
        ],
      ],
    );

    final Widget body = switch (friends) {
      null => Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: ink.muted),
          ),
        ),
      ),
      Err(:final problem) => GlassBanner(
        icon: Icons.error_outline_rounded,
        title: problem.displayMessage,
        error: true,
        action: GlassTextButton(label: 'Retry', onPressed: _fetch),
      ),
      Ok(:final value) when value.isEmpty => _Block(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Add friends first',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text('Only friends can be told.', style: small),
                  ],
                ),
              ),
              if (widget.onInvite != null)
                PanelTextButton('Invite', onTap: widget.onInvite),
            ],
          ),
        ),
      ),
      Ok() when rows.isEmpty => Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text('No matches.', textAlign: TextAlign.center, style: small),
      ),
      Ok() => _Block(
        child: ListView.separated(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          itemCount: rows.length,
          separatorBuilder: (_, _) => Padding(
            padding: const EdgeInsets.only(left: 62),
            child: Divider(height: 1, thickness: 1, color: ink.line),
          ),
          itemBuilder: (_, i) {
            final f = rows[i];
            final on = _picked.contains(f.userId);
            return _PersonRow(
              friend: f,
              on: on,
              onTap: !on && full ? null : () => _toggle(f.userId),
            );
          },
        ),
      ),
    };

    return PanelFrame(
      title: 'Friends',
      onCancel: widget.onCancel,
      top: top,
      scroll: false,
      onDone: friends is Ok && (count > 0 || widget.initial.isNotEmpty)
          ? () => _done(all)
          : null,
      removeLabel: widget.initial.isEmpty ? null : 'Remove friends from habit',
      onRemove: () => widget.onDone(const []),
      child: body,
    );
  }
}

/// The glass block the rows sit in.
class _Block extends StatelessWidget {
  final Widget child;
  const _Block({required this.child});

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(17),
    child: ColoredBox(color: FlowInk.of(context).glass, child: child),
  );
}

/// One friend: avatar, name and a round check. Disabled (null [onTap])
/// once the cap is reached and this friend isn't picked.
class _PersonRow extends StatelessWidget {
  final FriendRes friend;
  final bool on;
  final VoidCallback? onTap;
  const _PersonRow({required this.friend, required this.on, this.onTap});

  @override
  Widget build(BuildContext context) {
    final ink = FlowInk.of(context);
    return Semantics(
      checked: on,
      enabled: onTap != null,
      label: friend.username,
      excludeSemantics: true,
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? 0.45 : 1,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 58),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                FriendAvatar(friend.username, size: 38),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    friend.username,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                AnimatedContainer(
                  duration: GlassMotion.of(context, GlassMotion.fast),
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: on ? ink.accent : null,
                    border: on ? null : Border.all(color: ink.muted, width: 2),
                  ),
                  child: on
                      ? Icon(Icons.check_rounded, size: 17, color: ink.onAccent)
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
