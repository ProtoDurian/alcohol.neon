import '../core/problem.dart';
import '../networking/api_client.dart';
import 'circle_repository.dart';

/// One person on today's team list. [status]: `waiting`, `open`, `done`,
/// `protected`, `missed`, `not_scheduled`.
class TeamMemberRes {
  final UserRef user;
  final String status;
  final bool nudged;
  final bool canNudge;

  /// What a nudge would do now: `push`, `held` or `inbox`.
  final String? nudgeDelivery;
  const TeamMemberRes({
    required this.user,
    required this.status,
    this.nudged = false,
    this.canNudge = false,
    this.nudgeDelivery,
  });

  factory TeamMemberRes.fromJson(Json j) => TeamMemberRes(
    user: UserRef.fromJson(j['user'] as Json),
    status: j['status'] as String? ?? 'waiting',
    nudged: j['nudged'] as bool? ?? false,
    canNudge: j['canNudge'] as bool? ?? false,
    nudgeDelivery: j['nudgeDelivery'] as String?,
  );
}

/// The challenge date that is today in my locked time zone.
class ChallengeDayRes {
  final DateTime date;
  final int done;
  final int taking;
  final List<TeamMemberRes> members;

  /// `waiting`, `done` or `all_done`.
  final String message;
  const ChallengeDayRes({
    required this.date,
    required this.done,
    required this.taking,
    required this.members,
    required this.message,
  });

  factory ChallengeDayRes.fromJson(Json j) => ChallengeDayRes(
    date: parseDay(j['date']) ?? DateTime.now(),
    done: (j['done'] as num?)?.toInt() ?? 0,
    taking: (j['taking'] as num?)?.toInt() ?? 0,
    members: listOf(j['members'], TeamMemberRes.fromJson),
    message: j['message'] as String? ?? 'waiting',
  );
}

class MyChallengeRes {
  /// `invited`, `joined`, `declined`, `withdrawn`, `left`, `removed`, `none`.
  final String status;
  final String? habitId;
  final String? timezone;
  final int graceLeft;
  final bool muted;
  final DateTime? today;

  /// `waiting`, `open`, `done`, `protected`, `missed`, `not_scheduled`.
  final String? todayStatus;
  final DateTime? openCheckDate;
  final DateTime? slotOpensAt;
  const MyChallengeRes({
    required this.status,
    this.habitId,
    this.timezone,
    this.graceLeft = 1,
    this.muted = false,
    this.today,
    this.todayStatus,
    this.openCheckDate,
    this.slotOpensAt,
  });

  bool get joined => status == 'joined';

  factory MyChallengeRes.fromJson(Json j) => MyChallengeRes(
    status: j['status'] as String? ?? 'none',
    habitId: j['habitId'] as String?,
    timezone: j['timezone'] as String?,
    graceLeft: (j['graceLeft'] as num?)?.toInt() ?? 1,
    muted: j['muted'] as bool? ?? false,
    today: parseDay(j['today']),
    todayStatus: j['todayStatus'] as String?,
    openCheckDate: parseDay(j['openCheckDate']),
    slotOpensAt: parseInstant(j['slotOpensAt']),
  );
}

class Streak {
  final int current;
  final int best;
  final DateTime? confirmedThrough;
  const Streak(this.current, this.best, this.confirmedThrough);

  factory Streak.fromJson(Json? j) => Streak(
    (j?['current'] as num?)?.toInt() ?? 0,
    (j?['best'] as num?)?.toInt() ?? 0,
    parseDay(j?['confirmedThrough']),
  );
}

class ParticipantRes {
  final UserRef user;

  /// `invited`, `joined`, `declined`, `withdrawn`, `left`, `removed`.
  final String status;
  const ParticipantRes(this.user, this.status);

  factory ParticipantRes.fromJson(Json j) => ParticipantRes(
    UserRef.fromJson(j['user'] as Json),
    j['status'] as String? ?? 'invited',
  );
}

const weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

class ChallengeRes {
  final String id;
  final String circleId;
  final String circleName;
  final UserRef host;
  final String task;

  /// 1 = Monday … 7 = Sunday, like [DateTime.weekday].
  final List<int> days;
  final DateTime startDate;

  /// The last day of the last week, which may be a rest day.
  final DateTime endDate;
  final int weeks;
  final int checks;
  final DateTime? joinDeadline;
  final bool openToLink;

  /// `upcoming`, `active`, `ended`, `cancelled`.
  final String status;
  final Streak streak;
  final MyChallengeRes me;
  final ChallengeDayRes? day;
  final List<({DateTime date, int waitingFor})> waitingDates;
  final List<ParticipantRes> participants;

  /// Join preview only: whether I already joined.
  final bool isJoined;

  /// The last scheduled day, which people see as the end ("8 Mar – 19 Mar").
  DateTime get lastCheck {
    var d = endDate;
    for (var i = 0; i < 7 && !days.contains(d.weekday); i++) {
      d = DateTime(d.year, d.month, d.day - 1);
    }
    return days.contains(d.weekday) ? d : endDate;
  }

  const ChallengeRes({
    required this.id,
    this.circleId = '',
    this.circleName = '',
    this.host = const UserRef('', ''),
    required this.task,
    required this.days,
    required this.startDate,
    required this.endDate,
    required this.weeks,
    required this.checks,
    this.joinDeadline,
    this.openToLink = false,
    this.status = 'upcoming',
    this.streak = const Streak(0, 0, null),
    this.me = const MyChallengeRes(status: 'none'),
    this.day,
    this.waitingDates = const [],
    this.participants = const [],
    this.isJoined = false,
  });

  List<UserRef> get joined => [
    for (final p in participants)
      if (p.status == 'joined') p.user,
  ];

  factory ChallengeRes.fromJson(Json j) {
    final start = parseDay(j['startDate']) ?? DateTime.now();
    // The join preview lists participants as plain UserRefs (all joined).
    final rawParticipants = j['participants'] as List<dynamic>? ?? const [];
    return ChallengeRes(
      id: j['id'] as String,
      circleId: j['circleId'] as String? ?? '',
      circleName: j['circleName'] as String? ?? '',
      host: UserRef.fromJson(j['host'] as Json? ?? const {}),
      task: j['task'] as String? ?? '',
      days: [
        for (final d in (j['daysOfWeek'] as List<dynamic>? ?? const []))
          weekdayNames.indexOf('$d') + 1,
      ]..removeWhere((d) => d == 0),
      startDate: start,
      endDate: parseDay(j['endDate']) ?? start,
      weeks: (j['weeks'] as num?)?.toInt() ?? 1,
      checks: (j['checks'] as num?)?.toInt() ?? 0,
      joinDeadline: parseInstant(j['joinDeadline']),
      openToLink: j['openToLink'] as bool? ?? false,
      status: j['status'] as String? ?? 'upcoming',
      streak: Streak.fromJson(j['streak'] as Json?),
      me: j['me'] == null
          ? const MyChallengeRes(status: 'none')
          : MyChallengeRes.fromJson(j['me'] as Json),
      day: j['day'] == null ? null : ChallengeDayRes.fromJson(j['day'] as Json),
      waitingDates: [
        for (final w in (j['waitingDates'] as List<dynamic>? ?? const []))
          (
            date: parseDay((w as Json)['date']) ?? start,
            waitingFor: (w['waitingFor'] as num?)?.toInt() ?? 0,
          ),
      ],
      participants: [
        for (final p in rawParticipants)
          (p as Json).containsKey('user')
              ? ParticipantRes.fromJson(p)
              : ParticipantRes(UserRef.fromJson(p), 'joined'),
      ],
      isJoined: j['isJoined'] as bool? ?? false,
    );
  }
}

/// One person on one past date, for the date sheet in Team history.
class HistoryMemberRes {
  final UserRef user;
  final String status;
  const HistoryMemberRes(this.user, this.status);

  factory HistoryMemberRes.fromJson(Json j) => HistoryMemberRes(
    UserRef.fromJson(j['user'] as Json),
    j['status'] as String? ?? 'waiting',
  );
}

class HistoryDateRes {
  final DateTime date;

  /// `waiting`, `everyone_finished`, `held`, `reset`, or `upcoming`.
  final String result;
  final int? streakAfter;
  final bool myGraceUsed;
  final List<HistoryMemberRes> members;

  /// Results only: my own check that date.
  final String? mine;
  const HistoryDateRes({
    required this.date,
    required this.result,
    this.streakAfter,
    this.myGraceUsed = false,
    this.members = const [],
    this.mine,
  });

  factory HistoryDateRes.fromJson(Json j) => HistoryDateRes(
    date: parseDay(j['date']) ?? DateTime.now(),
    result: j['result'] as String? ?? 'waiting',
    streakAfter: (j['streakAfter'] as num?)?.toInt(),
    myGraceUsed: j['myGraceUsed'] as bool? ?? false,
    members: listOf(j['members'], HistoryMemberRes.fromJson),
    mine: j['mine'] as String?,
  );
}

class ResultsRes {
  final bool finalResults;
  final int together;
  final int scheduledDays;
  final int bestStreak;
  final int graceDaysUsed;
  final bool endedEarly;
  final List<HistoryDateRes> dates;
  const ResultsRes({
    required this.finalResults,
    required this.together,
    required this.scheduledDays,
    required this.bestStreak,
    required this.graceDaysUsed,
    required this.endedEarly,
    required this.dates,
  });

  /// How many dates I finished myself.
  int get mineDone => dates.where((d) => d.mine == 'done').length;

  factory ResultsRes.fromJson(Json j) => ResultsRes(
    finalResults: j['final'] as bool? ?? false,
    together: (j['together'] as num?)?.toInt() ?? 0,
    scheduledDays: (j['scheduledDays'] as num?)?.toInt() ?? 0,
    bestStreak: (j['bestStreak'] as num?)?.toInt() ?? 0,
    graceDaysUsed: (j['graceDaysUsed'] as num?)?.toInt() ?? 0,
    endedEarly: j['endedEarly'] as bool? ?? false,
    dates: listOf(j['dates'], HistoryDateRes.fromJson),
  );
}

class CreateChallengeReq {
  final String circleId;
  final String task;
  final List<int> days;
  final DateTime startDate;
  final int weeks;
  final List<String> teamUserIds;
  final bool openToLink;
  final ChallengeHabitReq habit;
  const CreateChallengeReq({
    required this.circleId,
    required this.task,
    required this.days,
    required this.startDate,
    required this.weeks,
    required this.teamUserIds,
    this.openToLink = false,
    required this.habit,
  });

  Json toJson() => {
    'circleId': circleId,
    'task': task,
    'daysOfWeek': [for (final d in days) weekdayNames[d - 1]],
    'startDate': formatDay(startDate),
    'weeks': weeks,
    'teamUserIds': teamUserIds,
    'openToLink': openToLink,
    'habit': habit.toJson(),
  };
}

/// zinc `/Challenge` endpoints. Check-ins use the habit endpoints.
class ChallengeRepository {
  final ApiClient _api;
  ChallengeRepository(this._api);

  static const base = '/api/v1.0/Challenge';

  Future<Result<ChallengeRes>> create(String userId, CreateChallengeReq req) =>
      _api.post(
        '$base/$userId',
        req.toJson(),
        (j) => ChallengeRes.fromJson(j as Json),
      );

  Future<Result<ChallengeRes>> get(String userId, String id) =>
      _api.get('$base/$userId/$id', (j) => ChallengeRes.fromJson(j as Json));

  Future<Result<JoinRes>> join(
    String userId,
    String id,
    ChallengeHabitReq habit,
  ) => _api.post('$base/$userId/$id/join', {
    'habit': habit.toJson(),
  }, (j) => JoinRes.fromJson(j as Json?));

  Future<Result<void>> decline(String userId, String id) =>
      _api.post('$base/$userId/$id/decline', null, (_) {});

  Future<Result<void>> withdraw(String userId, String id) =>
      _api.post('$base/$userId/$id/withdraw', null, (_) {});

  Future<Result<void>> cancel(String userId, String id) =>
      _api.post('$base/$userId/$id/cancel', null, (_) {});

  Future<Result<void>> mute(String userId, String id, bool muted) =>
      _api.put('$base/$userId/$id/mute', {'muted': muted}, (_) {});

  Future<Result<void>> leave(String userId, String id) =>
      _api.post('$base/$userId/$id/leave', null, (_) {});

  Future<Result<List<HistoryDateRes>>> history(String userId, String id) =>
      _api.get(
        '$base/$userId/$id/history',
        (j) => listOf((j as Json)['dates'], HistoryDateRes.fromJson),
      );

  /// `push`, `held` or `inbox`.
  Future<Result<String>> nudge(String userId, String id, String target) =>
      _api.post('$base/$userId/$id/nudge', {
        'targetUserId': target,
      }, (j) => (j as Json?)?['delivery'] as String? ?? 'inbox');

  Future<Result<ResultsRes>> results(String userId, String id) => _api.get(
    '$base/$userId/$id/results',
    (j) => ResultsRes.fromJson(j as Json),
  );

  /// Returns the date the personal habit starts.
  Future<Result<DateTime?>> keepSolo(
    String userId,
    String id,
    ChallengeHabitReq habit,
  ) => _api.post('$base/$userId/$id/keep-solo', {
    'habit': habit.toJson(),
  }, (j) => parseDay((j as Json?)?['startsOn']));

  Future<Result<SlotsRes>> slots(String userId) =>
      _api.get('$base/$userId/slots', (j) => SlotsRes.fromJson(j as Json));
}

/// zinc `/Device`: the phone's FCM token, so friends' finishes and nudges
/// reach it when the app is closed.
class DeviceRepository {
  final ApiClient _api;
  DeviceRepository(this._api);

  static const base = '/api/v1.0/Device';

  Future<Result<void>> register(String userId, String token, String platform) =>
      _api.put('$base/$userId', {'token': token, 'platform': platform}, (_) {});

  Future<Result<void>> unregister(String userId, String token) =>
      _api.delete('$base/$userId?token=${Uri.encodeQueryComponent(token)}');
}

/// Problems the friend quest screens explain in their own words.
bool isProblem(Problem p, String id) => problemId(p) == id;

/// Which habits belong to a challenge, read from the overview's
/// `challengeId` (the generated overview model doesn't carry it yet).
class ChallengeHabits {
  static final _byHabit = <String, String>{};
  static final _window = <String, (DateTime?, DateTime?)>{};

  /// The challenge of habit [habitId]; null for a personal habit.
  static String? of(String? habitId) =>
      habitId == null ? null : _byHabit[habitId];

  /// The challenges I hold a habit for, which is each one I joined.
  static Set<String> get joined => _byHabit.values.toSet();

  /// Whether habit [habitId] can be checked on [day]: always for a personal
  /// habit, and only from `startsOn` to `endsOn` for a challenge habit.
  static bool runsOn(String? habitId, DateTime day) {
    final (start, end) = _window[habitId] ?? (null, null);
    final d = DateTime(day.year, day.month, day.day);
    return !(start != null && d.isBefore(start)) &&
        !(end != null && d.isAfter(end));
  }

  /// Records each habit's challenge from an overview page's JSON.
  static void read(Object? overview) {
    if (overview is! Map) return;
    for (final h in (overview['habits'] as List<dynamic>? ?? const [])) {
      if (h is! Map) continue;
      final id = h['id'], challenge = h['challengeId'];
      if (id is! String) continue;
      if (challenge is String && challenge.isNotEmpty) {
        _byHabit[id] = challenge;
        _window[id] = (parseDay(h['startsOn']), parseDay(h['endsOn']));
      } else {
        _byHabit.remove(id);
        _window.remove(id);
      }
    }
  }
}
