/// One manager's accumulated debt under the league money rule, from `GET /fantasy/debts` (rule and
/// tie handling in the backend's `league-debts.ts`). `managerId`/`managerName` are LALIGA's own manager
/// identity. [departed] marks a manager who left the league: his amount is frozen and he is listed last.
class FantasyDebt {
  const FantasyDebt({
    required this.managerId,
    required this.managerName,
    required this.debtCents,
    this.departed = false,
  });

  final String managerId;
  final String managerName;
  final int debtCents;
  final bool departed;

  factory FantasyDebt.fromJson(Map<String, dynamic> json) {
    return FantasyDebt(
      managerId: json['managerId']?.toString() ?? '',
      managerName: json['managerName']?.toString() ?? 'Manager',
      debtCents: (json['debtCents'] as num?)?.toInt() ?? 0,
      departed: json['departed'] == true,
    );
  }
}

/// A manager who left the LALIGA league but still pays what he owed (`GET /fantasy/departed`).
/// [appUserId] is his app account, when he had one, so Managers can grey that card out.
class DepartedManager {
  const DepartedManager({
    required this.managerId,
    required this.managerName,
    required this.debtCents,
    this.appUserId,
    this.appUserName,
  });

  final String managerId;
  final String managerName;
  final int debtCents;
  final String? appUserId;

  /// Name of his app account (e.g. "Lorro" for LALIGA's "ElMeroRuco"), when he had one.
  final String? appUserName;

  factory DepartedManager.fromJson(Map<String, dynamic> json) {
    return DepartedManager(
      managerId: json['managerId']?.toString() ?? '',
      managerName: json['managerName']?.toString() ?? 'Manager',
      debtCents: (json['debtCents'] as num?)?.toInt() ?? 0,
      appUserId: json['appUserId']?.toString(),
      appUserName: json['appUserName']?.toString(),
    );
  }
}

/// Full `GET /fantasy/debts` response: the debt per manager plus the jornadas still missing a finished
/// match, which are excluded from the calculation (numbers come from LALIGA's calendar).
class FantasyDebtsSnapshot {
  const FantasyDebtsSnapshot({
    required this.managers,
    required this.pendingWeeks,
    this.weeksEvaluated = 0,
  });

  final List<FantasyDebt> managers;
  final List<int> pendingWeeks;

  /// Highest jornada that has started, finished or still pending: the season's current one. Also used
  /// by Actividad's "Jx EN VIVO" indicator together with [pendingWeeks].
  final int weeksEvaluated;

  factory FantasyDebtsSnapshot.fromJson(Map<String, dynamic> json) {
    final managersJson = json['managers'] as List? ?? const [];
    final pendingJson = json['pendingWeeks'] as List? ?? const [];
    return FantasyDebtsSnapshot(
      managers: managersJson
          .whereType<Map>()
          .map((e) => FantasyDebt.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      pendingWeeks: pendingJson.whereType<num>().map((n) => n.toInt()).toList(),
      weeksEvaluated: (json['weeksEvaluated'] as num?)?.toInt() ?? 0,
    );
  }
}

/// One finished jornada in the "Tabla general" chart: each manager's accumulated debt right after it
/// (`GET /fantasy/debts/history`). A pending or unstarted jornada never produces one.
class FantasyDebtHistoryPoint {
  const FantasyDebtHistoryPoint({required this.week, required this.managers});

  final int week;
  final List<FantasyDebt> managers;

  factory FantasyDebtHistoryPoint.fromJson(Map<String, dynamic> json) {
    final managersJson = json['managers'] as List? ?? const [];
    return FantasyDebtHistoryPoint(
      week: (json['week'] as num?)?.toInt() ?? 0,
      managers: managersJson
          .whereType<Map>()
          .map((e) => FantasyDebt.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

/// Full `GET /fantasy/debts/history` response.
class FantasyDebtHistory {
  const FantasyDebtHistory({required this.pendingWeeks, required this.points});

  final List<int> pendingWeeks;
  final List<FantasyDebtHistoryPoint> points;

  factory FantasyDebtHistory.fromJson(Map<String, dynamic> json) {
    final pendingJson = json['pendingWeeks'] as List? ?? const [];
    final pointsJson = json['points'] as List? ?? const [];
    return FantasyDebtHistory(
      pendingWeeks: pendingJson.whereType<num>().map((n) => n.toInt()).toList(),
      points: pointsJson
          .whereType<Map>()
          .map((e) =>
              FantasyDebtHistoryPoint.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}
