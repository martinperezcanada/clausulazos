import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../models/fantasy_debt.dart';
import 'departed_skull.dart';

/// Managers list card for someone who left the league. Same size and layout as `PlayerCard` (header,
/// quota panel and status band) but in the lighter "departed" grey, with a skull instead of the initial.
/// Not tappable on purpose (no InkWell, no chevron). What he owes is shown in "Tabla general", not here.
class DepartedManagerCard extends StatelessWidget {
  const DepartedManagerCard({super.key, required this.manager});

  final DepartedManager manager;

  @override
  Widget build(BuildContext context) {
    final name = manager.appUserName ?? manager.managerName;
    final laligaName =
        manager.appUserName != null && manager.appUserName != manager.managerName
            ? manager.managerName
            : null;

    return Semantics(
      label: '$name, abandonó la liga',
      enabled: false,
      child: Container(
        decoration: BoxDecoration(
          color: DepartedStyle.background,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: DepartedStyle.border),
        ),
        // 13 + the 1px border = PlayerCard's 14px padding, so both cards are exactly the same size.
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: DepartedStyle.border,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const DepartedSkull(size: 28),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    name,
                    style: AppTextStyles.headline(
                        fontSize: 16, color: DepartedStyle.text),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: DepartedStyle.border.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Expanded(child: _EmptyQuota(label: 'REALIZADAS')),
                      SizedBox(width: 14),
                      Expanded(child: _EmptyQuota(label: 'RECIBIDAS')),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: DepartedStyle.border,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      children: [
                        const DepartedSkull(size: 15),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'ABANDONÓ LA LIGA',
                            style: AppTextStyles.mono(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: DepartedStyle.text)
                                .copyWith(letterSpacing: 0.6),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (laligaName != null)
                          Text(
                            laligaName,
                            style: AppTextStyles.mono(
                                fontSize: 10, color: DepartedStyle.mutedText),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Greyed-out version of `PlayerCard`'s quota pips: same label, fraction and two bands, all empty.
class _EmptyQuota extends StatelessWidget {
  const _EmptyQuota({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.mono(
                        fontSize: 9, color: DepartedStyle.mutedText)
                    .copyWith(letterSpacing: 0.6),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '—',
              style: AppTextStyles.mono(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: DepartedStyle.mutedText),
            ),
          ],
        ),
        const SizedBox(height: 6),
        for (var i = 0; i < 2; i++) ...[
          if (i > 0) const SizedBox(height: 4),
          Container(
            width: double.infinity,
            height: 12,
            decoration: BoxDecoration(
              color: DepartedStyle.border,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ],
      ],
    );
  }
}
