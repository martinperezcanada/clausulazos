import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/debt_formatter.dart';
import '../models/fantasy_debt.dart';
import 'departed_skull.dart';

/// Managers list card for someone who left the league: same shape as `PlayerCard`, greyed out, with a
/// skull and the amount he still pays. Not tappable on purpose (no InkWell, no chevron).
class DepartedManagerCard extends StatelessWidget {
  const DepartedManagerCard({super.key, required this.manager});

  final DepartedManager manager;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${manager.appUserName ?? manager.managerName}, abandonó la liga',
      enabled: false,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: DepartedStyle.background,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: DepartedStyle.border),
        ),
        child: Row(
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    manager.appUserName ?? manager.managerName,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.headline(
                        fontSize: 16, color: DepartedStyle.text),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    manager.appUserName != null &&
                            manager.appUserName != manager.managerName
                        ? 'ABANDONÓ LA LIGA · ${manager.managerName}'
                        : 'ABANDONÓ LA LIGA',
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.mono(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: DepartedStyle.mutedText)
                        .copyWith(letterSpacing: 0.6),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  'DEBE',
                  style: AppTextStyles.mono(
                          fontSize: 9, color: DepartedStyle.mutedText)
                      .copyWith(letterSpacing: 0.6),
                ),
                const SizedBox(height: 2),
                Text(
                  DebtFormatter.format(manager.debtCents),
                  style: AppTextStyles.mono(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: DepartedStyle.text),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
