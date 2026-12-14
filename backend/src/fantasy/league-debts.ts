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
  /** Name of his account in this app, when it differs from his LALIGA name. */
  appUserName?: string;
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

// ElMeroRuco (app user "Lorro") left the league after jornada 15 and still pays the 12,00€ he owed then.
export const DEPARTED_MANAGERS: DepartedManager[] = [
  { managerName: 'ElMeroRuco', appUserName: 'Lorro', debtCents: 1200, lastWeek: 15 },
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
 * LALIGA dropped a departed manager from the old standings, so the per-jornada history can't be read
 * back as it was. This rebuilds it: for every jornada up to the frozen one it puts the departed manager
 * back at a position (`slot`) such that, jornada after jornada, everyone's accumulated money ends up
 * exactly at the frozen table. When LALIGA left a hole in the positions (or still lists him) his place
 * is known and only that option is tried. Returns the rows with him included, or null when no
 * combination reproduces the table (then the caller falls back to the frozen table alone).
 */
export function reconstructDepartedWeeks(input: {
  weeks: Array<{ week: number; rows: any[] }>;
  departedId: string;
  departedName: string;
  departedLaligaIds: Set<string>;
  targets: Map<string, number>;
  ruleForWeek: (week: number) => number[];
}): Array<{ week: number; rows: any[] }> | null {
  const ids = Array.from(input.targets.keys());
  const indexOf = new Map(ids.map((id, i) => [id, i]));
  const target = ids.map((id) => input.targets.get(id) ?? 0);
  const toKnownId = (id: string) =>
    input.departedLaligaIds.has(id) ? input.departedId : id;

  const options = input.weeks.map(({ week, rows }) => {
    const rule = input.ruleForWeek(week);
    let candidates: any[][];
    if (rows.some((r) => input.departedLaligaIds.has(managerIdOf(r)))) {
      candidates = [rows];
    } else {
      const n = rows.length;
      const positions = rows.map((r) => Number(r?.position) || 0);
      const maxPosition = Math.max(0, ...positions);
      const hasHole = maxPosition > n;
      const taken = new Set(positions);
      const hole = hasHole
        ? Array.from({ length: maxPosition }, (_, i) => i + 1).find((p) => !taken.has(p))
        : undefined;
      const slots = hole !== undefined ? [hole] : Array.from({ length: n + 1 }, (_, i) => i + 1);
      candidates = slots.map((slot) => [
        ...rows.map((r) =>
          hole === undefined && Number(r?.position) >= slot
            ? { ...r, position: Number(r.position) + 1 }
            : r,
        ),
        {
          position: slot,
          team: { manager: { id: input.departedId, managerName: input.departedName } },
        },
      ]);
    }

    const seen = new Set<string>();
    const out: Array<{ rows: any[]; delta: number[] }> = [];
    for (const candidate of candidates) {
      const delta = ids.map(() => 0);
      for (const { managerId, cents } of computeWeekPayouts(candidate, rule)) {
        const i = indexOf.get(toKnownId(managerId));
        if (i !== undefined) delta[i] += cents;
      }
      const key = delta.join(',');
      if (seen.has(key)) continue;
      seen.add(key);
      out.push({ rows: candidate, delta });
    }
    return { week, out, maxStep: Math.max(0, ...rule) };
  });

  const failed = new Set<string>();
  const chosen: any[][] = [];
  const search = (i: number, cum: number[]): boolean => {
    for (let j = 0; j < cum.length; j++) {
      if (cum[j] > target[j]) return false;
    }
    if (i === options.length) return cum.every((c, j) => c === target[j]);
    const maxLeft = options.slice(i).reduce((a, o) => a + o.maxStep, 0);
    for (let j = 0; j < cum.length; j++) {
      if (target[j] - cum[j] > maxLeft) return false;
    }
    const key = `${i}|${cum.join(',')}`;
    if (failed.has(key)) return false;
    for (const option of options[i].out) {
      chosen[i] = option.rows;
      if (search(i + 1, cum.map((c, j) => c + option.delta[j]))) return true;
    }
    failed.add(key);
    return false;
  };

  if (!search(0, ids.map(() => 0))) return null;
  return options.map((o, i) => ({ week: o.week, rows: chosen[i] }));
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
}): {
  points: DebtPoint[];
  totals: DebtEntry[];
  unmatchedFrozenKeys: string[];
  historyRebuilt: boolean;
} {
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

  // Departed manager's amount per jornada when the history was rebuilt (see below).
  const rebuiltDeparted = new Map<number, number>();

  const departedAt = (
    d: DepartedManager,
    week: number,
    frozenWeek?: FrozenWeek,
  ): number | null => {
    const rebuilt = rebuiltDeparted.get(week);
    if (rebuilt !== undefined && departed.length === 1) return rebuilt;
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

  const lastFrozen = frozen[frozen.length - 1];

  // Real jornada-by-jornada history up to the frozen table, with the departed manager put back in.
  let historyRebuilt = false;
  if (lastFrozen && departed.length === 1) {
    const d = departed[0];
    const departedId = departedIdOf(d);
    const targets = new Map<string, number>();
    for (const m of active) targets.set(m.managerId, frozenCentsOf(lastFrozen, m) ?? 0);
    targets.set(
      departedId,
      frozenCentsOf(lastFrozen, { managerId: d.managerId ?? '', managerName: d.managerName }) ??
        d.debtCents,
    );
    const weeks = input.finishedWeeks
      .filter(({ week }) => week <= lastFrozen.week)
      .sort((a, b) => a.week - b.week);
    const rebuilt =
      active.length > 0 && weeks.length > 0
        ? reconstructDepartedWeeks({
            weeks,
            departedId,
            departedName: d.managerName,
            departedLaligaIds,
            targets,
            ruleForWeek: (week) => payoutRuleForWeek(week, departed),
          })
        : null;
    if (rebuilt) {
      historyRebuilt = true;
      let departedCum = 0;
      for (const { week, rows } of rebuilt) {
        for (const { managerId, cents } of computeWeekPayouts(
          rows,
          payoutRuleForWeek(week, departed),
        )) {
          if (managerId === departedId || departedLaligaIds.has(managerId)) {
            departedCum += cents;
          } else {
            cumulative.set(managerId, (cumulative.get(managerId) ?? 0) + cents);
          }
        }
        rebuiltDeparted.set(week, departedCum);
        points.push(pointFor(week, (m) => cumulative.get(m.managerId) ?? 0));
      }
    }
  }

  if (!historyRebuilt) {
    for (const f of frozen) {
      points.push(pointFor(f.week, (m) => frozenCentsOf(f, m) ?? 0, f));
    }
  }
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

  return { points, totals: sortDebts(totals), unmatchedFrozenKeys, historyRebuilt };
}
