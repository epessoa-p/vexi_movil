import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vexi_movil/core/appearance.dart';

import 'app_test.dart' show MemoryStore;

void main() {
  test('el tema elegido se guarda y se recuerda al volver a abrir', () async {
    final store = MemoryStore();
    final first = Appearance(store: store);
    await first.load();
    expect(first.mode, ThemeMode.system);

    await first.set(ThemeMode.light);
    final reopened = Appearance(store: store);
    await reopened.load();
    expect(reopened.mode, ThemeMode.light);

    await reopened.set(ThemeMode.system);
    final again = Appearance(store: store);
    await again.load();
    expect(again.mode, ThemeMode.system);
  });

  testWidgets('elegir «Oscuro» cambia el tema de la app aunque el teléfono esté en claro', (tester) async {
    final appearance = Appearance(store: MemoryStore());
    await tester.pumpWidget(
      ListenableBuilder(
        listenable: appearance,
        builder: (context, _) => MaterialApp(
          theme: ThemeData(brightness: Brightness.light),
          darkTheme: ThemeData(brightness: Brightness.dark),
          themeMode: appearance.mode,
          home: Scaffold(body: Center(child: ThemeModePicker(appearance: appearance))),
        ),
      ),
    );
    BuildContext ctx() => tester.element(find.byType(ThemeModePicker));
    expect(Theme.of(ctx()).brightness, Brightness.light);

    await tester.tap(find.text('Oscuro'));
    await tester.pumpAndSettle();
    expect(appearance.mode, ThemeMode.dark);
    expect(Theme.of(ctx()).brightness, Brightness.dark);
  });
}
