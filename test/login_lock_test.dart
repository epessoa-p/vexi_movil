import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:vexi_movil/core/api_client.dart';
import 'package:vexi_movil/core/session.dart';
import 'package:vexi_movil/screens/auth_screens.dart';

import 'app_test.dart' show MemoryStore, json;

void main() {
  testWidgets('bloqueado por intentos fallidos: botón desactivado con cuenta regresiva', (tester) async {
    var calls = 0;
    final api = ApiClient(
      baseUrl: 'https://vexi.test/api/v1',
      httpClient: MockClient((_) async {
        calls++;
        return json({'code': 'login_locked', 'message': 'Bloqueada', 'retry_after': 3, 'reason': 'account'}, 429);
      }),
    );
    final session = Session(api, store: MemoryStore())..status = SessionStatus.signedOut;

    await tester.pumpWidget(ChangeNotifierProvider.value(value: session, child: const MaterialApp(home: LoginScreen())));
    await tester.enterText(find.byType(TextFormField).at(0), 'vet@demo.test');
    await tester.enterText(find.byType(TextFormField).at(1), 'Correcta123');
    await tester.tap(find.text('Ingresar'));
    await tester.pump();
    await tester.pump();

    FilledButton button() => tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button().onPressed, isNull);
    expect(find.textContaining('Bloqueado · 0:0'), findsOneWidget);
    expect(find.textContaining('esta cuenta quedó bloqueada'), findsOneWidget);

    // Enviar con Enter tampoco llama al servidor mientras dura.
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(calls, 1);

    // Otro correo sí puede intentar (el bloqueo es de esa cuenta).
    await tester.enterText(find.byType(TextFormField).at(0), 'otra@demo.test');
    await tester.pump();
    expect(button().onPressed, isNotNull);
    await tester.enterText(find.byType(TextFormField).at(0), 'VET@demo.test');
    await tester.pump();
    expect(button().onPressed, isNull);

    // Al terminar el tiempo se habilita solo.
    await tester.pump(const Duration(seconds: 5));
    expect(button().onPressed, isNotNull);
    expect(find.text('Ingresar'), findsOneWidget);
  });

  test('ApiException lee los segundos del cuerpo o de la cabecera Retry-After', () async {
    final api = ApiClient(
      baseUrl: 'https://vexi.test/api/v1',
      httpClient: MockClient((_) async => json({'message': 'Too Many Attempts.'}, 429)..headers['retry-after'] = '42'),
    );
    try {
      await api.post('/auth/login', {});
      fail('debía lanzar');
    } on ApiException catch (e) {
      expect(e.isLocked, isTrue);
      expect(e.retryAfter, 42);
    }
  });
}
