import {
  buildDebtTimeline,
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
      { managerName: 'ElMeroRuco', debtCents: 1200, lastWeek: 15 },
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
      named('1', 'alexjl_15', 1),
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
      ['alexjl_15', 50, false],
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
});
