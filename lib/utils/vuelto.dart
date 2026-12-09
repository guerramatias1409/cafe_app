// Lógica para sugerir con cuánto puede pagar un cliente en efectivo.
//
// Se basa en los billetes grandes que circulan en Argentina
// ($1.000, $2.000, $10.000, $20.000).

/// Escalones de redondeo, de menor a mayor. Cada sugerencia es el monto
/// redondeado hacia arriba al múltiplo más cercano de cada escalón.
const List<int> _escalones = [1000, 2000, 10000, 20000];

/// Nadie paga sobrepasándose en más de un billete de $20.000.
const int _maxExcedente = 20000;

/// Devuelve los montos con los que es razonable que el cliente pague
/// [monto], ordenados de menor a mayor y sin incluir el monto exacto.
///
/// Ejemplo: `sugerenciasPago(5400)` → `[6000, 10000, 20000]`.
List<int> sugerenciasPago(int monto, {int maximo = 5}) {
  if (monto <= 0) return const [];
  final set = <int>{};
  for (final e in _escalones) {
    final redondeado = ((monto + e - 1) ~/ e) * e;
    if (redondeado > monto && redondeado - monto <= _maxExcedente) {
      set.add(redondeado);
    }
  }
  final lista = set.toList()..sort();
  return lista.take(maximo).toList();
}
