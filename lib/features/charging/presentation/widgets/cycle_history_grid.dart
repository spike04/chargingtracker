import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../domain/entities/charging_cycle.dart';
import '../../domain/entities/charging_prediction.dart';
import '../../domain/entities/charging_session.dart';
import '../utils/charging_type_ui.dart';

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
    this.prediction,
    this.compact = false,
    super.key,
  });

  final List<ChargingSession> sessions;
  final ChargingCycle cycle;
  final VoidCallback onLogCharge;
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
  static const _actionWidth = 92.0;
  static const _actionGap = 12.0;
  static const _maxBoxSize = 46.0;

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
        child: Padding(
          padding: compact
              ? const EdgeInsets.fromLTRB(16, 14, 16, 14)
              : const EdgeInsets.fromLTRB(16, 14, 16, 12),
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
                    _Legend(scheme: scheme),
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
                    _Legend(scheme: scheme),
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
              builder: (context, constraints) {
                const gaps = _gap * (_cycleLen - 1);
                // Keep the action from squeezing the boxes on narrow screens.
                final actionWidth = math.min(
                  _actionWidth,
                  constraints.maxWidth * 0.3,
                );
                final room =
                    constraints.maxWidth - actionWidth - _actionGap - gaps;
                final boxSize = (room / _cycleLen).clamp(18.0, _maxBoxSize);

                return _CycleRow(
                  recent: _recentCharges(cycles),
                  boxSize: boxSize,
                  actionWidth: actionWidth,
                  cycle: cycle,
                  showTooltips: !compact,
                  onLogCharge: onLogCharge,
                  scheme: scheme,
                );
              },
            ),
            if (!compact) ...[
              const SizedBox(height: 14),
              _NextUpHint(cycle: cycle, hasSessions: sessions.isNotEmpty),
            ],
          ],
        ),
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
            child: _ChargeBox(
              session: i < filledCount ? recent[i] : null,
              hintType: i < filledCount ? null : _typeDue(i - filledCount),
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

  /// The type of the charge due [position] places after the next one: the fast
  /// charges left in this cycle, its slow charge, then whole cycles after that.
  ChargingType _typeDue(int position) {
    final afterFast = position - cycle.fastRemaining;
    final isSlow = afterFast >= 0 && afterFast % (cycle.targetFast + 1) == 0;
    return isSlow ? ChargingType.slow : ChargingType.fast;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Individual box
// ─────────────────────────────────────────────────────────────────────────────
class _ChargeBox extends StatelessWidget {
  const _ChargeBox({
    required this.session,
    required this.hintType,
    required this.isNext,
    required this.showTooltip,
    required this.size,
    required this.scheme,
  });

  final ChargingSession? session;
  final ChargingType? hintType;
  final bool isNext;
  final bool showTooltip;
  final double size;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final filled = session;

    if (filled == null) {
      return _EmptyBox(
        size: size,
        scheme: scheme,
        hintType: hintType,
        isNext: isNext,
        showTooltip: showTooltip,
      );
    }

    final color = _tint(filled.type.color(scheme), filled.addedPercentage);

    final box = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(size * 0.24),
        border: Border.all(
          color: filled.type.color(scheme).withValues(alpha: 0.85),
        ),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.28),
            blurRadius: 7,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Center(
        child: Icon(
          filled.type.icon,
          size: size * 0.44,
          color: Colors.white.withValues(alpha: 0.92),
        ),
      ),
    );

    if (!showTooltip) return box;

    return Tooltip(
      message:
          '${filled.type.label} charge · +${filled.addedPercentage}%\n'
          '${AppDateFormatter.dateTime(filled.chargedAt)}',
      waitDuration: const Duration(milliseconds: 350),
      child: box,
    );
  }

  /// Relative shade: heavier charges are brighter, top-ups are faint.
  Color _tint(Color base, int addedPercentage) {
    final level = switch (addedPercentage) {
      >= 60 => 1.0,
      >= 35 => 0.82,
      >= 18 => 0.6,
      _ => 0.38,
    };
    return Color.lerp(base.withValues(alpha: 0.38), base, level)!;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Empty slot — shows the charge that belongs in it. Fast slots carry a faint
// teal bolt, the slow slot that closes the cycle carries amber, which turns
// strong once the slow charge is the one that is due.
// ─────────────────────────────────────────────────────────────────────────────
class _EmptyBox extends StatelessWidget {
  const _EmptyBox({
    required this.size,
    required this.scheme,
    required this.hintType,
    required this.isNext,
    required this.showTooltip,
  });

  final double size;
  final ColorScheme scheme;
  final ChargingType? hintType;
  final bool isNext;
  final bool showTooltip;

  @override
  Widget build(BuildContext context) {
    final hint = hintType;
    final accent = hint?.color(scheme);
    final isSlowDue = isNext && hint == ChargingType.slow;

    final fill = accent == null
        ? scheme.onSurface.withValues(alpha: 0.04)
        : accent.withValues(alpha: isSlowDue ? 0.22 : (isNext ? 0.16 : 0.08));
    final border = accent == null
        ? scheme.onSurface.withValues(alpha: 0.16)
        : accent.withValues(alpha: isSlowDue ? 0.7 : (isNext ? 0.45 : 0.28));

    final box = SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        foregroundPainter: _DashedBorderPainter(
          color: border,
          radius: size * 0.24,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(size * 0.24),
          ),
          child: accent == null
              ? null
              : Center(
                  child: Icon(
                    hint!.icon,
                    size: size * 0.4,
                    color: accent.withValues(alpha: isNext ? 0.9 : 0.55),
                  ),
                ),
        ),
      ),
    );

    if (hint == null || !showTooltip) return box;

    return Tooltip(
      message: isNext
          ? '${hint.label} charge needed next'
          : '${hint.label} charge slot',
      waitDuration: const Duration(milliseconds: 350),
      child: box,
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
// Legend
// ─────────────────────────────────────────────────────────────────────────────
class _Legend extends StatelessWidget {
  const _Legend({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _LegendDot(color: ChargingType.fast.color(scheme)),
        const SizedBox(width: 4),
        Text('Fast', style: theme.textTheme.labelSmall),
        const SizedBox(width: 10),
        _LegendDot(color: ChargingType.slow.color(scheme)),
        const SizedBox(width: 4),
        Text('Slow', style: theme.textTheme.labelSmall),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 10,
    height: 10,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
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

// ─────────────────────────────────────────────────────────────────────────────
// Dashed border painter for open slots
// ─────────────────────────────────────────────────────────────────────────────
class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0.75, 0.75, size.width - 1.5, size.height - 1.5),
      Radius.circular(radius),
    );

    const dashLen = 4.0;
    const gapLen = 3.0;

    final path = Path()..addRRect(rrect);
    final metrics = path.computeMetrics().first;
    final total = metrics.length;

    var dist = 0.0;
    while (dist < total) {
      final end = (dist + dashLen).clamp(0.0, total);
      canvas.drawPath(metrics.extractPath(dist, end), paint);
      dist += dashLen + gapLen;
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) =>
      old.color != color || old.radius != radius;
}
