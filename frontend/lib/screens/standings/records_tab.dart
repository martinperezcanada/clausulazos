import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../models/clause.dart';
import '../../providers/clause_provider.dart';

/// Records derived from our own clause history (`ClauseProvider.history`, already loaded for the whole
/// app). Only aggregates computed from that data; records only count confirmed clausulazos.
class RecordsTab extends StatelessWidget {
  const RecordsTab({super.key, this.header});

  /// Optional content above the record cards, e.g. the debt evolution chart on Estadísticas.
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final clauseProvider = context.watch<ClauseProvider>();
    final history = clauseProvider.history;

    if (clauseProvider.isLoading && history.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (header != null) ...[header!, const SizedBox(height: 20)],
          const SizedBox(height: 60),
          const Center(child: CircularProgressIndicator()),
        ],
      );
    }

    // Only confirmed clausulazos count for records: PENDING and AGREED movements aren't clausulazos.
    final confirmed = history
        .where((c) => c.classification == ClauseClassification.clause)
        .toList();

    final withAmount = confirmed.where((c) => c.amount != null).toList()
      ..sort((a, b) => b.amount!.compareTo(a.amount!));

    // Manager names by id, from both sides of every movement.
    final names = <String, String>{};
    for (final c in history) {
      final from = c.fromUser?.name;
      final to = c.toUser?.name;
      if (from != null && from.isNotEmpty) names[c.fromUserId] = from;
      if (to != null && to.isNotEmpty) names[c.toUserId] = to;
    }

    // "El Verdugo": most clausulazos executed (fromUserId). "La Víctima": most received (toUserId). Plain
    // tallies over the confirmed ones; a tie shows every tied manager.
    final executed = _leaders(confirmed.map((c) => c.fromUserId), names);
    final received = _leaders(confirmed.map((c) => c.toUserId), names);

    if (history.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (header != null) ...[header!, const SizedBox(height: 20)],
          const SizedBox(height: 40),
          const Center(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                'Todavía no hay historial suficiente para mostrar récords.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ),
          ),
        ],
      );
    }

    return ListView(
      padding: EdgeInsets.fromLTRB(
          20, 20, 20, 20 + MediaQuery.of(context).padding.bottom),
      children: [
        if (header != null) ...[header!, const SizedBox(height: 20)],
        Text(
          'RADAR HISTÓRICO DE RIVALIDAD',
          style: AppTextStyles.mono(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary)
              .copyWith(letterSpacing: 1),
        ),
        const SizedBox(height: 12),
        if (withAmount.isNotEmpty)
          RecordCard(
            icon: Icons.payments_outlined,
            title: 'Mayor clausulazo',
            value: '${withAmount.first.amount}€',
            subtitle: _biggestSubtitle(withAmount.first, names),
          ),
        if (withAmount.isNotEmpty) const SizedBox(height: 12),
        if (executed != null)
          RecordCard(
            icon: Icons.bolt_rounded,
            title: 'El Verdugo',
            value: '${executed.count}',
            subtitle: '${executed.names} · cláusulazos ejecutados',
          ),
        if (executed != null) const SizedBox(height: 12),
        if (received != null)
          RecordCard(
            icon: Icons.gps_fixed_rounded,
            title: 'La Víctima',
            value: '${received.count}',
            subtitle: '${received.names} · cláusulazos sufridos',
          ),
        if (received != null) const SizedBox(height: 12),
        RecordCard(
          icon: Icons.history_rounded,
          title: 'Movimientos totales',
          value: '${history.length}',
          subtitle: 'entre todos los managers de la liga',
        ),
      ],
    );
  }
}

/// Who is on top of a tally and with how many; `null` when nobody has any.
class _Leaders {
  const _Leaders(this.count, this.names);
  final int count;
  final String names;
}

_Leaders? _leaders(Iterable<String> ids, Map<String, String> names) {
  final counts = <String, int>{};
  for (final id in ids) {
    counts[id] = (counts[id] ?? 0) + 1;
  }
  if (counts.isEmpty) return null;
  final top = counts.values.reduce((a, b) => a > b ? a : b);
  final leaders = counts.entries
      .where((e) => e.value == top)
      .map((e) => names[e.key] ?? 'Manager')
      .toList()
    ..sort();
  final joined = leaders.length == 1
      ? leaders.first
      : '${leaders.sublist(0, leaders.length - 1).join(', ')} y ${leaders.last}';
  return _Leaders(top, joined);
}

String _biggestSubtitle(Clause clause, Map<String, String> names) {
  final from = names[clause.fromUserId];
  return from == null
      ? clause.displayPlayerName
      : '${clause.displayPlayerName} · $from';
}

class RecordCard extends StatelessWidget {
  const RecordCard({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.subtitle,
  });
  final IconData icon;
  final String title;
  final String value;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: AppColors.surface, borderRadius: BorderRadius.circular(8)),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: AppColors.surfaceElevated,
                borderRadius: BorderRadius.circular(8)),
            child: Icon(icon, color: AppColors.primaryGreen, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title.toUpperCase(),
                  style: AppTextStyles.mono(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary)
                      .copyWith(letterSpacing: 1),
                ),
                const SizedBox(height: 2),
                Text(subtitle,
                    style: AppTextStyles.body(
                        fontSize: 12, color: AppColors.textSecondary)),
              ],
            ),
          ),
          Text(value,
              style: AppTextStyles.mono(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryGreen)),
        ],
      ),
    );
  }
}
