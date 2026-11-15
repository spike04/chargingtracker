import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/entities/charging_prediction.dart';

class NextChargePredictionCard extends StatefulWidget {
  const NextChargePredictionCard({required this.prediction, super.key});

  final ChargingPrediction prediction;

  @override
  State<NextChargePredictionCard> createState() =>
      _NextChargePredictionCardState();
}

class _NextChargePredictionCardState extends State<NextChargePredictionCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _pulse;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat(reverse: true);

    _pulse = CurvedAnimation(parent: _controller, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = scheme.primary;
    final fill = widget.prediction.fillFraction;
    final isOverdue = widget.prediction.urgency == PredictionUrgency.soon;
    final (IconData icon, String dateLine, String statusLine) = _copy(
      widget.prediction,
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (context, child) => CustomPaint(
          painter: _PulseFillPainter(
            fraction: fill,
            pulse: _pulse.value,
            color: accent,
            baseAlpha: isOverdue ? 0.20 : 0.12,
          ),
          child: child,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: accent.withValues(alpha: 0.28)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Icon(icon, size: 14, color: accent),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      dateLine,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      statusLine,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  (IconData, String, String) _copy(ChargingPrediction p) {
    final date = _fmt(p.nextChargeDate);

    return switch (p.urgency) {
      PredictionUrgency.soon => (
        Icons.battery_alert_rounded,
        'Next charge was around $date',
        'Charging may already be due',
      ),
      PredictionUrgency.tomorrow => (
        Icons.bolt_rounded,
        'Next charge around $date',
        'Could be due around tomorrow',
      ),
      PredictionUrgency.laterThisWeek => (
        Icons.calendar_today_rounded,
        'Next charge around $date',
        'Likely later this week',
      ),
      PredictionUrgency.dateAhead => (
        Icons.event_rounded,
        'Next charge around $date',
        'Based on your charging pattern',
      ),
    };
  }

  String _fmt(DateTime date) => DateFormat('MMM d, yyyy').format(date);
}

/// Paints a solid left-to-right fill that breathes — the opacity gently
/// cycles between [baseAlpha] and [baseAlpha + 0.08] driven by [pulse].
class _PulseFillPainter extends CustomPainter {
  const _PulseFillPainter({
    required this.fraction,
    required this.pulse,
    required this.color,
    required this.baseAlpha,
  });

  final double fraction;
  final double pulse;
  final Color color;
  final double baseAlpha;

  @override
  void paint(Canvas canvas, Size size) {
    if (fraction <= 0) return;

    final alpha = baseAlpha + 0.08 * pulse;

    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width * fraction, size.height),
      Paint()
        ..color = color.withValues(alpha: alpha)
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(_PulseFillPainter old) =>
      old.fraction != fraction ||
      old.pulse != pulse ||
      old.color != color ||
      old.baseAlpha != baseAlpha;
}
