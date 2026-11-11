import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/pedido_producto.dart';
import 'pedido_producto_mapeo.dart';
import 'pedidos_productos_repository.dart';

/// La fuente real del módulo Pedidos de Productos (SPEC 18). Habla con las
/// tablas `pedidos_productos` y `abonos_pedidos` de Supabase.
///
/// `Abono` no tiene id, así que guardar un pedido es: guardar la fila, borrar
/// los abonos que tenía e insertar los que trae el modelo. Es un borrado y una
/// inserción, no un diff, porque el modelo no puede saber cuál de los dos abonos
/// con la misma fecha es el nuevo.
class PedidosProductosSupabaseRepository implements PedidosProductosRepository {
  const PedidosProductosSupabaseRepository({required this.cliente});

  final SupabaseClient cliente;

  static const String _pedidos = 'pedidos_productos';
  static const String _abonos = 'abonos_pedidos';
  static const List<String> _todos = [...estadosAbiertos, ...estadosCerrados];

  @override
  Future<List<PedidoProducto>> listar({bool incluirCerrados = false}) async {
    final filas = await _consulta(incluirCerrados: incluirCerrados);
    return filas.map(pedidoDesdeFila).toList();
  }

  @override
  Stream<List<PedidoProducto>> listarStream({bool incluirCerrados = false}) =>
      _consulta(incluirCerrados: incluirCerrados)
          .asStream()
          .map((filas) => filas.map(pedidoDesdeFila).toList());

  /// El filtro no puede ser `esCerrado` porque eso se deriva en Dart: en la
  /// base son los dos estados terminales de la columna `estado`. La historial
  /// pide `incluirCerrados: true` y filtra ella misma, porque también necesita
  /// el sello `fecha_cierre` para purgar.
  ///
  /// El orden de los abonos lo pone la consulta, no Dart: `List.sort` no es
  /// estable y el modelo `Abono` no guarda el `created_at` que desempata.
  PostgrestTransformBuilder<PostgrestList> _consulta({
    required bool incluirCerrados,
  }) => cliente
      .from(_pedidos)
      .select(selectConAbonos)
      .inFilter('estado', incluirCerrados ? _todos : estadosAbiertos)
      .order('fecha', referencedTable: _abonos, ascending: true)
      .order('created_at', referencedTable: _abonos, ascending: true);

  @override
  Future<PedidoProducto?> obtener(String id) async {
    final fila = await cliente
        .from(_pedidos)
        .select(selectConAbonos)
        .eq('id', id)
        .maybeSingle();
    return fila == null ? null : pedidoDesdeFila(fila);
  }

  /// El alta manda el `id` del modelo cuando ya lo tiene (SPEC 27): el push del
  /// sincronizador sube un registro que nació en SQLite y el id tiene que ser el
  /// mismo en los dos lados. Con `id` vacío lo pone `gen_random_uuid()`.
  @override
  Future<PedidoProducto> crear(PedidoProducto pedido) async {
    final fila = await cliente
        .from(_pedidos)
        .insert(filaDesdePedido(pedido, incluirId: true))
        .select(selectConAbonos)
        .single();
    return _guardar(pedidoDesdeFila(fila), pedido);
  }

  @override
  Future<PedidoProducto> actualizar(PedidoProducto pedido) async {
    final fila = await cliente
        .from(_pedidos)
        .update(filaDesdePedido(pedido))
        .eq('id', pedido.id)
        .select(selectConAbonos)
        .single();
    return _guardar(pedidoDesdeFila(fila), pedido);
  }

  @override
  Future<void> eliminar(String id) async {
    await cliente.from(_pedidos).delete().eq('id', id);
  }

  /// Escribe los abonos y devuelve el pedido ya guardado.
  ///
  /// El `select` de arriba corrió **antes** de escribirlos, así que los abonos
  /// que trae esa fila son los que ya había —en una edición, los viejos— y en un
  /// alta no hay ninguno. Por eso los hijos se toman del modelo del formulario y
  /// no de la fila: son los que se acaban de guardar. El `id`, en cambio, sí sale
  /// de la base, y es el que necesitan las filas hijas.
  Future<PedidoProducto> _guardar(
    PedidoProducto desdeLaFila,
    PedidoProducto delFormulario,
  ) async {
    final guardado = desdeLaFila.copyWith(
      abonos: List.unmodifiable(delFormulario.abonos),
    );
    await cliente.from(_abonos).delete().eq('pedido_id', guardado.id);
    final filas = filasDesdeAbonos(guardado);
    if (filas.isNotEmpty) {
      await cliente.from(_abonos).insert(filas);
    }
    return guardado;
  }
}
