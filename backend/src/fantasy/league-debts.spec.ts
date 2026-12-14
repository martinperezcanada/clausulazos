import {
  buildDebtTimeline,
  normalizeName,
  reconstructDepartedWeeks,
  computeWeekPayouts,
  DepartedManager,
  FROZEN_WEEKS,
  DEPARTED_MANAGERS,
  payoutRuleForWeek,
  PAYOUT_RULE_AFTER_DEPARTURE,
  PAYOUT_RULE_ORIGINAL,
} from './league-debts';

// Unit tests (no database): the money rule and the handling of a manager who left the league.

function row(managerId: string, position: number) {
  return { position, team: { manager: { id: managerId, managerName: managerId } } };
}

function roster(...ids: string[]) {
  return new Map(ids.map((id) => [id, { managerId: id, managerName: id }]));
}

const totalsById = (totals: Array<{ managerId: string; debtCents: number }>) =>
  Object.fromEntries(totals.map((t) => [t.managerId, t.debtCents]));

describe('league debts', () => {
  it('real league config: ElMeroRuco left after J15 owing 12,00€ and J15 is frozen', () => {
    expect(DEPARTED_MANAGERS).toEqual([
      { managerName: 'ElMeroRuco', appUserName: 'Lorro', debtCents: 1200, lastWeek: 15 },
    ]);
    expect(FROZEN_WEEKS).toHaveLength(1);
    expect(FROZEN_WEEKS[0].week).toBe(15);
  });

  it('real league config: J16 adds 1,00€ to last and 0,50€ to penultimate on top of the J15 table', () => {
    // LALIGA no longer lists ElMeroRuco; it may also return the old weeks without him (ignored: frozen).
    const named = (id: string, name: string, position: number) => ({
      position,
      team: { manager: { id, managerName: name } },
    });
    const j16 = [
      named('1', 'alexj_15', 1),
      named('2', 'espiinosa_20', 2),
      named('3', 'martinillo illo', 3),
      named('4', 'JoseOC7', 4),
      named('5', 'Constaneltino', 5),
      named('6', 'alberto.05', 6),
    ];
    const managers = new Map(
      j16.map((r) => [
        r.team.manager.id,
        { managerId: r.team.manager.id, managerName: r.team.manager.managerName },
      ]),
    );
    const { totals, points, unmatchedFrozenKeys } = buildDebtTimeline({
      finishedWeeks: [
        { week: 15, rows: j16 }, // altered past data, must be ignored
        { week: 16, rows: j16 },
      ],
      managers,
      departed: DEPARTED_MANAGERS,
      frozenWeeks: FROZEN_WEEKS,
    });

    expect(unmatchedFrozenKeys).toEqual([]);
    expect(totals.map((t) => [t.managerName, t.debtCents, t.departed])).toEqual([
      ['alberto.05', 700 + 100, false],
      ['Constaneltino', 650 + 50, false],
      ['JoseOC7', 300, false],
      ['martinillo illo', 275, false],
      ['espiinosa_20', 200, false],
      ['alexj_15', 50, false],
      ['ElMeroRuco', 1200, true],
    ]);
    expect(points.map((p) => p.week)).toEqual([15, 16]);
  });

  it('matches frozen names ignoring case and spaces, and reports names LALIGA does not know', () => {
    const { totals, unmatchedFrozenKeys } = buildDebtTimeline({
      finishedWeeks: [],
      managers: new Map([['9', { managerId: '9', managerName: ' Alberto.05 ' }]]),
      departed: [{ managerName: 'Ex', debtCents: 1200, lastWeek: 15 }],
      frozenWeeks: [{ week: 15, debtCents: { 'alberto.05': 700, Ex: 1200, Typo: 100 } }],
    });
    expect(totalsById(totals)).toEqual({ '9': 700, 'departed:ex': 1200 });
    expect(unmatchedFrozenKeys).toEqual(['Typo']);
  });

  it('original rule: last 1,00€, penultimate 0,75€, antepenultimate 0,50€', () => {
    const rows = [row('a', 1), row('b', 2), row('c', 3), row('d', 4), row('e', 5)];
    expect(computeWeekPayouts(rows, PAYOUT_RULE_ORIGINAL)).toEqual([
      { managerId: 'e', cents: 100 },
      { managerId: 'd', cents: 75 },
      { managerId: 'c', cents: 50 },
    ]);
  });

  it('reduced rule: last 1,00€, penultimate 0,50€, nobody else pays', () => {
    const rows = [row('a', 1), row('b', 2), row('c', 3), row('d', 4)];
    expect(computeWeekPayouts(rows, PAYOUT_RULE_AFTER_DEPARTURE)).toEqual([
      { managerId: 'd', cents: 100 },
      { managerId: 'c', cents: 50 },
    ]);
  });

  it('a tie pays every tied manager', () => {
    const rows = [row('a', 1), row('b', 2), row('c', 3), row('d', 3)];
    expect(computeWeekPayouts(rows, PAYOUT_RULE_AFTER_DEPARTURE)).toEqual([
      { managerId: 'c', cents: 50 },
      { managerId: 'd', cents: 50 },
    ]);
  });

  it('switches rule only after the departed manager’s last jornada', () => {
    const departed: DepartedManager[] = [
      { managerId: 'x', managerName: 'X', debtCents: 1200, lastWeek: 10 },
    ];
    expect(payoutRuleForWeek(10, departed)).toBe(PAYOUT_RULE_ORIGINAL);
    expect(payoutRuleForWeek(11, departed)).toBe(PAYOUT_RULE_AFTER_DEPARTURE);
    expect(payoutRuleForWeek(30, [])).toBe(PAYOUT_RULE_ORIGINAL);
  });

  it('without departures behaves exactly like before', () => {
    const { points, totals } = buildDebtTimeline({
      finishedWeeks: [
        { week: 1, rows: [row('a', 1), row('b', 2), row('c', 3), row('d', 4)] },
        { week: 2, rows: [row('d', 1), row('c', 2), row('b', 3), row('a', 4)] },
      ],
      managers: roster('a', 'b', 'c', 'd'),
    });
    expect(totalsById(totals)).toEqual({ a: 100, b: 50 + 75, c: 75 + 50, d: 100 });
    expect(points.map((p) => p.week)).toEqual([1, 2]);
    expect(totals.every((t) => !t.departed)).toBe(true);
  });

  it('keeps frozen jornadas, adds the departed manager last and applies the new rule afterwards', () => {
    const departed: DepartedManager[] = [
      { managerId: 'x', managerName: 'Ex', debtCents: 1200, lastWeek: 2 },
    ];
    const { points, totals } = buildDebtTimeline({
      // LALIGA no longer has "x" anywhere, so recomputing weeks 1-2 would give other numbers.
      finishedWeeks: [
        { week: 1, rows: [row('a', 1), row('b', 2), row('c', 3)] },
        { week: 2, rows: [row('a', 1), row('b', 2), row('c', 3)] },
        { week: 3, rows: [row('a', 1), row('b', 2), row('c', 3)] },
      ],
      managers: roster('a', 'b', 'c'),
      departed,
      frozenWeeks: [
        { week: 1, debtCents: { a: 0, b: 50, c: 75, x: 100 } },
        { week: 2, debtCents: { a: 50, b: 125, c: 150, x: 1200 } },
      ],
    });

    // Week 3 with the reduced rule: c (last) +1,00€, b (penultimate) +0,50€, a nothing.
    expect(totalsById(totals)).toEqual({ a: 50, b: 175, c: 250, x: 1200 });
    expect(totals[totals.length - 1]).toMatchObject({ managerId: 'x', departed: true });
    expect(totals.slice(0, -1).map((t) => t.managerId)).toEqual(['c', 'b', 'a']);

    expect(points.map((p) => p.week)).toEqual([1, 2, 3]);
    const xAt = (i: number) => points[i].managers.find((m) => m.managerId === 'x')?.debtCents;
    expect([xAt(0), xAt(1), xAt(2)]).toEqual([100, 1200, 1200]);
  });

  it('without a frozen history the departed amount is only drawn from his last jornada on', () => {
    const { points, totals } = buildDebtTimeline({
      finishedWeeks: [
        { week: 1, rows: [row('a', 1), row('b', 2)] },
        { week: 2, rows: [row('a', 1), row('b', 2)] },
      ],
      managers: roster('a', 'b'),
      departed: [{ managerId: 'x', managerName: 'Ex', debtCents: 1200, lastWeek: 1 }],
    });
    expect(points[0].managers.find((m) => m.managerId === 'x')?.debtCents).toBe(1200);
    // Week 1 keeps the original rule (a 0,75€, b 1,00€); week 2 the reduced one (a 0,50€, b 1,00€).
    expect(totalsById(totals)).toEqual({ a: 75 + 50, b: 100 + 100, x: 1200 });
  });

  it('ignores the departed manager’s own payout if LALIGA still lists him', () => {
    const { totals } = buildDebtTimeline({
      finishedWeeks: [{ week: 5, rows: [row('a', 1), row('b', 2), row('x', 3)] }],
      managers: roster('a', 'b', 'x'),
      departed: [{ managerId: 'x', managerName: 'Ex', debtCents: 1200, lastWeek: 4 }],
    });
    expect(totalsById(totals)).toEqual({ a: 0, b: 50, x: 1200 });
    expect(totals.filter((t) => t.managerId === 'x')).toHaveLength(1);
  });

  describe('rebuilding the jornada history after a departure', () => {
    // Deterministic pseudo-random standings for 7 managers over 15 jornadas.
    const ids = ['m1', 'm2', 'm3', 'm4', 'm5', 'm6', 'x'];
    let seed = 7;
    const rand = () => {
      seed = (seed * 1103515245 + 12345) % 2147483648;
      return seed / 2147483648;
    };
    const original = Array.from({ length: 15 }, (_, w) => {
      const order = [...ids].sort(() => rand() - 0.5);
      return { week: w + 1, rows: order.map((id, i) => row(id, i + 1)) };
    });
    // What the real league owed after J15, with "x" in it.
    const truth = buildDebtTimeline({
      finishedWeeks: original,
      managers: roster(...ids),
    });
    const frozenTable = Object.fromEntries(truth.totals.map((t) => [t.managerId, t.debtCents]));

    it('without a hole in the positions, finds a history that ends exactly at the frozen table', () => {
      // LALIGA now: "x" removed and the rest renumbered 1..6.
      const altered = original.map(({ week, rows }) => ({
        week,
        rows: rows
          .filter((r) => r.team.manager.id !== 'x')
          .map((r, i) => row(r.team.manager.id, i + 1)),
      }));
      const departed = [{ managerId: 'x', managerName: 'x', debtCents: frozenTable.x, lastWeek: 15 }];
      const result = buildDebtTimeline({
        finishedWeeks: altered,
        managers: roster('m1', 'm2', 'm3', 'm4', 'm5', 'm6'),
        departed,
        frozenWeeks: [{ week: 15, debtCents: frozenTable }],
      });

      expect(result.historyRebuilt).toBe(true);
      expect(result.points.map((p) => p.week)).toEqual(original.map((w) => w.week));
      expect(totalsById(result.totals)).toEqual(frozenTable);
      // Every manager has a line that grows over time, not a single frozen point.
      const xLine = result.points.map((p) => p.managers.find((m) => m.managerId === 'x')!.debtCents);
      expect(xLine[xLine.length - 1]).toBe(frozenTable.x);
      expect(new Set(xLine).size).toBeGreaterThan(1);
    });

    it('with a hole in the positions, puts him back exactly where he was', () => {
      const withHole = original.map(({ week, rows }) => ({
        week,
        rows: rows.filter((r) => r.team.manager.id !== 'x'),
      }));
      const rebuilt = reconstructDepartedWeeks({
        weeks: withHole,
        departedId: 'x',
        departedName: 'x',
        departedLaligaIds: new Set(),
        targets: new Map(Object.entries(frozenTable)),
        ruleForWeek: () => PAYOUT_RULE_ORIGINAL,
      });
      expect(rebuilt).not.toBeNull();
      rebuilt!.forEach(({ rows }, w) => {
        const was = original[w].rows.find((r) => r.team.manager.id === 'x')!.position;
        expect(rows.find((r: any) => r.team.manager.id === 'x').position).toBe(was);
      });
    });

    it('returns null when no history can produce the frozen table', () => {
      const rebuilt = reconstructDepartedWeeks({
        weeks: [{ week: 1, rows: [row('a', 1), row('b', 2)] }],
        departedId: 'x',
        departedName: 'x',
        departedLaligaIds: new Set(),
        targets: new Map([['a', 0], ['b', 0], ['x', 5000]]),
        ruleForWeek: () => PAYOUT_RULE_ORIGINAL,
      });
      expect(rebuilt).toBeNull();
    });

    it('falls back to the frozen table when the history cannot be rebuilt', () => {
      const result = buildDebtTimeline({
        finishedWeeks: [{ week: 15, rows: [row('a', 1), row('b', 2)] }],
        managers: roster('a', 'b'),
        departed: [{ managerName: 'Ex', debtCents: 1200, lastWeek: 15 }],
        frozenWeeks: [{ week: 15, debtCents: { a: 9999, b: 0, Ex: 1200 } }],
      });
      expect(result.historyRebuilt).toBe(false);
      expect(totalsById(result.totals)).toEqual({ a: 9999, b: 0, 'departed:ex': 1200 });
    });
  });

  describe('real league: names that differ from LALIGA', () => {
    const names = ['alberto.05', 'Constaneltino', 'JoseOC7', 'martinillo illo', 'espiinosa_20', 'alexj_15'];
    // How LALIGA might spell them: different case/spaces, and one completely different.
    const laliga = ['Alberto.05', 'constaneltino', 'JoseOC7', 'Martinillo Illo', 'espiinosa_20', 'Alex JL'];
    const named = (i: number, position: number) => ({
      position,
      team: { manager: { id: `id${i}`, managerName: laliga[i] } },
    });
    const roster6 = new Map(laliga.map((n, i) => [`id${i}`, { managerId: `id${i}`, managerName: n }]));

    it('normalizes names ignoring case, accents, spaces and symbols', () => {
      expect(normalizeName(' Martinillo  Illo ')).toBe(normalizeName('martinillo illo'));
      expect(normalizeName('alexj-15')).toBe(normalizeName('alexj_15'));
      expect(normalizeName('Josè')).toBe('jose');
    });

    it('pairs the one name left over, so alexj_15 keeps his 0,50€', () => {
      const { totals, unmatchedFrozenKeys, pairedFrozenKeys } = buildDebtTimeline({
        finishedWeeks: [],
        managers: roster6,
        departed: DEPARTED_MANAGERS,
        frozenWeeks: FROZEN_WEEKS,
      });
      expect(unmatchedFrozenKeys).toEqual([]);
      expect(pairedFrozenKeys).toEqual(['alexj_15']);
      expect(totals.map((t) => [t.managerName, t.debtCents])).toEqual([
        ['Alberto.05', 700],
        ['constaneltino', 650],
        ['JoseOC7', 300],
        ['Martinillo Illo', 275],
        ['espiinosa_20', 200],
        ['Alex JL', 50],
        ['ElMeroRuco', 1200],
      ]);
    });

    it('rebuilds all 15 jornadas from LALIGA data without ElMeroRuco and adds J16 on top', () => {
      // A season that ends exactly at the agreed J15 table (positions 7/6/5 pay 1€/0,75€/0,50€).
      // Each entry: who was 5th, 6th and 7th that jornada (index 6 = ElMeroRuco).
      const bottom: Array<[number, number, number]> = [
        [6, 0, 1], [6, 0, 1], [6, 1, 0], [6, 0, 1], [6, 1, 0],
        [6, 2, 1], [6, 1, 2], [6, 2, 1], [6, 1, 2], [6, 2, 3],
        [3, 6, 0], [4, 6, 3], [5, 6, 4], [1, 6, 2], [6, 3, 0],
      ];
      const ids = [0, 1, 2, 3, 4, 5, 6];
      const truthWeeks = bottom.map(([fifth, sixth, seventh], w) => {
        const top = ids.filter((i) => ![fifth, sixth, seventh].includes(i));
        const order = [...top, fifth, sixth, seventh];
        return { week: w + 1, order };
      });
      // Totals in cents from that season, by index.
      const totals = ids.map(() => 0);
      for (const { order } of truthWeeks) {
        totals[order[6]] += 100;
        totals[order[5]] += 75;
        totals[order[4]] += 50;
      }
      const frozen = {
        week: 15,
        debtCents: Object.fromEntries([
          ...names.map((n, i) => [n, totals[i]] as [string, number]),
          ['ElMeroRuco', totals[6]] as [string, number],
        ]),
      };
      // LALIGA today: ElMeroRuco gone, the rest renumbered.
      const lalWeeks = truthWeeks.map(({ week, order }) => ({
        week,
        rows: order.filter((i) => i !== 6).map((i, pos) => named(i, pos + 1)),
      }));
      // J16 with 6 managers: id5 last (+1€), id4 penultimate (+0,50€).
      lalWeeks.push({ week: 16, rows: [0, 1, 2, 3, 4, 5].map((i) => named(i, i + 1)) });

      const result = buildDebtTimeline({
        finishedWeeks: lalWeeks,
        managers: roster6,
        departed: [{ managerName: 'ElMeroRuco', debtCents: totals[6], lastWeek: 15 }],
        frozenWeeks: [frozen],
      });

      expect(result.historyRebuilt).toBe(true);
      expect(result.points.map((p) => p.week)).toEqual(Array.from({ length: 16 }, (_, i) => i + 1));
      const at = (week: number, id: string) =>
        result.points.find((p) => p.week === week)!.managers.find((m) => m.managerId === id)!.debtCents;
      for (let i = 0; i < 6; i++) expect(at(15, `id${i}`)).toBe(totals[i]);
      expect(at(15, 'departed:elmeroruco')).toBe(totals[6]);
      expect(at(16, 'id5')).toBe(totals[5] + 100);
      expect(at(16, 'id4')).toBe(totals[4] + 50);
      expect(at(16, 'id0')).toBe(totals[0]);
      // Lines grow over the season instead of jumping straight to J15.
      expect(at(1, 'departed:elmeroruco')).toBeLessThan(at(15, 'departed:elmeroruco'));
    });

    it('also rebuilds when ElMeroRuco tied with someone in an old jornada', () => {
      // 3 managers + him; J1: him tied last with "b" (both position 3 of 4 -> both pay 0,75€? no: 4 rows,
      // positions 1,2,3,3 -> nobody at 4; 3 = total-1 pays 0,75€ each), J2: plain.
      const r = (id: string, position: number) => row(id, position);
      const truth = [
        { week: 1, rows: [r('a', 1), r('c', 2), r('b', 3), r('x', 3)] },
        { week: 2, rows: [r('a', 1), r('b', 2), r('c', 3), r('x', 4)] },
      ];
      const t = buildDebtTimeline({ finishedWeeks: truth, managers: roster('a', 'b', 'c', 'x') });
      const table = Object.fromEntries(t.totals.map((e) => [e.managerId, e.debtCents]));
      const altered = [
        { week: 1, rows: [r('a', 1), r('c', 2), r('b', 3)] },
        { week: 2, rows: [r('a', 1), r('b', 2), r('c', 3)] },
      ];
      const result = buildDebtTimeline({
        finishedWeeks: altered,
        managers: roster('a', 'b', 'c'),
        departed: [{ managerId: 'x', managerName: 'x', debtCents: table.x, lastWeek: 2 }],
        frozenWeeks: [{ week: 2, debtCents: table }],
      });
      expect(result.historyRebuilt).toBe(true);
      expect(totalsById(result.totals)).toEqual(table);
    });
  });
});
