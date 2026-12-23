import 'package:flutter/material.dart';

import '../../widgets/glass_page.dart';
import '../../widgets/paper_button.dart';
import '../dashboard/dashboard_view.dart';
import '../visit/flight.dart';
import '../visit/visit_card.dart';
import '../visit/visit_controller.dart';
import '../visit/visit_streak.dart';

/// The dev menu's flight demos with their real haptics and Reduce Motion:
/// the daily landing on Today's real visit streak ([landing]), or the
/// perfect-week flight from Today's real day card, under it. A
/// made-up 7-day streak; no visit or week is saved, so it plays again on
/// every tap.
class FlightDemoView extends StatefulWidget {
  final bool landing;
  const FlightDemoView({super.key, required this.landing});

  @override
  State<FlightDemoView> createState() => _FlightDemoViewState();
}

class _FlightDemoViewState extends State<FlightDemoView> {
  final _takeoff = GlobalKey();
  // A new key remounts the card and the block: the landing or the flight
  // plays again.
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
        // Today's top, layout D: the day card under the visit streak, with
        // Wisp sitting on it.
        Column(
          key: ValueKey(_run),
          verticalDirection: VerticalDirection.up,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TodayDayBlock(
              done: 5,
              total: 5,
              title: 'All done',
              subtitle: 'See you tomorrow.',
              win: true,
              party: false,
              friends: null,
              onOpen: (_) {},
              takeoff: _takeoff,
            ),
            VisitCard(
              greeting: VisitGreeting(
                streak: computeVisitStreak([
                  for (var i = 6; i >= 0; i--)
                    today.subtract(Duration(days: i)),
                ], today),
                first: false,
                offline: false,
                counted: !widget.landing,
              ),
              hour: DateTime.now().hour,
              onOpen: () {},
              demo: true,
            ),
          ],
        ),
        const SizedBox(height: 24),
        PaperButton(label: 'Play again', onPressed: _play),
      ],
    );
  }
}
