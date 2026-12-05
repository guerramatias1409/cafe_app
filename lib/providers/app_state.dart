import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/models.dart';

class AppState extends ChangeNotifier {
  // ── Insumos dinámicos
  List<InsumoModel> insumos = kDefaultInsumos();

  // ── Stock de insumos (insumoId → StockEntry)
  Map<String, StockEntry> stock = {};

  // ── Ventas registradas
  List<Venta> ventas = [];

  // ── Combos editables
  List<Combo> combos = [];

  // ── Categorías dinámicas de productos
  List<CategoriaModel> categorias = [];

  // ── Productos del menú
  List<Producto> productos = [];

  // ── Stock inicial de productos (id → cantidad inicial)
  Map<String, int> stockInicialProductos = {};

  // ── Vendidos extra de productos (consumidos por combos, no directamente)
  Map<String, int> _stockVendidosProductosExtra = {};

  // ── Proveedores y pedidos
  List<Proveedor> proveedores = [];
  List<PedidoProveedor> pedidos = [];

  // ── Stock mínimo (para alertas)
  Map<String, int> stockMinimoInsumos = {};
  Map<String, int> stockMinimoProductos = {};

  // ── Precios de compra más recientes (para calcular márgenes)
  // key: "i_${insumo.index}" para insumos, "p_${id}" para productos
  Map<String, int> preciosCompra = {};

  // ── Extras del pedido (nombres de insumos a mostrar en el resumen de venta)
  List<String> extrasPedido = [];

  // ── Ajustes de stock
  List<StockAjuste> stockAjustes = [];

  // ── Historial de cambios de precio
  List<CambioPrecio> cambiosPrecio = [];

  // ── Costos fijos (para costeo)
  List<CostoFijo> costosFijos = [];
  int facturacionMensualEsperada = 0;

  // ── Firestore
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // ── Estado de carga inicial
  bool isLoading = true;

  // ── Legacy SharedPreferences keys (solo para migración)
  static const _kStock          = 'stock_v3';
  static const _kVentas         = 'ventas_v2';
  static const _kCombos         = 'combos_v2';
  static const _kProductos      = 'productos_v1';
  static const _kStockProductos = 'stock_productos_v1';
  static const _kVendidosExtra  = 'vendidos_extra_v1';

  AppState() { _init(); }

  // ── Derived ────────────────────────────────────────────────────────────────

  int get totalRecaudado =>
      ventas.fold(0, (s, v) => s + v.precioTotal + v.propina);

  int get totalPropinas => ventas.fold(0, (s, v) => s + v.propina);

  int recaudadoPorMedio(MedioPago m) {
    final ventas_ = ventas.fold(0, (s, v) =>
        s + v.pagos.where((p) => p.medioPago == m).fold(0, (ps, p) => ps + p.monto));
    final propinas = ventas.where((v) => v.propinaMedioPago == m).fold(0, (s, v) => s + v.propina);
    return ventas_ + propinas;
  }

  int ventasPorCombo(String comboId) => ventas
      .expand((v) => v.items)
      .where((it) => it.comboId == comboId)
      .length;

  int stockVendidosProducto(String id) {
    final directo = ventas
        .expand((v) => v.items)
        .where((it) => it.comboId == id)
        .fold(0, (s, it) => s + it.cantidad);
    return directo + (_stockVendidosProductosExtra[id] ?? 0);
  }

  int gastoConProveedor(String proveedorId) => pedidos
      .where((p) => p.proveedorId == proveedorId && p.estado == EstadoPedido.recibido)
      .fold(0, (s, p) => s + p.costoTotal);

  /// Costo estimado de un producto en base a precios de compra registrados.
  /// Retorna null si no hay suficiente información.
  int? costoEstimadoProducto(Producto p) {
    // Producto sin componentes: precio de compra directo
    if (p.insumosConsumidos.isEmpty && p.productosConsumidos.isEmpty) {
      return preciosCompra['p_${p.id}'];
    }
    int costo = 0;
    for (final e in p.insumosConsumidos.entries) {
      final precio = preciosCompra['i_${e.key}'];
      if (precio == null) return null;
      costo += precio * e.value;
    }
    for (final e in p.productosConsumidos.entries) {
      final precio = preciosCompra['p_${e.key}'];
      if (precio == null) return null;
      costo += precio * e.value;
    }
    return costo;
  }

  // ── Costeo ─────────────────────────────────────────────────────────────────

  /// Costo de un producto usando costoUnitario de cada InsumoModel.
  /// Retorna null si algún insumo no tiene costo cargado.
  double? costeoProducto(Producto p) {
    double costo = 0;
    for (final e in p.insumosConsumidos.entries) {
      final insumo = insumos.firstWhere((i) => i.id == e.key,
          orElse: () => InsumoModel(id: e.key, nombre: e.key));
      if (insumo.costoUnitario <= 0) return null;
      costo += insumo.costoUnitario * e.value;
    }
    for (final e in p.productosConsumidos.entries) {
      final sub = productos.firstWhere((pr) => pr.id == e.key,
          orElse: () => Producto(id: e.key, nombre: e.key, precio: 0, categoriaId: ''));
      final subcosto = costeoProducto(sub);
      if (subcosto == null) return null;
      costo += subcosto * e.value;
    }
    return costo;
  }

  /// Costo de un combo usando costoUnitario de cada InsumoModel.
  double? costeoCombo(Combo c) {
    double costo = 0;
    for (final e in c.insumos.entries) {
      final insumo = insumos.firstWhere((i) => i.id == e.key,
          orElse: () => InsumoModel(id: e.key, nombre: e.key));
      if (insumo.costoUnitario <= 0) return null;
      costo += insumo.costoUnitario * e.value;
    }
    for (final e in c.productosConsumidos.entries) {
      final sub = productos.firstWhere((pr) => pr.id == e.key,
          orElse: () => Producto(id: e.key, nombre: e.key, precio: 0, categoriaId: ''));
      final subcosto = costeoProducto(sub);
      if (subcosto == null) return null;
      costo += subcosto * e.value;
    }
    return costo;
  }

  // ── Costos fijos ───────────────────────────────────────────────────────────

  int get totalCostosFijos =>
      costosFijos.fold(0, (s, c) => s + c.montoMensual);

  /// Ratio: qué porción de cada peso vendido va a cubrir costos fijos.
  double get ratioCostosFijos =>
      facturacionMensualEsperada > 0 ? totalCostosFijos / facturacionMensualEsperada : 0;

  /// Costo de estructura asignado a un ítem según su precio de venta.
  double costoEstructura(int precio) => precio * ratioCostosFijos;

  void guardarCostoFijo(CostoFijo cf) {
    final idx = costosFijos.indexWhere((c) => c.id == cf.id);
    if (idx >= 0) {
      costosFijos[idx] = cf;
    } else {
      costosFijos.add(cf);
    }
    _saveCostosFijosToDb();
    notifyListeners();
  }

  void eliminarCostoFijo(String id) {
    costosFijos.removeWhere((c) => c.id == id);
    _saveCostosFijosToDb();
    notifyListeners();
  }

  void setFacturacionMensual(int valor) {
    facturacionMensualEsperada = valor;
    _saveCostosFijosToDb();
    notifyListeners();
  }

  Future<void> _saveCostosFijosToDb() => _db.collection('config').doc('costos_fijos').set({
        'items': costosFijos.map((c) => c.toJson()).toList(),
        'facturacionMensual': facturacionMensualEsperada,
      });

  void guardarInsumo(InsumoModel insumo) {
    final idx = insumos.indexWhere((i) => i.id == insumo.id);
    if (idx >= 0) {
      insumos[idx] = insumo;
    } else {
      insumos.add(insumo);
      stock.putIfAbsent(insumo.id, () => StockEntry(insumoId: insumo.id, inicial: 0));
    }
    _sortInsumos();
    _saveInsumosToDb();
    notifyListeners();
  }

  bool stockBajoMinimo(String insumoId) {
    final min = stockMinimoInsumos[insumoId];
    if (min == null || min == 0) return false;
    return (stock[insumoId]?.actual ?? 0) < min;
  }

  bool stockProductoBajoMinimo(String id) {
    final min = stockMinimoProductos[id];
    if (min == null || min == 0) return false;
    final actual = (stockInicialProductos[id] ?? 0) - stockVendidosProducto(id);
    return actual < min;
  }

  bool get hayStockBajoMinimo =>
      insumos.any((i) => stockBajoMinimo(i.id)) ||
      productos.any((p) => stockProductoBajoMinimo(p.id));

  // ── Init & Migration ───────────────────────────────────────────────────────

  Future<void> _init() async {
    try {
      final metaDoc = await _db.collection('config').doc('meta').get();
      if (!metaDoc.exists) {
        // Before migrating, check if Firestore already has real data.
        // This prevents wiping Firestore if 'meta' was accidentally deleted.
        final stockDoc = await _db.collection('config').doc('stock').get();
        final insumosDoc = await _db.collection('config').doc('insumos').get();
        if (stockDoc.exists || insumosDoc.exists) {
          debugPrint('AppState: meta ausente pero Firestore tiene datos — cargando sin migrar.');
          await _db.collection('config').doc('meta').set({
            'migratedAt': DateTime.now().toIso8601String(),
            'version': '1.0',
          });
          await _loadFromFirestore();
        } else {
          await _migrateFromSharedPreferences();
        }
      } else {
        await _loadFromFirestore();
      }
    } catch (e) {
      debugPrint('AppState Firestore error, usando SharedPreferences: $e');
      await _loadFromSharedPrefs();
    }
    isLoading = false;
    notifyListeners();
  }

  Future<void> _loadFromFirestore() async {
    // Insumos
    final insumosDoc = await _db.collection('config').doc('insumos').get();
    if (insumosDoc.exists) {
      final list = insumosDoc.data()?['items'] as List? ?? [];
      if (list.isNotEmpty) {
        insumos = list.map((j) => InsumoModel.fromJson(Map<String, dynamic>.from(j as Map))).toList();
        _sortInsumos();
      }
    }
    _ensureStockEntries();

    // Combos
    final combosDoc = await _db.collection('config').doc('combos').get();
    if (combosDoc.exists) {
      final list = combosDoc.data()?['items'] as List? ?? [];
      combos = list
          .map((j) => Combo.fromJson(Map<String, dynamic>.from(j as Map)))
          .toList();
    } else {
      combos = kDefaultCombos();
    }
    _sortCombos();

    // Categorías
    final categoriasDoc = await _db.collection('config').doc('categorias').get();
    if (categoriasDoc.exists) {
      final list = categoriasDoc.data()?['items'] as List? ?? [];
      categorias = list
          .map((j) => CategoriaModel.fromJson(Map<String, dynamic>.from(j as Map)))
          .toList();
    }
    if (categorias.isEmpty) {
      categorias = kDefaultCategorias();
      await _saveCategoriasToDb();
    }
    _sortCategorias();

    // Productos
    final productosDoc = await _db.collection('config').doc('productos').get();
    if (productosDoc.exists) {
      final list = productosDoc.data()?['items'] as List? ?? [];
      productos = list
          .map((j) => Producto.fromJson(Map<String, dynamic>.from(j as Map)))
          .toList();
    }
    _sortProductos();

    // Stock
    final stockDoc = await _db.collection('config').doc('stock').get();
    if (stockDoc.exists) {
      final data = stockDoc.data()!;
      final stockList = data['insumos'] as List? ?? [];
      for (final j in stockList) {
        final e = StockEntry.fromJson(Map<String, dynamic>.from(j as Map));
        stock[e.insumoId] = e;
      }
      _ensureStockEntries();
      final inicialProds = data['inicialProductos'] as Map<String, dynamic>? ?? {};
      stockInicialProductos = inicialProds.map((k, v) => MapEntry(k, (v as num).toInt()));
      final extra = data['vendidosExtra'] as Map<String, dynamic>? ?? {};
      _stockVendidosProductosExtra = extra.map((k, v) => MapEntry(k, (v as num).toInt()));
    }

    // Stock mínimo y precios de compra
    final stockData = stockDoc.exists ? stockDoc.data()! : <String, dynamic>{};
    final minimoIns = stockData['minimoInsumos'] as Map<String, dynamic>? ?? {};
    stockMinimoInsumos = minimoIns.map((k, v) => MapEntry(k, (v as num).toInt()));
    final minimoProds = stockData['minimoProductos'] as Map<String, dynamic>? ?? {};
    stockMinimoProductos = minimoProds.map((k, v) => MapEntry(k, (v as num).toInt()));

    final preciosDoc = await _db.collection('config').doc('precios_compra').get();
    if (preciosDoc.exists) {
      final m = preciosDoc.data() ?? {};
      preciosCompra = m.map((k, v) => MapEntry(k, (v as num).toInt()));
    }

    final extrasDoc = await _db.collection('config').doc('extras_pedido').get();
    if (extrasDoc.exists) {
      extrasPedido = List<String>.from(extrasDoc.data()?['items'] as List? ?? []);
    }

    final ajustesSnap = await _db.collection('stock_ajustes').get();
    stockAjustes = ajustesSnap.docs
        .map((d) => StockAjuste.fromJson(Map<String, dynamic>.from(d.data())))
        .toList();
    stockAjustes.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    _recalcularInicialDesdeAjustes();

    // Cambios de precio
    final cambiosPrecioSnap = await _db.collection('cambios_precio').get();
    cambiosPrecio = cambiosPrecioSnap.docs
        .map((d) => CambioPrecio.fromJson(Map<String, dynamic>.from(d.data())))
        .toList();
    cambiosPrecio.sort((a, b) => b.timestamp.compareTo(a.timestamp));

    // Ventas
    final ventasSnap = await _db.collection('ventas').get();
    ventas = ventasSnap.docs
        .map((d) => Venta.fromJson(Map<String, dynamic>.from(d.data())))
        .toList();
    ventas.sort((a, b) => a.timestamp.compareTo(b.timestamp));

    // Proveedores
    final provSnap = await _db.collection('proveedores').get();
    proveedores = provSnap.docs
        .map((d) => Proveedor.fromJson(Map<String, dynamic>.from(d.data())))
        .toList();
    proveedores.sort((a, b) => a.nombre.compareTo(b.nombre));

    // Pedidos
    final pedidosSnap = await _db.collection('pedidos').get();
    pedidos = pedidosSnap.docs
        .map((d) => PedidoProveedor.fromJson(Map<String, dynamic>.from(d.data())))
        .toList();
    pedidos.sort((a, b) => b.fecha.compareTo(a.fecha));

    // Mesas
    final mesasSnap = await _db.collection('mesas').get();
    mesas = mesasSnap.docs
        .map((d) => Mesa.fromJson(Map<String, dynamic>.from(d.data())))
        .toList();
    mesas.sort((a, b) => a.nombre.compareTo(b.nombre));

    // Cuentas abiertas
    final cuentasSnap = await _db.collection('cuentas_mesas').get();
    for (final d in cuentasSnap.docs) {
      final cuenta = CuentaMesa.fromJson(Map<String, dynamic>.from(d.data()));
      cuentasAbiertas[cuenta.mesaId] = cuenta;
    }

    // Costos fijos
    final costosFijosDoc = await _db.collection('config').doc('costos_fijos').get();
    if (costosFijosDoc.exists) {
      final data = costosFijosDoc.data()!;
      costosFijos = (data['items'] as List? ?? [])
          .map((j) => CostoFijo.fromJson(Map<String, dynamic>.from(j)))
          .toList();
      facturacionMensualEsperada = (data['facturacionMensual'] as num?)?.toInt() ?? 0;
    }

    // Salon config
    final salonDoc = await _db.collection('config').doc('salon').get();
    if (salonDoc.exists) {
      salonConfig = SalonConfig.fromJson(Map<String, dynamic>.from(salonDoc.data()!));
    }
  }

  Future<void> _migrateFromSharedPreferences() async {
    debugPrint('AppState: migrando SharedPreferences → Firestore...');
    await _loadFromSharedPrefs();

    // Subir config en batch
    final batch = _db.batch();
    batch.set(_db.collection('config').doc('combos'), {
      'items': combos.map((c) => c.toJson()).toList(),
    });
    batch.set(_db.collection('config').doc('productos'), {
      'items': productos.map((p) => p.toJson()).toList(),
    });
    batch.set(_db.collection('config').doc('insumos'), {
      'items': insumos.map((i) => i.toJson()).toList(),
    });
    batch.set(_db.collection('config').doc('stock'), {
      'insumos': stock.values.map((e) => e.toJson()).toList(),
      'inicialProductos': stockInicialProductos,
      'vendidosExtra': _stockVendidosProductosExtra,
    });
    batch.set(_db.collection('config').doc('meta'), {
      'migratedAt': DateTime.now().toIso8601String(),
      'version': '1.0',
    });
    await batch.commit();

    // Ventas individualmente (evita límite de 500 del batch)
    for (final v in ventas) {
      await _db.collection('ventas').doc(v.id).set(v.toJson());
    }

    debugPrint('AppState: migración completa (${ventas.length} ventas).');
  }

  Future<void> _loadFromSharedPrefs() async {
    final prefs = await SharedPreferences.getInstance();

    _ensureStockEntries();
    final stockStr = prefs.getString(_kStock);
    if (stockStr != null) {
      final list = jsonDecode(stockStr) as List;
      for (final j in list) {
        final e = StockEntry.fromJson(j);
        stock[e.insumoId] = e;
      }
      _ensureStockEntries();
    }

    final ventasStr = prefs.getString(_kVentas) ?? prefs.getString('ventas_v1');
    if (ventasStr != null) {
      final list = jsonDecode(ventasStr) as List;
      ventas = list.map((j) => Venta.fromJson(j)).toList();
    }

    final combosStr = prefs.getString(_kCombos);
    if (combosStr != null) {
      final list = jsonDecode(combosStr) as List;
      combos = list.map((j) => Combo.fromJson(j)).toList();
    } else {
      combos = kDefaultCombos();
    }

    final productosStr = prefs.getString(_kProductos);
    if (productosStr != null) {
      final list = jsonDecode(productosStr) as List;
      productos = list.map((j) => Producto.fromJson(j)).toList();
    }

    final stockProdStr = prefs.getString(_kStockProductos);
    if (stockProdStr != null) {
      final m = jsonDecode(stockProdStr) as Map<String, dynamic>;
      stockInicialProductos = m.map((k, v) => MapEntry(k, v as int));
    }

    final extraStr = prefs.getString(_kVendidosExtra);
    if (extraStr != null) {
      final m = jsonDecode(extraStr) as Map<String, dynamic>;
      _stockVendidosProductosExtra = m.map((k, v) => MapEntry(k, v as int));
    }
  }

  // ── Historial de precios ───────────────────────────────────────────────────

  List<CambioPrecio> cambiosPrecioDeProducto(String id) =>
      cambiosPrecio.where((c) => c.referenciaId == id).toList();

  void _registrarCambioPrecio({
    required String referenciaId,
    required String nombre,
    required TipoCambioPrecio tipo,
    required int precioAnterior,
    required int precioNuevo,
  }) {
    final cambio = CambioPrecio(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      referenciaId: referenciaId,
      nombre: nombre,
      tipo: tipo,
      precioAnterior: precioAnterior,
      precioNuevo: precioNuevo,
      timestamp: DateTime.now(),
    );
    _db.collection('cambios_precio').doc(cambio.id).set(cambio.toJson());
    cambiosPrecio.insert(0, cambio);
  }

  // ── Firestore helpers ──────────────────────────────────────────────────────

  Future<void> _saveCombosToDb() => _db.collection('config').doc('combos').set({
        'items': combos.map((c) => c.toJson()).toList(),
      });

  Future<void> _saveProductosToDb() =>
      _db.collection('config').doc('productos').set({
        'items': productos.map((p) => p.toJson()).toList(),
      });

  Future<void> _saveCategoriasToDb() =>
      _db.collection('config').doc('categorias').set({
        'items': categorias.map((c) => c.toJson()).toList(),
      });

  void _recalcularInicialDesdeAjustes() {
    // Resetear ajustes de insumos
    for (final entry in stock.values) {
      entry.ajuste = 0;
    }
    // Resetear ajustes de productos
    _ajusteTotalProductos.clear();
    for (final a in stockAjustes) {
      if (a.tipo == 'producto') {
        _ajusteTotalProductos[a.referenciaId] =
            (_ajusteTotalProductos[a.referenciaId] ?? 0) + a.cantidad;
      } else {
        stock.putIfAbsent(a.referenciaId, () => StockEntry(insumoId: a.referenciaId, inicial: 0));
        stock[a.referenciaId]!.ajuste += a.cantidad;
      }
    }
  }

  final Map<String, int> _ajusteTotalProductos = {};
  int ajusteTotalProducto(String id) => _ajusteTotalProductos[id] ?? 0;

  void _sortInsumos()    => insumos.sort((a, b) => a.nombre.compareTo(b.nombre));
  void _sortCombos()     => combos.sort((a, b) => a.nombre.compareTo(b.nombre));
  void _sortProductos()  => productos.sort((a, b) => a.nombre.compareTo(b.nombre));
  void _sortCategorias() => categorias.sort((a, b) => a.orden.compareTo(b.orden));

  void _ensureStockEntries() {
    for (final insumo in insumos) {
      stock.putIfAbsent(insumo.id, () => StockEntry(insumoId: insumo.id, inicial: 0));
    }
  }

  Future<void> _saveInsumosToDb() => _db.collection('config').doc('insumos').set({
        'items': insumos.map((i) => i.toJson()).toList(),
      });

  Future<void> _saveStockToDb() {
    if (isLoading) return Future.value();
    return _db.collection('config').doc('stock').set({
      'insumos': stock.values.map((e) => e.toJson()).toList(),
      'inicialProductos': stockInicialProductos,
      'vendidosExtra': _stockVendidosProductosExtra,
      'minimoInsumos': stockMinimoInsumos,
      'minimoProductos': stockMinimoProductos,
    });
  }

  Future<void> _savePreciosCompraToDb() =>
      _db.collection('config').doc('precios_compra').set(preciosCompra);

  Future<void> _saveVentaToDb(Venta v) =>
      _db.collection('ventas').doc(v.id).set(v.toJson());

  Future<void> _deleteVentaFromDb(String id) =>
      _db.collection('ventas').doc(id).delete();

  Future<void> _saveProveedorToDb(Proveedor p) =>
      _db.collection('proveedores').doc(p.id).set(p.toJson());

  Future<void> _deleteProveedorFromDb(String id) =>
      _db.collection('proveedores').doc(id).delete();

  Future<void> _savePedidoToDb(PedidoProveedor p) =>
      _db.collection('pedidos').doc(p.id).set(p.toJson());

  Future<void> _deletePedidoFromDb(String id) =>
      _db.collection('pedidos').doc(id).delete();

  // ── Combos CRUD ────────────────────────────────────────────────────────────

  void agregarCombo({required String nombre, required int precio,
      Map<String, int>? insumos, Map<String, int>? productosConsumidos}) {
    combos.add(Combo(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      nombre: nombre,
      precioFijo: precio,
      insumos: insumos,
      productosConsumidos: productosConsumidos,
    ));
    _sortCombos();
    _saveCombosToDb();
    notifyListeners();
  }

  void editarCombo(String id,
      {String? nombre,
      int? precio,
      Map<String, int>? insumos,
      Map<String, int>? productosConsumidos}) {
    final c = combos.firstWhere((c) => c.id == id);
    if (precio != null && precio != c.precioFijo) {
      _registrarCambioPrecio(
        referenciaId: id,
        nombre: nombre ?? c.nombre,
        tipo: TipoCambioPrecio.combo,
        precioAnterior: c.precioFijo,
        precioNuevo: precio,
      );
    }
    if (nombre != null) c.nombre = nombre;
    if (precio != null) c.precioFijo = precio;
    if (insumos != null) c.insumos = insumos;
    if (productosConsumidos != null) c.productosConsumidos = productosConsumidos;
    _sortCombos();
    _saveCombosToDb();
    notifyListeners();
  }

  void eliminarCombo(String id) {
    combos.removeWhere((c) => c.id == id);
    _saveCombosToDb();
    notifyListeners();
  }

  // ── Stock ──────────────────────────────────────────────────────────────────

  void setStockInicialProducto(String id, int cantidad) {
    stockInicialProductos[id] = cantidad;
    _saveStockToDb();
    notifyListeners();
  }

  // ── Productos CRUD ─────────────────────────────────────────────────────────

  void agregarProducto(String nombre, int precio, String categoriaId,
      {TamanoBebida? tamanoBebida,
      Map<String, int>? insumosConsumidos,
      Map<String, int>? productosConsumidos,
      List<String>? opciones}) {
    productos.add(Producto(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      nombre: nombre,
      precio: precio,
      categoriaId: categoriaId,
      tamanoBebida: tamanoBebida,
      insumosConsumidos: insumosConsumidos,
      productosConsumidos: productosConsumidos,
      opciones: opciones,
    ));
    _sortProductos();
    _saveProductosToDb();
    notifyListeners();
  }

  void editarProducto(String id,
      {String? nombre,
      int? precio,
      String? categoriaId,
      TamanoBebida? tamanoBebida,
      bool updateTamano = false,
      Map<String, int>? insumosConsumidos,
      Map<String, int>? productosConsumidos,
      bool updateConsumos = false,
      List<String>? opciones}) {
    final p = productos.firstWhere((p) => p.id == id);
    if (precio != null && precio != p.precio) {
      _registrarCambioPrecio(
        referenciaId: id,
        nombre: nombre ?? p.nombre,
        tipo: TipoCambioPrecio.producto,
        precioAnterior: p.precio,
        precioNuevo: precio,
      );
    }
    if (nombre != null) p.nombre = nombre;
    if (precio != null) p.precio = precio;
    if (categoriaId != null) p.categoriaId = categoriaId;
    if (updateTamano) p.tamanoBebida = tamanoBebida;
    if (updateConsumos) {
      p.insumosConsumidos = insumosConsumidos ?? {};
      p.productosConsumidos = productosConsumidos ?? {};
    }
    if (opciones != null) p.opciones = opciones;
    _sortProductos();
    _saveProductosToDb();
    notifyListeners();
  }

  // ── Categorías CRUD ────────────────────────────────────────────────────────

  void agregarCategoria(String nombre) {
    final id = '${nombre.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')}_${DateTime.now().millisecondsSinceEpoch}';
    final orden = categorias.isEmpty ? 0 : categorias.last.orden + 1;
    categorias.add(CategoriaModel(id: id, nombre: nombre, orden: orden));
    _saveCategoriasToDb();
    notifyListeners();
  }

  void editarCategoria(String id, String nuevoNombre) {
    final cat = categorias.firstWhere((c) => c.id == id);
    cat.nombre = nuevoNombre;
    _saveCategoriasToDb();
    notifyListeners();
  }

  void eliminarCategoria(String id) {
    categorias.removeWhere((c) => c.id == id);
    _saveCategoriasToDb();
    notifyListeners();
  }

  void reordenarCategorias(int oldIndex, int newIndex) {
    if (newIndex > oldIndex) newIndex--;
    final item = categorias.removeAt(oldIndex);
    categorias.insert(newIndex, item);
    for (var i = 0; i < categorias.length; i++) {
      categorias[i].orden = i;
    }
    _saveCategoriasToDb();
    notifyListeners();
  }

  void toggleProductoActivo(String id) {
    final p = productos.firstWhere((p) => p.id == id);
    p.activo = !p.activo;
    _saveProductosToDb();
    notifyListeners();
  }

  void eliminarProducto(String id) {
    productos.removeWhere((p) => p.id == id);
    stockInicialProductos.remove(id);
    _saveProductosToDb();
    _saveStockToDb();
    notifyListeners();
  }

  // ── Actions ────────────────────────────────────────────────────────────────

  void registrarVenta({
    required List<ItemCarrito> items,
    required List<Pago> pagos,
    int propina = 0,
    MedioPago? propinaMedioPago,
    String? mesaNombre,
  }) {
    final total = items.fold(0, (s, it) => s + it.precioTotal);
    final venta = Venta(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      items: items,
      precioTotal: total,
      pagos: pagos,
      timestamp: DateTime.now(),
      propina: propina,
      propinaMedioPago: propina > 0 ? (propinaMedioPago ?? pagos.first.medioPago) : null,
      mesaNombre: mesaNombre,
    );
    ventas.add(venta);
    _descontarStock(items);
    _saveVentaToDb(venta);
    _saveStockToDb();
    notifyListeners();
  }

  void registrarVentaMesa({
    required List<ItemCarrito> items,
    required List<Pago> pagos,
    required String mesaNombre,
    int propina = 0,
    MedioPago? propinaMedioPago,
  }) {
    final total = items.fold(0, (s, it) => s + it.precioTotal);
    final venta = Venta(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      items: items,
      precioTotal: total,
      pagos: pagos,
      timestamp: DateTime.now(),
      propina: propina,
      propinaMedioPago: propina > 0 ? propinaMedioPago : null,
      mesaNombre: mesaNombre,
    );
    ventas.add(venta);
    _descontarStock(items);
    _saveVentaToDb(venta);
    _saveStockToDb();
    notifyListeners();
  }

  void editarMedioPago(String id, MedioPago nuevo) {
    final idx = ventas.indexWhere((v) => v.id == id);
    if (idx == -1) return;
    final v = ventas[idx];
    ventas[idx] = Venta(
      id: v.id,
      items: v.items,
      precioTotal: v.precioTotal,
      pagos: [Pago(medioPago: nuevo, monto: v.precioTotal)],
      timestamp: v.timestamp,
      propina: v.propina,
      propinaMedioPago: v.propinaMedioPago,
      mesaNombre: v.mesaNombre,
    );
    _saveVentaToDb(ventas[idx]);
    notifyListeners();
  }

  void editarPropina(String id, int propina, MedioPago propinaMedioPago) {
    final idx = ventas.indexWhere((v) => v.id == id);
    if (idx == -1) return;
    final v = ventas[idx];
    ventas[idx] = Venta(
      id: v.id,
      items: v.items,
      precioTotal: v.precioTotal,
      pagos: v.pagos,
      timestamp: v.timestamp,
      propina: propina,
      propinaMedioPago: propina > 0 ? propinaMedioPago : null,
      mesaNombre: v.mesaNombre,
    );
    _saveVentaToDb(ventas[idx]);
    notifyListeners();
  }

  // ── Mesas CRUD ────────────────────────────────────────────────────────────

  List<Mesa> mesas = [];
  Map<String, CuentaMesa> cuentasAbiertas = {}; // mesaId → cuenta
  SalonConfig salonConfig = SalonConfig();

  EstadoCuenta? estadoCuenta(String mesaId) => cuentasAbiertas[mesaId]?.estado;

  CuentaMesa? cuentaDe(String mesaId) => cuentasAbiertas[mesaId];

  Future<void> guardarSalonConfig(SalonConfig config) async {
    salonConfig = config;
    await _db.collection('config').doc('salon').set(config.toJson());
    notifyListeners();
  }

  Future<void> agregarMesa(Mesa mesa) async {
    mesas.add(mesa);
    mesas.sort((a, b) => a.nombre.compareTo(b.nombre));
    await _db.collection('mesas').doc(mesa.id).set(mesa.toJson());
    notifyListeners();
  }

  Future<void> editarMesa(Mesa mesa) async {
    final idx = mesas.indexWhere((m) => m.id == mesa.id);
    if (idx != -1) mesas[idx] = mesa;
    await _db.collection('mesas').doc(mesa.id).set(mesa.toJson());
    notifyListeners();
  }

  Future<void> eliminarMesa(String id) async {
    mesas.removeWhere((m) => m.id == id);
    cuentasAbiertas.remove(id);
    await _db.collection('mesas').doc(id).delete();
    await _db.collection('cuentas_mesas').doc(id).delete();
    notifyListeners();
  }

  Future<void> actualizarPosicionMesa(String id, double x, double y) async {
    final idx = mesas.indexWhere((m) => m.id == id);
    if (idx == -1) return;
    mesas[idx].x = x;
    mesas[idx].y = y;
    await _db.collection('mesas').doc(id).update({'x': x, 'y': y});
    notifyListeners();
  }

  Future<void> abrirCuenta(String mesaId, int cantidadPersonas) async {
    if (cuentasAbiertas.containsKey(mesaId)) return;
    final cuenta = CuentaMesa(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      mesaId: mesaId,
      apertura: DateTime.now(),
      cantidadPersonas: cantidadPersonas,
    );
    cuentasAbiertas[mesaId] = cuenta;
    await _db.collection('cuentas_mesas').doc(mesaId).set(cuenta.toJson());
    notifyListeners();
  }

  Future<void> agregarItemACuenta(String mesaId, ItemCarrito item) async {
    final cuenta = cuentasAbiertas[mesaId];
    if (cuenta == null) return;
    cuenta.items.add(item);
    await _db.collection('cuentas_mesas').doc(mesaId).set(cuenta.toJson());
    notifyListeners();
  }

  Future<void> quitarItemDeCuenta(String mesaId, int index) async {
    final cuenta = cuentasAbiertas[mesaId];
    if (cuenta == null || index >= cuenta.items.length) return;
    cuenta.items.removeAt(index);
    await _db.collection('cuentas_mesas').doc(mesaId).set(cuenta.toJson());
    notifyListeners();
  }

  Future<void> pedirCuenta(String mesaId) async {
    final cuenta = cuentasAbiertas[mesaId];
    if (cuenta == null) return;
    cuenta.estado = EstadoCuenta.esperandoCuenta;
    await _db.collection('cuentas_mesas').doc(mesaId).update({'estado': EstadoCuenta.esperandoCuenta.index});
    notifyListeners();
  }

  Future<void> cobrarCuenta({
    required String mesaId,
    required List<Pago> pagos,
    int propina = 0,
    MedioPago? propinaMedioPago,
  }) async {
    final cuenta = cuentasAbiertas[mesaId];
    if (cuenta == null) return;
    final mesa = mesas.firstWhere((m) => m.id == mesaId);
    registrarVentaMesa(
      items: List.from(cuenta.items),
      pagos: pagos,
      mesaNombre: mesa.nombre,
      propina: propina,
      propinaMedioPago: propinaMedioPago,
    );
    cuentasAbiertas.remove(mesaId);
    await _db.collection('cuentas_mesas').doc(mesaId).delete();
    notifyListeners();
  }

  Future<void> cancelarCuenta(String mesaId) async {
    cuentasAbiertas.remove(mesaId);
    await _db.collection('cuentas_mesas').doc(mesaId).delete();
    notifyListeners();
  }

  void eliminarUltimaVenta() {
    if (ventas.isEmpty) return;
    final ultima = ventas.removeLast();
    _revertirStock(ultima.items);
    _deleteVentaFromDb(ultima.id);
    _saveStockToDb();
    notifyListeners();
  }

  void eliminarVenta(String id) {
    final idx = ventas.indexWhere((v) => v.id == id);
    if (idx == -1) return;
    final venta = ventas.removeAt(idx);
    _revertirStock(venta.items);
    _deleteVentaFromDb(venta.id);
    _saveStockToDb();
    notifyListeners();
  }


  // ── Backup / Restore ───────────────────────────────────────────────────────

  Future<void> importarBackup(Map<String, dynamic> data) async {
    if (data['combos'] != null) {
      combos = (data['combos'] as List)
          .map((j) => Combo.fromJson(Map<String, dynamic>.from(j as Map)))
          .toList();
      await _saveCombosToDb();
    }
    if (data['productos'] != null) {
      productos = (data['productos'] as List)
          .map((j) => Producto.fromJson(Map<String, dynamic>.from(j as Map)))
          .toList();
      await _saveProductosToDb();
    }
    if (data['stock'] != null) {
      for (final j in data['stock'] as List) {
        final e = StockEntry.fromJson(Map<String, dynamic>.from(j as Map));
        stock[e.insumoId] = e;
      }
    }
    if (data['stockInicialProductos'] != null) {
      final m = data['stockInicialProductos'] as Map<String, dynamic>;
      stockInicialProductos = m.map((k, v) => MapEntry(k, (v as num).toInt()));
    }
    await _saveStockToDb();
    for (final v in ventas) {
      await _deleteVentaFromDb(v.id);
    }
    if (data['ventas'] != null) {
      ventas = (data['ventas'] as List)
          .map((j) => Venta.fromJson(Map<String, dynamic>.from(j as Map)))
          .toList();
      ventas.sort((a, b) => a.timestamp.compareTo(b.timestamp));
      for (final v in ventas) {
        await _saveVentaToDb(v);
      }
    } else {
      ventas = [];
    }
    notifyListeners();
  }

  // ── Stock mínimo ──────────────────────────────────────────────────────────

  void setStockMinimoInsumo(String insumoId, int minimo) {
    stockMinimoInsumos[insumoId] = minimo;
    _saveStockToDb();
    notifyListeners();
  }

  // ── Insumos CRUD ───────────────────────────────────────────────────────────

  void agregarInsumo(String nombre) {
    final id = '${nombre.toLowerCase().replaceAll(RegExp(r'\W+'), '_')}_${DateTime.now().millisecondsSinceEpoch}';
    insumos.add(InsumoModel(id: id, nombre: nombre));
    stock.putIfAbsent(id, () => StockEntry(insumoId: id, inicial: 0));
    _sortInsumos();
    _saveInsumosToDb();
    _saveStockToDb();
    notifyListeners();
  }

  void editarInsumo(String id, String nuevoNombre) {
    final idx = insumos.indexWhere((i) => i.id == id);
    if (idx == -1) return;
    insumos[idx].nombre = nuevoNombre;
    _sortInsumos();
    _saveInsumosToDb();
    notifyListeners();
  }

  void eliminarInsumo(String id) {
    insumos.removeWhere((i) => i.id == id);
    stock.remove(id);
    stockMinimoInsumos.remove(id);
    _saveInsumosToDb();
    _saveStockToDb();
    notifyListeners();
  }

  void setStockMinimoProducto(String id, int minimo) {
    stockMinimoProductos[id] = minimo;
    _saveStockToDb();
    notifyListeners();
  }

  // ── Proveedores CRUD ───────────────────────────────────────────────────────

  void agregarProveedor({required String nombre, String telefono = '', String notas = ''}) {
    final p = Proveedor(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      nombre: nombre,
      telefono: telefono,
      notas: notas,
    );
    proveedores.add(p);
    proveedores.sort((a, b) => a.nombre.compareTo(b.nombre));
    _saveProveedorToDb(p);
    notifyListeners();
  }

  void editarProveedor(String id, {String? nombre, String? telefono, String? notas}) {
    final idx = proveedores.indexWhere((p) => p.id == id);
    if (idx == -1) return;
    final p = proveedores[idx];
    if (nombre != null) p.nombre = nombre;
    if (telefono != null) p.telefono = telefono;
    if (notas != null) p.notas = notas;
    proveedores.sort((a, b) => a.nombre.compareTo(b.nombre));
    _saveProveedorToDb(p);
    notifyListeners();
  }

  void eliminarProveedor(String id) {
    proveedores.removeWhere((p) => p.id == id);
    _deleteProveedorFromDb(id);
    notifyListeners();
  }

  // ── Pedidos CRUD ───────────────────────────────────────────────────────────

  void agregarPedido({
    required String proveedorId,
    required String proveedorNombre,
    required DateTime fecha,
    required List<ItemPedido> items,
    String notas = '',
  }) {
    final p = PedidoProveedor(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      proveedorId: proveedorId,
      proveedorNombre: proveedorNombre,
      fecha: fecha,
      items: items,
      notas: notas,
    );
    pedidos.insert(0, p);
    _savePedidoToDb(p);
    notifyListeners();
  }

  // Recibe un único ítem del pedido (por índice). Si quedan ítems sin recibir → parcial.
  Future<void> recibirItemPedido(String pedidoId, int itemIdx) async {
    final idx = pedidos.indexWhere((p) => p.id == pedidoId);
    if (idx == -1) return;
    final pedido = pedidos[idx];
    if (pedido.itemsRecibidos.contains(itemIdx)) return;

    final item = pedido.items[itemIdx];
    await _registrarAjusteItem(pedido, item);

    pedido.itemsRecibidos.add(itemIdx);
    pedido.estado = pedido.itemsRecibidos.length == pedido.items.length
        ? EstadoPedido.recibido
        : EstadoPedido.parcial;
    if (pedido.estado == EstadoPedido.recibido) {
      pedido.fechaRecepcion = DateTime.now();
    }
    await _savePedidoToDb(pedido);
    await _saveStockToDb();
    await _savePreciosCompraToDb();
    notifyListeners();
  }

  // Revierte la recepción de un único ítem.
  Future<void> revertirItemPedido(String pedidoId, int itemIdx) async {
    final idx = pedidos.indexWhere((p) => p.id == pedidoId);
    if (idx == -1) return;
    final pedido = pedidos[idx];
    if (!pedido.itemsRecibidos.contains(itemIdx)) return;

    final item = pedido.items[itemIdx];
    await _eliminarAjusteItem(pedido, item);

    pedido.itemsRecibidos.remove(itemIdx);
    pedido.estado = pedido.itemsRecibidos.isEmpty
        ? EstadoPedido.pendiente
        : EstadoPedido.parcial;
    if (pedido.estado != EstadoPedido.recibido) pedido.fechaRecepcion = null;
    await _savePedidoToDb(pedido);
    await _saveStockToDb();
    notifyListeners();
  }

  // Recibe todos los ítems pendientes de un pedido.
  Future<void> marcarPedidoRecibido(String id) async {
    final idx = pedidos.indexWhere((p) => p.id == id);
    if (idx == -1) return;
    final pedido = pedidos[idx];
    if (pedido.estado == EstadoPedido.recibido) return;

    for (var i = 0; i < pedido.items.length; i++) {
      if (pedido.itemsRecibidos.contains(i)) continue;
      await _registrarAjusteItem(pedido, pedido.items[i]);
      pedido.itemsRecibidos.add(i);
    }

    pedido.estado = EstadoPedido.recibido;
    pedido.fechaRecepcion = DateTime.now();
    await _savePedidoToDb(pedido);
    await _saveStockToDb();
    await _savePreciosCompraToDb();
    notifyListeners();
  }

  // Revierte todos los ítems recibidos de un pedido.
  Future<void> revertirPedido(String id) async {
    final idx = pedidos.indexWhere((p) => p.id == id);
    if (idx == -1) return;
    final pedido = pedidos[idx];
    if (pedido.estado == EstadoPedido.pendiente) return;

    for (final itemIdx in pedido.itemsRecibidos.toList()) {
      await _eliminarAjusteItem(pedido, pedido.items[itemIdx]);
    }

    pedido.itemsRecibidos.clear();
    pedido.estado = EstadoPedido.pendiente;
    pedido.fechaRecepcion = null;
    await _savePedidoToDb(pedido);
    await _saveStockToDb();
    notifyListeners();
  }

  Future<void> _registrarAjusteItem(PedidoProveedor pedido, ItemPedido item) async {
    final fechaStr = '${pedido.fecha.day.toString().padLeft(2,'0')}/${pedido.fecha.month.toString().padLeft(2,'0')}/${pedido.fecha.year}';
    final desc = 'Pedido de ${pedido.proveedorNombre} · $fechaStr';
    final tipoStr = item.tipo == TipoItemPedido.insumo ? 'insumo' : 'producto';
    final ajuste = StockAjuste(
      id: '${DateTime.now().microsecondsSinceEpoch}_${item.referenciaId}',
      referenciaId: item.referenciaId,
      tipo: tipoStr,
      cantidad: item.cantidad,
      descripcion: desc,
      timestamp: DateTime.now(),
      pedidoId: pedido.id,
    );
    await _db.collection('stock_ajustes').doc(ajuste.id).set(ajuste.toJson());
    stockAjustes.insert(0, ajuste);
    if (item.tipo == TipoItemPedido.insumo) {
      preciosCompra['i_${item.referenciaId}'] = item.precioUnitario;
      stock.putIfAbsent(item.referenciaId, () => StockEntry(insumoId: item.referenciaId, inicial: 0));
      stock[item.referenciaId]!.ajuste += item.cantidad;
    } else {
      preciosCompra['p_${item.referenciaId}'] = item.precioUnitario;
      _ajusteTotalProductos[item.referenciaId] =
          (_ajusteTotalProductos[item.referenciaId] ?? 0) + item.cantidad;
    }
  }

  Future<void> _eliminarAjusteItem(PedidoProveedor pedido, ItemPedido item) async {
    final ids = stockAjustes
        .where((a) => a.referenciaId == item.referenciaId && a.pedidoId == pedido.id)
        .map((a) => a.id)
        .toList();
    for (final ajusteId in ids) {
      await _db.collection('stock_ajustes').doc(ajusteId).delete();
      stockAjustes.removeWhere((a) => a.id == ajusteId);
      if (item.tipo == TipoItemPedido.insumo) {
        stock[item.referenciaId]?.ajuste -= item.cantidad;
      } else {
        _ajusteTotalProductos[item.referenciaId] =
            (_ajusteTotalProductos[item.referenciaId] ?? 0) - item.cantidad;
      }
    }
  }

  Future<void> marcarPedidoPagado(String id, DateTime fechaPago) async {
    final pedido = pedidos.firstWhere((p) => p.id == id);
    pedido.pagado = true;
    pedido.fechaPago = fechaPago;
    await _savePedidoToDb(pedido);
    notifyListeners();
  }

  Future<void> desmarcarPedidoPagado(String id) async {
    final pedido = pedidos.firstWhere((p) => p.id == id);
    pedido.pagado = false;
    pedido.fechaPago = null;
    await _savePedidoToDb(pedido);
    notifyListeners();
  }

  int get totalDeudaPendiente => pedidos
      .where((p) => !p.pagado)
      .fold(0, (s, p) => s + p.costoTotal);

  void eliminarPedido(String id) {
    pedidos.removeWhere((p) => p.id == id);
    _deletePedidoFromDb(id);
    notifyListeners();
  }

  // ── Stock helpers ──────────────────────────────────────────────────────────

  void _descontarStock(List<ItemCarrito> items) {
    for (final item in items) {
      final comboIdx = combos.indexWhere((c) => c.id == item.comboId);
      if (comboIdx != -1) {
        final combo = combos[comboIdx];
        combo.insumos.forEach((insumoId, qty) {
          stock[insumoId]?.vendidos += qty * item.cantidad;
        });
        combo.productosConsumidos.forEach((prodId, qty) {
          _stockVendidosProductosExtra[prodId] =
              (_stockVendidosProductosExtra[prodId] ?? 0) + qty * item.cantidad;
        });
        continue;
      }
      final pIdx = productos.indexWhere((p) => p.id == item.comboId);
      if (pIdx != -1) {
        final p = productos[pIdx];
        if (p.categoriaId == 'cafeteria' && p.tamanoBebida != null) {
          stock[p.tamanoBebida!.vasoInsumoId]?.vendidos += item.cantidad;
          stock[p.tamanoBebida!.tapaInsumoId]?.vendidos += item.cantidad;
        }
        p.insumosConsumidos.forEach((insumoId, qty) {
          stock[insumoId]?.vendidos += qty * item.cantidad;
        });
        p.productosConsumidos.forEach((prodId, qty) {
          _stockVendidosProductosExtra[prodId] =
              (_stockVendidosProductosExtra[prodId] ?? 0) + qty * item.cantidad;
        });
      }
    }
  }

  void _revertirStock(List<ItemCarrito> items) {
    for (final item in items) {
      final comboIdx = combos.indexWhere((c) => c.id == item.comboId);
      if (comboIdx != -1) {
        final combo = combos[comboIdx];
        combo.insumos.forEach((insumoId, qty) {
          final e = stock[insumoId];
          if (e != null) e.vendidos -= qty * item.cantidad;
        });
        combo.productosConsumidos.forEach((prodId, qty) {
          _stockVendidosProductosExtra[prodId] =
              (_stockVendidosProductosExtra[prodId] ?? 0) - qty * item.cantidad;
        });
        continue;
      }
      final pIdx = productos.indexWhere((p) => p.id == item.comboId);
      if (pIdx != -1) {
        final p = productos[pIdx];
        if (p.categoriaId == 'cafeteria' && p.tamanoBebida != null) {
          final ev = stock[p.tamanoBebida!.vasoInsumoId];
          final et = stock[p.tamanoBebida!.tapaInsumoId];
          if (ev != null) ev.vendidos -= item.cantidad;
          if (et != null) et.vendidos -= item.cantidad;
        }
        p.insumosConsumidos.forEach((insumoId, qty) {
          final e = stock[insumoId];
          if (e != null) e.vendidos -= qty * item.cantidad;
        });
        p.productosConsumidos.forEach((prodId, qty) {
          _stockVendidosProductosExtra[prodId] =
              (_stockVendidosProductosExtra[prodId] ?? 0) - qty * item.cantidad;
        });
      }
    }
  }

  // ── Extras del pedido ──────────────────────────────────────────────────────

  void agregarExtraPedido(String nombre) {
    extrasPedido.add(nombre);
    _saveExtrasPedidoToDb();
    notifyListeners();
  }

  void editarExtraPedido(int idx, String nombre) {
    extrasPedido[idx] = nombre;
    _saveExtrasPedidoToDb();
    notifyListeners();
  }

  void eliminarExtraPedido(int idx) {
    extrasPedido.removeAt(idx);
    _saveExtrasPedidoToDb();
    notifyListeners();
  }

  void _saveExtrasPedidoToDb() {
    _db.collection('config').doc('extras_pedido').set({'items': extrasPedido});
  }

  // ── Ajustes de stock ───────────────────────────────────────────────────────

  List<StockAjuste> ajustesParaInsumo(String insumoId) =>
      stockAjustes.where((a) => a.tipo == 'insumo' && a.referenciaId == insumoId).toList();

  List<StockAjuste> ajustesParaProducto(String productoId) =>
      stockAjustes.where((a) => a.tipo == 'producto' && a.referenciaId == productoId).toList();

  Future<void> agregarStockAjuste(
      String insumoId, int cantidad, String descripcion) async {
    final ajuste = StockAjuste(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      referenciaId: insumoId,
      tipo: 'insumo',
      cantidad: cantidad,
      descripcion: descripcion,
      timestamp: DateTime.now(),
    );
    await _db.collection('stock_ajustes').doc(ajuste.id).set(ajuste.toJson());
    stockAjustes.insert(0, ajuste);
    stock.putIfAbsent(insumoId, () => StockEntry(insumoId: insumoId, inicial: 0));
    stock[insumoId]!.ajuste += cantidad;
    notifyListeners();
  }

  Future<void> agregarStockAjusteProducto(
      String productoId, int cantidad, String descripcion) async {
    final ajuste = StockAjuste(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      referenciaId: productoId,
      tipo: 'producto',
      cantidad: cantidad,
      descripcion: descripcion,
      timestamp: DateTime.now(),
    );
    await _db.collection('stock_ajustes').doc(ajuste.id).set(ajuste.toJson());
    stockAjustes.insert(0, ajuste);
    _ajusteTotalProductos[productoId] = (_ajusteTotalProductos[productoId] ?? 0) + cantidad;
    notifyListeners();
  }

  Future<void> eliminarStockAjuste(String ajusteId) async {
    final ajuste = stockAjustes.firstWhere((a) => a.id == ajusteId);
    await _db.collection('stock_ajustes').doc(ajusteId).delete();
    stockAjustes.removeWhere((a) => a.id == ajusteId);
    if (ajuste.tipo == 'producto') {
      _ajusteTotalProductos[ajuste.referenciaId] =
          (_ajusteTotalProductos[ajuste.referenciaId] ?? 0) - ajuste.cantidad;
    } else {
      stock[ajuste.referenciaId]?.ajuste -= ajuste.cantidad;
    }
    notifyListeners();
  }

  void descontarExtrasStock(Map<String, int> extras) {
    extras.forEach((insumoId, qty) {
      stock[insumoId]?.vendidos += qty;
    });
    _saveStockToDb();
    notifyListeners();
  }
}
