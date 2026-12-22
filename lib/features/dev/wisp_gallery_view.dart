import 'package:flutter/material.dart';

import '../../widgets/glass_list.dart';
import '../../widgets/glass_page.dart';
import '../../widgets/wisp.dart';

/// Every Wisp animation, to see on a real phone. In the hidden dev menu.
class WispGalleryView extends StatefulWidget {
  const WispGalleryView({super.key});

  @override
  State<WispGalleryView> createState() => _WispGalleryViewState();
}

class _WispGalleryViewState extends State<WispGalleryView> {
  WispClip _clip = WispClip.wave;

  @override
  Widget build(BuildContext context) => GlassPage(
    title: 'Wisp',
    children: [
      SizedBox(height: 300, child: Center(child: Wisp(_clip))),
      for (final pose in WispPose.values) ...[
        GlassHeading(pose.name),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final clip in WispClip.values.where((c) => c.pose == pose))
              ChoiceChip(
                label: Text(clip.name),
                selected: clip == _clip,
                onSelected: (_) => setState(() => _clip = clip),
              ),
          ],
        ),
      ],
    ],
  );
}
