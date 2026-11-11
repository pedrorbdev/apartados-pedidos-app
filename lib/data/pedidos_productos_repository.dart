import '../models/pedido_producto.dart';
import 'mock_pedidos_productos.dart';

/// Fuente de datos del módulo Pedidos de Productos (SPEC 18).
///
/// Las pantallas ya no tocan `mockPedidosProductos`: hablan con esta interfaz y
/// no saben si detrás hay memoria o Supabase. Todas las operaciones son
/// asíncronas aunque la implementación en memoria resuelva en el acto, porque la
/// de red no puede.
///
/// [crear] y [actualizar] devuelven **el registro ya persistido**, con el id que
/// le puso la fuente: el modelo que entra es un borrador y el que sale es el que
/// se puede volver a leer. En Supabase ese id lo genera `gen_random_uuid()`.
abstract class PedidosProductosRepository {
  /// Los pedidos que la lista principal muestra: los que no están cerrados.
  Future<List<PedidoProducto>> listar({bool incluirCerrados = false});

  Future<PedidoProducto?> obtener(String id);

  /// El `id` de [pedido] se ignora: lo asigna la fuente.
  Future<PedidoProducto> crear(PedidoProducto pedido);

  /// Localiza por [PedidoProducto.id] y reemplaza la fila y sus abonos.
  Future<PedidoProducto> actualizar(PedidoProducto pedido);

  /// Los abonos caen solos en la base por el `ON DELETE CASCADE` de la clave
  /// foránea; aquí van dentro del modelo.
  Future<void> eliminar(String id);

  /// Un solo disparo, no una suscripción en vivo: sirve para envolver la lista
  /// en un `StreamBuilder`, no para reactividad.
  Stream<List<PedidoProducto>> listarStream({bool incluirCerrados = false});
}

/// La fuente con la que arranca la app cuando la build no trae credenciales de
/// Supabase, y la que usan las pruebas.
///
/// Envuelve `mockPedidosProductos` **en vivo**: lee y escribe esa misma lista,
/// sin copiarla, así que quien la toca por fuera (las pruebas) sigue viendo los
/// efectos. Por eso el constructor es `const` y no hay estado: dos instancias
/// son la misma fuente.
class PedidosProductosMockRepository implements PedidosProductosRepository {
  const PedidosProductosMockRepository();

  /// Devuelve los mismos objetos, no copias: `FiltroLista` compara por
  /// identidad, así que recargar sin cambios no reconstruye las tarjetas.
  List<PedidoProducto> _visibles({required bool incluirCerrados}) =>
      mockPedidosProductos
          .where((p) => incluirCerrados || !p.esCerrado)
          .toList();

  @override
  Future<List<PedidoProducto>> listar({bool incluirCerrados = false}) async =>
      _visibles(incluirCerrados: incluirCerrados);

  @override
  Future<PedidoProducto?> obtener(String id) async {
    for (final pedido in mockPedidosProductos) {
      if (pedido.id == id) return pedido;
    }
    return null;
  }

  @override
  Future<PedidoProducto> crear(PedidoProducto pedido) async {
    final nuevo = _conId(pedido, _siguienteId());
    mockPedidosProductos.add(nuevo);
    return nuevo;
  }

  @override
  Future<PedidoProducto> actualizar(PedidoProducto pedido) async {
    final indice = mockPedidosProductos.indexWhere((p) => p.id == pedido.id);
    // No se da: el detalle devuelve el mismo `PedidoProducto` que recibió, así
    // que el id siempre está. Si llegara, no se inserta —un `actualizar` que
    // agrega un pedido nuevo es peor que uno que no hace nada.
    if (indice < 0) return pedido;
    mockPedidosProductos[indice] = pedido;
    return pedido;
  }

  @override
  Future<void> eliminar(String id) async {
    mockPedidosProductos.removeWhere((p) => p.id == id);
  }

  @override
  Stream<List<PedidoProducto>> listarStream({bool incluirCerrados = false}) =>
      Stream.value(_visibles(incluirCerrados: incluirCerrados));

  /// `p001`, `p002`… como en los mocks. En Supabase lo pone la base.
  static String _siguienteId() =>
      'p${(mockPedidosProductos.length + 1).toString().padLeft(3, '0')}';

  /// `copyWith` no cambia el `id` —en el modelo el id es fijo, como la clave
  /// primaria— así que un alta con id nuevo se arma a mano.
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
