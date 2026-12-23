import 'dart:math' as math;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/date_formatter.dart';
import '../../domain/entities/charging_cycle.dart';
import '../../domain/entities/charging_session.dart';
import '../bloc/charging_bloc.dart';
import '../bloc/charging_state.dart';
import '../widgets/charge_box.dart';
import '../widgets/cycle_history_grid.dart';
import '../widgets/empty_state.dart';
import '../widgets/frosted_bar.dart';
import 'dashboard_page.dart';

Future<void> openChargingPattern(BuildContext context) {
  final bloc = context.read<ChargingBloc>();
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          BlocProvider.value(value: bloc, child: const ChargingPatternPage()),
    ),
  );
}

/// Every logged charge as one continuous line, oldest first, that runs on from
/// row to row. A tinted, bordered background marks each stretch that followed
/// the pattern, and the next few charges due follow the latest one.
class ChargingPatternPage extends StatelessWidget {
  const ChargingPatternPage({super.key});

  static const _horizontal = 16.0;
  static const _minDue = 2;
  static const _maxDue = 5;

  @override
  Widget build(BuildContext context) => Scaffold(
    extendBodyBehindAppBar: true,
    appBar: AppBar(
      flexibleSpace: const SizedBox.expand(child: FrostedBar()),
      toolbarHeight: FrostedBar.toolbarHeight,
      title: const Text('Charging pattern'),
      actions: [
        ChargeLegend(scheme: Theme.of(context).colorScheme),
        const SizedBox(width: 16),
      ],
    ),
    body: BlocBuilder<ChargingBloc, ChargingState>(
      buildWhen: (previous, current) =>
          !identical(previous.sessions, current.sessions),
      builder: (context, state) {
        if (state.sessions.isEmpty) {
          return const EmptyState(
            icon: Icons.grid_view_rounded,
            title: 'No charges yet',
            message: 'Your charging pattern will show here once you log one.',
          );
        }

        final cycles = ChargingCycle.group(state.sessions);
        final charges = cycles.expand((cycle) => cycle).toList(growable: false);
        // The body runs behind the bar, so this includes the bar's height.
        final insets = MediaQuery.paddingOf(context);

        return LayoutBuilder(
          builder: (context, constraints) {
            final width =
                math.min(constraints.maxWidth, dashboardMaxWidth) -
                _horizontal * 2;
            final boxSize = CycleHistoryGrid.boxSizeFor(width);
            final columns = math.max(1, width ~/ (boxSize + _ChargeRow.gap));
            final marks = _marksByRow(cycles, columns);
            // Enough to finish the row, within limits.
            final dueCount = (columns - charges.length % columns).clamp(
              _minDue,
              _maxDue,
            );
            final slots = <_Slot>[
              for (final charge in charges)
                (charge: charge, due: null, isNext: false),
              for (var i = 0; i < dueCount; i++)
                (charge: null, due: state.cycle.typeDue(i), isNext: i == 0),
            ];

            return ListView.separated(
              padding: EdgeInsets.fromLTRB(
                _horizontal,
                insets.top + 16,
                _horizontal,
                insets.bottom + 24,
              ),
              itemCount: (slots.length / columns).ceil(),
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, row) => Center(
                child: _ChargeRow(
                  slots: slots
                      .skip(row * columns)
                      .take(columns)
                      .toList(growable: false),
                  columns: columns,
                  marks: marks[row] ?? const [],
                  boxSize: boxSize,
                ),
              ),
            );
          },
        );
      },
    ),
  );

  /// Where the stretches that followed the pattern fall in each row. One that
  /// crosses into the next row is split into a mark for each.
  static Map<int, List<_Mark>> _marksByRow(
    List<List<ChargingSession>> cycles,
    int columns,
  ) {
    final marks = <int, List<_Mark>>{};
    var start = 0;
    for (final cycle in cycles) {
      final end = start + cycle.length;
      if (ChargingCycle.followsPattern(cycle)) {
        for (var from = start; from < end;) {
          final row = from ~/ columns;
          final to = math.min(end, (row + 1) * columns);
          (marks[row] ??= []).add((
            first: from % columns,
            last: (to - 1) % columns,
            isStart: from == start,
            isEnd: to == end,
          ));
          from = to;
        }
      }
      start = end;
    }
    return marks;
  }
}

/// A logged charge, or the type of one still due.
typedef _Slot = ({ChargingSession? charge, ChargingType? due, bool isNext});

/// The columns a highlight covers in one row, and whether the stretch
/// starts and ends there or carries on in the row before or after.
typedef _Mark = ({int first, int last, bool isStart, bool isEnd});

class _ChargeRow extends StatelessWidget {
  const _ChargeRow({
    required this.slots,
    required this.columns,
    required this.marks,
    required this.boxSize,
  });

  /// Space between boxes, wide enough for the borders of two neighbours.
  static const gap = 10.0;

  final List<_Slot> slots;
  final int columns;
  final List<_Mark> marks;
  final double boxSize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cell = boxSize + gap;

    return CustomPaint(
      painter: _MarkPainter(
        marks: marks,
        cell: cell,
        radius: boxSize * 0.24 + _MarkPainter.inset,
        color: scheme.primary,
      ),
      child: SizedBox(
        width: cell * columns,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (:charge, :due, :isNext) in slots)
              Padding(
                padding: const EdgeInsets.all(gap / 2),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ChargeBox(
                      session: charge,
                      hintType: due,
                      isNext: isNext,
                      showTooltip: true,
                      size: boxSize,
                      scheme: scheme,
                    ),
                    if (charge != null) ...[
                      const SizedBox(height: 4),
                      SizedBox(
                        width: boxSize,
                        // Shrinks the date when large text would not fit.
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            AppDateFormatter.monthDay(charge.chargedAt),
                            maxLines: 1,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              height: 1.2,
                              letterSpacing: 0,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Highlights behind the marked boxes, in the style of the home page's next
/// charge card. They are left open on the side where the stretch carries on in
/// another row.
class _MarkPainter extends CustomPainter {
  const _MarkPainter({
    required this.marks,
    required this.cell,
    required this.radius,
    required this.color,
  });

  /// Keeps the highlights of neighbouring stretches apart.
  static const inset = 1.5;

  final List<_Mark> marks;
  final double cell;
  final double radius;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = color.withValues(alpha: 0.16);
    final border = Paint()
      ..color = color.withValues(alpha: 0.4)
      ..style = PaintingStyle.stroke;

    for (final mark in marks) {
      final left = mark.first * cell;
      final right = (mark.last + 1) * cell;
      // An open side runs past the clip, which cuts off its border and corners.
      final outline = RRect.fromLTRBR(
        mark.isStart ? left + inset : left - radius * 2,
        inset,
        mark.isEnd ? right - inset : right + radius * 2,
        size.height - inset,
        Radius.circular(radius),
      );

      canvas
        ..save()
        ..clipRect(Rect.fromLTRB(left, 0, right, size.height))
        ..drawRRect(outline, fill)
        ..drawRRect(outline, border)
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.marks != marks ||
      old.cell != cell ||
      old.radius != radius ||
      old.color != color;
}
