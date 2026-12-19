import 'package:flutter/material.dart';

import '../../widgets/glass_list.dart';
import 'flow_widgets.dart';
import 'habit_draft.dart';

/// Where the wheels start when there is no time yet: 7:00.
const _initialTime = TimeOfDay(hour: 7, minute: 0);

/// Habit time: wheels for hour, minute and (on a 12-hour phone) AM or PM.
/// Done applies the wheels, Anytime clears the time, Cancel changes
/// nothing. Plain content: the host gives it a surface and padding.
class HabitTimePanel extends StatefulWidget {
  const HabitTimePanel({
    super.key,
    required this.value,
    required this.hasLead,
    required this.onDone,
    required this.onCancel,
  });

  /// Null is Anytime.
  final TimeOfDay? value;

  /// Whether a lead reminder follows the habit time, which Anytime turns off.
  final bool hasLead;

  /// Null is Anytime.
  final ValueChanged<TimeOfDay?> onDone;
  final VoidCallback onCancel;

  @override
  State<HabitTimePanel> createState() => _HabitTimePanelState();
}

class _HabitTimePanelState extends State<HabitTimePanel> {
  late TimeOfDay _time = widget.value ?? _initialTime;

  @override
  Widget build(BuildContext context) {
    return _TimeFrame(
      title: 'Habit time',
      onCancel: widget.onCancel,
      onDone: () => widget.onDone(_time),
      anytime: () => widget.onDone(null),
      body: [
        _ClockWheels(
          value: _time,
          onChanged: (change) => setState(() => _time = change(_time)),
        ),
        _Readout(_time.format(context)),
        if (widget.hasLead) const _Note('Anytime turns off the lead reminder.'),
      ],
    );
  }
}

/// Reminder time: a Remind me switch, then either one wheel of lead times
/// before the habit time, or fixed-time wheels when the habit is Anytime.
/// Plain content: the host gives it a surface and padding.
class ReminderPanel extends StatefulWidget {
  const ReminderPanel({
    super.key,
    required this.habitTime,
    required this.reminder,
    required this.lead,
    required this.onDone,
    required this.onCancel,
  });

  final TimeOfDay? habitTime;
  final TimeOfDay? reminder;
  final int? lead;

  /// Off: both null. A lead: lead set, at null. A fixed time: at set, lead null.
  final void Function({int? lead, TimeOfDay? at}) onDone;
  final VoidCallback onCancel;

  @override
  State<ReminderPanel> createState() => _ReminderPanelState();
}

class _ReminderPanelState extends State<ReminderPanel> {
  late bool _on = widget.reminder != null || widget.lead != null;
  late final List<int> _leads = widget.habitTime == null
      ? const []
      : offsetsFor(widget.habitTime!);
  late int _lead = _initialLead();
  late TimeOfDay _at = widget.reminder ?? widget.habitTime ?? _initialTime;

  /// The current lead, else the saved reminder's exact gap when it is a
  /// lead, else At habit time.
  int _initialLead() {
    for (final l in [
      widget.lead,
      leadFromClocks(widget.habitTime, widget.reminder),
    ]) {
      if (l != null && _leads.contains(l)) return l;
    }
    return 0;
  }

  void _done() {
    if (!_on) return widget.onDone();
    if (widget.habitTime != null) return widget.onDone(lead: _lead);
    widget.onDone(at: _at);
  }

  @override
  Widget build(BuildContext context) {
    final ink = FlowInk.of(context);
    final habit = widget.habitTime;
    return _TimeFrame(
      title: 'Reminder time',
      onCancel: widget.onCancel,
      onDone: _done,
      top: MergeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _on = !_on),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Remind me',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                  ),
                ),
                ExcludeSemantics(
                  child: Text(
                    _on ? 'On' : 'Off',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: _on ? ink.accent : ink.muted,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                GlassSwitch(
                  value: _on,
                  onChanged: (v) => setState(() => _on = v),
                ),
              ],
            ),
          ),
        ),
      ),
      body: [
        if (!_on)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'No reminder will be sent.',
              style: TextStyle(fontSize: 15),
            ),
          )
        else if (habit != null) ...[
          _Wheels(
            children: [
              TimeWheel(
                label: 'Minutes before',
                values: [for (final l in _leads) offsetLabel(l)],
                index: _leads.indexOf(_lead),
                fontSize: 20,
                onChanged: (i) => setState(() => _lead = _leads[i]),
              ),
            ],
          ),
          _Readout(
            'Reminder at '
            '${fromMinutes(minutesOf(habit) - _lead).format(context)}',
          ),
          const _Note(
            'Follows your habit time. Only same-day reminders are shown.',
          ),
        ] else ...[
          _ClockWheels(
            value: _at,
            onChanged: (change) => setState(() => _at = change(_at)),
          ),
          _Readout(_at.format(context)),
          const _Note('Anytime has no start time. Pick a fixed reminder.'),
        ],
      ],
    );
  }
}

/// A panel's layout: the title with Cancel, an optional [top] line, the
/// [body] (scrolling when text grows), then Anytime on the left when given
/// and the Done pill on the right.
class _TimeFrame extends StatelessWidget {
  const _TimeFrame({
    required this.title,
    required this.onCancel,
    required this.onDone,
    required this.body,
    this.top,
    this.anytime,
  });

  final String title;
  final VoidCallback onCancel;
  final VoidCallback onDone;
  final List<Widget> body;
  final Widget? top;
  final VoidCallback? anytime;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                  ),
                ),
              ),
            ),
            PanelTextButton('Cancel', onTap: onCancel),
          ],
        ),
        ?top,
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: body,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            if (anytime != null) PanelTextButton('Anytime', onTap: anytime),
            const Spacer(),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 92),
              child: CtaButton('Done', onTap: onDone),
            ),
          ],
        ),
      ],
    );
  }
}

/// The clock the wheels make, or where the reminder goes off.
class _Readout extends StatelessWidget {
  const _Readout(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4, bottom: 6),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w700,
        fontFeatures: [FontFeature.tabularFigures()],
      ),
    ),
  );
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Text(
      text,
      style: TextStyle(fontSize: 13, color: FlowInk.of(context).muted),
    ),
  );
}

/// Hour, minute and, unless the phone uses a 24-hour clock, AM or PM.
/// [onChanged] gets how a wheel changes the time, so wheels moved in the
/// same frame don't undo each other.
class _ClockWheels extends StatelessWidget {
  const _ClockWheels({required this.value, required this.onChanged});
  final TimeOfDay value;
  final ValueChanged<TimeOfDay Function(TimeOfDay)> onChanged;

  @override
  Widget build(BuildContext context) {
    final h24 = MediaQuery.alwaysUse24HourFormatOf(context);
    String two(int n) => n.toString().padLeft(2, '0');
    return _Wheels(
      children: [
        TimeWheel(
          label: 'Hour',
          values: h24
              ? [for (var h = 0; h < 24; h++) two(h)]
              : [for (var h = 1; h <= 12; h++) '$h'],
          index: h24 ? value.hour : (value.hour + 11) % 12,
          onChanged: (i) => onChanged(
            (t) => t.replacing(
              hour: h24 ? i : (i + 1) % 12 + (t.hour >= 12 ? 12 : 0),
            ),
          ),
        ),
        TimeWheel(
          label: 'Minute',
          values: [for (var m = 0; m < 60; m++) two(m)],
          index: value.minute,
          onChanged: (i) => onChanged((t) => t.replacing(minute: i)),
        ),
        if (!h24)
          TimeWheel(
            label: 'AM or PM',
            values: const ['AM', 'PM'],
            index: value.hour >= 12 ? 1 : 0,
            onChanged: (i) =>
                onChanged((t) => t.replacing(hour: t.hour % 12 + i * 12)),
          ),
      ],
    );
  }
}

/// Wheels side by side over one selection band, fading at the top and
/// bottom: 5 items of 48 visible.
class _Wheels extends StatelessWidget {
  const _Wheels({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final accent = FlowInk.of(context).accent;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: SizedBox(
        height: TimeWheel.itemExtent * 5,
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (rect) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0x00000000),
              Color(0xFF000000),
              Color(0xFF000000),
              Color(0x00000000),
            ],
            stops: [0, 0.37, 0.63, 1],
          ).createShader(rect),
          child: Stack(
            children: [
              Center(
                child: Container(
                  height: TimeWheel.itemExtent,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
              ),
              Row(children: [for (final w in children) Expanded(child: w)]),
            ],
          ),
        ),
      ),
    );
  }
}

/// One scroll wheel, a single adjustable control for screen readers: it
/// reads [label] and the value, and increase or decrease moves one item.
class TimeWheel extends StatefulWidget {
  const TimeWheel({
    super.key,
    required this.label,
    required this.values,
    required this.index,
    required this.onChanged,
    this.fontSize = 25,
  });

  static const double itemExtent = 48;

  final String label;
  final List<String> values;
  final int index;
  final ValueChanged<int> onChanged;
  final double fontSize;

  @override
  State<TimeWheel> createState() => _TimeWheelState();
}

class _TimeWheelState extends State<TimeWheel> {
  late int _index = widget.index;
  late final _controller = FixedExtentScrollController(
    initialItem: widget.index,
  );

  @override
  void didUpdateWidget(TimeWheel old) {
    super.didUpdateWidget(old);
    // Another wheel moved this one, such as AM or PM.
    if (widget.index != _index) {
      _index = widget.index;
      if (_controller.hasClients && _controller.selectedItem != widget.index) {
        _controller.jumpToItem(widget.index);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _select(int i) {
    if (i == _index) return;
    setState(() => _index = i);
    widget.onChanged(i);
  }

  /// Moves by [step] items, for screen readers.
  void _step(int step) {
    final i = (_index + step).clamp(0, widget.values.length - 1);
    if (i == _index) return;
    _controller.jumpToItem(i);
    _select(i);
  }

  @override
  Widget build(BuildContext context) {
    final ink = FlowInk.of(context);
    final last = widget.values.length - 1;
    return Semantics(
      container: true,
      label: widget.label,
      value: widget.values[_index],
      increasedValue: _index < last ? widget.values[_index + 1] : null,
      decreasedValue: _index > 0 ? widget.values[_index - 1] : null,
      onIncrease: _index < last ? () => _step(1) : null,
      onDecrease: _index > 0 ? () => _step(-1) : null,
      child: ExcludeSemantics(
        child: ListWheelScrollView.useDelegate(
          controller: _controller,
          itemExtent: TimeWheel.itemExtent,
          diameterRatio: 100,
          physics: const FixedExtentScrollPhysics(),
          onSelectedItemChanged: _select,
          childDelegate: ListWheelChildBuilderDelegate(
            childCount: widget.values.length,
            builder: (context, i) {
              final on = i == _index;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _controller.animateToItem(
                  i,
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                ),
                child: Center(
                  child: Text(
                    widget.values[i],
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    softWrap: false,
                    style: TextStyle(
                      fontSize: widget.fontSize,
                      fontWeight: on ? const FontWeight(650) : FontWeight.w400,
                      color: on ? ink.accent : ink.muted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
