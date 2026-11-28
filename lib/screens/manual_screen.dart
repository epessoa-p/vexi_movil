import 'package:flutter/material.dart';

import '../core/models.dart';
import '../ui/common.dart';
import 'shell.dart';

/// Manual de usuario a la medida del cargo: el servidor manda solo los temas
/// que la persona puede abrir (mismo menú que la web) y, dentro de cada tema,
/// solo los pasos que su cargo permite. Lo que no está en la app se marca
/// «Se hace en la web».
class ManualScreen extends StatefulWidget {
  const ManualScreen({super.key});

  @override
  State<ManualScreen> createState() => _ManualScreenState();
}

class _ManualScreenState extends State<ManualScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(leading: shellMenuButton(context), title: const Text('Manual de usuario')),
      body: Loader<Map<String, dynamic>>(
        load: () => context.session.api.get('/manual'),
        builder: (context, data, reload) {
          final groups = <(String, Color?, List<Map<String, dynamic>>)>[
            ('General', null, data.list('general')),
            for (final s in data.list('sections')) (s.str('label') ?? '', hexColor(s.str('color')), s.list('topics')),
          ];
          final q = normalize(_query.trim());
          final shown = [
            for (final (label, color, topics) in groups)
              if (topics.where((t) => q.isEmpty || normalize(topicText(t)).contains(q)).toList() case final list when list.isNotEmpty)
                (label, color, list),
          ];

          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  'Hecho a tu medida: explica solo lo que puedes usar según tu cargo.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: TextField(
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Buscar: cita, vacuna, receta…', isDense: true),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              if (shown.isEmpty)
                const EmptyState(icon: Icons.search_off, message: 'No encontramos nada con esa palabra entre tus temas.')
              else
                for (final (label, color, topics) in shown) ...[
                  _GroupTitle(label: label, color: color),
                  for (final t in topics) ManualTopicTile(topic: t, color: color, expanded: q.isNotEmpty),
                ],
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                child: Text(
                  '¿Necesitas algo que no aparece? Pídele al administrador que revise los permisos de tu cargo.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle({required this.label, this.color});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
      child: Row(
        children: [
          Container(width: 4, height: 16, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 8),
          Text(label.toUpperCase(), style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: 12, letterSpacing: .6)),
        ],
      ),
    );
  }
}

/// Un tema: título y resumen; al abrirlo, pasos numerados, consejos y el botón
/// para ir a esa pantalla de la app (si la tiene y el cargo puede abrirla).
class ManualTopicTile extends StatelessWidget {
  const ManualTopicTile({super.key, required this.topic, this.color, this.expanded = false, this.showOpen = true});

  final Map<String, dynamic> topic;
  final Color? color;
  final bool expanded;

  /// Falso en la ayuda de una pantalla: ya estás en ella.
  final bool showOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final webOnly = topic.flag('web_only');
    final steps = texts(topic, 'steps');
    final tips = texts(topic, 'tips');
    final profile = context.session.profile;
    final section = Section.values.where((s) => s.name == topic.str('section')).firstOrNull;
    final canOpen = showOpen && section != null && profile != null && section.allowedFor(profile);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: PageStorageKey('manual-${topic.str('id')}-$expanded'),
        initiallyExpanded: expanded,
        leading: Icon(webOnly ? Icons.computer_outlined : Icons.menu_book_outlined, color: color ?? scheme.primary),
        title: Text(topic.str('title') ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(topic.str('summary') ?? ''),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (webOnly)
            Row(
              children: [
                Icon(Icons.info_outline, size: 18, color: scheme.onSurfaceVariant),
                const SizedBox(width: 8),
                Expanded(child: Text('Se hace en la web de Vexi; en el manual de la web están los pasos.', style: TextStyle(color: scheme.onSurfaceVariant))),
              ],
            ),
          for (final (i, step) in steps.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 22, child: Text('${i + 1}.', style: const TextStyle(fontWeight: FontWeight.w700))),
                  Expanded(child: richManualText(context, step)),
                ],
              ),
            ),
          if (!webOnly && steps.isEmpty) Text('Con tu acceso puedes consultar esta pantalla.', style: TextStyle(color: scheme.onSurfaceVariant)),
          for (final tip in tips)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.lightbulb_outline, size: 18, color: Colors.amber),
                  const SizedBox(width: 8),
                  Expanded(child: richManualText(context, tip, muted: true)),
                ],
              ),
            ),
          if (canOpen)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => openSection(context, section),
                icon: const Icon(Icons.arrow_forward),
                label: Text('Abrir ${section.label}'),
              ),
            ),
        ],
      ),
    );
  }
}

/// Botón ❓ de la barra superior: muestra la ayuda de la sección que se está
/// viendo, sin salir de ella. Solo aparece dentro del shell (en una pantalla
/// abierta encima no se sabe de qué sección es).
class HelpButton extends StatelessWidget {
  const HelpButton({super.key});

  @override
  Widget build(BuildContext context) {
    final shell = context.findAncestorStateOfType<AppShellState>();
    if (shell == null) return const SizedBox.shrink();
    return IconButton(
      tooltip: 'Ayuda',
      icon: const Icon(Icons.help_outline),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => HelpSheet(section: shell.current, onFullManual: () => shell.select(Section.manual)),
      ),
    );
  }
}

/// La ayuda de una sección: su tema del manual, abierto, y el enlace al manual completo.
class HelpSheet extends StatelessWidget {
  const HelpSheet({super.key, required this.section, required this.onFullManual});

  final Section section;
  final VoidCallback onFullManual;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .8),
      child: Loader<Map<String, dynamic>>(
        load: () => context.session.api.get('/manual'),
        builder: (context, data, reload) {
          Map<String, dynamic>? topic;
          Color? color;
          for (final t in data.list('general')) {
            if (t.str('section') == section.name) topic ??= t;
          }
          for (final s in data.list('sections')) {
            for (final t in s.list('topics')) {
              if (topic == null && t.str('section') == section.name) {
                topic = t;
                color = hexColor(s.str('color'));
              }
            }
          }

          return ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              if (topic != null)
                ManualTopicTile(topic: topic, color: color, expanded: true, showOpen: false)
              else
                const EmptyState(icon: Icons.menu_book_outlined, message: 'Esta pantalla no tiene ayuda propia todavía; búscala en el manual.'),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context).pop();
                    onFullManual();
                  },
                  icon: const Icon(Icons.menu_book_outlined),
                  label: const Text('Ver el manual completo'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Texto del manual con **negrita** para lo que se ve en pantalla.
Widget richManualText(BuildContext context, String text, {bool muted = false}) {
  final base = DefaultTextStyle.of(context).style.copyWith(color: muted ? Theme.of(context).colorScheme.onSurfaceVariant : null);
  final parts = text.split('**');
  return Text.rich(
    TextSpan(
      style: base,
      children: [
        for (final (i, part) in parts.indexed)
          TextSpan(text: part, style: i.isOdd ? const TextStyle(fontWeight: FontWeight.w700) : null),
      ],
    ),
  );
}

/// Lista de textos del JSON (pasos o consejos).
List<String> texts(Map<String, dynamic> m, String key) => [for (final s in (m[key] as List? ?? const [])) '$s'];

/// Todo el texto de un tema, para el buscador.
String topicText(Map<String, dynamic> t) =>
    [t.str('title'), t.str('summary'), ...texts(t, 'steps'), ...texts(t, 'tips')].whereType<String>().join(' ').replaceAll('**', '');

/// Minúsculas y sin tildes: «vacunación» encuentra «vacunacion».
String normalize(String s) {
  const from = 'áéíóúüñÁÉÍÓÚÜÑ';
  const to = 'aeiouunaeiouun';
  final buffer = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    final i = from.indexOf(ch);
    buffer.write(i >= 0 ? to[i] : ch);
  }
  return buffer.toString();
}

/// '#2563eb' → Color.
Color? hexColor(String? hex) {
  if (hex == null || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(hex)) return null;
  return Color(int.parse('FF${hex.substring(1)}', radix: 16));
}
