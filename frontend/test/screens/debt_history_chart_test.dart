import 'package:clausulazos/models/fantasy_debt.dart';
import 'package:clausulazos/screens/standings/standings_screen.dart';
import 'package:clausulazos/widgets/departed_skull.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

FantasyDebt _d(String id, int cents, {bool departed = false}) => FantasyDebt(
    managerId: id, managerName: id, debtCents: cents, departed: departed);

Future<void> _pump(WidgetTester tester, List<FantasyDebtHistoryPoint> points) async {
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(child: DebtHistoryChart(points: points)),
    ),
  ));
  await tester.pump();
}

List<FantasyDebtHistoryPoint> _threeWeeks() => [
      FantasyDebtHistoryPoint(week: 1, managers: [_d('Ana', 50), _d('Luis', 100)]),
      FantasyDebtHistoryPoint(
          week: 2,
          managers: [_d('Ana', 125), _d('Luis', 150), _d('Ex', 1200, departed: true)]),
      FantasyDebtHistoryPoint(
          week: 3,
          managers: [_d('Ana', 175), _d('Luis', 250), _d('Ex', 1200, departed: true)]),
    ];

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  testWidgets('dibuja una sola jornada sin errores', (tester) async {
    await _pump(tester, [
      FantasyDebtHistoryPoint(week: 1, managers: [_d('Ana', 75), _d('Luis', 100)]),
    ]);
    expect(tester.takeException(), isNull);
    expect(find.text('J1'), findsOneWidget);
    expect(find.text('JORNADA 1'), findsOneWidget);
  });

  testWidgets(
      'muestra la última jornada en el panel, con el manager que abandonó y ejes redondos',
      (tester) async {
    await _pump(tester, _threeWeeks());
    expect(tester.takeException(), isNull);
    expect(find.text('JORNADA 3'), findsOneWidget);
    expect(find.byType(DepartedSkull), findsOneWidget);
    expect(find.text('Ex'), findsOneWidget);
    // What Luis added in J3 (2,50€ - 1,50€).
    expect(find.textContaining('+1,00'), findsOneWidget);
    // Round, non-repeating Y labels (step 5€ up to 15€).
    expect(find.text('5€'), findsOneWidget);
    expect(find.text('15€'), findsOneWidget);
  });

  testWidgets('al tocar una jornada el panel muestra esa jornada', (tester) async {
    await _pump(tester, _threeWeeks());
    final chart = tester.getRect(find.byType(LineChart));
    // Jornada 1 is the first of three equal columns.
    await tester.tapAt(Offset(chart.left + chart.width / 6, chart.center.dy));
    await tester.pump();
    expect(find.text('JORNADA 1'), findsOneWidget);
    // In J1 the departed manager had no known amount: he is not listed.
    expect(find.byType(DepartedSkull), findsNothing);
  });

  testWidgets('con muchas jornadas se desplaza y abre en la última, sin apretar el espaciado',
      (tester) async {
    await _pump(tester, [
      for (var w = 1; w <= 30; w++)
        FantasyDebtHistoryPoint(week: w, managers: [_d('Ana', w * 25)]),
    ]);
    expect(tester.takeException(), isNull);
    final chartWidth = tester.getSize(find.byType(LineChart)).width;
    expect(chartWidth, greaterThanOrEqualTo(30 * 44));
    final scrollable = tester.state<ScrollableState>(find.descendant(
        of: find.byType(DebtHistoryChart), matching: find.byType(Scrollable)));
    expect(scrollable.position.pixels, scrollable.position.maxScrollExtent);
    expect(scrollable.position.maxScrollExtent, greaterThan(0));
    expect(find.text('JORNADA 30'), findsOneWidget);
  });
}
