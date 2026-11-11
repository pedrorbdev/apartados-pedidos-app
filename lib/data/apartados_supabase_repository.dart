import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/apartado.dart';
import 'apartado_mapeo.dart';
import 'apartados_repository.dart';

/// La fuente real del módulo Apartados (SPEC 19). Habla con las tablas
/// `apartados`, `productos_apartados` y `abonos_apartados` de Supabase.
///
/// Ni `ProductoApartado` ni `Abono` tienen id, así que guardar un apartado es:
/// guardar la fila, borrar los hijos que tenía e insertar los que trae el
/// modelo. Es un borrado y una inserción, no un diff, porque el modelo no puede
/// saber cuál de dos productos iguales es el que quedó, y ese orden es la única
/// cosa que los distingue una vez que `posicion` se numera desde el índice.
class ApartadosSupabaseRepository implements ApartadosRepository {
  const ApartadosSupabaseRepository({required this.cliente});

  final SupabaseClient cliente;

  static const String _apartados = 'apartados';
  static const String _productos = 'productos_apartados';
  static const String _abonos = 'abonos_apartados';

  @override
  Future<List<Apartado>> listar() async =>
      (await _consulta()).map(apartadoDesdeFila).toList();

  /// No hay filtro posible: `esCerrado` se deriva de `saldo`, y `saldo` sale de
  /// sumar las dos tablas hijas, así que la base no puede decidir qué filas son
  /// del listado y cuáles del historial. Trae todo y cada pantalla filtra en
  /// Dart, que es donde ya se filtraba.
  ///
  /// Los dos órdenes de los hijos los pone la consulta: `List.sort` no es
  /// estable y los modelos hijos no guardan la clave que desempata.
  PostgrestTransformBuilder<PostgrestList> _consulta() => cliente
      .from(_apartados)
      .select(selectConHijos)
      .order('posicion', referencedTable: _productos, ascending: true)
      .order('fecha', referencedTable: _abonos, ascending: true)
      .order('created_at', referencedTable: _abonos, ascending: true);

  /// Una fila puntual con sus hijos. La usa el sincronizador para comparar la
  /// versión remota (`actualizado_en`) antes de pisarla (SPEC 27).
  Future<Apartado?> obtener(String id) async {
    final fila = await cliente
        .from(_apartados)
        .select(selectConHijos)
        .eq('id', id)
        .maybeSingle();
    return fila == null ? null : apartadoDesdeFila(fila);
  }

  /// El alta manda el `id` del modelo cuando ya lo tiene (SPEC 27): el push del
  /// sincronizador sube un registro que nació en SQLite y el id tiene que ser el
  /// mismo en los dos lados. Con `id` vacío lo pone `gen_random_uuid()`.
  @override
  Future<Apartado> crear(Apartado apartado) async {
    final fila = await cliente
        .from(_apartados)
        .insert(filaDesdeApartado(apartado, incluirId: true))
        .select(selectConHijos)
        .single();
    return _guardar(apartadoDesdeFila(fila), apartado);
  }

  @override
  Future<Apartado> actualizar(Apartado apartado) async {
    final fila = await cliente
        .from(_apartados)
        .update(filaDesdeApartado(apartado))
        .eq('id', apartado.id)
        .select(selectConHijos)
        .single();
    return _guardar(apartadoDesdeFila(fila), apartado);
  }

  @override
  Future<void> eliminar(String id) async {
    await cliente.from(_apartados).delete().eq('id', id);
  }

  /// Escribe los dos conjuntos de hijos y devuelve el apartado ya guardado.
  ///
  /// El `select` de arriba corrió **antes** de escribirlos, así que los hijos
  /// que trae esa fila son los que ya había —en una edición, los viejos— y en un
  /// alta no hay ninguno. Por eso los hijos se toman del modelo del formulario y
  /// no de la fila: son los que se acaban de guardar. El `id`, en cambio, sí sale
  /// de la base, y es el que necesitan las filas hijas.
  Future<Apartado> _guardar(Apartado desdeLaFila, Apartado delFormulario) async {
    final guardado = desdeLaFila.copyWith(
      productos: List.unmodifiable(delFormulario.productos),
      abonos: List.unmodifiable(delFormulario.abonos),
    );
    await cliente.from(_productos).delete().eq('apartado_id', guardado.id);
    await cliente.from(_abonos).delete().eq('apartado_id', guardado.id);
    final productos = filasDesdeProductos(guardado);
    if (productos.isNotEmpty) {
      await cliente.from(_productos).insert(productos);
    }
    final abonos = filasDesdeAbonos(guardado);
    if (abonos.isNotEmpty) {
      await cliente.from(_abonos).insert(abonos);
    }
    return guardado;
  }
}