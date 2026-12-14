import 'package:clausulazos/models/fantasy_debt.dart';
import 'package:clausulazos/widgets/departed_manager_card.dart';
import 'package:clausulazos/widgets/departed_skull.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  group('DepartedManager / FantasyDebt', () {
    test('lee el manager que abandonó la liga, con o sin cuenta en la app', () {
      final linked = DepartedManager.fromJson({
        'managerId': '123',
        'managerName': 'Pepe',
        'debtCents': 1200,
        'appUserId': 'u-1',
      });
      expect(linked.debtCents, 1200);
      expect(linked.appUserId, 'u-1');

      final unlinked = DepartedManager.fromJson(
          {'managerId': '123', 'managerName': 'Pepe', 'debtCents': 1200, 'appUserId': null});
      expect(unlinked.appUserId, isNull);
    });

    test('marca la deuda como abandonada solo si el backend lo dice', () {
      expect(FantasyDebt.fromJson({'debtCents': 100, 'departed': true}).departed, isTrue);
      expect(FantasyDebt.fromJson({'debtCents': 100}).departed, isFalse);
    });
  });

  testWidgets('la tarjeta muestra calavera y nombre, sin dinero, y no se puede pulsar',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: DepartedManagerCard(
          manager: DepartedManager(
              managerId: '123', managerName: 'Pepe', debtCents: 1200),
        ),
      ),
    ));

    expect(find.text('Pepe'), findsOneWidget);
    expect(find.text('ABANDONÓ LA LIGA'), findsOneWidget);
    // What he owes is only shown in "Tabla general".
    expect(find.textContaining('12,00'), findsNothing);
    expect(find.byType(DepartedSkull), findsNWidgets(2)); // avatar + status band
    expect(find.byType(InkWell), findsNothing);
    expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
  });
}
