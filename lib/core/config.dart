import 'package:flutter/foundation.dart';

/// Configuración de compilación.
///
/// - En depuración (`flutter run`) la app usa el servidor local [localApiUrl].
/// - Al compilar (`flutter build apk`, `appbundle`, `ipa`…) usa producción, [productionApiUrl].
///
/// Para forzar otra URL sin tocar este archivo:
///   flutter run --dart-define=API_URL=http://otra-ip:8070/api/v1
class AppConfig {
  /// Servidor de desarrollo en la red local (la PC con `php artisan serve --host=0.0.0.0 --port=8070`).
  static const localApiUrl = 'http://192.168.0.10:8070/api/v1';

  /// Servidor de producción. TODO: reemplazar por el dominio real.
  static const productionApiUrl = 'https://app.vexi.com/api/v1';

  static const _override = String.fromEnvironment('API_URL');

  static const apiUrl = _override != '' ? _override : (kDebugMode ? localApiUrl : productionApiUrl);

  static const appName = 'Vexi';
}
