import 'charging_session.dart';

/// The urgency bucket that drives the display copy.
enum PredictionUrgency {
  /// More than 7 days away — show the specific date.
  dateAhead,

  /// Within the next 7 days but not today or tomorrow.
  laterThisWeek,

  /// Tomorrow.
  tomorrow,

  /// Today or already overdue.
  soon,
}

/// A predicted next charging date derived purely from session history.
///
/// Computing this requires at least two sessions (one interval). When there is
/// not enough data the factory returns `null` — callers should hide the widget
/// entirely in that case.
///
/// Algorithm
/// ─────────
/// 1. Sort sessions oldest-first and extract the day-gap between each pair
///    of consecutive sessions.
/// 2. With 2–4 sessions (1–3 intervals) the latest interval is used directly —
///    not enough history to average meaningfully.
/// 3. With 5+ sessions the predicted interval is a blend:
///       predicted = median × 0.6 + latest × 0.4
///    This keeps the estimate stable over time while letting a string of shorter
///    recent gaps pull the prediction forward naturally.
/// 4. Add the predicted interval (rounded to whole days) to the most recent
///    charge date to get [nextChargeDate].
class ChargingPrediction {
  const ChargingPrediction._({
    required this.nextChargeDate,
    required this.lastChargedAt,
    required this.urgency,
    required this.intervalDays,
  });

  /// For testing only — bypasses the session-based algorithm.
  /// Remove the call site once you are done inspecting the UI.
  static ChargingPrediction testOverride({
    required DateTime lastChargedAt,
    required DateTime nextChargeDate,
  }) {
    final today = _dateOnly(DateTime.now());
    final daysUntil = _dateOnly(nextChargeDate).difference(today).inDays;
    final urgency = switch (daysUntil) {
      <= 0 => PredictionUrgency.soon,
      1 => PredictionUrgency.tomorrow,
      <= 7 => PredictionUrgency.laterThisWeek,
      _ => PredictionUrgency.dateAhead,
    };
    final intervalDays = _dateOnly(nextChargeDate)
        .difference(_dateOnly(lastChargedAt))
        .inDays
        .clamp(1, 365);
    return ChargingPrediction._(
      nextChargeDate: _dateOnly(nextChargeDate),
      lastChargedAt: _dateOnly(lastChargedAt),
      urgency: urgency,
      intervalDays: intervalDays,
    );
  }

  /// Returns `null` when there are fewer than two sessions.
  static ChargingPrediction? fromSessions(List<ChargingSession> sessions) {
    if (sessions.length < 2) return null;

    final ordered = [...sessions]
      ..sort((a, b) => a.chargedAt.compareTo(b.chargedAt));

    final gaps = <int>[];
    for (var i = 1; i < ordered.length; i++) {
      final days = _daysBetween(ordered[i - 1].chargedAt, ordered[i].chargedAt);
      if (days > 0) gaps.add(days);
    }

    if (gaps.isEmpty) return null;

    final latest = gaps.last.toDouble();
    final predicted = gaps.length < 4
        ? latest
        : _median(gaps) * 0.6 + latest * 0.4;

    final intervalDays = predicted.round().clamp(1, 365);
    final lastCharged = ordered.last.chargedAt;
    final nextChargeDate = _dateOnly(lastCharged)
        .add(Duration(days: intervalDays));

    final today = _dateOnly(DateTime.now());
    final daysUntil = nextChargeDate.difference(today).inDays;

    final urgency = switch (daysUntil) {
      <= 0 => PredictionUrgency.soon,
      1 => PredictionUrgency.tomorrow,
      <= 7 => PredictionUrgency.laterThisWeek,
      _ => PredictionUrgency.dateAhead,
    };

    return ChargingPrediction._(
      nextChargeDate: nextChargeDate,
      lastChargedAt: _dateOnly(lastCharged),
      urgency: urgency,
      intervalDays: intervalDays,
    );
  }

  /// The predicted date of the next charging session.
  final DateTime nextChargeDate;

  /// The date of the most recent session, used as the fill start point.
  final DateTime lastChargedAt;

  /// How far away the prediction is.
  final PredictionUrgency urgency;

  /// The predicted interval in whole days, for display as context.
  final int intervalDays;

  /// How far through the predicted interval today is, 0.0–1.0.
  /// Reaches 1.0 on the predicted date and stays there if overdue.
  double get fillFraction {
    final today = _dateOnly(DateTime.now());
    final totalDays = nextChargeDate.difference(lastChargedAt).inDays;
    if (totalDays <= 0) return 1.0;
    final elapsed = today.difference(lastChargedAt).inDays;
    return (elapsed / totalDays).clamp(0.0, 1.0);
  }

  // ─── Helpers ──────────────────────────────────────────────────────────────

  static int _daysBetween(DateTime a, DateTime b) =>
      _dateOnly(b).difference(_dateOnly(a)).inDays;

  static DateTime _dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  static double _median(List<int> gaps) {
    final sorted = [...gaps]..sort();
    final mid = sorted.length ~/ 2;
    return sorted.length.isOdd
        ? sorted[mid].toDouble()
        : (sorted[mid - 1] + sorted[mid]) / 2.0;
  }
}
