import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/date_formatter.dart';
import '../../domain/entities/charging_session.dart';
import '../utils/charging_type_ui.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Individual box
// ─────────────────────────────────────────────────────────────────────────────
class ChargeBox extends StatelessWidget {
  const ChargeBox({
    required this.session,
    required this.hintType,
    required this.isNext,
    required this.showTooltip,
    required this.size,
    required this.scheme,
    super.key,
  });

  /// The logged charge, or null for a slot still to be filled.
  final ChargingSession? session;

  /// The charge that belongs in an empty slot.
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
// Legend
// ─────────────────────────────────────────────────────────────────────────────
class ChargeLegend extends StatelessWidget {
  const ChargeLegend({required this.scheme, super.key});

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
