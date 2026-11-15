import 'package:equatable/equatable.dart';

import '../../domain/entities/charging_cycle.dart';
import '../../domain/entities/charging_prediction.dart';
import '../../domain/entities/charging_session.dart';
import '../../domain/entities/charging_summary.dart';

enum ChargingStatus { initial, loading, loaded, failure }

enum ChargingFilter { all, fast, slow }

class ChargingState extends Equatable {
  const ChargingState({
    this.status = ChargingStatus.initial,
    this.sessions = const [],
    this.summary = ChargingSummary.empty,
    this.locations = const [],
    this.filter = ChargingFilter.all,
    this.isSaving = false,
    this.errorMessage,
  });

  final ChargingStatus status;
  final List<ChargingSession> sessions;
  final ChargingSummary summary;
  final List<String> locations;
  final ChargingFilter filter;
  final bool isSaving;
  final String? errorMessage;

  bool get isLoading => status == ChargingStatus.loading;

  bool get hasError => errorMessage != null;

  ChargingCycle get cycle => ChargingCycle.fromSessions(sessions);

  ChargingPrediction? get prediction =>
      ChargingPrediction.fromSessions(sessions);

  List<ChargingSession> get visibleSessions => switch (filter) {
    ChargingFilter.all => sessions,
    ChargingFilter.fast =>
      sessions
          .where((session) => session.type == ChargingType.fast)
          .toList(growable: false),
    ChargingFilter.slow =>
      sessions
          .where((session) => session.type == ChargingType.slow)
          .toList(growable: false),
  };

  int get visiblePercentageAdded => visibleSessions.fold(
    0,
    (total, session) => total + session.addedPercentage,
  );

  ChargingState copyWith({
    ChargingStatus? status,
    List<ChargingSession>? sessions,
    ChargingSummary? summary,
    List<String>? locations,
    ChargingFilter? filter,
    bool? isSaving,
    String? errorMessage,
    bool clearError = false,
  }) => ChargingState(
    status: status ?? this.status,
    sessions: sessions ?? this.sessions,
    summary: summary ?? this.summary,
    locations: locations ?? this.locations,
    filter: filter ?? this.filter,
    isSaving: isSaving ?? this.isSaving,
    errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
  );

  @override
  List<Object?> get props => [
    status,
    sessions,
    summary,
    locations,
    filter,
    isSaving,
    errorMessage,
  ];
}
