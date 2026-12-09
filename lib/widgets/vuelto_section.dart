import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../theme.dart';
import '../utils/vuelto.dart';

final _moneda = NumberFormat.currency(locale: 'es_AR', symbol: '\$', decimalDigits: 0);

/// Sección "Paga con" para cobros en efectivo: muestra montos sugeridos
/// (un toque) y calcula el vuelto. Si el monto no está entre las sugerencias,
/// "Otro" permite ingresarlo a mano.
///
/// Es solo informativa: no modifica la venta. Se reinicia sola cuando cambia
/// el monto en efectivo a cobrar.
class VueltoSection extends StatefulWidget {
  /// Monto que se cobra en efectivo (incluye propina en efectivo si la hay).
  final int montoEfectivo;

  const VueltoSection({super.key, required this.montoEfectivo});

  @override
  State<VueltoSection> createState() => _VueltoSectionState();
}

class _VueltoSectionState extends State<VueltoSection> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();

  /// Monto con el que paga el cliente; null = no indicado.
  int? _recibido;
  bool _otro = false;

  @override
  void didUpdateWidget(VueltoSection old) {
    super.didUpdateWidget(old);
    if (old.montoEfectivo != widget.montoEfectivo) {
      // Si se estaba escribiendo un monto a mano, se conserva; si se había
      // elegido una sugerencia, deja de tener sentido con el nuevo total.
      if (!_otro) _recibido = null;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _elegir(int monto) => setState(() {
        _otro = false;
        _ctrl.clear();
        _focus.unfocus();
        _recibido = _recibido == monto ? null : monto;
      });

  void _toggleOtro() => setState(() {
        _otro = !_otro;
        _recibido = null;
        _ctrl.clear();
        if (_otro) {
          _focus.requestFocus();
        } else {
          _focus.unfocus();
        }
      });

  @override
  Widget build(BuildContext context) {
    final monto = widget.montoEfectivo;
    final sugerencias = sugerenciasPago(monto);
    final recibido = _recibido;
    final vuelto = recibido == null ? null : recibido - monto;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text('💵 Paga con',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.brownMed)),
            const Spacer(),
            Text('Efectivo ${_moneda.format(monto)}',
                style: const TextStyle(fontSize: 12, color: AppTheme.grey600)),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _Chip(
              label: 'Justo',
              selected: !_otro && recibido == monto,
              onTap: () => _elegir(monto),
            ),
            ...sugerencias.map((s) => _Chip(
                  label: _moneda.format(s),
                  selected: !_otro && recibido == s,
                  onTap: () => _elegir(s),
                )),
            _Chip(
              label: 'Otro',
              icon: Icons.edit,
              selected: _otro,
              onTap: _toggleOtro,
            ),
          ],
        ),
        if (_otro) ...[
          const SizedBox(height: 8),
          SizedBox(
            width: 160,
            child: TextField(
              controller: _ctrl,
              focusNode: _focus,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                hintText: 'Monto recibido',
                prefixText: '\$ ',
                isDense: true,
                filled: true,
                fillColor: AppTheme.white,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              onChanged: (v) => setState(() => _recibido = int.tryParse(v)),
            ),
          ),
        ],
        if (vuelto != null) ...[
          const SizedBox(height: 10),
          _VueltoBanner(vuelto: vuelto),
        ],
      ],
    );
  }
}

class _VueltoBanner extends StatelessWidget {
  final int vuelto;
  const _VueltoBanner({required this.vuelto});

  @override
  Widget build(BuildContext context) {
    final falta = vuelto < 0;
    final color = falta ? AppTheme.red : AppTheme.green;
    final label = falta ? 'Falta' : 'Vuelto';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: falta ? AppTheme.redLight : AppTheme.greenLight,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w600, color: color)),
          const Spacer(),
          Text(_moneda.format(vuelto.abs()),
              style: TextStyle(
                  fontSize: 22, fontWeight: FontWeight.w800, color: color)),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? AppTheme.caramel : AppTheme.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: selected ? AppTheme.caramel : AppTheme.grey300),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon,
                  size: 13,
                  color: selected ? Colors.white : AppTheme.grey600),
              const SizedBox(width: 4),
            ],
            Text(label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: selected ? Colors.white : AppTheme.brownDark,
                )),
          ],
        ),
      ),
    );
  }
}
