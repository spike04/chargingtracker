import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../domain/entities/charging_cycle.dart';
import '../../domain/entities/charging_prediction.dart';
import '../../domain/entities/charging_session.dart';
import '../utils/charging_type_ui.dart';
import 'charge_box.dart';

/// The latest charges and the ones due after them, one box per charge.
///
/// Layout rules
/// ─────────────
/// • There is one row of [AppConstants.cycleLength] boxes. The first two are the
///   latest logged charges and the rest are the charges due next, in order, so
///   the row moves one place to the left with every charge.
/// • Before anything is logged, every box is a charge still to come.
/// • The charges due run on into the next cycle: the fast charges left in this
///   one, its slow charge, then fast charges again.
/// • Fast charge → teal hues, slow charge → amber hues. Logged charges are
///   solid, the ones due are dashed, and the very next one is the strongest.
/// • A logged charge's shade is relative to the amount it added, so heavy
///   charges stand out from top-up charges at a glance.
class CycleHistoryGrid extends StatelessWidget {
  const CycleHistoryGrid({
    required this.sessions,
    required this.cycle,
    required this.onLogCharge,
    this.onViewPattern,
    this.prediction,
    this.compact = false,
    super.key,
  });

  final List<ChargingSession> sessions;
  final ChargingCycle cycle;
  final VoidCallback onLogCharge;

  /// Opens the grid of every cycle. The button is left out when this is null.
  final VoidCallback? onViewPattern;
  final ChargingPrediction? prediction;

  /// The one row home screen version: the title, the row of charges and the
  /// action. It leaves out tooltips too, as they need an [Overlay], which the
  /// offscreen render does not have.
  final bool compact;

  /// Finds the compact card's progress track, which the native home screen
  /// widget fills in.
  static const progressTrackKey = ValueKey('charging-progress-track');

  static const _cycleLen = AppConstants.cycleLength;
  static const _recentCount = 2;
  static const _gap = 7.0;
  static const _padding = 16.0;
  static const _actionWidth = 92.0;
  static const _actionGap = 12.0;
  static const _maxBoxSize = 46.0;

  /// The size of a box in a card [cardWidth] wide, so other screens can show
  /// charges at the same size.
  static double boxSizeFor(double cardWidth) =>
      _boxSize(cardWidth - _padding * 2);

  static double _boxSize(double rowWidth) {
    final room =
        rowWidth -
        _actionWidthFor(rowWidth) -
        _actionGap -
        _gap * (_cycleLen - 1);
    return (room / _cycleLen).clamp(18.0, _maxBoxSize);
  }

  /// Keeps the action from squeezing the boxes on narrow screens.
  static double _actionWidthFor(double rowWidth) =>
      math.min(_actionWidth, rowWidth * 0.3);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final cycles = ChargingCycle.group(sessions);
    final completedCycles = cycles.length - 1;

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: AppSpacing.radiusJumbo,
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.55)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
          padding: compact
              ? const EdgeInsets.fromLTRB(_padding, 14, _padding, 14)
              : const EdgeInsets.fromLTRB(_padding, 14, _padding, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'Charging',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (!compact) ...[
                    const Spacer(),
                    ChargeLegend(scheme: scheme),
                  ] else ...[
                    const Spacer(),
                    if (prediction case final prediction?) ...[
                      _PredictionTrack(key: progressTrackKey, scheme: scheme),
                      const SizedBox(width: 6),
                      Text(
                        AppDateFormatter.monthDay(prediction.nextChargeDate),
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    ChargeLegend(scheme: scheme),
                  ],
                ],
              ),
              if (!compact) ...[
                const SizedBox(height: 2),
                Text(
                  _subtitle(completedCycles),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              SizedBox(height: compact ? 12 : 14),
            LayoutBuilder(
              builder: (context, constraints) => _CycleRow(
                  recent: _recentCharges(cycles),
                  boxSize: _boxSize(constraints.maxWidth),
                  actionWidth: _actionWidthFor(constraints.maxWidth),
                  cycle: cycle,
                  showTooltips: !compact,
                  onLogCharge: onLogCharge,
                  scheme: scheme,
                ),
            ),
            if (!compact) ...[
              const SizedBox(height: 14),
              _NextUpHint(cycle: cycle, hasSessions: sessions.isNotEmpty),
            ],
          ],
        ),
          ),
          // Outside the padding, so the line reaches both edges of the card.
          if (!compact)
            if (onViewPattern case final onViewPattern?) ...[
              Divider(
                height: 1,
                color: scheme.outlineVariant.withValues(alpha: 0.55),
              ),
              Padding(
                padding: const EdgeInsets.all(6),
                child: SizedBox(
                  width: double.infinity,
                  child: TextButton.icon(
                    onPressed: onViewPattern,
                    icon: const Icon(Icons.grid_view_rounded, size: 18),
                    label: const Text('View charging pattern'),
                  ),
                ),
              ),
            ],
        ],
      ),
    );
  }

  String _subtitle(int completedCycles) {
    if (sessions.isEmpty) return 'Each box is one charge, starting with the next';

    final cycleWord = completedCycles == 1 ? 'cycle' : 'cycles';
    return '$completedCycles $cycleWord complete · '
        '${cycle.fastCount}/${cycle.targetFast} fast this cycle';
  }

  /// The latest charges, oldest first, whichever cycles they belong to.
  List<ChargingSession> _recentCharges(List<List<ChargingSession>> cycles) {
    final ordered = cycles.expand((cycle) => cycle).toList();
    return ordered.sublist(math.max(0, ordered.length - _recentCount));
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// The row of boxes and its action
// ─────────────────────────────────────────────────────────────────────────────
class _CycleRow extends StatelessWidget {
  const _CycleRow({
    required this.recent,
    required this.boxSize,
    required this.actionWidth,
    required this.cycle,
    required this.showTooltips,
    required this.onLogCharge,
    required this.scheme,
  });

  final List<ChargingSession> recent;
  final double boxSize;
  final double actionWidth;
  final ChargingCycle cycle;
  final bool showTooltips;
  final VoidCallback onLogCharge;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    const length = CycleHistoryGrid._cycleLen;
    final filledCount = recent.length;

    return Row(
      children: [
        for (var i = 0; i < length; i++)
          Padding(
            padding: EdgeInsets.only(
              right: i == length - 1 ? 0 : CycleHistoryGrid._gap,
            ),
            child: ChargeBox(
              session: i < filledCount ? recent[i] : null,
              hintType: i < filledCount ? null : cycle.typeDue(i - filledCount),
              // The first open slot is the one to log right now.
              isNext: i == filledCount,
              showTooltip: showTooltips,
              size: boxSize,
              scheme: scheme,
            ),
          ),
        const SizedBox(width: CycleHistoryGrid._actionGap),
        SizedBox(
          width: actionWidth,
          child: _LogChargeButton(onPressed: onLogCharge),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Log-charge action (right of the active row)
// ─────────────────────────────────────────────────────────────────────────────
class _LogChargeButton extends StatelessWidget {
  const _LogChargeButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return FilledButton.tonal(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        minimumSize: const Size(0, 34),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        textStyle: theme.textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      child: const FittedBox(
        fit: BoxFit.scaleDown,
        child: Text('Log charge', maxLines: 1),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Footer: what to log next
// ─────────────────────────────────────────────────────────────────────────────
class _NextUpHint extends StatelessWidget {
  const _NextUpHint({required this.cycle, required this.hasSessions});

  final ChargingCycle cycle;
  final bool hasSessions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (IconData icon, String message, Color color) = _hint(scheme);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            message,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }

  (IconData, String, Color) _hint(ColorScheme scheme) {
    if (!hasSessions) {
      return (
        Icons.grid_view_rounded,
        'Log ${cycle.targetFast} fast charges, then a slow one to close the '
            'cycle.',
        scheme.onSurfaceVariant,
      );
    }

    if (cycle.isComplete) {
      return (
        Icons.restart_alt_rounded,
        'Cycle ${cycle.cycleNumber - 1} complete — cycle ${cycle.cycleNumber} '
            'needs ${cycle.targetFast} fast charges, then a slow one.',
        scheme.primary,
      );
    }

    if (cycle.needsFast) {
      final remaining = cycle.fastRemaining;
      return (
        ChargingType.fast.icon,
        '$remaining more fast ${remaining == 1 ? 'charge' : 'charges'} '
            'before the slow one.',
        ChargingType.fast.color(scheme),
      );
    }

    return (
      ChargingType.slow.icon,
      'Slow charge next to close cycle ${cycle.cycleNumber}.',
      ChargingType.slow.color(scheme),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Prediction track — the empty bar shown inside the compact card header
// ─────────────────────────────────────────────────────────────────────────────
/// Only the track is drawn here. The fill depends on today's date, so the
/// native widget paints it and can move it on without the app being opened.
class _PredictionTrack extends StatelessWidget {
  const _PredictionTrack({required this.scheme, super.key});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) => Container(
    width: 72,
    height: 8,
    decoration: BoxDecoration(
      color: scheme.primary.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(99),
    ),
  );
}
