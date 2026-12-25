import 'package:flutter/material.dart';

import '../../widgets/glass_page.dart';
import '../../widgets/paper_button.dart';
import '../dashboard/today_top.dart';
import '../visit/flight.dart';
import '../visit/visit_controller.dart';
import '../visit/visit_streak.dart';

/// The dev menu's flight demos with their real haptics and Reduce Motion:
/// the daily landing on Today's real "Day N" sign ([landing]), or the
/// perfect-week flight from its small sign. A made-up 7-day streak; no
/// visit or week is saved, so it plays again on every tap.
class FlightDemoView extends StatefulWidget {
  final bool landing;
  const FlightDemoView({super.key, required this.landing});

  @override
  State<FlightDemoView> createState() => _FlightDemoViewState();
}

class _FlightDemoViewState extends State<FlightDemoView> {
  final _takeoff = GlobalKey();
  // A new key remounts the top: the landing or the flight plays again.
  var _run = 0;

  @override
  void initState() {
    super.initState();
    if (!widget.landing) _fly();
  }

  /// Flies once the block is on screen.
  void _fly() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) flyPerfectWeek(context, _takeoff);
  });

  void _play() {
    setState(() => _run++);
    if (!widget.landing) _fly();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now().toUtc();
    final today = DateTime.utc(now.year, now.month, now.day);
    return GlassPage(
      title: widget.landing ? 'Streak landing' : 'Butterfly flight',
      children: [
        // Today's top, layout E: Wisp on the branch with the 2 signs, all
        // done.
        TodayTop(
          key: ValueKey(_run),
          left: 0,
          total: 5,
          greeting: VisitGreeting(
            streak: computeVisitStreak([
              for (var i = 6; i >= 0; i--) today.subtract(Duration(days: i)),
            ], today),
            first: false,
            offline: false,
            counted: !widget.landing,
          ),
          friends: null,
          party: false,
          onOpenDay: (_) {},
          onOpenVisit: () {},
          takeoff: _takeoff,
          demo: true,
          inbox: false,
        ),
        const SizedBox(height: 24),
        PaperButton(label: 'Play again', onPressed: _play),
      ],
    );
  }
}
