import 'package:flutter/material.dart';

import '../../widgets/glass_page.dart';
import '../../widgets/paper_button.dart';
import '../visit/visit_card.dart';
import '../visit/visit_controller.dart';
import '../visit/visit_streak.dart';

/// The dev menu's flight demos on Today's real visit card, with their real
/// haptics and Reduce Motion: the daily landing ([landing]) or the
/// perfect-week flight. A made-up 7-day streak; no visit or week is saved,
/// so it plays again on every tap.
class FlightDemoView extends StatefulWidget {
  final bool landing;
  const FlightDemoView({super.key, required this.landing});

  @override
  State<FlightDemoView> createState() => _FlightDemoViewState();
}

class _FlightDemoViewState extends State<FlightDemoView> {
  final _flight = ValueNotifier(false);
  // A new key remounts the card: the landing plays again, and the butterfly
  // is back on the count to fly out again.
  var _run = 0;

  @override
  void initState() {
    super.initState();
    if (!widget.landing) _fly();
  }

  @override
  void dispose() {
    _flight.dispose();
    super.dispose();
  }

  /// Flies once the card is on screen.
  void _fly() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _flight.value = true;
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
        VisitCard(
          key: ValueKey(_run),
          greeting: VisitGreeting(
            streak: computeVisitStreak([
              for (var i = 6; i >= 0; i--) today.subtract(Duration(days: i)),
            ], today),
            first: false,
            offline: false,
            counted: !widget.landing,
          ),
          hour: DateTime.now().hour,
          onOpen: () {},
          flight: widget.landing ? null : _flight,
          demo: true,
        ),
        const SizedBox(height: 24),
        PaperButton(label: 'Play again', onPressed: _play),
      ],
    );
  }
}
