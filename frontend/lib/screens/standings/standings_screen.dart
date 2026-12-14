import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/debt_formatter.dart';
import '../../models/fantasy_debt.dart';
import '../../providers/clause_provider.dart';
import '../../providers/user_provider.dart';
import '../../repositories/fantasy_repository.dart';
import '../../widgets/app_top_bar.dart';
import '../../widgets/departed_skull.dart';
import 'records_tab.dart';

class StandingsScreen extends StatefulWidget {
  const StandingsScreen({super.key});

  @override
  State<StandingsScreen> createState() => _StandingsScreenState();
}

class _StandingsScreenState extends State<StandingsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController =
      TabController(length: 2, vsync: this);
  // Last loaded "Tabla general" (and its chart data), kept in memory for the app process only, never on
  // disk. Screens are rebuilt on every visit, so the cache is static: re-entering shows the last table
  // immediately instead of a spinner. It's replaced whenever a load finishes and is gone on the next app
  // start.
  static List<FantasyDebt>? _cachedDebts;
  static List<int>? _cachedPendingWeeks;
  static List<FantasyDebtHistoryPoint>? _cachedHistoryPoints;
  static DateTime? _cachedAt;

  // Re-entering within this window just shows the cached table; after it, the table is refreshed once
  // in the background. Matches the 10-minute sync cycle.
  static const Duration _cacheTtl = Duration(minutes: 10);

  bool _isLoading = true;
  // True once a table (cached or freshly loaded) is available to show.
  bool _hasData = false;
  String? _error;
  List<FantasyDebt> _debts = [];
  List<int> _pendingWeeks = [];
  List<FantasyDebtHistoryPoint> _debtHistoryPoints = [];

  @override
  void initState() {
    super.initState();
    final cachedDebts = _cachedDebts;
    if (cachedDebts != null) {
      _debts = cachedDebts;
      _pendingWeeks = _cachedPendingWeeks ?? const [];
      _debtHistoryPoints = _cachedHistoryPoints ?? const [];
      _isLoading = false;
      _hasData = true;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final cachedAt = _cachedAt;
      final stale =
          cachedAt == null || DateTime.now().difference(cachedAt) > _cacheTtl;
      if (!_hasData || stale) _load();
      context.read<UserProvider>().refreshAll();
      context.read<ClauseProvider>().loadHistory();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    // With a table already on screen the refresh is silent: the table stays
    // visible (no spinner) and is replaced when the new data arrives.
    final silent = _hasData;
    if (!silent) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }
    try {
      final repo = context.read<FantasyRepository>();
      // Independent requests, fetched together; the chart data is a separate dataset built by the backend,
      // not derived from `snapshot`.
      final results = await Future.wait([
        repo.fetchDebts(),
        repo.fetchDebtsHistory(),
      ]);
      final snapshot = results[0] as FantasyDebtsSnapshot;
      final history = results[1] as FantasyDebtHistory;
      // Keep the cache up to date even if the user already left the screen.
      _cachedDebts = snapshot.managers;
      _cachedPendingWeeks = snapshot.pendingWeeks;
      _cachedHistoryPoints = history.points;
      _cachedAt = DateTime.now();
      if (!mounted) return;
      setState(() {
        _debts = snapshot.managers;
        _pendingWeeks = snapshot.pendingWeeks;
        _debtHistoryPoints = history.points;
        _hasData = true;
        _error = null;
      });
    } catch (e) {
      // A failed silent refresh keeps the table that is already showing.
      if (mounted && !silent) {
        setState(() => _error = ApiClient.messageFromError(e));
      }
    } finally {
      if (mounted && !silent) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        automaticallyImplyLeading: false,
        titleSpacing: 20,
        title: AppTopBar(
          showBack: true,
          title: 'Clasificación',
          onBack: () => context.go('/players'),
        ),
        bottom: TabBar(
          controller: _tabController,
          labelStyle:
              AppTextStyles.mono(fontSize: 11, fontWeight: FontWeight.w700),
          unselectedLabelStyle:
              AppTextStyles.mono(fontSize: 11, fontWeight: FontWeight.w500),
          labelColor: AppColors.primaryGreen,
          unselectedLabelColor: AppColors.textSecondary,
          indicatorColor: AppColors.primaryGreen,
          tabs: const [
            Tab(text: 'TABLA GENERAL'),
            Tab(text: 'RÉCORDS Y HITOS'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _DebtsTab(
            isLoading: _isLoading,
            error: _error,
            debts: _debts,
            pendingWeeks: _pendingWeeks,
            onRetry: _load,
          ),
          RecordsTab(
            header: _debtHistoryPoints.isNotEmpty
                ? DebtHistoryChart(points: _debtHistoryPoints)
                : null,
          ),
        ],
      ),
    );
  }
}

/// Debt per manager, computed server-side from LALIGA's per-jornada points (see
/// `FantasyRepository.fetchDebts()` / `FantasySyncService.getLeagueDebts()` for the rule and tie
/// handling), ordered by who owes the most.
class _DebtsTab extends StatelessWidget {
  const _DebtsTab({
    required this.isLoading,
    required this.error,
    required this.debts,
    required this.pendingWeeks,
    required this.onRetry,
  });

  final bool isLoading;
  final String? error;
  final List<FantasyDebt> debts;
  final List<int> pendingWeeks;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final showBanner = !isLoading && error == null && pendingWeeks.isNotEmpty;
    // Managers who left the league go last, outside the ranking (the backend already sorts them last).
    final active = debts.where((d) => !d.departed).toList();
    final departed = debts.where((d) => d.departed).toList();

    return RefreshIndicator(
      onRefresh: onRetry,
      child: Column(
        children: [
          if (showBanner)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: _PendingWeeksBanner(weeks: pendingWeeks),
            ),
          Expanded(
            child: isLoading
                ? const Center(child: CircularProgressIndicator())
                : error != null
                    ? ListView(
                        children: [
                          const SizedBox(height: 100),
                          Center(
                            child: Column(
                              children: [
                                Text(error!,
                                    style: const TextStyle(
                                        color: AppColors.textSecondary)),
                                const SizedBox(height: 12),
                                OutlinedButton(
                                    onPressed: onRetry,
                                    child: const Text('Reintentar')),
                              ],
                            ),
                          ),
                        ],
                      )
                    : debts.isEmpty
                        ? ListView(
                            children: const [
                              SizedBox(height: 100),
                              Center(
                                child: Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 32),
                                  child: Text(
                                    'Todavía no hay jornadas terminadas suficientes para calcular lo que debe cada manager.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                        color: AppColors.textSecondary),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : ListView(
                            padding: const EdgeInsets.all(20),
                            children: [
                              for (var index = 0;
                                  index < active.length;
                                  index++) ...[
                                if (index > 0) const SizedBox(height: 10),
                                DebtRow(
                                    rank: index + 1, debt: active[index]),
                              ],
                              for (final debt in departed) ...[
                                const SizedBox(height: 10),
                                DebtRow(debt: debt),
                              ],
                            ],
                          ),
          ),
        ],
      ),
    );
  }
}

/// One row of "Tabla general". Without [rank] it is a manager who left the league: greyed out, with a
/// skull instead of the position and his frozen amount.
class DebtRow extends StatelessWidget {
  const DebtRow({super.key, required this.debt, this.rank});

  final FantasyDebt debt;
  final int? rank;

  @override
  Widget build(BuildContext context) {
    final departed = rank == null;
    final amountColor = departed
        ? DepartedStyle.text
        : debt.debtCents > 0
            ? AppColors.dangerRed
            : AppColors.primaryGreen;

    return Card(
      color: departed ? DepartedStyle.background : null,
      shape: departed
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: const BorderSide(color: DepartedStyle.border),
            )
          : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            SizedBox(
              width: 28,
              child: departed
                  ? const DepartedSkull(size: 22)
                  : Text(
                      '$rank',
                      style: AppTextStyles.mono(
                          fontWeight: FontWeight.bold,
                          color: AppColors.textSecondary),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    debt.managerName,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.headline(
                      fontSize: 16,
                      color: departed ? DepartedStyle.text : null,
                    ),
                  ),
                  if (departed) ...[
                    const SizedBox(height: 2),
                    Text(
                      'ABANDONÓ LA LIGA',
                      style: AppTextStyles.mono(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: DepartedStyle.mutedText)
                          .copyWith(letterSpacing: 0.8),
                    ),
                  ],
                ],
              ),
            ),
            Text(
              DebtFormatter.format(debt.debtCents),
              style: AppTextStyles.mono(
                  color: amountColor, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }
}

/// Danger notice above the debt table when at least one jornada has a pending match and was excluded
/// from the calculation. `weeks` comes from the backend's per-jornada calendar check, so it updates
/// itself when that jornada's last match finishes.
class _PendingWeeksBanner extends StatelessWidget {
  const _PendingWeeksBanner({required this.weeks});

  final List<int> weeks;

  static String _weeksList(List<int> weeks) {
    final sorted = [...weeks]..sort();
    if (sorted.length == 1) return 'Jornada ${sorted.first}';
    if (sorted.length == 2) return 'Jornadas ${sorted[0]} y ${sorted[1]}';
    final allButLast = sorted.sublist(0, sorted.length - 1).join(', ');
    return 'Jornadas $allButLast y ${sorted.last}';
  }

  @override
  Widget build(BuildContext context) {
    final subtitle = weeks.length == 1
        ? 'Esta jornada todavía no ha terminado y no se ha incluido en el cálculo.'
        : 'Estas jornadas todavía no han terminado y no se han incluido en el cálculo.';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.dangerRed.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.dangerRed.withOpacity(0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.pending_actions_rounded,
              size: 18, color: AppColors.dangerRed),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_weeksList(weeks)} en curso',
                  style: AppTextStyles.headline(
                      fontSize: 13, color: AppColors.dangerRed),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: AppTextStyles.body(
                      fontSize: 12, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One line per manager with the accumulated debt after each finished jornada (`GET
/// /fantasy/debts/history`, same calculation as "Tabla general"). Shown as the header of "Récords y
/// hitos" (`RecordsTab.header`).
///
/// Every jornada gets a fixed, comfortable width: with few jornadas the chart fills the card, with many
/// it scrolls horizontally (opening at the latest one) while the euro axis stays fixed on the left.
/// Instead of a floating tooltip (which could go off screen), tapping a jornada marks it and the panel
/// under the chart lists every manager's amount at that jornada and what it added. A manager who left
/// the league is drawn as a grey dashed line, only where his amount is known.
class DebtHistoryChart extends StatefulWidget {
  const DebtHistoryChart({super.key, required this.points});

  final List<FantasyDebtHistoryPoint> points;

  @override
  State<DebtHistoryChart> createState() => _DebtHistoryChartState();
}

class _DebtHistoryChartState extends State<DebtHistoryChart> {
  static const _palette = <Color>[
    AppColors.primaryGreen,
    AppColors.infoBlue,
    AppColors.dangerRed,
    AppColors.pendingYellow,
    Color(0xFFB48CFF),
    Color(0xFFFF9F43),
    Color(0xFFFF6FB5),
    Color(0xFF2DD4BF),
    Color(0xFF7C9CFF),
    Color(0xFFA3E635),
    Color(0xFFF87171),
    Color(0xFFE2E8F0),
  ];

  /// Y axis steps, in cents: the first one giving at most 4 grid lines is used, so labels are always
  /// round amounts and never repeat.
  static const _stepsCents = [25, 50, 100, 200, 250, 500, 1000, 2000, 2500, 5000, 10000];

  static const double _chartHeight = 200;
  static const double _bottomReserved = 24;
  static const double _topPadding = 10;
  static const double _axisWidth = 40;
  static const double _jornadaWidth = 44;

  final _scrollController = ScrollController();
  int? _selected;

  List<FantasyDebtHistoryPoint> get points => widget.points;

  int get _selectedIndex =>
      (_selected ?? points.length - 1).clamp(0, points.length - 1);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToEnd());
  }

  @override
  void didUpdateWidget(DebtHistoryChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.points.length != points.length) {
      _selected = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToEnd());
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToEnd() {
    if (!mounted || !_scrollController.hasClients) return;
    _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
  }

  /// Every manager that appears in any point (the roster can change between jornadas): active ones in
  /// their first-seen order, departed ones last.
  List<FantasyDebt> _managers() {
    final seen = <String, FantasyDebt>{};
    for (final p in points) {
      for (final m in p.managers) {
        seen.putIfAbsent(m.managerId, () => m);
      }
    }
    final all = seen.values.toList();
    return [
      ...all.where((m) => !m.departed),
      ...all.where((m) => m.departed),
    ];
  }

  int? _debtCentsAt(int pointIndex, String managerId) {
    for (final m in points[pointIndex].managers) {
      if (m.managerId == managerId) return m.debtCents;
    }
    return null;
  }

  static String _axisEuros(int cents) => cents % 100 == 0
      ? '${cents ~/ 100}€'
      : '${(cents / 100).toStringAsFixed(2).replaceAll('.', ',')}€';

  @override
  Widget build(BuildContext context) {
    final managers = _managers();
    Color colorOf(int mi) => managers[mi].departed
        ? DepartedStyle.text
        : _palette[mi % _palette.length];

    final maxDebtCents = points
        .expand((p) => p.managers)
        .map((m) => m.debtCents)
        .fold<int>(0, (a, b) => a > b ? a : b);
    final stepCents = _stepsCents.firstWhere(
      (s) => s * 4 >= maxDebtCents,
      orElse: () => ((maxDebtCents / 4 / 10000).ceil()) * 10000,
    );
    final maxCents = maxDebtCents <= 0
        ? stepCents
        : (maxDebtCents / stepCents).ceil() * stepCents;
    final maxY = maxCents / 100.0;
    final yInterval = stepCents / 100.0;
    final selected = _selectedIndex;

    const plotHeight = _chartHeight - _bottomReserved;
    final axisLabels = <Widget>[
      for (var cents = 0; cents <= maxCents; cents += stepCents)
        Positioned(
          right: 6,
          top: _topPadding + plotHeight * (1 - cents / maxCents) - 6,
          child: Text(
            _axisEuros(cents),
            style: AppTextStyles.mono(
                fontSize: 9, color: AppColors.textSecondary),
          ),
        ),
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(4, 16, 16, 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 12, bottom: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text('Evolución por jornada',
                      style: AppTextStyles.headline(fontSize: 14)),
                ),
                Text(
                  'Toca una jornada',
                  style: AppTextStyles.mono(
                      fontSize: 9, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          SizedBox(
            height: _chartHeight + _topPadding,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: _axisWidth,
                  height: _chartHeight + _topPadding,
                  child: Stack(clipBehavior: Clip.none, children: axisLabels),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final width = (points.length * _jornadaWidth)
                          .clamp(constraints.maxWidth, double.infinity);
                      return SingleChildScrollView(
                        controller: _scrollController,
                        scrollDirection: Axis.horizontal,
                        child: Padding(
                          padding: const EdgeInsets.only(top: _topPadding),
                          child: SizedBox(
                            width: width,
                            height: _chartHeight,
                            child: _buildChart(
                                managers, colorOf, maxY, yInterval, selected),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: _JornadaDetail(
              week: points[selected].week,
              rows: [
                for (var mi = 0; mi < managers.length; mi++)
                  if (_debtCentsAt(selected, managers[mi].managerId)
                      case final cents?)
                    _JornadaDetailRow(
                      manager: managers[mi],
                      color: colorOf(mi),
                      cents: cents,
                      addedCents: selected == 0
                          ? cents
                          : cents -
                              (_debtCentsAt(
                                      selected - 1, managers[mi].managerId) ??
                                  cents),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChart(
    List<FantasyDebt> managers,
    Color Function(int) colorOf,
    double maxY,
    double yInterval,
    int selected,
  ) {
    const half = _jornadaWidth / 2;
    return LineChart(
      LineChartData(
        minX: -0.5,
        maxX: points.length - 0.5,
        minY: 0,
        maxY: maxY,
        clipData: const FlClipData.all(),
        gridData: FlGridData(
          drawVerticalLine: false,
          horizontalInterval: yInterval,
          getDrawingHorizontalLine: (_) =>
              const FlLine(color: AppColors.divider, strokeWidth: 1),
        ),
        extraLinesData: ExtraLinesData(
          verticalLines: [
            VerticalLine(
              x: selected.toDouble(),
              color: AppColors.textSecondary.withValues(alpha: 0.5),
              strokeWidth: 1,
              dashArray: const [3, 3],
            ),
          ],
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: _bottomReserved,
              interval: 1,
              getTitlesWidget: (value, meta) {
                final i = value.round();
                if ((value - i).abs() > 0.001 || i < 0 || i >= points.length) {
                  return const SizedBox.shrink();
                }
                final isSelected = i == selected;
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'J${points[i].week}',
                    style: AppTextStyles.mono(
                      fontSize: 9,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w400,
                      color: isSelected
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchSpotThreshold: half,
          // No floating tooltip: the selected jornada is shown in the panel below the chart.
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => Colors.transparent,
            getTooltipItems: (spots) => spots.map((_) => null).toList(),
          ),
          getTouchedSpotIndicator: (bar, indexes) => indexes
              .map((_) => const TouchedSpotIndicatorData(
                    FlLine(color: Colors.transparent, strokeWidth: 0),
                    FlDotData(show: false),
                  ))
              .toList(),
          touchCallback: (event, response) {
            final spots = response?.lineBarSpots;
            if (spots == null || spots.isEmpty) return;
            if (event is FlTapUpEvent ||
                event is FlPanUpdateEvent ||
                event is FlLongPressMoveUpdate ||
                event is FlPointerHoverEvent) {
              final index = spots.first.x.round();
              if (index != _selected) setState(() => _selected = index);
            }
          },
        ),
        lineBarsData: [
          for (var mi = 0; mi < managers.length; mi++)
            LineChartBarData(
              spots: [
                for (var pi = 0; pi < points.length; pi++)
                  switch (_debtCentsAt(pi, managers[mi].managerId)) {
                    null => FlSpot.nullSpot,
                    final cents => FlSpot(pi.toDouble(), cents / 100.0),
                  },
              ],
              isCurved: false,
              color: colorOf(mi),
              barWidth: managers[mi].departed ? 1.5 : 2,
              dashArray: managers[mi].departed ? const [4, 4] : null,
              dotData: FlDotData(
                getDotPainter: (spot, percent, bar, index) =>
                    FlDotCirclePainter(
                  radius: index == selected ? 4 : 2.5,
                  color: bar.color ?? AppColors.primaryGreen,
                  strokeWidth: index == selected ? 1.5 : 0,
                  strokeColor: AppColors.surface,
                ),
              ),
              belowBarData: BarAreaData(show: false),
            ),
        ],
      ),
    );
  }
}

class _JornadaDetailRow {
  const _JornadaDetailRow({
    required this.manager,
    required this.color,
    required this.cents,
    required this.addedCents,
  });

  final FantasyDebt manager;
  final Color color;
  final int cents;
  final int addedCents;
}

/// Fixed panel under the chart with the selected jornada: every manager's accumulated amount (highest
/// first, departed last) and what that jornada added.
class _JornadaDetail extends StatelessWidget {
  const _JornadaDetail({required this.week, required this.rows});

  final int week;
  final List<_JornadaDetailRow> rows;

  @override
  Widget build(BuildContext context) {
    final sorted = [...rows]..sort((a, b) {
        if (a.manager.departed != b.manager.departed) {
          return a.manager.departed ? 1 : -1;
        }
        return b.cents.compareTo(a.cents);
      });

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'JORNADA $week',
            style: AppTextStyles.mono(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary)
                .copyWith(letterSpacing: 1),
          ),
          const SizedBox(height: 8),
          for (final row in sorted)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  SizedBox(
                    width: 14,
                    child: row.manager.departed
                        ? const DepartedSkull(size: 12)
                        : Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                                shape: BoxShape.circle, color: row.color),
                          ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      row.manager.managerName,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.body(
                          fontSize: 12,
                          color: row.manager.departed
                              ? DepartedStyle.mutedText
                              : AppColors.textPrimary),
                    ),
                  ),
                  if (row.addedCents > 0)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: Text(
                        '+${DebtFormatter.format(row.addedCents)}',
                        style: AppTextStyles.mono(
                            fontSize: 10, color: AppColors.dangerRed),
                      ),
                    ),
                  Text(
                    DebtFormatter.format(row.cents),
                    style: AppTextStyles.mono(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: row.manager.departed
                            ? DepartedStyle.text
                            : row.color),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
