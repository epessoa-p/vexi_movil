import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:vexi_movil/core/models.dart';
import 'package:vexi_movil/screens/report_screens.dart';

import 'app_test.dart' show json;
import 'screens_test.dart' show app, sessionWith;

Profile _profile(List<String> permissions, List<String> features) => Profile.fromJson({
  'user': {'id': 1, 'name': 'X', 'email': 'x@x'},
  'company': {'id': 1, 'name': 'Vet'},
  'companies': [
    {'id': 1, 'name': 'Vet'},
  ],
  'permissions': permissions,
  'plan': {'name': 'Pro', 'features': features},
});

Map<String, dynamic> _period() => {
  'period': {'preset': 'this_month', 'label': 'Este mes', 'previous_label': 'el mes pasado'},
  'presets': [
    {'key': 'this_month', 'label': 'Este mes'},
    {'key': 'last_month', 'label': 'Mes pasado'},
  ],
  'branches': [],
};

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  test('las pestañas siguen las mismas reglas que la web', () {
    const all = ['pos', 'estadisticas', 'consultas', 'inventario'];

    expect(reportTabs(_profile(['reports.finance'], all)).map((t) => t.$1), ['resumen', 'finanzas', 'ventas', 'clinica', 'inventario']);
    // Sin permiso de dinero: solo lo clínico y el stock.
    expect(reportTabs(_profile(['reports.view'], all)).map((t) => t.$1), ['clinica', 'inventario']);
    // Sin el módulo de estadísticas no hay reportes, aunque tenga el permiso.
    expect(reportsVisible(_profile(['reports.finance'], ['pos', 'consultas'])), isFalse);
    // Sin ningún permiso de reportes, tampoco.
    expect(reportsVisible(_profile(['sales.view'], all)), isFalse);
    // Plan sin ventas: el dinero no aparece aunque tenga reports.finance.
    expect(reportTabs(_profile(['reports.finance'], ['estadisticas', 'consultas'])).map((t) => t.$1), ['clinica']);
  });

  testWidgets('clínica e inventario para quien no ve dinero', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    addTearDown(tester.view.reset);

    final paths = <String>[];
    final client = MockClient((request) async {
      paths.add(request.url.path);
      if (request.url.path.endsWith('/reports/clinica')) {
        return json({
          ..._period(),
          'count': 12,
          'patients': 9,
          'vaccines': null,
          'deltas': {},
          'chart': {
            'labels': ['1', '2'],
            'values': [5, 7],
          },
          'veterinarians': [
            {'label': 'Dra. Paula Rojas', 'value': 12, 'share': 100},
          ],
          'diagnoses': [],
          'species': [],
          'vaccines_by_type': null,
          'hospital': null,
        });
      }
      return json({
        ..._period(),
        'with_value': false,
        'cost': null,
        'sale': null,
        'by_category': null,
        'by_product': null,
        'negative': 0,
        'low_count': 1,
        'low': [
          {'label': 'Amoxicilina 500 mg', 'stock': 2, 'min': 10},
        ],
        'expired_count': 0,
        'expiring_count': 0,
        'expiring': [],
        'movements': [],
        'expiry_days': 30,
      });
    });

    final session = sessionWith(client, permissions: ['reports.view'], features: ['estadisticas', 'consultas', 'inventario']);
    await tester.pumpWidget(app(session, const ReportsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Clínica'), findsOneWidget);
    expect(find.text('Inventario'), findsOneWidget);
    expect(find.text('Finanzas'), findsNothing);
    expect(find.text('CONSULTAS POR VETERINARIO'), findsOneWidget);
    expect(find.text('Dra. Paula Rojas'), findsOneWidget);
    expect(find.text('VACUNAS APLICADAS'), findsNothing);

    await tester.tap(find.text('Inventario'));
    await tester.pumpAndSettle();
    expect(find.text('Amoxicilina 500 mg'), findsOneWidget);
    expect(find.text('2 / mín. 10'), findsOneWidget);
    expect(find.text('Al costo'), findsNothing);
    expect(paths, ['/api/v1/reports/clinica', '/api/v1/reports/inventario']);
  });
}
