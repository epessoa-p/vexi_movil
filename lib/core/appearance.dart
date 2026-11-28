import 'package:flutter/material.dart';

import 'session.dart';

/// Tema de la app elegido por el usuario: el del sistema, siempre claro o siempre oscuro.
///
/// Se guarda en el teléfono (no en el servidor): cada dispositivo tiene el suyo.
class Appearance extends ChangeNotifier {
  Appearance({TokenStore? store}) : _store = store ?? const SecureTokenStore();

  final TokenStore _store;
  static const _key = 'vexi_theme';

  ThemeMode mode = ThemeMode.system;

  static const labels = {ThemeMode.system: 'Sistema', ThemeMode.light: 'Claro', ThemeMode.dark: 'Oscuro'};

  /// Lee la preferencia guardada. Si falla, se queda con la del sistema.
  Future<void> load() async {
    try {
      final saved = await _store.read(_key);
      mode = ThemeMode.values.firstWhere((m) => m.name == saved, orElse: () => ThemeMode.system);
    } catch (_) {
      mode = ThemeMode.system;
    }
  }

  Future<void> set(ThemeMode value) async {
    if (value == mode) return;
    mode = value;
    notifyListeners();
    try {
      await _store.write(_key, value == ThemeMode.system ? null : value.name);
    } catch (_) {
      // Si no se pudo guardar, igual se aplica mientras la app esté abierta.
    }
  }
}

/// Selector Sistema / Claro / Oscuro.
class ThemeModePicker extends StatelessWidget {
  const ThemeModePicker({super.key, required this.appearance});

  final Appearance appearance;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appearance,
      builder: (context, _) => SegmentedButton<ThemeMode>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto_outlined), label: Text('Sistema')),
          ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode_outlined), label: Text('Claro')),
          ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode_outlined), label: Text('Oscuro')),
        ],
        selected: {appearance.mode},
        onSelectionChanged: (s) => appearance.set(s.first),
      ),
    );
  }
}
