import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:vexi_movil/screens/manual_screen.dart';
import 'package:vexi_movil/screens/shell.dart';

import 'app_test.dart' show json;
import 'screens_test.dart' show app, sessionWith;

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  final manual = {
    'general': [
      {
        'id': 'primeros-pasos',
        'title': 'Primeros pasos',
        'summary': 'Entrar y moverte por la app.',
        'steps': ['Toca **☰** para ver tus secciones.'],
        'tips': [],
        'section': null,
        'web_only': false,
      },
    ],
    'sections': [
      {
        'key': 'clinica',
        'label': 'Clínica',
        'color': '#059669',
        'topics': [
          {
            'id': 'appointments-index',
            'title': 'Agenda',
            'summary': 'Las citas del día.',
            'steps': ['Toca **Agendar** para crear una cita.'],
            'tips': ['Puedes enviar recordatorios.'],
            'section': 'agenda',
            'web_only': false,
          },
        ],
      },
      {
        'key': 'finanzas',
        'label': 'Finanzas',
        'color': '#ca8a04',
        'topics': [
          {'id': 'expenses-index', 'title': 'Gastos', 'summary': 'Los gastos del negocio.', 'steps': [], 'tips': [], 'section': null, 'web_only': true},
        ],
      },
    ],
  };

  testWidgets('muestra los temas del cargo, busca sin tildes y marca lo que es de la web', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    addTearDown(tester.view.reset);
    final session = sessionWith(MockClient((request) async => json(manual)), permissions: ['appointments.view'], features: ['agenda']);

    await tester.pumpWidget(app(session, const ManualScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Primeros pasos'), findsOneWidget);
    expect(find.text('Agenda'), findsOneWidget);
    expect(find.text('Gastos'), findsOneWidget);
    expect(find.text('CLÍNICA'), findsOneWidget);

    await tester.tap(find.text('Gastos'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Se hace en la web'), findsOneWidget);

    // «citas» sin tilde también encuentra; solo queda la Agenda, abierta.
    await tester.enterText(find.byType(TextField), 'CITAS');
    await tester.pumpAndSettle();
    expect(find.text('Gastos'), findsNothing);
    expect(find.text('Primeros pasos'), findsNothing);
    expect(find.text('Abrir Agenda'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.textContaining('No encontramos nada'), findsOneWidget);
  });

  testWidgets('el botón ❓ muestra la ayuda de la sección abierta y lleva al manual completo', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    addTearDown(tester.view.reset);
    final withHome = {
      ...manual,
      'sections': [
        {
          'key': 'principal',
          'label': 'Principal',
          'color': '#2563eb',
          'topics': [
            {
              'id': 'dashboard',
              'title': 'Dashboard',
              'summary': 'El resumen del día.',
              'steps': ['Toca **Ver agenda** para ir a las citas.'],
              'tips': [],
              'section': 'home',
              'web_only': false,
            },
          ],
        },
        ...(manual['sections'] as List),
      ],
    };
    final client = MockClient(
      (request) async => request.url.path.endsWith('/manual') ? json(withHome) : json({'data': [], 'alerts': [], 'today': null}),
    );
    final session = sessionWith(client, permissions: ['appointments.view'], features: ['agenda']);

    await tester.pumpWidget(app(session, const AppShell()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Ayuda'));
    await tester.pumpAndSettle();

    final sheet = find.byType(HelpSheet);
    expect(find.descendant(of: sheet, matching: find.text('Dashboard')), findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.textContaining('Ver agenda', findRichText: true)), findsOneWidget);
    // Ya estás en esa pantalla: no ofrece «Abrir».
    expect(find.descendant(of: sheet, matching: find.textContaining('Abrir')), findsNothing);

    await tester.tap(find.text('Ver el manual completo'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Manual de usuario'), findsOneWidget);
    expect(find.text('Primeros pasos'), findsOneWidget);
  });

  test('normaliza tildes y lee colores', () {
    expect(normalize('Vacunación Ñandú'), 'vacunacion nandu');
    expect(hexColor('#059669'), const Color(0xFF059669));
    expect(hexColor('verde'), isNull);
  });
}
