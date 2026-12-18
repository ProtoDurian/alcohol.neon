import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../data/challenge_repository.dart';
import '../../data/circle_repository.dart';
import '../../data/friend_repository.dart';
import '../../session/session_controller.dart';

/// The friend quest repositories for the signed-in user, from the session's
/// shared [ApiClient].
class QuestApi {
  final String userId;
  final CircleRepository circles;
  final ChallengeRepository challenges;
  final FriendRepository friends;
  const QuestApi(this.userId, this.circles, this.challenges, this.friends);

  factory QuestApi.of(BuildContext context) {
    final session = context.read<SessionController>();
    final api = session.auth.makeApiClient();
    return QuestApi(
      session.userId ?? '',
      CircleRepository(api),
      ChallengeRepository(api),
      FriendRepository(api),
    );
  }
}
