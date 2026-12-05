
// ─── Costos fijos ─────────────────────────────────────────────────────────────

class CostoFijo {
  final String id;
  String nombre;
  int montoMensual;

  CostoFijo({required this.id, required this.nombre, required this.montoMensual});

  Map<String, dynamic> toJson() => {
        'id': id,
        'nombre': nombre,
        'montoMensual': montoMensual,
      };

  factory CostoFijo.fromJson(Map<String, dynamic> j) => CostoFijo(
        id: j['id'],
        nombre: j['nombre'],
        montoMensual: (j['montoMensual'] as num).toInt(),
      );
}

// ─── Insumos ──────────────────────────────────────────────────────────────────

class InsumoModel {
  final String id;
  String nombre;
  double costoUnitario;
  String unidad;       // 'unidad', 'g', 'ml', 'kg', 'l'
  bool soloParaCosteo; // no aparece en stock, solo en costeo

  InsumoModel({
    required this.id,
    required this.nombre,
    this.costoUnitario = 0,
    this.unidad = 'unidad',
    this.soloParaCosteo = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'nombre': nombre,
        if (costoUnitario > 0) 'costoUnitario': costoUnitario,
        if (unidad != 'unidad') 'unidad': unidad,
        if (soloParaCosteo) 'soloParaCosteo': soloParaCosteo,
      };

  factory InsumoModel.fromJson(Map<String, dynamic> j) => InsumoModel(
        id: j['id'],
        nombre: j['nombre'],
        costoUnitario: (j['costoUnitario'] ?? 0).toDouble(),
        unidad: j['unidad'] ?? 'unidad',
        soloParaCosteo: j['soloParaCosteo'] ?? false,
      );
}

// IDs semilla (usados también por TamanoBebida para descontar stock automáticamente)
const kVasoStdId = 'vaso';
const kTapaStdId = 'tapa';
const kVaso12Id  = 'vaso12';
const kTapa12Id  = 'tapa12';

/// Insumos por defecto que se cargan en la primera ejecución.
List<InsumoModel> kDefaultInsumos() => [
      InsumoModel(id: kVasoStdId,  nombre: 'Vaso 8oz'),
      InsumoModel(id: kTapaStdId,  nombre: 'Tapa 8oz'),
      InsumoModel(id: 'triangulos', nombre: 'Triángulos de Miga'),
      InsumoModel(id: kVaso12Id,   nombre: 'Vaso 12oz'),
      InsumoModel(id: kTapa12Id,   nombre: 'Tapa 12oz'),
      InsumoModel(id: 'croissant', nombre: 'Croissant'),
    ];

/// Mapeo de índice legacy (enum Insumo) → ID de cadena para migración.
const kLegacyInsumoIds = [
  kVasoStdId, kTapaStdId, 'triangulos', kVaso12Id, kTapa12Id, 'croissant'
];

// ─── Combo ────────────────────────────────────────────────────────────────────

class Combo {
  final String id;
  String nombre;
  int precioFijo;
  Map<String, int> insumos; // insumoId → qty
  Map<String, int> productosConsumidos; // productoId → qty

  Combo({
    required this.id,
    required this.nombre,
    required this.precioFijo,
    Map<String, int>? insumos,
    Map<String, int>? productosConsumidos,
  })  : insumos = insumos ?? {},
        productosConsumidos = productosConsumidos ?? {};

  Map<String, dynamic> toJson() => {
        'id': id,
        'nombre': nombre,
        'precioFijo': precioFijo,
        'insumos': insumos,
        'productosConsumidos': productosConsumidos,
      };

  factory Combo.fromJson(Map<String, dynamic> j) {
    final insumos = <String, int>{};
    if (j['insumos'] != null) {
      (j['insumos'] as Map<String, dynamic>).forEach((k, v) {
        // Formato nuevo: clave ya es un id string; formato legacy: clave era índice int
        final id = int.tryParse(k) != null
            ? (int.parse(k) < kLegacyInsumoIds.length
                ? kLegacyInsumoIds[int.parse(k)]
                : k)
            : k;
        insumos[id] = v as int;
      });
    }
    final productos = <String, int>{};
    if (j['productosConsumidos'] != null) {
      (j['productosConsumidos'] as Map<String, dynamic>).forEach((k, v) => productos[k] = v as int);
    }
    return Combo(
      id: j['id'],
      nombre: j['nombre'],
      precioFijo: j['precioFijo'],
      insumos: insumos,
      productosConsumidos: productos,
    );
  }
}

/// Combos iniciales (sin insumos asignados — el usuario los configura)
List<Combo> kDefaultCombos() => [
      Combo(id: 'medialunas', nombre: 'Café + 2 Medialunas', precioFijo: 3600),
      Combo(id: 'tostado', nombre: 'Café + Tostado', precioFijo: 4000),
      Combo(id: 'brownie', nombre: 'Café + Brownie', precioFijo: 4300),
      Combo(id: 'lemonie', nombre: 'Café + Lemonie', precioFijo: 4300),
      Combo(id: 'cookie_rv', nombre: 'Café + Cookie Red Velvet', precioFijo: 4300),
      Combo(id: 'cookie_choco', nombre: 'Café + Cookie Choco', precioFijo: 4300),
    ];

// ─── Ítem de carrito ──────────────────────────────────────────────────────────

class ItemCarrito {
  final String comboId;
  final String comboNombre;
  final int cafesAdicionales;
  final int precioUnitario; // precio por unidad (combo + adicionales)
  final int cantidad; // unidades (siempre 1 para combos; ≥1 para productos)
  final String? opcion; // sabor / variante seleccionada (opcional)

  ItemCarrito({
    required this.comboId,
    required this.comboNombre,
    required this.cafesAdicionales,
    required this.precioUnitario,
    this.cantidad = 1,
    this.opcion,
  });

  int get precioTotal => precioUnitario * cantidad;

  String get nombreConOpcion => opcion != null ? '$comboNombre · $opcion' : comboNombre;

  Map<String, dynamic> toJson() => {
        'comboId': comboId,
        'comboNombre': comboNombre,
        'cafesAdicionales': cafesAdicionales,
        'precioUnitario': precioUnitario,
        'cantidad': cantidad,
        if (opcion != null) 'opcion': opcion,
      };

  factory ItemCarrito.fromJson(Map<String, dynamic> j) => ItemCarrito(
        comboId: j['comboId'],
        comboNombre: j['comboNombre'],
        cafesAdicionales: j['cafesAdicionales'],
        precioUnitario: j['precioUnitario'],
        cantidad: j['cantidad'] ?? 1,
        opcion: j['opcion'] as String?,
      );
}

// ─── Medio de pago ────────────────────────────────────────────────────────────

enum MedioPago { efectivo, transferencia, posnet }

extension MedioPagoLabel on MedioPago {
  String get label {
    switch (this) {
      case MedioPago.efectivo:
        return 'Efectivo';
      case MedioPago.transferencia:
        return 'Transferencia';
      case MedioPago.posnet:
        return 'Posnet';
    }
  }

  String get emoji {
    switch (this) {
      case MedioPago.efectivo:
        return '💵';
      case MedioPago.transferencia:
        return '📲';
      case MedioPago.posnet:
        return '💳';
    }
  }
}

// ─── Pago ────────────────────────────────────────────────────────────────────

class Pago {
  final MedioPago medioPago;
  final int monto;

  const Pago({required this.medioPago, required this.monto});

  Map<String, dynamic> toJson() => {'medioPago': medioPago.index, 'monto': monto};

  factory Pago.fromJson(Map<String, dynamic> j) =>
      Pago(medioPago: MedioPago.values[j['medioPago']], monto: j['monto']);
}

// ─── Venta ────────────────────────────────────────────────────────────────────

class Venta {
  final String id;
  final List<ItemCarrito> items;
  final int precioTotal;
  final List<Pago> pagos; // uno o más pagos, suma == precioTotal
  final DateTime timestamp;
  final int propina;
  final MedioPago? propinaMedioPago;
  final String? mesaNombre; // null para ventas directas

  Venta({
    required this.id,
    required this.items,
    required this.precioTotal,
    required this.pagos,
    required this.timestamp,
    this.propina = 0,
    this.propinaMedioPago,
    this.mesaNombre,
  });

  // Medio de pago principal (para compatibilidad con código existente)
  MedioPago get medioPago => pagos.first.medioPago;

  String get resumenCorto {
    final prefix = mesaNombre != null ? '$mesaNombre · ' : '';
    if (items.length == 1) {
      final it = items.first;
      var label = it.nombreConOpcion;
      if (it.cafesAdicionales > 0) label += ' +${it.cafesAdicionales} café${it.cafesAdicionales > 1 ? 's' : ''}';
      if (it.cantidad > 1) label += ' ×${it.cantidad}';
      return '$prefix$label';
    }
    return '$prefix${items.length} ítems';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'items': items.map((i) => i.toJson()).toList(),
        'precioTotal': precioTotal,
        'pagos': pagos.map((p) => p.toJson()).toList(),
        'timestamp': timestamp.toIso8601String(),
        if (propina > 0) 'propina': propina,
        if (propinaMedioPago != null) 'propinaMedioPago': propinaMedioPago!.index,
        if (mesaNombre != null) 'mesaNombre': mesaNombre,
      };

  factory Venta.fromJson(Map<String, dynamic> j) {
    List<Pago> parsePagos() {
      if (j['pagos'] != null) {
        return (j['pagos'] as List).map((p) => Pago.fromJson(Map<String, dynamic>.from(p))).toList();
      }
      // Retrocompat: ventas antiguas con medioPago único
      return [Pago(medioPago: MedioPago.values[j['medioPago']], monto: j['precioTotal'])];
    }

    // Migración de ventas antiguas (formato de un solo combo)
    if (j.containsKey('comboId')) {
      return Venta(
        id: j['id'],
        items: [
          ItemCarrito(
            comboId: j['comboId'],
            comboNombre: j['comboNombre'],
            cafesAdicionales: j['cafesAdicionales'] ?? 0,
            precioUnitario: j['precioTotal'],
          )
        ],
        precioTotal: j['precioTotal'],
        pagos: [Pago(medioPago: MedioPago.values[j['medioPago']], monto: j['precioTotal'])],
        timestamp: DateTime.parse(j['timestamp']),
      );
    }
    return Venta(
      id: j['id'],
      items: (j['items'] as List).map((i) => ItemCarrito.fromJson(Map<String, dynamic>.from(i))).toList(),
      precioTotal: j['precioTotal'],
      pagos: parsePagos(),
      timestamp: DateTime.parse(j['timestamp']),
      propina: j['propina'] ?? 0,
      propinaMedioPago: j['propinaMedioPago'] != null ? MedioPago.values[j['propinaMedioPago']] : null,
      mesaNombre: j['mesaNombre'],
    );
  }
}

// ─── Salón config ────────────────────────────────────────────────────────────

enum SalonShape { rectangulo, L, U }

extension SalonShapeLabel on SalonShape {
  String get label {
    switch (this) {
      case SalonShape.rectangulo: return 'Rectángulo';
      case SalonShape.L: return 'Forma L';
      case SalonShape.U: return 'Forma U';
    }
  }
}

class SalonConfig {
  SalonShape shape;
  double aspectRatio; // ancho/alto del canvas (ej. 1.6 = landscape)
  // Para formas L y U: fracción del lado donde empieza el recorte (0.0–1.0)
  double cutoutX; // desde qué fracción del ancho empieza el recorte (L) o el centro (U)
  double cutoutY; // desde qué fracción del alto empieza el recorte

  SalonConfig({
    this.shape = SalonShape.rectangulo,
    this.aspectRatio = 1.6,
    this.cutoutX = 0.5,
    this.cutoutY = 0.5,
  });

  Map<String, dynamic> toJson() => {
        'shape': shape.index,
        'aspectRatio': aspectRatio,
        'cutoutX': cutoutX,
        'cutoutY': cutoutY,
      };

  factory SalonConfig.fromJson(Map<String, dynamic> j) => SalonConfig(
        shape: SalonShape.values[j['shape'] ?? 0],
        aspectRatio: (j['aspectRatio'] as num?)?.toDouble() ?? 1.6,
        cutoutX: (j['cutoutX'] as num?)?.toDouble() ?? 0.5,
        cutoutY: (j['cutoutY'] as num?)?.toDouble() ?? 0.5,
      );
}

// ─── Mesa ─────────────────────────────────────────────────────────────────────

enum MesaForma { circulo, cuadrado, rectangulo }

class Mesa {
  final String id;
  String nombre;
  int capacidad;
  double x; // posición relativa 0.0–1.0 en el canvas
  double y;
  MesaForma forma;

  Mesa({
    required this.id,
    required this.nombre,
    this.capacidad = 4,
    this.x = 0.5,
    this.y = 0.5,
    this.forma = MesaForma.circulo,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'nombre': nombre,
        'capacidad': capacidad,
        'x': x,
        'y': y,
        'forma': forma.index,
      };

  factory Mesa.fromJson(Map<String, dynamic> j) => Mesa(
        id: j['id'],
        nombre: j['nombre'],
        capacidad: j['capacidad'] ?? 4,
        x: (j['x'] as num).toDouble(),
        y: (j['y'] as num).toDouble(),
        forma: MesaForma.values[j['forma'] ?? 0],
      );
}

// ─── Cuenta de mesa ───────────────────────────────────────────────────────────

enum EstadoCuenta { abierta, esperandoCuenta }

class CuentaMesa {
  final String id;
  final String mesaId;
  List<ItemCarrito> items;
  final DateTime apertura;
  int cantidadPersonas;
  EstadoCuenta estado;

  CuentaMesa({
    required this.id,
    required this.mesaId,
    List<ItemCarrito>? items,
    required this.apertura,
    this.cantidadPersonas = 1,
    this.estado = EstadoCuenta.abierta,
  }) : items = items ?? [];

  int get total => items.fold(0, (s, i) => s + i.precioUnitario * i.cantidad);

  Map<String, dynamic> toJson() => {
        'id': id,
        'mesaId': mesaId,
        'items': items.map((i) => i.toJson()).toList(),
        'apertura': apertura.toIso8601String(),
        'cantidadPersonas': cantidadPersonas,
        'estado': estado.index,
      };

  factory CuentaMesa.fromJson(Map<String, dynamic> j) => CuentaMesa(
        id: j['id'],
        mesaId: j['mesaId'],
        items: (j['items'] as List).map((i) => ItemCarrito.fromJson(Map<String, dynamic>.from(i))).toList(),
        apertura: DateTime.parse(j['apertura']),
        cantidadPersonas: j['cantidadPersonas'] ?? 1,
        estado: EstadoCuenta.values[j['estado'] ?? 0],
      );
}

// ─── Categoría de producto ────────────────────────────────────────────────────

// Legacy enum — solo para migración de datos antiguos. No usar para lógica nueva.
enum CategoriaProducto { cafeteria, deliciasDulces, salados, combos }

/// IDs de las categorías built-in, en el mismo orden que el enum legacy.
const kLegacyCategoriaIds = ['cafeteria', 'delicias_dulces', 'salados', 'combos'];

class CategoriaModel {
  final String id;
  String nombre;
  int orden;

  CategoriaModel({required this.id, required this.nombre, this.orden = 0});

  Map<String, dynamic> toJson() => {'id': id, 'nombre': nombre, 'orden': orden};

  factory CategoriaModel.fromJson(Map<String, dynamic> j) => CategoriaModel(
        id: j['id'],
        nombre: j['nombre'],
        orden: (j['orden'] as num?)?.toInt() ?? 0,
      );
}

List<CategoriaModel> kDefaultCategorias() => [
      CategoriaModel(id: 'cafeteria',      nombre: 'Cafetería',      orden: 0),
      CategoriaModel(id: 'delicias_dulces', nombre: 'Delicias Dulces', orden: 1),
      CategoriaModel(id: 'salados',        nombre: 'Salados',        orden: 2),
    ];

// ─── Tamaño de bebida ─────────────────────────────────────────────────────────

enum TamanoBebida { oz8, oz12 }

extension TamanoBebidaLabel on TamanoBebida {
  String get label {
    switch (this) {
      case TamanoBebida.oz8:
        return '8 oz';
      case TamanoBebida.oz12:
        return '12 oz';
    }
  }

  /// Insumos correspondientes al tamaño
  String get vasoInsumoId => this == TamanoBebida.oz12 ? kVaso12Id : kVasoStdId;
  String get tapaInsumoId => this == TamanoBebida.oz12 ? kTapa12Id : kTapaStdId;
}

// ─── Producto (ítem libre del menú) ───────────────────────────────────────────

class Producto {
  final String id;
  String nombre;
  int precio;
  String categoriaId; // id de CategoriaModel
  TamanoBebida? tamanoBebida; // solo relevante para Cafetería
  Map<String, int> insumosConsumidos; // insumoId → qty
  Map<String, int> productosConsumidos; // productoId → qty
  bool activo;
  List<String> opciones; // variantes seleccionables (ej: sabores)

  Producto({
    required this.id,
    required this.nombre,
    required this.precio,
    required this.categoriaId,
    this.tamanoBebida,
    Map<String, int>? insumosConsumidos,
    Map<String, int>? productosConsumidos,
    this.activo = true,
    List<String>? opciones,
  })  : insumosConsumidos = insumosConsumidos ?? {},
        productosConsumidos = productosConsumidos ?? {},
        opciones = opciones ?? [];

  String get displayNombre => tamanoBebida != null ? '$nombre · ${tamanoBebida!.label}' : nombre;

  bool get consumeItems => insumosConsumidos.isNotEmpty || productosConsumidos.isNotEmpty;

  Map<String, dynamic> toJson() => {
        'id': id,
        'nombre': nombre,
        'precio': precio,
        'categoriaId': categoriaId,
        if (tamanoBebida != null) 'tamanoBebida': tamanoBebida!.index,
        if (insumosConsumidos.isNotEmpty) 'insumosConsumidos': insumosConsumidos,
        if (productosConsumidos.isNotEmpty) 'productosConsumidos': productosConsumidos,
        'activo': activo,
        if (opciones.isNotEmpty) 'opciones': opciones,
      };

  factory Producto.fromJson(Map<String, dynamic> j) {
    final insumos = <String, int>{};
    if (j['insumosConsumidos'] != null) {
      (j['insumosConsumidos'] as Map<String, dynamic>).forEach((k, v) {
        final id = int.tryParse(k) != null
            ? (int.parse(k) < kLegacyInsumoIds.length
                ? kLegacyInsumoIds[int.parse(k)]
                : k)
            : k;
        insumos[id] = v as int;
      });
    }
    final productos = <String, int>{};
    if (j['productosConsumidos'] != null) {
      (j['productosConsumidos'] as Map<String, dynamic>).forEach((k, v) => productos[k] = v as int);
    }

    // Migración: campo antiguo 'categoria' (int enum) → nuevo 'categoriaId' (string)
    String categoriaId;
    if (j['categoriaId'] != null) {
      categoriaId = j['categoriaId'] as String;
    } else {
      final idx = (j['categoria'] as num?)?.toInt() ?? 0;
      categoriaId = idx < kLegacyCategoriaIds.length ? kLegacyCategoriaIds[idx] : 'cafeteria';
    }

    return Producto(
      id: j['id'],
      nombre: j['nombre'],
      precio: j['precio'],
      categoriaId: categoriaId,
      tamanoBebida: j['tamanoBebida'] != null ? TamanoBebida.values[j['tamanoBebida']] : null,
      insumosConsumidos: insumos,
      productosConsumidos: productos,
      activo: j['activo'] as bool? ?? true,
      opciones: List<String>.from(j['opciones'] as List? ?? []),
    );
  }
}

// ─── Proveedor ────────────────────────────────────────────────────────────────

class Proveedor {
  final String id;
  String nombre;
  String telefono;
  String notas;

  Proveedor({required this.id, required this.nombre, this.telefono = '', this.notas = ''});

  Map<String, dynamic> toJson() => {
        'id': id,
        'nombre': nombre,
        'telefono': telefono,
        'notas': notas,
      };

  factory Proveedor.fromJson(Map<String, dynamic> j) => Proveedor(
        id: j['id'],
        nombre: j['nombre'],
        telefono: j['telefono'] ?? '',
        notas: j['notas'] ?? '',
      );
}

// ─── Pedido a proveedor ───────────────────────────────────────────────────────

enum TipoItemPedido { insumo, producto }

class ItemPedido {
  final TipoItemPedido tipo;
  final String referenciaId; // Insumo.index.toString() o Producto.id
  final String nombre;
  int cantidad;
  int precioUnitario;

  ItemPedido({
    required this.tipo,
    required this.referenciaId,
    required this.nombre,
    required this.cantidad,
    required this.precioUnitario,
  });

  int get subtotal => cantidad * precioUnitario;

  Map<String, dynamic> toJson() => {
        'tipo': tipo.index,
        'referenciaId': referenciaId,
        'nombre': nombre,
        'cantidad': cantidad,
        'precioUnitario': precioUnitario,
      };

  factory ItemPedido.fromJson(Map<String, dynamic> j) => ItemPedido(
        tipo: TipoItemPedido.values[j['tipo']],
        referenciaId: j['referenciaId'],
        nombre: j['nombre'],
        cantidad: j['cantidad'],
        precioUnitario: j['precioUnitario'],
      );
}

enum EstadoPedido { pendiente, recibido, parcial }

class PedidoProveedor {
  final String id;
  final String proveedorId;
  String proveedorNombre;
  DateTime fecha;
  List<ItemPedido> items;
  EstadoPedido estado;
  String notas;
  DateTime? fechaRecepcion;
  Set<int> itemsRecibidos; // índices de items ya recibidos

  bool pagado;
  DateTime? fechaPago;

  PedidoProveedor({
    required this.id,
    required this.proveedorId,
    required this.proveedorNombre,
    required this.fecha,
    required this.items,
    this.estado = EstadoPedido.pendiente,
    this.notas = '',
    this.fechaRecepcion,
    Set<int>? itemsRecibidos,
    this.pagado = false,
    this.fechaPago,
  }) : itemsRecibidos = itemsRecibidos ?? {};

  int get costoTotal => items.fold(0, (s, i) => s + i.subtotal);
  int get costoRecibido => items.asMap().entries
      .where((e) => itemsRecibidos.contains(e.key))
      .fold(0, (s, e) => s + e.value.subtotal);

  Map<String, dynamic> toJson() => {
        'id': id,
        'proveedorId': proveedorId,
        'proveedorNombre': proveedorNombre,
        'fecha': fecha.toIso8601String(),
        'items': items.map((i) => i.toJson()).toList(),
        'estado': estado.index,
        'notas': notas,
        if (fechaRecepcion != null) 'fechaRecepcion': fechaRecepcion!.toIso8601String(),
        'itemsRecibidos': itemsRecibidos.toList(),
        'pagado': pagado,
        if (fechaPago != null) 'fechaPago': fechaPago!.toIso8601String(),
      };

  factory PedidoProveedor.fromJson(Map<String, dynamic> j) => PedidoProveedor(
        id: j['id'],
        proveedorId: j['proveedorId'],
        proveedorNombre: j['proveedorNombre'],
        fecha: DateTime.parse(j['fecha']),
        items: (j['items'] as List).map((i) => ItemPedido.fromJson(Map<String, dynamic>.from(i))).toList(),
        estado: EstadoPedido.values[j['estado'] ?? 0],
        notas: j['notas'] ?? '',
        fechaRecepcion: j['fechaRecepcion'] != null ? DateTime.parse(j['fechaRecepcion']) : null,
        itemsRecibidos: (j['itemsRecibidos'] as List?)?.map((e) => e as int).toSet(),
        pagado: j['pagado'] as bool? ?? false,
        fechaPago: j['fechaPago'] != null ? DateTime.parse(j['fechaPago']) : null,
      );
}

// ─── Cambio de precio ─────────────────────────────────────────────────────────

enum TipoCambioPrecio { producto, combo }

class CambioPrecio {
  final String id;
  final String referenciaId;
  final String nombre;
  final TipoCambioPrecio tipo;
  final int precioAnterior;
  final int precioNuevo;
  final DateTime timestamp;

  CambioPrecio({
    required this.id,
    required this.referenciaId,
    required this.nombre,
    required this.tipo,
    required this.precioAnterior,
    required this.precioNuevo,
    required this.timestamp,
  });

  double get porcentajeCambio =>
      precioAnterior > 0 ? (precioNuevo - precioAnterior) / precioAnterior * 100 : 0;

  Map<String, dynamic> toJson() => {
        'id': id,
        'referenciaId': referenciaId,
        'nombre': nombre,
        'tipo': tipo.index,
        'precioAnterior': precioAnterior,
        'precioNuevo': precioNuevo,
        'timestamp': timestamp.toIso8601String(),
      };

  factory CambioPrecio.fromJson(Map<String, dynamic> j) => CambioPrecio(
        id: j['id'],
        referenciaId: j['referenciaId'],
        nombre: j['nombre'],
        tipo: TipoCambioPrecio.values[j['tipo'] ?? 0],
        precioAnterior: j['precioAnterior'],
        precioNuevo: j['precioNuevo'],
        timestamp: DateTime.parse(j['timestamp']),
      );
}

// ─── Stock entry ──────────────────────────────────────────────────────────────

class StockEntry {
  final String insumoId;
  final int inicial; // inmutable — nunca modificar después de crear
  int vendidos;
  int ajuste; // suma de StockAjuste.cantidad, no persiste en Firestore

  StockEntry({required this.insumoId, required this.inicial, this.vendidos = 0, this.ajuste = 0});

  int get actual => inicial + ajuste - vendidos;

  Map<String, dynamic> toJson() => {
        'insumoId': insumoId,
        'inicial': inicial,
        'vendidos': vendidos,
      };

  static StockEntry fromJson(Map<String, dynamic> j) {
    // Migración: formato antiguo tenía 'insumo' como índice int
    final id = j['insumoId'] as String? ??
        (j['insumo'] != null && (j['insumo'] as int) < kLegacyInsumoIds.length
            ? kLegacyInsumoIds[j['insumo'] as int]
            : 'desconocido_${j['insumo']}');
    return StockEntry(
      insumoId: id,
      inicial: j['inicial'],
      vendidos: j['vendidos'],
    );
  }
}

// ─── Ajuste de stock ──────────────────────────────────────────────────────────

class StockAjuste {
  final String id;
  final String referenciaId; // insumoId o productoId según tipo
  final String tipo; // 'insumo' o 'producto'
  final int cantidad; // positivo = agrega, negativo = resta
  final String descripcion;
  final DateTime timestamp;
  final String? pedidoId; // referencia al pedido de proveedor, si aplica

  StockAjuste({
    required this.id,
    required this.referenciaId,
    this.tipo = 'insumo',
    required this.cantidad,
    required this.descripcion,
    required this.timestamp,
    this.pedidoId,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'insumoId': referenciaId, // nombre legacy mantenido para compat
        'tipo': tipo,
        'cantidad': cantidad,
        'descripcion': descripcion,
        'timestamp': timestamp.toIso8601String(),
        if (pedidoId != null) 'pedidoId': pedidoId,
      };

  factory StockAjuste.fromJson(Map<String, dynamic> j) => StockAjuste(
        id: j['id'],
        referenciaId: j['insumoId'] as String,
        tipo: j['tipo'] as String? ?? 'insumo',
        cantidad: (j['cantidad'] as num).toInt(),
        descripcion: j['descripcion'] ?? '',
        timestamp: DateTime.parse(j['timestamp']),
        pedidoId: j['pedidoId'] as String?,
      );
}
