import 'package:clausulazos/models/fantasy_debt.dart';
import 'package:clausulazos/screens/standings/standings_screen.dart';
import 'package:clausulazos/widgets/departed_skull.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

FantasyDebt _d(String id, int cents, {bool departed = false}) => FantasyDebt(
    managerId: id, managerName: id, debtCents: cents, departed: departed);

Future<void> _pump(WidgetTester tester, List<FantasyDebtHistoryPoint> points) =>
    tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(child: DebtHistoryChart(points: points)),
      ),
    ));

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('dibuja una sola jornada sin errores', (tester) async {
    await _pump(tester, [
      FantasyDebtHistoryPoint(week: 1, managers: [_d('Ana', 75), _d('Luis', 100)]),
    ]);
    expect(tester.takeException(), isNull);
    expect(find.text('J1'), findsOneWidget);
  });

  testWidgets(
      'incluye al manager que abandonó con calavera aunque falte en jornadas antiguas',
      (tester) async {
    await _pump(tester, [
      FantasyDebtHistoryPoint(week: 1, managers: [_d('Ana', 50), _d('Luis', 100)]),
      FantasyDebtHistoryPoint(
          week: 2,
          managers: [_d('Ana', 125), _d('Luis', 150), _d('Ex', 1200, departed: true)]),
      FantasyDebtHistoryPoint(
          week: 3,
          managers: [_d('Ana', 175), _d('Luis', 250), _d('Ex', 1200, departed: true)]),
    ]);
    expect(tester.takeException(), isNull);
    expect(find.byType(DepartedSkull), findsOneWidget);
    expect(find.text('Ex'), findsOneWidget);
    // Round, non-repeating Y labels (step 5€ up to 15€).
    expect(find.text('5€'), findsOneWidget);
    expect(find.text('15€'), findsOneWidget);
  });

  testWidgets('con muchas jornadas no pinta todas las etiquetas', (tester) async {
    await _pump(tester, [
      for (var w = 1; w <= 30; w++)
        FantasyDebtHistoryPoint(week: w, managers: [_d('Ana', w * 25)]),
    ]);
    expect(tester.takeException(), isNull);
    expect(find.text('J30'), findsOneWidget);
    expect(find.text('J2'), findsNothing);
  });
}
