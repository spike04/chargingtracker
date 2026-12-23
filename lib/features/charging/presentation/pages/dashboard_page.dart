import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../domain/entities/charging_summary.dart';
import '../bloc/charging_bloc.dart';
import '../bloc/charging_event.dart';
import '../bloc/charging_state.dart';
import '../utils/charging_backup_actions.dart';
import '../utils/refresh_charging_data.dart';
import '../widgets/add_session_sheet.dart';
import '../widgets/async_state_views.dart';
import '../widgets/cycle_history_grid.dart';
import '../widgets/empty_state.dart';
import '../widgets/frosted_bar.dart';
import '../widgets/next_charge_prediction_card.dart';
import '../widgets/session_card.dart';
import '../widgets/stat_card.dart';
import 'charging_pattern_page.dart';

const _horizontal = 16.0;

/// Widest the dashboard's content gets.
const dashboardMaxWidth = 1100.0;

/// How many sessions "Recent activity" lists; "View all" has the rest.
const _recentCount = 10;

enum _BackupAction { export, import }

class DashboardPage extends StatelessWidget {
  const DashboardPage({required this.onViewAll, super.key});

  final VoidCallback onViewAll;

  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<ChargingBloc, ChargingState>(
    builder: (context, state) {
      if (state.status == ChargingStatus.initial ||
          (state.isLoading && state.sessions.isEmpty)) {
        return const ChargingLoadingView(title: AppConstants.appName);
      }

      if (state.status == ChargingStatus.failure && state.sessions.isEmpty) {
        return ChargingErrorView(
          title: AppConstants.appName,
          message:
              state.errorMessage ??
              'Your charging history could not be loaded.',
          onRetry: () =>
              context.read<ChargingBloc>().add(const ChargingLoadRequested()),
        );
      }

      return Scaffold(
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          flexibleSpace: const SizedBox.expand(child: FrostedBar()),
          toolbarHeight: FrostedBar.toolbarHeight,
          titleSpacing: 16,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(AppConstants.appName),
              Text(
                '${AppDateFormatter.fullDate(DateTime.now())}  ·  '
                '${state.summary.totalSessions} sessions',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Refresh',
              onPressed: state.isLoading
                  ? null
                  : () => context.read<ChargingBloc>().add(
                      const ChargingRefreshRequested(),
                    ),
              icon: const Icon(Icons.refresh_rounded),
            ),
            PopupMenuButton<_BackupAction>(
              tooltip: 'Backup',
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (action) => switch (action) {
                _BackupAction.export => exportChargingBackup(context),
                _BackupAction.import => importChargingBackup(context),
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: _BackupAction.export,
                  child: Text('Export backup'),
                ),
                PopupMenuItem(
                  value: _BackupAction.import,
                  child: Text('Import backup'),
                ),
              ],
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: dashboardMaxWidth),
            child: RefreshIndicator(
              onRefresh: () => refreshChargingData(context),
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.only(top: 8, bottom: 110),
                    sliver: SliverList.list(
                      children: [
                        // The bar floats over the list, which has to start below it.
                        SizedBox(
                          height:
                              MediaQuery.paddingOf(context).top +
                              FrostedBar.toolbarHeight +
                              8,
                        ),
                        if (state.prediction != null)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              _horizontal,
                              0,
                              _horizontal,
                              16,
                            ),
                            child: NextChargePredictionCard(
                              prediction: state.prediction!,
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: _horizontal,
                          ),
                          child: CycleHistoryGrid(
                            sessions: state.sessions,
                            cycle: state.cycle,
                            prediction: state.prediction,
                            onLogCharge: () =>
                                openChargingSessionSheet(context),
                            onViewPattern: () => openChargingPattern(context),
                          ),
                        ),
                        const SizedBox(height: 24),
                        const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: _horizontal,
                          ),
                          child: _SectionHeader(
                            title: 'At a glance',
                            subtitle: 'Your charging habits in numbers',
                          ),
                        ),
                        const SizedBox(height: 12),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: _horizontal,
                          ),
                          child: _StatsGrid(summary: state.summary),
                        ),
                        const SizedBox(height: 24),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: _horizontal,
                          ),
                          child: _SectionHeader(
                            title: 'Recent activity',
                            subtitle: state.sessions.isEmpty
                                ? 'Your latest sessions will show here'
                                : 'Your most recent charging sessions',
                            action: TextButton(
                              onPressed: onViewAll,
                              child: const Text('View all'),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        if (state.sessions.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: _horizontal,
                            ),
                            child: SizedBox(
                              height: 280,
                              child: EmptyState(
                                icon: Icons.ev_station_outlined,
                                title: 'No charging sessions yet',
                                message:
                                    'Log your first charge to start '
                                    'tracking your fast and slow cycles.',
                              ),
                            ),
                          )
                        else
                          for (final session in state.sessions.take(_recentCount)) ...[
                            SessionCard(
                              session: session,
                              onEdit: () => openChargingSessionSheet(
                                context,
                                session: session,
                              ),
                            ),
                            Divider(
                              height: 1,
                              color: Theme.of(context)
                                  .colorScheme
                                  .outlineVariant
                                  .withValues(alpha: 0.35),
                            ),
                          ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _StatsGrid extends StatelessWidget {
  const _StatsGrid({required this.summary});

  final ChargingSummary summary;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final items = <({String label, String value, IconData icon, Color color})>[
      (
        label: 'Total',
        value: '${summary.totalSessions}',
        icon: Icons.ev_station_rounded,
        color: const Color(0xFF0EA5E9),
      ),
      (
        label: 'Fast',
        value: '${summary.fastCount}',
        icon: Icons.bolt_rounded,
        color: scheme.primary,
      ),
      (
        label: 'Slow',
        value: '${summary.slowCount}',
        icon: Icons.battery_charging_full_rounded,
        color: const Color(0xFFF59E0B),
      ),
      (
        label: 'Avg ${summary.averagePercentageAdded.toStringAsFixed(0)}%',
        value: '${summary.totalPercentageAdded}%',
        icon: Icons.trending_up_rounded,
        color: const Color(0xFF3B82F6),
      ),
      (
        label: 'Total spent',
        value: 'Rs ${NumberFormat.decimalPattern().format(summary.totalCost)}',
        icon: Icons.payments_rounded,
        color: const Color(0xFF22C55E),
      ),
      (
        label: 'Total energy',
        value:
            '${NumberFormat.decimalPattern().format(summary.totalEnergyKwh)}'
            ' kWh',
        icon: Icons.electric_meter_rounded,
        color: const Color(0xFF8B5CF6),
      ),
    ];

    return Column(
      children: [
        _StatsRow(items: items.sublist(0, 4)),
        const SizedBox(height: 12),
        // The money and energy tiles get the whole second row.
        _StatsRow(items: items.sublist(4)),
      ],
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.items});

  final List<({String label, String value, IconData icon, Color color})> items;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var i = 0; i < items.length; i++) ...[
        if (i > 0) const SizedBox(width: 12),
        Expanded(
          child: SizedBox(
            height: 72,
            child: StatCard(
              label: items[i].label,
              value: items[i].value,
              icon: items[i].icon,
              accent: items[i].color,
            ),
          ),
        ),
      ],
    ],
  );
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.subtitle,
    this.action,
  });

  final String title;
  final String subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleLarge),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
        if (action != null) ...[const SizedBox(width: 8), action!],
      ],
    );
  }
}
