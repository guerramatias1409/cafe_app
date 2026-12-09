import 'package:cafe_app_admin/utils/vuelto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('5400 sugiere 6000, 10000 y 20000', () {
    expect(sugerenciasPago(5400), [6000, 10000, 20000]);
  });

  test('monto chico incluye billetes de 1000 y 2000', () {
    expect(sugerenciasPago(800), [1000, 2000, 10000, 20000]);
  });

  test('monto redondo no se sugiere a sí mismo', () {
    expect(sugerenciasPago(12000), [20000]);
  });

  test('montos grandes no se pasan por más de 20000', () {
    expect(sugerenciasPago(34500), [35000, 36000, 40000]);
  });

  test('cero o negativo no sugiere nada', () {
    expect(sugerenciasPago(0), isEmpty);
  });
}
