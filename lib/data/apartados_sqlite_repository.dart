import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../models/apartado.dart';
import 'apartado_mapeo.dart';
import 'apartados_repository.dart';
import 'base_datos_sqlite.dart';

/// La fuente local del módulo Apartados (SPEC 26).
///
/// Es el espejo de `ApartadosSupabaseRepository` sobre SQLite: reutiliza los
/// mismos mapeos y guarda igual, con borrado + reinserción de las dos tablas
/// hijas. No hay filtro en [listar] porque `esCerrado` se deriva de `saldo` y
/// `saldo` sale de sumar a los hijos: la base no puede decidir qué filas son
/// del listado y cuáles del historial. Cada pantalla filtra en Dart.
///
/// El `id` de un alta lo genera aquí (`UUID v4`) porque no hay
/// `gen_random_uuid()` del lado de SQLite. Los `created_at` de los abonos los
/// pone [siguientesCreatedAt], que reemplaza al `clock_timestamp()` de Postgres.
class ApartadosSqliteRepository implements ApartadosRepository {
  ApartadosSqliteRepository({required this.baseDatos});

  /// La base ya abierta por el llamador ([abrirBaseDatos]). El repositorio no la
  /// abre ni la cierra: es el seam de prueba y lo que permite que los tres
  /// módulos compartan una sola transacción cuando llegue la sincronización.
  final Database baseDatos;

  /// El id de un alta nunca se toma del modelo que entra: lo genera aquí, como
  /// `gen_random_uuid()` en Supabase.
  static const Uuid _uuid = Uuid();

  static const String _apartados = 'apartados';
  static const String _productos = 'productos_apartados';
  static const String _abonos = 'abonos_apartados';

  @override
  Future<List<Apartado>> listar() async {
    final filas = await baseDatos.rawQuery(
      'SELECT * FROM $_apartados ORDER BY rowid ASC',
    );
    return _armar(filas);
  }

  @override
  Future<Apartado> crear(Apartado apartado) =>
      baseDatos.transaction((txn) => crearEn(txn, apartado));

  /// Igual que [crear] pero dentro de una transacción que ya está abierta.
  ///
  /// Es el seam que usa la facade de SPEC 27 para escribir el apartado y su
  /// fila en `cambios_pendientes` en la misma transacción.
  Future<Apartado> crearEn(DatabaseExecutor ejecutor, Apartado apartado) async {
    final nuevo = _conId(apartado, _uuid.v4());
    final fila = filaDesdeApartado(nuevo)..['id'] = nuevo.id;
    await ejecutor.insert(_apartados, fila);
    await _escribirHijos(ejecutor, nuevo);
    return nuevo;
  }

  @override
  Future<Apartado> actualizar(Apartado apartado) =>
      baseDatos.transaction((txn) => actualizarEn(txn, apartado));

  /// Igual que [actualizar] pero dentro de una transacción ya abierta.
  Future<Apartado> actualizarEn(
    DatabaseExecutor ejecutor,
    Apartado apartado,
  ) async {
    final fila = filaDesdeApartado(apartado)..['id'] = apartado.id;
    await ejecutor.update(
      _apartados,
      fila,
      where: 'id = ?',
      whereArgs: [apartado.id],
    );
    await _escribirHijos(ejecutor, apartado);
    return apartado;
  }

  @override
  Future<void> eliminar(String id) => eliminarEn(baseDatos, id);

  /// Igual que [eliminar] pero dentro de una transacción ya abierta. Lo usa el
  /// sincronizador cuando el push confirma un tombstone.
  Future<void> eliminarEn(DatabaseExecutor ejecutor, String id) =>
      ejecutor.delete(_apartados, where: 'id = ?', whereArgs: [id]);

  /// Escribe un apartado que viene de Supabase conservando **su** id y su sello
  /// (SPEC 27).
  ///
  /// No usa [crearEn] porque esa genera un id nuevo, y no usa [actualizar] a
  /// secas porque el registro puede no existir todavía en local. El
  /// `INSERT OR IGNORE` + `UPDATE` deja el `rowid` viejo cuando la fila ya
  /// estaba, así que el orden de la lista no salta al recibir una edición de
  /// otro dispositivo.
  Future<void> guardarRemoto(
    DatabaseExecutor ejecutor,
    Apartado apartado,
  ) async {
    final fila = filaDesdeApartado(apartado)..['id'] = apartado.id;
    await ejecutor.insert(
      _apartados,
      fila,
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    await ejecutor.update(
      _apartados,
      fila,
      where: 'id = ?',
      whereArgs: [apartado.id],
    );
    await _escribirHijos(ejecutor, apartado);
  }

  /// Arma cada apartado con sus dos conjuntos de hijos.
  ///
  /// Los productos se piden por `posicion ASC` y los abonos por
  /// `fecha ASC, created_at ASC`; se agrupan recorriendo esas listas, sin
  /// `sort`: `List.sort` no es estable y perdería el orden que acaba de dar
  /// SQLite. El orden de los hijos es dato del dominio, no un accidente.
  Future<List<Apartado>> _armar(List<Map<String, Object?>> filas) async {
    if (filas.isEmpty) return const [];

    final ids = [for (final fila in filas) fila['id'] as String];
    final marcas = List.filled(ids.length, '?').join(', ');

    final productos = await baseDatos.rawQuery(
      'SELECT apartado_id, posicion, nombre, costo, nota '
      'FROM $_productos '
      'WHERE apartado_id IN ($marcas) '
      'ORDER BY posicion ASC',
      ids,
    );
    final abonos = await baseDatos.rawQuery(
      'SELECT apartado_id, fecha, monto '
      'FROM $_abonos '
      'WHERE apartado_id IN ($marcas) '
      'ORDER BY fecha ASC, created_at ASC',
      ids,
    );

    final productosPorApartado = _agrupar(productos, 'apartado_id');
    final abonosPorApartado = _agrupar(abonos, 'apartado_id');

    return [
      for (final fila in filas)
        apartadoDesdeFila({
          ...Map<String, dynamic>.from(fila),
          'productos_apartados':
              productosPorApartado[fila['id']] ??
              const <Map<String, dynamic>>[],
          'abonos_apartados':
              abonosPorApartado[fila['id']] ?? const <Map<String, dynamic>>[],
        }),
    ];
  }

  /// Agrupa las filas hijas por la clave foránea conservando el orden en que
  /// vienen de la consulta.
  static Map<String, List<Map<String, dynamic>>> _agrupar(
    List<Map<String, Object?>> filas,
    String clave,
  ) {
    final porPadre = <String, List<Map<String, dynamic>>>{};
    for (final fila in filas) {
      final id = fila[clave] as String;
      (porPadre[id] ??= <Map<String, dynamic>>[]).add(
        Map<String, dynamic>.from(fila),
      );
    }
    return porPadre;
  }

  /// Borra los hijos del apartado y reinserta los del modelo. Los hijos salen
  /// del modelo y no de una lectura, porque en una edición la lectura los
  /// traería viejos.
  Future<void> _escribirHijos(
    DatabaseExecutor ejecutor,
    Apartado apartado,
  ) async {
    await ejecutor.delete(
      _productos,
      where: 'apartado_id = ?',
      whereArgs: [apartado.id],
    );
    await ejecutor.delete(
      _abonos,
      where: 'apartado_id = ?',
      whereArgs: [apartado.id],
    );

    for (final fila in filasDesdeProductos(apartado)) {
      await ejecutor.insert(_productos, fila);
    }

    final abonos = filasDesdeAbonos(apartado);
    if (abonos.isEmpty) return;

    final sellos = await siguientesCreatedAt(ejecutor, _abonos, abonos.length);
    for (var i = 0; i < abonos.length; i++) {
      await ejecutor.insert(_abonos, {...abonos[i], 'created_at': sellos[i]});
    }
  }

  /// `copyWith` no cambia el `id` —en el modelo el id es fijo, como la clave
  /// primaria— así que un alta con id nuevo se arma a mano. Es el mismo armado
  /// que hace el repositorio mock y el de red.
  static Apartado _conId(Apartado apartado, String id) => Apartado(
    id: id,
    cliente: apartado.cliente,
    creadoPor: apartado.creadoPor,
    fechaCreacion: apartado.fechaCreacion,
    vencimiento: apartado.vencimiento,
    telefono: apartado.telefono,
    productos: apartado.productos,
    abonos: apartado.abonos,
    fechaCierre: apartado.fechaCierre,
    actualizadoEn: apartado.actualizadoEn,
  );
}
