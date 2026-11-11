import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../models/pedido_producto.dart';
import 'base_datos_sqlite.dart';
import 'pedido_producto_mapeo.dart';
import 'pedidos_productos_repository.dart';

/// La fuente local del módulo Pedidos de Productos (SPEC 26).
///
/// Es el espejo de [PedidosProductosSupabaseRepository] sobre SQLite: reutiliza
/// los mismos mapeos, así que una fila local y una de Supabase se leen igual y
/// el round-trip no depende de la red. A diferencia de Supabase, el `id` de un
/// alta lo genera aquí (`UUID v4`, con el paquete `uuid`) porque no hay
/// `gen_random_uuid()` del lado de la base.
///
/// `Abono` no tiene id, así que guardar un pedido es igual que en red: guardar
/// la fila, borrar los abonos que tenía e insertar los que trae el modelo. La
/// única diferencia es `created_at`: SQLite no tiene `clock_timestamp()`, así
/// que el repositorio lo asigna con un contador monotónico
/// ([siguientesCreatedAt]) al escribir las filas hijas.
class PedidosProductosSqliteRepository implements PedidosProductosRepository {
  PedidosProductosSqliteRepository({required this.baseDatos});

  /// La base ya abierta por el llamador ([abrirBaseDatos]). El repositorio no la
  /// abre ni la cierra: es el seam de prueba y lo que permite que los tres
  /// módulos compartan una sola transacción cuando llegue la sincronización.
  final Database baseDatos;

  /// El id de un alta nunca se toma del modelo que entra: lo genera aquí, como
  /// `gen_random_uuid()` en Supabase.
  static const Uuid _uuid = Uuid();

  static const String _pedidos = 'pedidos_productos';
  static const String _abonos = 'abonos_pedidos';
  static const List<String> _todos = [...estadosAbiertos, ...estadosCerrados];

  @override
  Future<List<PedidoProducto>> listar({bool incluirCerrados = false}) async {
    final filas = await _consulta(incluirCerrados: incluirCerrados);
    return _armar(filas);
  }

  @override
  Stream<List<PedidoProducto>> listarStream({bool incluirCerrados = false}) =>
      Stream.fromFuture(listar(incluirCerrados: incluirCerrados));

  /// El filtro no puede ser `esCerrado` porque eso se deriva en Dart: en la
  /// base son los dos estados terminales de la columna `estado`, igual que en
  /// Supabase. La historial pide `incluirCerrados: true` y filtra ella misma.
  ///
  /// `ORDER BY rowid` conserva el orden de inserción, que es el que ve la lista
  /// y el que las pruebas consideran estable.
  Future<List<Map<String, Object?>>> _consulta({
    required bool incluirCerrados,
  }) {
    final estados = incluirCerrados ? _todos : estadosAbiertos;
    final marcas = List.filled(estados.length, '?').join(', ');
    return baseDatos.rawQuery(
      'SELECT * FROM $_pedidos WHERE estado IN ($marcas) ORDER BY rowid ASC',
      estados,
    );
  }

  @override
  Future<PedidoProducto?> obtener(String id) async {
    final filas = await baseDatos.rawQuery(
      'SELECT * FROM $_pedidos WHERE id = ? LIMIT 1',
      [id],
    );
    if (filas.isEmpty) return null;
    return (await _armar(filas)).single;
  }

  @override
  Future<PedidoProducto> crear(PedidoProducto pedido) =>
      baseDatos.transaction((txn) => crearEn(txn, pedido));

  /// Igual que [crear] pero dentro de una transacción que ya está abierta.
  ///
  /// Es el seam que usa la facade de SPEC 27 para escribir el pedido y su fila
  /// en `cambios_pendientes` en la misma transacción: o quedan los dos, o no
  /// queda ninguno.
  Future<PedidoProducto> crearEn(
    DatabaseExecutor ejecutor,
    PedidoProducto pedido,
  ) async {
    final nuevo = _conId(pedido, _uuid.v4());
    final fila = filaDesdePedido(nuevo)..['id'] = nuevo.id;
    await ejecutor.insert(_pedidos, fila);
    await _escribirAbonos(ejecutor, nuevo);
    return nuevo;
  }

  @override
  Future<PedidoProducto> actualizar(PedidoProducto pedido) =>
      baseDatos.transaction((txn) => actualizarEn(txn, pedido));

  /// Igual que [actualizar] pero dentro de una transacción ya abierta.
  Future<PedidoProducto> actualizarEn(
    DatabaseExecutor ejecutor,
    PedidoProducto pedido,
  ) async {
    final fila = filaDesdePedido(pedido)..['id'] = pedido.id;
    await ejecutor.update(_pedidos, fila, where: 'id = ?', whereArgs: [pedido.id]);
    await _escribirAbonos(ejecutor, pedido);
    return pedido;
  }

  @override
  Future<void> eliminar(String id) => eliminarEn(baseDatos, id);

  /// Igual que [eliminar] pero dentro de una transacción ya abierta. Lo usa el
  /// sincronizador cuando el push confirma un tombstone.
  Future<void> eliminarEn(DatabaseExecutor ejecutor, String id) => ejecutor.delete(
    _pedidos,
    where: 'id = ?',
    whereArgs: [id],
  );

  /// Escribe un pedido que viene de Supabase conservando **su** id y su sello
  /// (SPEC 27).
  ///
  /// No usa [crearEn] porque esa genera un id nuevo, y no usa [actualizar] a
  /// secas porque el registro puede no existir todavía en local. El
  /// `INSERT OR IGNORE` + `UPDATE` deja el `rowid` viejo cuando la fila ya
  /// estaba, así que el orden de la lista no salta al recibir una edición de
  /// otro dispositivo.
  Future<void> guardarRemoto(
    DatabaseExecutor ejecutor,
    PedidoProducto pedido,
  ) async {
    final fila = filaDesdePedido(pedido)..['id'] = pedido.id;
    await ejecutor.insert(
      _pedidos,
      fila,
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    await ejecutor.update(_pedidos, fila, where: 'id = ?', whereArgs: [pedido.id]);
    await _escribirAbonos(ejecutor, pedido);
  }

  /// Arma cada pedido con sus abonos anidados. Los abonos se piden en el orden
  /// que fija la consulta (`fecha ASC, created_at ASC`) y se agrupan recorriendo
  /// esa misma lista, sin `sort`: `List.sort` no es estable y perdería el
  /// desempate que acaba de dar SQLite.
  Future<List<PedidoProducto>> _armar(List<Map<String, Object?>> filas) async {
    if (filas.isEmpty) return const [];

    final ids = [for (final fila in filas) fila['id'] as String];
    final marcas = List.filled(ids.length, '?').join(', ');
    final abonos = await baseDatos.rawQuery(
      'SELECT pedido_id, fecha, monto FROM $_abonos '
      'WHERE pedido_id IN ($marcas) '
      'ORDER BY fecha ASC, created_at ASC',
      ids,
    );

    final porPedido = <String, List<Map<String, dynamic>>>{};
    for (final abono in abonos) {
      final id = abono['pedido_id'] as String;
      (porPedido[id] ??= <Map<String, dynamic>>[]).add(
        Map<String, dynamic>.from(abono),
      );
    }

    return [
      for (final fila in filas)
        pedidoDesdeFila({
          ...Map<String, dynamic>.from(fila),
          'abonos_pedidos':
              porPedido[fila['id']] ?? const <Map<String, dynamic>>[],
        }),
    ];
  }

  /// Borra los abonos del pedido y reinserta los del modelo con sus `created_at`
  /// nuevos. Los hijos salen del modelo y no de una lectura, porque en una
  /// edición la lectura los traería viejos.
  Future<void> _escribirAbonos(
    DatabaseExecutor ejecutor,
    PedidoProducto pedido,
  ) async {
    await ejecutor.delete(
      _abonos,
      where: 'pedido_id = ?',
      whereArgs: [pedido.id],
    );

    final filas = filasDesdeAbonos(pedido);
    if (filas.isEmpty) return;

    final sellos = await siguientesCreatedAt(ejecutor, _abonos, filas.length);
    for (var i = 0; i < filas.length; i++) {
      await ejecutor.insert(_abonos, {...filas[i], 'created_at': sellos[i]});
    }
  }

  /// `copyWith` no cambia el `id` —en el modelo el id es fijo, como la clave
  /// primaria— así que un alta con id nuevo se arma a mano. Es el mismo armado
  /// que hace el repositorio mock y el de red.
  static PedidoProducto _conId(PedidoProducto pedido, String id) =>
      PedidoProducto(
        id: id,
        cliente: pedido.cliente,
        producto: pedido.producto,
        fechaSolicitada: pedido.fechaSolicitada,
        usuarioCreador: pedido.usuarioCreador,
        estado: pedido.estado,
        telefono: pedido.telefono,
        costo: pedido.costo,
        anticipo: pedido.anticipo,
        nota: pedido.nota,
        abonos: pedido.abonos,
        fechaCierre: pedido.fechaCierre,
        actualizadoEn: pedido.actualizadoEn,
      );
}
