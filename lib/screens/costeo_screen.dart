import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/app_state.dart';
import '../models/models.dart';
import '../theme.dart';

class CosteoScreen extends StatefulWidget {
  const CosteoScreen({super.key});

  @override
  State<CosteoScreen> createState() => _CosteoScreenState();
}

class _CosteoScreenState extends State<CosteoScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tab;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TabBar(
          controller: _tab,
          tabs: const [
            Tab(text: 'Análisis'),
            Tab(text: 'Costos fijos'),
            Tab(text: 'Insumos'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tab,
            children: const [
              _AnalisisTab(),
              _CostosFijosTab(),
              _InsumosTab(),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Tab 1: análisis ──────────────────────────────────────────────────────────

class _AnalisisTab extends StatelessWidget {
  const _AnalisisTab();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final hayEstructura = state.ratioCostosFijos > 0;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (hayEstructura) _EstructuraBanner(state: state) else _SinEstructuraBanner(),
        const SizedBox(height: 16),
        if (state.productos.isNotEmpty) ...[
          const _SectionTitle('Productos'),
          const SizedBox(height: 8),
          ...state.productos.map((p) => _ProductoCosteoRow(producto: p)),
          const SizedBox(height: 20),
        ],
        if (state.combos.isNotEmpty) ...[
          const _SectionTitle('Combos'),
          const SizedBox(height: 8),
          ...state.combos.map((c) => _ComboCosteoRow(combo: c)),
        ],
        if (state.productos.isEmpty && state.combos.isEmpty)
          const Center(
            child: Padding(
              padding: EdgeInsets.only(top: 60),
              child: Text('No hay productos ni combos configurados.',
                  style: TextStyle(color: AppTheme.grey600)),
            ),
          ),
        const SizedBox(height: 16),
        _Leyenda(hayEstructura: hayEstructura),
      ],
    );
  }
}

class _EstructuraBanner extends StatelessWidget {
  const _EstructuraBanner({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final pct = (state.ratioCostosFijos * 100).toStringAsFixed(1);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.brownMed.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.brownMed.withValues(alpha: 0.3)),
      ),
      child: Row(children: [
        const Icon(Icons.info_outline, size: 16, color: AppTheme.brownMed),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Costos fijos: \$${_fmt(state.totalCostosFijos)} / mes  •  '
            'Facturación esperada: \$${_fmt(state.facturacionMensualEsperada)}  •  '
            'Ratio estructura: $pct%',
            style: const TextStyle(fontSize: 12, color: AppTheme.brownDark),
          ),
        ),
      ]),
    );
  }

  String _fmt(int v) {
    if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}M';
    if (v >= 1000) return '${(v / 1000).toStringAsFixed(0)}k';
    return '$v';
  }
}

class _SinEstructuraBanner extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.orange.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.orange.withValues(alpha: 0.3)),
        ),
        child: const Row(children: [
          Icon(Icons.warning_amber_rounded, size: 16, color: Colors.orange),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Sin costos fijos configurados — el análisis muestra solo costo de receta.',
              style: TextStyle(fontSize: 12, color: AppTheme.brownDark),
            ),
          ),
        ]),
      );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Text(title,
      style: const TextStyle(
          fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.brownDark));
}

class _ProductoCosteoRow extends StatelessWidget {
  const _ProductoCosteoRow({required this.producto});
  final Producto producto;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final costoReceta = state.costeoProducto(producto);
    final estructura =
        costoReceta != null ? state.costoEstructura(producto.precio) : null;
    return _CosteoCard(
      nombre: producto.nombre,
      precio: producto.precio,
      costoReceta: costoReceta,
      costoEstructura: estructura,
      hayEstructura: state.ratioCostosFijos > 0,
      onEdit: () => showRecetaSheet(context, state, producto: producto),
    );
  }
}

class _ComboCosteoRow extends StatelessWidget {
  const _ComboCosteoRow({required this.combo});
  final Combo combo;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final costoReceta = state.costeoCombo(combo);
    final estructura =
        costoReceta != null ? state.costoEstructura(combo.precioFijo) : null;
    return _CosteoCard(
      nombre: combo.nombre,
      precio: combo.precioFijo,
      costoReceta: costoReceta,
      costoEstructura: estructura,
      hayEstructura: state.ratioCostosFijos > 0,
      onEdit: () => showRecetaSheet(context, state, combo: combo),
    );
  }
}

class _CosteoCard extends StatelessWidget {
  const _CosteoCard({
    required this.nombre,
    required this.precio,
    required this.costoReceta,
    required this.costoEstructura,
    required this.hayEstructura,
    required this.onEdit,
  });
  final String nombre;
  final int precio;
  final double? costoReceta;
  final double? costoEstructura;
  final bool hayEstructura;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final sinReceta = costoReceta == null;
    final costoTotal = (costoReceta != null && costoEstructura != null)
        ? costoReceta! + costoEstructura!
        : costoReceta;
    final margen = costoTotal != null && precio > 0
        ? (precio - costoTotal) / precio * 100
        : null;
    final markup = costoTotal != null && costoTotal > 0
        ? (precio - costoTotal) / costoTotal * 100
        : null;

    Color? margenColor;
    if (margen != null) {
      if (margen >= 60) {
        margenColor = Colors.green.shade700;
      } else if (margen >= 40) {
        margenColor = Colors.orange.shade700;
      } else {
        margenColor = Colors.red.shade700;
      }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.grey300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(nombre,
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 14)),
            ),
            GestureDetector(
              onTap: onEdit,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.brownMed.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.edit_outlined, size: 14, color: AppTheme.brownMed),
                  SizedBox(width: 4),
                  Text('Editar receta',
                      style: TextStyle(fontSize: 12, color: AppTheme.brownMed,
                          fontWeight: FontWeight.w500)),
                ]),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            _Stat(label: 'Precio', value: '\$$precio'),
            const SizedBox(width: 12),
            _Stat(
              label: 'Costo receta',
              value: sinReceta ? '—' : '\$${_fmt(costoReceta!)}',
              muted: sinReceta,
            ),
            if (hayEstructura) ...[
              const SizedBox(width: 12),
              _Stat(
                label: 'Estructura',
                value: costoEstructura != null
                    ? '\$${_fmt(costoEstructura!)}'
                    : '—',
                muted: costoEstructura == null,
              ),
              const SizedBox(width: 12),
              _Stat(
                label: 'Costo total',
                value: costoTotal != null ? '\$${_fmt(costoTotal)}' : '—',
                muted: costoTotal == null,
                bold: true,
              ),
            ],
            const Spacer(),
            _Stat(
              label: 'Margen',
              value: margen != null ? '${margen.toStringAsFixed(1)}%' : '—',
              color: margenColor,
              bold: true,
            ),
            const SizedBox(width: 12),
            _Stat(
              label: 'Markup',
              value: markup != null ? '${markup.toStringAsFixed(0)}%' : '—',
              color: margenColor,
              bold: true,
            ),
          ]),
          if (sinReceta)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'Tocá "Editar receta" para cargar los ingredientes.',
                style: TextStyle(fontSize: 11, color: AppTheme.grey600),
              ),
            ),
        ],
      ),
    );
  }

  String _fmt(double v) =>
      v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(2);
}

class _Stat extends StatelessWidget {
  const _Stat(
      {required this.label,
      required this.value,
      this.color,
      this.muted = false,
      this.bold = false});
  final String label, value;
  final Color? color;
  final bool muted, bold;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(fontSize: 10, color: AppTheme.grey600)),
          Text(value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                color: muted ? AppTheme.grey600 : (color ?? AppTheme.brownDark),
              )),
        ],
      );
}

class _Leyenda extends StatelessWidget {
  const _Leyenda({required this.hayEstructura});
  final bool hayEstructura;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppTheme.grey300.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Referencias',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            if (hayEstructura) ...[
              _LeyendaRow('Costo receta', 'Suma de ingredientes'),
              _LeyendaRow('Estructura', 'Precio × ratio costos fijos'),
              _LeyendaRow('Costo total', 'Receta + Estructura'),
            ],
            _LeyendaRow('Margen %', '(Precio − Costo) / Precio × 100'),
            _LeyendaRow('Markup %', '(Precio − Costo) / Costo × 100'),
            const SizedBox(height: 6),
            Row(children: [
              _ColorDot(Colors.green.shade700), const SizedBox(width: 4),
              const Text('Margen ≥ 60%  ', style: TextStyle(fontSize: 11)),
              _ColorDot(Colors.orange.shade700), const SizedBox(width: 4),
              const Text('40–59%  ', style: TextStyle(fontSize: 11)),
              _ColorDot(Colors.red.shade700), const SizedBox(width: 4),
              const Text('< 40%', style: TextStyle(fontSize: 11)),
            ]),
          ],
        ),
      );
}

class _LeyendaRow extends StatelessWidget {
  const _LeyendaRow(this.term, this.def);
  final String term, def;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: RichText(
          text: TextSpan(
            style: const TextStyle(fontSize: 11, color: AppTheme.brownDark),
            children: [
              TextSpan(
                  text: '$term: ',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              TextSpan(text: def),
            ],
          ),
        ),
      );
}

class _ColorDot extends StatelessWidget {
  const _ColorDot(this.color);
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      );
}

// ── Bottom sheet: editor de receta ───────────────────────────────────────────

void showRecetaSheet(BuildContext context, AppState state,
    {Producto? producto, Combo? combo}) {
  assert(producto != null || combo != null);
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => ChangeNotifierProvider.value(
      value: state,
      child: _RecetaSheet(producto: producto, combo: combo),
    ),
  );
}

class _RecetaSheet extends StatefulWidget {
  const _RecetaSheet({this.producto, this.combo});
  final Producto? producto;
  final Combo? combo;

  @override
  State<_RecetaSheet> createState() => _RecetaSheetState();
}

class _RecetaSheetState extends State<_RecetaSheet> {
  late List<MapEntry<String, double>> _ingredientes;

  @override
  void initState() {
    super.initState();
    final raw = widget.producto?.insumosConsumidos ?? widget.combo?.insumos ?? {};
    _ingredientes =
        raw.entries.map((e) => MapEntry(e.key, e.value.toDouble())).toList();
  }

  void _guardar(AppState state) {
    final mapa = {
      for (final e in _ingredientes)
        if (e.key.isNotEmpty && e.value > 0) e.key: e.value.round()
    };
    if (widget.producto != null) {
      state.editarProducto(widget.producto!.id,
          insumosConsumidos: mapa, updateConsumos: true);
    } else {
      state.editarCombo(widget.combo!.id, insumos: mapa);
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final nombre =
        widget.producto?.nombre ?? widget.combo?.nombre ?? '';

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      minChildSize: 0.4,
      builder: (_, ctrl) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            // Handle
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 12, bottom: 4),
                width: 40, height: 4,
                decoration: BoxDecoration(
                  color: AppTheme.grey300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            // Header
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              child: Row(children: [
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(nombre,
                            style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.brownDark)),
                        const Text('Receta — ingredientes y cantidades',
                            style: TextStyle(
                                fontSize: 12, color: AppTheme.grey600)),
                      ]),
                ),
                ElevatedButton(
                  onPressed: () => _guardar(state),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.brownMed,
                      foregroundColor: Colors.white),
                  child: const Text('Guardar'),
                ),
              ]),
            ),
            const Divider(height: 1),
            // Lista ingredientes
            Expanded(
              child: ListView(
                controller: ctrl,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                children: [
                  ..._ingredientes.asMap().entries.map((entry) {
                    final idx = entry.key;
                    return _IngredienteRow(
                      key: ValueKey(idx),
                      insumoId: _ingredientes[idx].key,
                      cantidad: _ingredientes[idx].value,
                      allInsumos: state.insumos,
                      onInsumoChanged: (v) =>
                          setState(() => _ingredientes[idx] =
                              MapEntry(v, _ingredientes[idx].value)),
                      onCantidadChanged: (v) =>
                          setState(() => _ingredientes[idx] =
                              MapEntry(_ingredientes[idx].key, v)),
                      onRemove: () =>
                          setState(() => _ingredientes.removeAt(idx)),
                      onEditCosto: () => _showEditCostoDialog(
                          context, state, _ingredientes[idx].key),
                    );
                  }),
                  const SizedBox(height: 8),
                  // Botón agregar ingrediente
                  OutlinedButton.icon(
                    onPressed: () {
                      final primero = state.insumos.isNotEmpty
                          ? state.insumos.first.id
                          : '';
                      setState(() =>
                          _ingredientes.add(MapEntry(primero, 1.0)));
                    },
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Agregar ingrediente'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.brownMed,
                      side: const BorderSide(color: AppTheme.brownMed),
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  // Botón crear insumo nuevo
                  TextButton.icon(
                    onPressed: () =>
                        showInsumoDialog(context, state),
                    icon: const Icon(Icons.science_outlined, size: 16),
                    label: const Text('Crear insumo nuevo'),
                    style: TextButton.styleFrom(
                        foregroundColor: AppTheme.grey600),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showEditCostoDialog(
      BuildContext context, AppState state, String insumoId) {
    final insumo =
        state.insumos.firstWhere((i) => i.id == insumoId,
            orElse: () => InsumoModel(id: insumoId, nombre: insumoId));
    showInsumoDialog(context, state, insumo);
  }
}

class _IngredienteRow extends StatefulWidget {
  const _IngredienteRow({
    super.key,
    required this.insumoId,
    required this.cantidad,
    required this.allInsumos,
    required this.onInsumoChanged,
    required this.onCantidadChanged,
    required this.onRemove,
    required this.onEditCosto,
  });
  final String insumoId;
  final double cantidad;
  final List<InsumoModel> allInsumos;
  final ValueChanged<String> onInsumoChanged;
  final ValueChanged<double> onCantidadChanged;
  final VoidCallback onRemove;
  final VoidCallback onEditCosto;

  @override
  State<_IngredienteRow> createState() => _IngredienteRowState();
}

class _IngredienteRowState extends State<_IngredienteRow> {
  late final TextEditingController _cantCtrl;

  @override
  void initState() {
    super.initState();
    final v = widget.cantidad;
    _cantCtrl = TextEditingController(
        text: v % 1 == 0 ? v.toInt().toString() : v.toString());
  }

  @override
  void dispose() {
    _cantCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currentId = widget.allInsumos.any((i) => i.id == widget.insumoId)
        ? widget.insumoId
        : (widget.allInsumos.isNotEmpty ? widget.allInsumos.first.id : null);

    final insumo = currentId != null
        ? widget.allInsumos.firstWhere((i) => i.id == currentId)
        : null;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.grey300.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(children: [
        // Selector insumo
        Expanded(
          flex: 3,
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: currentId,
              isDense: true,
              isExpanded: true,
              items: widget.allInsumos
                  .map((i) => DropdownMenuItem(
                      value: i.id,
                      child: Text(i.nombre,
                          style: const TextStyle(fontSize: 13),
                          overflow: TextOverflow.ellipsis)))
                  .toList(),
              onChanged: (v) {
                if (v != null) widget.onInsumoChanged(v);
              },
            ),
          ),
        ),
        const SizedBox(width: 8),
        // Costo del insumo (tappable para editar)
        GestureDetector(
          onTap: widget.onEditCosto,
          child: Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: insumo != null && insumo.costoUnitario > 0
                  ? AppTheme.brownMed.withValues(alpha: 0.1)
                  : Colors.orange.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(
                insumo != null && insumo.costoUnitario > 0
                    ? '\$${_fmt(insumo.costoUnitario)}/${insumo.unidad}'
                    : 'sin costo',
                style: TextStyle(
                  fontSize: 11,
                  color: insumo != null && insumo.costoUnitario > 0
                      ? AppTheme.brownMed
                      : Colors.orange.shade700,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(width: 3),
              Icon(Icons.edit_outlined,
                  size: 11,
                  color: insumo != null && insumo.costoUnitario > 0
                      ? AppTheme.brownMed
                      : Colors.orange.shade700),
            ]),
          ),
        ),
        const SizedBox(width: 8),
        // Cantidad
        SizedBox(
          width: 60,
          child: TextField(
            controller: _cantCtrl,
            keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13),
            decoration: const InputDecoration(
              isDense: true,
              contentPadding:
                  EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              border: OutlineInputBorder(),
            ),
            onChanged: (v) {
              final d = double.tryParse(v.replaceAll(',', '.'));
              if (d != null) widget.onCantidadChanged(d);
            },
          ),
        ),
        const SizedBox(width: 6),
        // Eliminar
        GestureDetector(
          onTap: widget.onRemove,
          child: const Icon(Icons.close, size: 18, color: AppTheme.grey600),
        ),
      ]),
    );
  }

  String _fmt(double v) =>
      v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(2);
}

// ── Diálogo insumo (compartido con Tab Insumos) ───────────────────────────────

void showInsumoDialog(BuildContext context, AppState state,
    [InsumoModel? existing]) {
  final nombreCtrl =
      TextEditingController(text: existing?.nombre ?? '');
  final costoCtrl = TextEditingController(
      text: existing != null && existing.costoUnitario > 0
          ? existing.costoUnitario.toString()
          : '');
  String unidad = existing?.unidad ?? 'unidad';
  bool soloParaCosteo = existing?.soloParaCosteo ?? false;
  const unidades = ['unidad', 'g', 'ml', 'kg', 'l'];

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        title: Text(existing == null ? 'Nuevo insumo' : 'Editar insumo'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: nombreCtrl,
                decoration: const InputDecoration(labelText: 'Nombre'),
                textCapitalization: TextCapitalization.sentences,
                autofocus: existing == null,
                enabled: existing == null, // nombre no se cambia desde costeo
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: costoCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Costo unitario (\$)',
                        hintText: '0'),
                    keyboardType: const TextInputType.numberWithOptions(
                        decimal: true),
                    autofocus: existing != null,
                  ),
                ),
                const SizedBox(width: 12),
                DropdownButton<String>(
                  value: unidad,
                  items: unidades
                      .map((u) =>
                          DropdownMenuItem(value: u, child: Text(u)))
                      .toList(),
                  onChanged: (v) => setS(() => unidad = v!),
                ),
              ]),
              const SizedBox(height: 12),
              CheckboxListTile(
                value: soloParaCosteo,
                onChanged: (v) => setS(() => soloParaCosteo = v!),
                title: const Text('Solo para costeo',
                    style: TextStyle(fontSize: 14)),
                subtitle: const Text('No aparece en stock',
                    style: TextStyle(fontSize: 12)),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () {
              final nombre = existing?.nombre ?? nombreCtrl.text.trim();
              if (nombre.isEmpty) return;
              final costo = double.tryParse(
                      costoCtrl.text.replaceAll(',', '.')) ??
                  0;
              if (existing == null) {
                final id =
                    '${nombre.toLowerCase().replaceAll(RegExp(r'\W+'), '_')}_${DateTime.now().millisecondsSinceEpoch}';
                state.guardarInsumo(InsumoModel(
                    id: id,
                    nombre: nombre,
                    costoUnitario: costo,
                    unidad: unidad,
                    soloParaCosteo: soloParaCosteo));
              } else {
                existing.costoUnitario = costo;
                existing.unidad = unidad;
                existing.soloParaCosteo = soloParaCosteo;
                state.guardarInsumo(existing);
              }
              Navigator.pop(ctx);
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    ),
  );
}

// ── Tab 2: costos fijos ───────────────────────────────────────────────────────

class _CostosFijosTab extends StatelessWidget {
  const _CostosFijosTab();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final total = state.totalCostosFijos;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _FacturacionField(value: state.facturacionMensualEsperada),
        const SizedBox(height: 20),
        if (state.costosFijos.isNotEmpty) ...[
          Row(children: [
            const _SectionTitle('Ítems de costo fijo'),
            const Spacer(),
            Text('\$${_fmtMiles(total)}/mes',
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.brownDark)),
          ]),
          const SizedBox(height: 8),
          ...state.costosFijos.map((cf) => _CostoFijoTile(cf: cf)),
          const SizedBox(height: 8),
          if (state.facturacionMensualEsperada > 0)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.brownMed.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Ratio de estructura: ${(state.ratioCostosFijos * 100).toStringAsFixed(1)}%  '
                '— de cada \$100 de venta, \$${(state.ratioCostosFijos * 100).toStringAsFixed(1)} '
                'cubren costos fijos.',
                style: const TextStyle(fontSize: 12, color: AppTheme.brownDark),
              ),
            ),
          const SizedBox(height: 12),
        ],
        OutlinedButton.icon(
          onPressed: () => _showCostoFijoDialog(context, state),
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Agregar costo fijo'),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppTheme.brownMed,
            side: const BorderSide(color: AppTheme.brownMed),
            minimumSize: const Size.fromHeight(46),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppTheme.grey300.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Text(
            'Ejemplos: Alquiler, Sueldos, Electricidad, Gas, Internet, '
            'Contaduría, Seguro, etc.',
            style: TextStyle(fontSize: 12, color: AppTheme.grey600),
          ),
        ),
      ],
    );
  }

  String _fmtMiles(int v) {
    if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}M';
    if (v >= 1000) return '${(v / 1000).toStringAsFixed(0)}k';
    return '$v';
  }

  void _showCostoFijoDialog(BuildContext context, AppState state,
      [CostoFijo? existing]) {
    final nombreCtrl =
        TextEditingController(text: existing?.nombre ?? '');
    final montoCtrl = TextEditingController(
        text: existing != null ? existing.montoMensual.toString() : '');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
            existing == null ? 'Nuevo costo fijo' : 'Editar costo fijo'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nombreCtrl,
              decoration: const InputDecoration(
                  labelText: 'Nombre', hintText: 'Ej: Alquiler'),
              textCapitalization: TextCapitalization.sentences,
              autofocus: true,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: montoCtrl,
              decoration: const InputDecoration(
                  labelText: 'Monto mensual (\$)', hintText: 'Ej: 80000'),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () {
              final nombre = nombreCtrl.text.trim();
              final monto = int.tryParse(montoCtrl.text) ?? 0;
              if (nombre.isEmpty || monto <= 0) return;
              final cf = CostoFijo(
                id: existing?.id ??
                    '${nombre.toLowerCase().replaceAll(RegExp(r'\W+'), '_')}_${DateTime.now().millisecondsSinceEpoch}',
                nombre: nombre,
                montoMensual: monto,
              );
              state.guardarCostoFijo(cf);
              Navigator.pop(ctx);
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
  }
}

class _FacturacionField extends StatefulWidget {
  const _FacturacionField({required this.value});
  final int value;

  @override
  State<_FacturacionField> createState() => _FacturacionFieldState();
}

class _FacturacionFieldState extends State<_FacturacionField> {
  late final TextEditingController _ctrl;
  bool _editing = false;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(
        text: widget.value > 0 ? widget.value.toString() : '');
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _guardar() {
    final v = int.tryParse(_ctrl.text) ?? 0;
    context.read<AppState>().setFacturacionMensual(v);
    setState(() => _editing = false);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.grey300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Facturación mensual esperada',
              style: TextStyle(
                  fontWeight: FontWeight.w700, fontSize: 14)),
          const SizedBox(height: 4),
          const Text(
            'Base para calcular qué % de cada venta cubre los costos fijos.',
            style: TextStyle(fontSize: 12, color: AppTheme.grey600),
          ),
          const SizedBox(height: 10),
          if (_editing)
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                      prefixText: '\$ ',
                      labelText: 'Monto mensual',
                      isDense: true),
                  onSubmitted: (_) => _guardar(),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(onPressed: _guardar, child: const Text('OK')),
            ])
          else
            GestureDetector(
              onTap: () => setState(() => _editing = true),
              child: Row(children: [
                Text(
                  widget.value > 0
                      ? '\$ ${_fmtMiles(widget.value)}'
                      : 'Sin configurar — tocá para editar',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: widget.value > 0
                        ? AppTheme.brownDark
                        : AppTheme.grey600,
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.edit_outlined,
                    size: 16, color: AppTheme.grey600),
              ]),
            ),
        ],
      ),
    );
  }

  String _fmtMiles(int v) {
    if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}M';
    if (v >= 1000) return '${(v / 1000).toStringAsFixed(0)}k';
    return '$v';
  }
}

class _CostoFijoTile extends StatelessWidget {
  const _CostoFijoTile({required this.cf});
  final CostoFijo cf;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.grey300),
      ),
      child: Row(children: [
        Expanded(
            child: Text(cf.nombre,
                style: const TextStyle(fontWeight: FontWeight.w500))),
        Text('\$${_fmtMiles(cf.montoMensual)}/mes',
            style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppTheme.brownDark)),
        const SizedBox(width: 10),
        GestureDetector(
          onTap: () => _CostosFijosTab()
              ._showCostoFijoDialog(context, context.read<AppState>(), cf),
          child: const Icon(Icons.edit_outlined,
              size: 18, color: AppTheme.grey600),
        ),
        const SizedBox(width: 6),
        GestureDetector(
          onTap: () => _confirmarEliminar(context),
          child: const Icon(Icons.delete_outline,
              size: 18, color: AppTheme.red),
        ),
      ]),
    );
  }

  void _confirmarEliminar(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar costo fijo'),
        content: Text('¿Eliminar "${cf.nombre}"?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar')),
          TextButton(
            onPressed: () {
              context.read<AppState>().eliminarCostoFijo(cf.id);
              Navigator.pop(ctx);
            },
            child: const Text('Eliminar',
                style: TextStyle(color: AppTheme.red)),
          ),
        ],
      ),
    );
  }

  String _fmtMiles(int v) {
    if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}M';
    if (v >= 1000) return '${(v / 1000).toStringAsFixed(0)}k';
    return '$v';
  }
}

// ── Tab 3: insumos ────────────────────────────────────────────────────────────

class _InsumosTab extends StatelessWidget {
  const _InsumosTab();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final sinCosto = state.insumos.where((i) => i.costoUnitario <= 0).toList();
    final conCosto = state.insumos.where((i) => i.costoUnitario > 0).toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        OutlinedButton.icon(
          onPressed: () => showInsumoDialog(context, state),
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Nuevo insumo'),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppTheme.brownMed,
            side: const BorderSide(color: AppTheme.brownMed),
            minimumSize: const Size.fromHeight(46),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 16),
        if (sinCosto.isNotEmpty) ...[
          Row(children: [
            const Icon(Icons.warning_amber_rounded,
                size: 16, color: Colors.orange),
            const SizedBox(width: 6),
            Text('Sin costo cargado (${sinCosto.length})',
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.orange)),
          ]),
          const SizedBox(height: 8),
          ...sinCosto.map((i) => _InsumoResumen(insumo: i)),
          const SizedBox(height: 16),
        ],
        if (conCosto.isNotEmpty) ...[
          const _SectionTitle('Con costo cargado'),
          const SizedBox(height: 8),
          ...conCosto.map((i) => _InsumoResumen(insumo: i)),
        ],
        if (state.insumos.isEmpty)
          const Center(
            child: Padding(
              padding: EdgeInsets.only(top: 60),
              child: Text('No hay insumos configurados.',
                  style: TextStyle(color: AppTheme.grey600)),
            ),
          ),
      ],
    );
  }
}

class _InsumoResumen extends StatelessWidget {
  const _InsumoResumen({required this.insumo});
  final InsumoModel insumo;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () =>
          showInsumoDialog(context, context.read<AppState>(), insumo),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: AppTheme.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppTheme.grey300),
        ),
        child: Row(children: [
          Expanded(
            child: Row(children: [
              Text(insumo.nombre,
                  style: const TextStyle(fontWeight: FontWeight.w500)),
              if (insumo.soloParaCosteo) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: AppTheme.brownMed.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text('costeo',
                      style: TextStyle(
                          fontSize: 10, color: AppTheme.brownMed)),
                ),
              ],
            ]),
          ),
          if (insumo.costoUnitario > 0)
            Text(
              '\$${_fmt(insumo.costoUnitario)}/${insumo.unidad}',
              style: const TextStyle(
                  fontSize: 13,
                  color: AppTheme.brownDark,
                  fontWeight: FontWeight.w600),
            )
          else
            const Text('sin costo — tocá para editar',
                style: TextStyle(fontSize: 12, color: Colors.orange)),
          const SizedBox(width: 8),
          const Icon(Icons.edit_outlined, size: 16, color: AppTheme.grey600),
        ]),
      ),
    );
  }

  String _fmt(double v) =>
      v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(2);
}
