import '../../generated/zinc/models/challenge_res.dart';
import '../../generated/zinc/models/member_today_res.dart';
import 'quest_style.dart';

/// The words on quest screens, from the approved mockup. Few words, no em
/// dashes, and never who missed.
class QuestCopy {
  static String asksYou(String name) => '$name asks you';
  static String inARow(int n) => '$n in a row';
  static String dayOf(int day, int length) => 'Day $day/$length';
  static String best(int n) => 'Best $n';
  static String graceLeft(int n) => '$n left';
  static String doneOf(int done, int taking) => '$done/$taking';

  /// "Walk 20 min, 30 days".
  static String taskAndLength(String? task, int days) =>
      [if (task != null && task.isNotEmpty) task, '$days days'].join(', ');

  /// "Nudge Jo", or "Nudge a friend" when several are open.
  static String nudge(List<String> open) =>
      open.length == 1 ? 'Nudge ${open.first}' : 'Nudge a friend';
}

FaceState faceOf(String? status) => switch (status) {
  'done' => FaceState.done,
  'resting' => FaceState.resting,
  _ => FaceState.open,
};

/// Today's faces for a quest row: friends who are done first, as in the
/// mockup, then the rest. A waiting quest shows its members.
List<Face> questFaces(ChallengeRes q) {
  final today = q.today?.members;
  if (today != null && today.isNotEmpty) {
    final sorted = [...today]..sort((a, b) => _rank(a).compareTo(_rank(b)));
    return [
      for (final m in sorted) Face(m.user.username ?? '', faceOf(m.status)),
    ];
  }
  return [for (final m in q.members ?? const []) Face(m.user.username ?? '')];
}

int _rank(MemberTodayRes m) => m.status == 'done' ? 0 : 1;

/// What a screen reader says for a quest row.
String questRowLabel(ChallengeRes q) {
  final parts = <String>[q.name ?? 'Quest'];
  if (q.status == 'active') {
    final t = q.today;
    if (t != null) parts.add('${t.done} of ${t.taking} done');
    parts.add(QuestCopy.inARow(q.streak.current));
  } else if (q.status == 'waiting') {
    parts.add('Starts when a friend joins');
  } else if (q.status == 'ended') {
    parts.add('Ended');
  }
  return parts.join(', ');
}
