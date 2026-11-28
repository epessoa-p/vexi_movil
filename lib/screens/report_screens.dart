import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/models.dart';
import '../core/session.dart';
import '../ui/common.dart';
import 'finance_screens.dart';
import 'manual_screen.dart';
import 'shell.dart';

/// Reportes (§13 / §17.13): las mismas pantallas que Reportes de la web, con
/// las mismas reglas de plan y permiso. El servidor vuelve a revisar cada una.
///
/// - Resumen, Finanzas y Ventas: `reports.finance` y el módulo de ventas (pos).
/// - Clínica: `reports.view` o `reports.finance` y el módulo de consultas.
/// - Inventario: igual, con el módulo de inventario; sin `reports.finance` no
///   muestra cuánto vale el stock.
List<(String key, String label)> reportTabs(Profile p) {
  if (!p.has('estadisticas')) return const [];
  final money = p.can('reports.finance') && p.has('pos');
  final operations = p.can('reports.view') || p.can('reports.finance');

  return [
    if (money) ('resumen', 'Resumen'),
    if (money) ('finanzas', 'Finanzas'),
    if (money) ('ventas', 'Ventas'),
    if (operations && p.has('consultas')) ('clinica', 'Clínica'),
    if (operations && p.has('inventario')) ('inventario', 'Inventario'),
  ];
}

bool reportsVisible(Profile p) => reportTabs(p).isNotEmpty;

/// El resumen económico (la tarjeta del inicio lleva aquí).
bool summaryVisible(Profile p) => reportTabs(p).any((t) => t.$1 == 'resumen');

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key, this.initial});

  /// Pestaña con la que abre (`clinica`, `inventario`…); si no está permitida, la primera.
  final String? initial;

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  // El período y la sucursal se comparten entre pestañas, como en la web.
  String _preset = 'this_month';
  int? _branchId;
  List<Map<String, dynamic>> _branches = const [];

  void _gotBranches(List<Map<String, dynamic>> branches) {
    if (mounted && branches.length != _branches.length) setState(() => _branches = branches);
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<Session>().profile!;
    final tabs = reportTabs(profile);
    final branchName = _branches.where((b) => b['id'] == _branchId).firstOrNull?.str('name');

    return DefaultTabController(
      length: tabs.length,
      initialIndex: math.max(0, tabs.indexWhere((t) => t.$1 == widget.initial)),
      child: Scaffold(
        appBar: AppBar(
          leading: shellMenuButton(context),
          title: const Text('Reportes'),
          actions: [
            if (_branches.isNotEmpty)
              PopupMenuButton<int?>(
                tooltip: 'Sucursal',
                icon: const Icon(Icons.store_outlined),
                initialValue: _branchId,
                onSelected: (id) => setState(() => _branchId = id),
                itemBuilder: (_) => [
                  const PopupMenuItem<int?>(value: null, child: Text('Todas las sucursales')),
                  for (final b in _branches) PopupMenuItem<int?>(value: b['id'] as int, child: Text(b.str('name') ?? '')),
                ],
              ),
            const HelpButton(),
          ],
          bottom: tabs.length > 1
              ? TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  tabs: [for (final t in tabs) Tab(text: t.$2)],
                )
              : null,
        ),
        body: TabBarView(
          children: [
            for (final t in tabs)
              _ReportTab(
                key: ValueKey('${t.$1}-$_preset-$_branchId'),
                section: t.$1,
                preset: _preset,
                branchId: _branchId,
                branchName: branchName,
                profile: profile,
                onPreset: (p) => setState(() => _preset = p),
                onBranches: _gotBranches,
              ),
          ],
        ),
      ),
    );
  }
}

class _ReportTab extends StatefulWidget {
  const _ReportTab({
    super.key,
    required this.section,
    required this.preset,
    required this.branchId,
    required this.branchName,
    required this.profile,
    required this.onPreset,
    required this.onBranches,
  });

  final String section;
  final String preset;
  final int? branchId;
  final String? branchName;
  final Profile profile;
  final ValueChanged<String> onPreset;
  final ValueChanged<List<Map<String, dynamic>>> onBranches;

  @override
  State<_ReportTab> createState() => _ReportTabState();
}

class _ReportTabState extends State<_ReportTab> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final w = widget;
    final path = w.section == 'resumen' ? '/reports/summary' : '/reports/${w.section}';

    return Loader<Map<String, dynamic>>(
      load: () async {
        final data = await context.session.api.get(path, query: {'preset': w.preset, 'branch_id': w.branchId?.toString()});
        w.onBranches(data.list('branches'));
        return data;
      },
      builder: (context, data, reload) {
        if (w.section == 'resumen') {
          return SummaryBody(data: data, profile: w.profile, preset: w.preset, branchName: w.branchName, onPreset: w.onPreset);
        }
        final header = PeriodHeader(data: data, preset: w.preset, onPreset: w.onPreset, branchName: w.branchName);
        final children = switch (w.section) {
          'finanzas' => _finance(context, data),
          'ventas' => _sales(context, data),
          'clinica' => _clinic(context, data),
          _ => _inventory(context, data),
        };
        return RefreshIndicator(
          onRefresh: () async => reload(),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [header, ...children, _footnote(context)],
          ),
        );
      },
    );
  }

  // ── Finanzas: ¿cuánto dinero entró y cuánto salió? ──────────────────────

  List<Widget> _finance(BuildContext context, Map<String, dynamic> data) {
    final totals = data.obj('totals') ?? const {};
    final deltas = data.obj('deltas') ?? const {};
    final chart = data.obj('chart') ?? const {};
    final withExpenses = data.flag('with_expenses');
    final profit = totals.number('profit') ?? 0;
    final overdue = data.number('receivable_overdue') ?? 0;

    return [
      const SectionTitle('Dinero del período'),
      KpiGrid([
        Kpi(label: 'Ingresos', value: money(context, totals.number('income')), delta: deltas.obj('income')),
        Kpi(label: 'Costo de lo vendido', value: money(context, totals.number('cost')), delta: deltas.obj('cost')),
        if (withExpenses) Kpi(label: 'Gastos', value: money(context, totals.number('expenses')), delta: deltas.obj('expenses')),
        Kpi(label: 'Utilidad estimada', value: money(context, profit), delta: deltas.obj('profit'), tone: profit < 0 ? 'danger' : null),
      ]),
      _chartCard(_labels(chart), _values(chart['income'])),
      ..._rank(context, 'Cómo te pagaron', data.list('by_method')),
      if (withExpenses) ..._rank(context, 'En qué se gastó', data.list('expenses_by_category')),
      const SectionTitle('Te deben'),
      _amountRow(
        context,
        Icons.request_quote_outlined,
        'Total por cobrar',
        data.number('receivable'),
        subtitle: overdue > 0 ? '${money(context, overdue)} vencido' : null,
        subtitleTone: 'danger',
      ),
      ..._rank(context, null, data.list('debtors')),
      if (data.number('payable') != null) ...[
        const SectionTitle('Debes a proveedores'),
        _amountRow(context, Icons.local_shipping_outlined, 'Total por pagar', data.number('payable')),
        ..._rank(context, null, data.list('creditors')),
      ],
    ];
  }

  // ── Ventas: ¿qué se vende y quién lo vende? ─────────────────────────────

  List<Widget> _sales(BuildContext context, Map<String, dynamic> data) {
    final deltas = data.obj('deltas') ?? const {};
    final chart = data.obj('chart') ?? const {};

    return [
      const SectionTitle('Ventas del período'),
      KpiGrid([
        Kpi(label: 'Vendido', value: money(context, data.number('total')), delta: deltas.obj('total')),
        Kpi(label: 'Ventas', value: fmtNumber(data.number('count')), delta: deltas.obj('count')),
        Kpi(label: 'Ticket promedio', value: money(context, data.number('ticket')), delta: deltas.obj('ticket')),
      ]),
      _chartCard(_labels(chart), _values(chart['values'])),
      ..._rank(context, 'Servicios y productos', data.list('by_type')),
      ..._rank(context, 'Servicios más vendidos', data.list('services'), withQuantity: true),
      ..._rank(context, 'Productos más vendidos', data.list('products'), withQuantity: true),
      ..._rank(context, 'Por categoría de producto', data.list('categories')),
      ..._rank(context, 'Por vendedor', data.list('users')),
      ..._rank(context, 'Por sucursal', data.list('by_branch')),
      if (data.number('count') == 0) const _Empty('No hubo ventas en este período.'),
    ];
  }

  // ── Clínica: ¿a cuántos pacientes atendimos y por qué? ──────────────────

  List<Widget> _clinic(BuildContext context, Map<String, dynamic> data) {
    final deltas = data.obj('deltas') ?? const {};
    final chart = data.obj('chart') ?? const {};
    final hospital = data.obj('hospital');

    return [
      const SectionTitle('Atención del período'),
      KpiGrid([
        Kpi(label: 'Consultas', value: fmtNumber(data.number('count')), delta: deltas.obj('count')),
        Kpi(label: 'Pacientes atendidos', value: fmtNumber(data.number('patients')), delta: deltas.obj('patients')),
        if (data.number('vaccines') != null)
          Kpi(label: 'Vacunas aplicadas', value: fmtNumber(data.number('vaccines')), delta: deltas.obj('vaccines')),
      ]),
      _chartCard(_labels(chart), _values(chart['values']), count: true),
      ..._rank(context, 'Consultas por veterinario', data.list('veterinarians'), count: true),
      ..._rank(context, 'Diagnósticos más frecuentes', data.list('diagnoses'), count: true),
      ..._rank(context, 'Pacientes por especie', data.list('species'), count: true),
      if (data['vaccines_by_type'] != null) ..._rank(context, 'Vacunas aplicadas', data.list('vaccines_by_type'), count: true),
      if (hospital != null) ...[
        const SectionTitle('Hospitalización'),
        KpiGrid([
          Kpi(label: 'Ingresos a internación', value: fmtNumber(hospital.number('admitted'))),
          Kpi(label: 'Internados ahora', value: fmtNumber(hospital.number('active'))),
          Kpi(label: 'Altas', value: fmtNumber(hospital.number('discharged'))),
          Kpi(
            label: 'Fallecidos',
            value: fmtNumber(hospital.number('deceased')),
            tone: (hospital.number('deceased') ?? 0) > 0 ? 'danger' : null,
          ),
          if (hospital.number('average_days') != null) Kpi(label: 'Días promedio', value: fmtNumber(hospital.number('average_days'))),
        ]),
      ],
      if (data.number('count') == 0) const _Empty('No hubo consultas en este período.'),
    ];
  }

  // ── Inventario: ¿qué hay en estantería y qué necesita atención? ─────────

  List<Widget> _inventory(BuildContext context, Map<String, dynamic> data) {
    final withValue = data.flag('with_value');
    final days = data.integer('expiry_days') ?? 30;
    final low = data.list('low');
    final expiring = data.list('expiring');
    final movements = data.list('movements');
    int count(String k) => data.integer(k) ?? 0;

    return [
      if (withValue) ...[
        const SectionTitle('Valor en estantería (hoy)'),
        KpiGrid([
          Kpi(label: 'Al costo', value: money(context, data.number('cost'))),
          Kpi(label: 'A precio de venta', value: money(context, data.number('sale'))),
        ]),
      ],
      const SectionTitle('Necesita atención'),
      KpiGrid([
        Kpi(label: 'Bajo el mínimo', value: fmtNumber(count('low_count')), tone: count('low_count') > 0 ? 'warning' : null),
        Kpi(label: 'Lotes vencidos', value: fmtNumber(count('expired_count')), tone: count('expired_count') > 0 ? 'danger' : null),
        Kpi(label: 'Vencen en $days días', value: fmtNumber(count('expiring_count')), tone: count('expiring_count') > 0 ? 'warning' : null),
        Kpi(label: 'Existencias negativas', value: fmtNumber(count('negative')), tone: count('negative') > 0 ? 'danger' : null),
      ]),
      if (low.isNotEmpty) ...[
        const SectionTitle('Bajo el stock mínimo'),
        _listCard([
          for (final p in low)
            ListTile(
              dense: true,
              leading: Icon(Icons.inventory_2_outlined, color: toneColor(context, 'warning')),
              title: Text(p.str('label') ?? ''),
              trailing: Text('${fmtNumber(p.number('stock'))} / mín. ${fmtNumber(p.number('min'))}'),
            ),
        ]),
      ],
      if (expiring.isNotEmpty) ...[
        const SectionTitle('Vencidos y por vencer'),
        _listCard([
          for (final b in expiring)
            ListTile(
              dense: true,
              leading: Icon(
                b.flag('expired') ? Icons.event_busy_outlined : Icons.event_outlined,
                color: toneColor(context, b.flag('expired') ? 'danger' : 'warning'),
              ),
              title: Text(b.str('product') ?? ''),
              subtitle: Text(
                [if (b.str('lot') != null) 'Lote ${b.str('lot')}', ?b.str('branch'), '${fmtNumber(b.number('quantity'))} u.'].join(' · '),
              ),
              trailing: Text(
                fmtDate(b.date('expires_at')),
                style: TextStyle(color: toneColor(context, b.flag('expired') ? 'danger' : 'warning'), fontWeight: FontWeight.w600),
              ),
            ),
        ]),
      ],
      if (movements.isNotEmpty) ...[
        const SectionTitle('Movimientos del período'),
        _listCard([
          for (final m in movements)
            ListTile(
              dense: true,
              title: Text(m.str('label') ?? ''),
              trailing: Text(
                [
                  if ((m.number('in') ?? 0) > 0) '+${fmtNumber(m.number('in'))}',
                  if ((m.number('out') ?? 0) > 0) '−${fmtNumber(m.number('out'))}',
                ].join('   '),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
        ]),
      ],
      if (withValue) ...[
        ..._rank(context, 'Valor por categoría', data.list('by_category')),
        ..._rank(context, 'Productos con más valor en estantería', data.list('by_product'), withQuantity: true),
      ],
    ];
  }

  // ── Piezas ───────────────────────────────────────────────────────────────

  List<String> _labels(Map<String, dynamic> chart) => [for (final l in (chart['labels'] as List? ?? const [])) '$l'];

  List<double> _values(Object? raw) => [for (final v in (raw as List? ?? const [])) (v as num).toDouble()];

  Widget _chartCard(List<String> labels, List<double> values, {bool count = false}) {
    if (values.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: BarsChart(labels: labels, values: values, count: count),
        ),
      ),
    );
  }

  /// Un ranking con título; nada si está vacío.
  List<Widget> _rank(BuildContext context, String? title, List<Map<String, dynamic>> rows, {bool withQuantity = false, bool count = false}) {
    if (rows.isEmpty) return const [];
    return [
      if (title != null) SectionTitle(title),
      Padding(
        padding: EdgeInsets.fromLTRB(16, title == null ? 8 : 0, 16, 0),
        child: ShareList(rows, withQuantity: withQuantity, count: count),
      ),
    ];
  }

  Widget _amountRow(BuildContext context, IconData icon, String label, num? amount, {String? subtitle, String? subtitleTone}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Card(
        child: ListTile(
          leading: Icon(icon),
          title: Text(label),
          subtitle: subtitle == null ? null : Text(subtitle, style: TextStyle(color: toneColor(context, subtitleTone))),
          trailing: Text(money(context, amount), style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        ),
      ),
    );
  }

  Widget _listCard(List<Widget> tiles) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Card(
      clipBehavior: Clip.antiAlias,
      child: Column(children: tiles),
    ),
  );

  Widget _footnote(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
    child: Text('Para descargar en Excel, entra a Reportes en la web.', textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
  );
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
    child: Text(text, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
  );
}
