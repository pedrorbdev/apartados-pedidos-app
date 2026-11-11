import 'package:sqflite/sqflite.dart';

import '../models/pedido_producto.dart';
import 'cola_cambios.dart';
import 'disparador_sincronizacion.dart';
import 'pedido_producto_mapeo.dart';
import 'pedidos_productos_repository.dart';
import 'pedidos_productos_sqlite_repository.dart';
import 'reloj.dart';

/// La fuente con la que trabaja la app desde SPEC 27: local-first.
///
/// **Lee** delegando en [PedidosProductosSqliteRepository] —SQLite es la única
/// fuente de lectura, así que la app abre y trabaja sin red— y **escribe**
/// primero en local, estampando `actualizado_en`, y dejando el cambio en la
/// cola de pendientes de la misma transacción. El push a Supabase lo hace el
/// sincronizador después; la pantalla no espera a la red.
///
/// Un borrado no toca la tabla local: deja un tombstone en la cola y la facade
/// filtra ese id de [listar] y [obtener]. El borrado físico ocurre cuando el
/// push lo confirma.
class PedidosProductosLocalFirstRepository
    implements PedidosProductosRepository {
  PedidosProductosLocalFirstRepository({
    required this.local,
    required this.cola,
    this.disparador,
  });

  final PedidosProductosSqliteRepository local;
  final ColaCambios cola;

  /// Lo que se avisa tras cada escritura. Es opcional a propósito: en las
  /// pruebas no hace falta motor, y la sincronización no es requisito para que
  /// el dato quede guardado.
  final DisparadorDeSincronizacion? disparador;

  static const TipoCambio _tipo = TipoCambio.pedido;

  Database get _baseDatos => local.baseDatos;

  @override
  Future<List<PedidoProducto>> listar({bool incluirCerrados = false}) async {
    final pedidos = await local.listar(incluirCerrados: incluirCerrados);
    final borrados = await cola.idsPendientesDeEliminar(_tipo);
    if (borrados.isEmpty) return pedidos;
    return [
      for (final pedido in pedidos)
        if (!borrados.contains(pedido.id)) pedido,
    ];
  }

  @override
  Stream<List<PedidoProducto>> listarStream({bool incluirCerrados = false}) =>
      Stream.fromFuture(listar(incluirCerrados: incluirCerrados));

  @override
  Future<PedidoProducto?> obtener(String id) async {
    final borrados = await cola.idsPendientesDeEliminar(_tipo);
    if (borrados.contains(id)) return null;
    return local.obtener(id);
  }

  @override
  Future<PedidoProducto> crear(PedidoProducto pedido) async {
    final conSello = pedido.copyWith(actualizadoEn: ahoraEnZonaBase());
    final creado = await _baseDatos.transaction((txn) async {
      final nuevo = await local.crearEn(txn, conSello);
      await _encolar(txn, nuevo, OperacionCambio.crear);
      return nuevo;
    });
    _disparar();
    return creado;
  }

  @override
  Future<PedidoProducto> actualizar(PedidoProducto pedido) async {
    final conSello = pedido.copyWith(actualizadoEn: ahoraEnZonaBase());
    final guardado = await _baseDatos.transaction((txn) async {
      final actualizado = await local.actualizarEn(txn, conSello);
      await _encolar(txn, actualizado, OperacionCambio.actualizar);
      return actualizado;
    });
    _disparar();
    return guardado;
  }

  @override
  Future<void> eliminar(String id) async {
    await _baseDatos.transaction(
      (txn) => cola.encolar(
        txn,
        tipo: _tipo,
        registroId: id,
        operacion: OperacionCambio.eliminar,
        actualizadoEn: ahoraEnZonaBase(),
      ),
    );
    _disparar();
  }

  Future<void> _encolar(
    DatabaseExecutor ejecutor,
    PedidoProducto pedido,
    OperacionCambio operacion,
  ) => cola.encolar(
    ejecutor,
    tipo: _tipo,
    registroId: pedido.id,
    operacion: operacion,
    actualizadoEn: pedido.actualizadoEn!,
    payload: payloadDesdePedido(pedido),
  );

  void _disparar() => disparador?.solicitar();
}
