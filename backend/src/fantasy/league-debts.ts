// League money: who owes what after each finished jornada, plus the handling of managers who left the
// LALIGA league mid-season.
//
// When a manager leaves, LALIGA removes him from every per-jornada standing, past ones included. Since
// debts are recomputed from those standings on every request, his departure would silently shift
// everyone's past positions (and money). To avoid that:
//   - he is listed in `DEPARTED_MANAGERS` with the amount he still pays, frozen;
//   - the jornadas he played are frozen in `FROZEN_WEEKS` (accumulated debt per manager as it was with
//     him in the league), so they are never recomputed from LALIGA's altered data;
//   - jornadas after his last one use the reduced rule (`PAYOUT_RULE_AFTER_DEPARTURE`).
// Managers are matched by LALIGA manager id or, when only the name is known, by LALIGA's manager name
// (case and surrounding spaces ignored). With both lists empty the behaviour is the original one.

export interface DepartedManager {
  /** LALIGA manager id (`team.manager.id`, same as `User.laligaUserId`), when known. */
  managerId?: string;
  managerName: string;
  /** Amount he still pays, frozen. */
  debtCents: number;
  /** Last jornada he played. Later jornadas use `PAYOUT_RULE_AFTER_DEPARTURE`. */
  lastWeek: number;
}

export interface FrozenWeek {
  week: number;
  /** Accumulated debt right after `week`, keyed by LALIGA manager id or manager name. */
  debtCents: Record<string, number>;
}

// ElMeroRuco left the league after jornada 15 and still pays the 12,00€ he owed then.
export const DEPARTED_MANAGERS: DepartedManager[] = [
  { managerName: 'ElMeroRuco', debtCents: 1200, lastWeek: 15 },
];

// Table agreed by the league right after jornada 15, with ElMeroRuco still in it.
export const FROZEN_WEEKS: FrozenWeek[] = [
  {
    week: 15,
    debtCents: {
      ElMeroRuco: 1200,
      'alberto.05': 700,
      Constaneltino: 650,
      JoseOC7: 300,
      'martinillo illo': 275,
      espiinosa_20: 200,
      alexjl_15: 50,
    },
  },
];

/** Cents owed by last, penultimate and antepenultimate place, while the league was complete. */
export const PAYOUT_RULE_ORIGINAL = [100, 75, 50];

/** Cents owed by last and penultimate place, for jornadas after a manager left. */
export const PAYOUT_RULE_AFTER_DEPARTURE = [100, 50];

export interface DebtEntry {
  managerId: string;
  managerName: string;
  debtCents: number;
  departed: boolean;
}

export interface DebtPoint {
  week: number;
  /** A departed manager is omitted from a point where his amount is unknown. */
  managers: DebtEntry[];
}

export function managerIdOf(row: any): string {
  return String(row?.team?.manager?.id ?? row?.team?.managerId ?? '');
}

export function normalizeName(name: string): string {
  return name.trim().toLowerCase();
}

/** Stable id for a departed manager: his LALIGA id, or one derived from his name. */
export function departedIdOf(d: DepartedManager): string {
  return d.managerId || `departed:${normalizeName(d.managerName)}`;
}

function matchesDeparted(
  m: { managerId: string; managerName: string },
  d: DepartedManager,
): boolean {
  if (d.managerId) return m.managerId === d.managerId;
  return normalizeName(m.managerName) === normalizeName(d.managerName);
}

/** Frozen amount for a manager: by id first, then by name. */
function frozenCentsOf(
  f: FrozenWeek,
  m: { managerId: string; managerName: string },
): number | undefined {
  const byId = f.debtCents[m.managerId];
  if (typeof byId === 'number') return byId;
  const wanted = normalizeName(m.managerName);
  for (const [key, cents] of Object.entries(f.debtCents)) {
    if (normalizeName(key) === wanted) return cents;
  }
  return undefined;
}

/** Last jornada played with the full league, or null when nobody has left. */
export function departureWeek(departed: DepartedManager[]): number | null {
  if (departed.length === 0) return null;
  return Math.max(...departed.map((d) => d.lastWeek));
}

export function payoutRuleForWeek(
  week: number,
  departed: DepartedManager[],
): number[] {
  const cutoff = departureWeek(departed);
  return cutoff !== null && week > cutoff
    ? PAYOUT_RULE_AFTER_DEPARTURE
    : PAYOUT_RULE_ORIGINAL;
}

// Uses LALIGA's own `position`, so a tie pays every tied manager (`.filter`, not `.find`).
export function computeWeekPayouts(
  rows: any[],
  rule: number[],
): Array<{ managerId: string; cents: number }> {
  const total = rows.length;
  const payouts: Array<{ managerId: string; cents: number }> = [];
  rule.forEach((cents, offset) => {
    const position = total - offset;
    if (position < 1) return;
    for (const row of rows.filter((r) => r?.position === position)) {
      const managerId = managerIdOf(row);
      if (managerId) payouts.push({ managerId, cents });
    }
  });
  return payouts;
}

export function sortDebts(entries: DebtEntry[]): DebtEntry[] {
  return [...entries].sort((a, b) => {
    if (a.departed !== b.departed) return a.departed ? 1 : -1;
    if (b.debtCents !== a.debtCents) return b.debtCents - a.debtCents;
    return a.managerName.localeCompare(b.managerName);
  });
}

/**
 * Accumulated debt after each finished jornada (`points`), the current totals (`totals`, sorted: highest
 * debt first, departed managers last) and the frozen-table keys that matched no LALIGA manager
 * (`unmatchedFrozenKeys`, so a typo in a name is visible in the logs). Pure: all LALIGA data comes in
 * through the arguments.
 */
export function buildDebtTimeline(input: {
  finishedWeeks: Array<{ week: number; rows: any[] }>;
  managers: Map<string, { managerId: string; managerName: string }>;
  departed?: DepartedManager[];
  frozenWeeks?: FrozenWeek[];
}): { points: DebtPoint[]; totals: DebtEntry[]; unmatchedFrozenKeys: string[] } {
  const departed = input.departed ?? [];
  const cutoff = departureWeek(departed);

  const all = Array.from(input.managers.values());
  // LALIGA ids that belong to a departed manager (if LALIGA still lists him): his own payout is ignored.
  const departedLaligaIds = new Set(
    all.filter((m) => departed.some((d) => matchesDeparted(m, d))).map((m) => m.managerId),
  );
  const active = all.filter((m) => !departedLaligaIds.has(m.managerId));

  const frozen =
    cutoff === null
      ? []
      : [...(input.frozenWeeks ?? [])]
          .filter((f) => f.week <= cutoff)
          .sort((a, b) => a.week - b.week);

  const departedAt = (
    d: DepartedManager,
    week: number,
    frozenWeek?: FrozenWeek,
  ): number | null => {
    if (week >= d.lastWeek) return d.debtCents;
    const value = frozenWeek
      ? frozenCentsOf(frozenWeek, {
          managerId: d.managerId ?? '',
          managerName: d.managerName,
        })
      : undefined;
    return typeof value === 'number' ? value : null;
  };

  const pointFor = (
    week: number,
    activeCents: (m: { managerId: string; managerName: string }) => number,
    frozenWeek?: FrozenWeek,
  ): DebtPoint => {
    const managers: DebtEntry[] = active.map((m) => ({
      ...m,
      debtCents: activeCents(m),
      departed: false,
    }));
    for (const d of departed) {
      const cents = departedAt(d, week, frozenWeek);
      if (cents !== null) {
        managers.push({
          managerId: departedIdOf(d),
          managerName: d.managerName,
          debtCents: cents,
          departed: true,
        });
      }
    }
    return { week, managers };
  };

  const points: DebtPoint[] = [];
  const cumulative = new Map<string, number>();
  for (const m of active) cumulative.set(m.managerId, 0);

  for (const f of frozen) {
    points.push(pointFor(f.week, (m) => frozenCentsOf(f, m) ?? 0, f));
  }
  const lastFrozen = frozen[frozen.length - 1];
  if (lastFrozen) {
    for (const m of active) {
      cumulative.set(m.managerId, frozenCentsOf(lastFrozen, m) ?? 0);
    }
  }

  const computed = input.finishedWeeks
    .filter(({ week }) => !lastFrozen || week > lastFrozen.week)
    .sort((a, b) => a.week - b.week);
  for (const { week, rows } of computed) {
    const rule = payoutRuleForWeek(week, departed);
    for (const { managerId, cents } of computeWeekPayouts(rows, rule)) {
      // A departed manager's amount is fixed; his row (if LALIGA still has it) only counts for positions.
      if (departedLaligaIds.has(managerId)) continue;
      cumulative.set(managerId, (cumulative.get(managerId) ?? 0) + cents);
    }
    points.push(pointFor(week, (m) => cumulative.get(m.managerId) ?? 0));
  }

  const totals: DebtEntry[] = [
    ...active.map((m) => ({
      ...m,
      debtCents: cumulative.get(m.managerId) ?? 0,
      departed: false,
    })),
    ...departed.map((d) => ({
      managerId: departedIdOf(d),
      managerName: d.managerName,
      debtCents: d.debtCents,
      departed: true,
    })),
  ];

  // Only meaningful once LALIGA's roster is known (an empty roster means the scan found nothing).
  const known = [
    ...active,
    ...departed.map((d) => ({ managerId: d.managerId ?? '', managerName: d.managerName })),
  ];
  const unmatchedFrozenKeys =
    active.length === 0
      ? []
      : Array.from(
          new Set(
            frozen.flatMap((f) =>
              Object.keys(f.debtCents).filter(
                (key) =>
                  !known.some(
                    (m) =>
                      m.managerId === key ||
                      normalizeName(m.managerName) === normalizeName(key),
                  ),
              ),
            ),
          ),
        );

  return { points, totals: sortDebts(totals), unmatchedFrozenKeys };
}
