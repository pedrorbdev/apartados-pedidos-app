import 'dart:convert';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../models/manualidad.dart';
import '../widgets/ruta_imagen.dart';
import 'base_datos_sqlite.dart';
import 'manualidad_mapeo.dart';
import 'manualidades_repository.dart';

/// La fuente local del módulo Pedidos de Manualidades (SPEC 26).
///
/// Es el espejo de `ManualidadesSupabaseRepository` sobre SQLite, con dos
/// diferencias propias del almacenamiento:
///
/// - `imagenes` es `TEXT` con JSON (o `NULL`): SQLite no tiene `text[]`, así
///   que se codifica al escribir y se decodifica al leer. La forma que se
///   guarda sigue siendo la canónica de [imagenesCanonicas] —`NULL` o de una a
///   tres rutas— y el mapeo no cambia.
/// - `pagado` es `INTEGER` 0/1: se traduce al `bool` del modelo al leer y al
///   revés al escribir.
///
/// No sube imágenes ni borra objetos huérfanos: el archivo local de una foto es
/// un tema de sincronización (SPEC 27) y aquí la columna solo se espeja tal
/// cual.
class ManualidadesSqliteRepository implements ManualidadesRepository {
  ManualidadesSqliteRepository({required this.baseDatos});

  /// La base ya abierta por el llamador ([abrirBaseDatos]). El repositorio no la
  /// abre ni la cierra: es el seam de prueba y lo que permite que los tres
  /// módulos compartan una sola transacción cuando llegue la sincronización.
  final Database baseDatos;

  /// El id de un alta nunca se toma del modelo que entra: lo genera aquí, como
  /// `gen_random_uuid()` en Supabase.
  static const Uuid _uuid = Uuid();

  static const String _manualidades = 'manualidades';
  static const String _productos = 'productos_manualidades';
  static const String _abonos = 'abonos_manualidades';

  @override
  Future<List<Manualidad>> listar() async {
    final filas = await baseDatos.rawQuery(
      'SELECT * FROM $_manualidades ORDER BY rowid ASC',
    );
    return _armar(filas);
  }

  @override
  Future<Manualidad> crear(Manualidad manualidad) =>
      baseDatos.transaction((txn) => crearEn(txn, manualidad));

  /// Igual que [crear] pero dentro de una transacción que ya está abierta.
  ///
  /// Es el seam que usa la facade de SPEC 27 para escribir el trabajo y su fila
  /// en `cambios_pendientes` en la misma transacción.
  Future<Manualidad> crearEn(
    DatabaseExecutor ejecutor,
    Manualidad manualidad,
  ) async {
    final nueva = _conId(manualidad, _uuid.v4());
    final fila = _filaDesdeManualidad(nueva);
    await ejecutor.insert(_manualidades, fila);
    await _escribirHijos(ejecutor, nueva);
    return nueva;
  }

  @override
  Future<Manualidad> actualizar(Manualidad manualidad) =>
      baseDatos.transaction((txn) => actualizarEn(txn, manualidad));

  /// Igual que [actualizar] pero dentro de una transacción ya abierta.
  Future<Manualidad> actualizarEn(
    DatabaseExecutor ejecutor,
    Manualidad manualidad,
  ) async {
    final fila = _filaDesdeManualidad(manualidad);
    await ejecutor.update(
      _manualidades,
      fila,
      where: 'id = ?',
      whereArgs: [manualidad.id],
    );
    await _escribirHijos(ejecutor, manualidad);
    return manualidad;
  }

  @override
  Future<void> eliminar(String id) => eliminarEn(baseDatos, id);

  /// Igual que [eliminar] pero dentro de una transacción ya abierta. Lo usa el
  /// sincronizador cuando el push confirma un tombstone.
  Future<void> eliminarEn(DatabaseExecutor ejecutor, String id) =>
      ejecutor.delete(_manualidades, where: 'id = ?', whereArgs: [id]);

  /// Escribe un trabajo que viene de Supabase conservando **su** id y su sello
  /// (SPEC 27).
  ///
  /// No usa [crearEn] porque esa genera un id nuevo, y no usa [actualizar] a
  /// secas porque el registro puede no existir todavía en local. El
  /// `INSERT OR IGNORE` + `UPDATE` deja el `rowid` viejo cuando la fila ya
  /// estaba, así que el orden de la lista no salta al recibir una edición de
  /// otro dispositivo.
  Future<void> guardarRemoto(
    DatabaseExecutor ejecutor,
    Manualidad manualidad,
  ) async {
    final fila = _filaDesdeManualidad(manualidad);
    await ejecutor.insert(
      _manualidades,
      fila,
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    await ejecutor.update(
      _manualidades,
      fila,
      where: 'id = ?',
      whereArgs: [manualidad.id],
    );
    await _escribirHijos(ejecutor, manualidad);
  }

  /// El mapa del mapeo compartido, más las dos traducciones que exige SQLite:
  /// `imagenes` pasa de lista a JSON y `pagado` de `bool` a 0/1.
  static Map<String, dynamic> _filaDesdeManualidad(Manualidad manualidad) {
    final fila = filaDesdeManualidad(manualidad);
    fila['id'] = manualidad.id;
    fila['imagenes'] = _imagenesAJson(manualidad.imagenes);
    fila['pagado'] = (manualidad.pagado ?? false) ? 1 : 0;
    return fila;
  }

  /// Arma cada trabajo con sus dos conjuntos de hijos, en el orden que fija la
  /// consulta: productos por `posicion ASC` y abonos por
  /// `fecha ASC, created_at ASC`. Se agrupan recorriendo esas listas, sin
  /// `sort`: `List.sort` no es estable y perdería el desempate de SQLite.
  Future<List<Manualidad>> _armar(List<Map<String, Object?>> filas) async {
    if (filas.isEmpty) return const [];

    final ids = [for (final fila in filas) fila['id'] as String];
    final marcas = List.filled(ids.length, '?').join(', ');

    final productos = await baseDatos.rawQuery(
      'SELECT manualidad_id, posicion, nombre, costo, nota '
      'FROM $_productos '
      'WHERE manualidad_id IN ($marcas) '
      'ORDER BY posicion ASC',
      ids,
    );
    final abonos = await baseDatos.rawQuery(
      'SELECT manualidad_id, fecha, monto '
      'FROM $_abonos '
      'WHERE manualidad_id IN ($marcas) '
      'ORDER BY fecha ASC, created_at ASC',
      ids,
    );

    final productosPorManualidad = _agrupar(productos, 'manualidad_id');
    final abonosPorManualidad = _agrupar(abonos, 'manualidad_id');

    return [
      for (final fila in filas)
        _manualidadDesdeFila(
          fila,
          productos:
              productosPorManualidad[fila['id']] ??
              const <Map<String, dynamic>>[],
          abonos:
              abonosPorManualidad[fila['id']] ?? const <Map<String, dynamic>>[],
        ),
    ];
  }

  /// El mapeo compartido, más las dos vueltas de SQLite: `imagenes` de JSON a
  /// lista y `pagado` de 0/1 a `bool`. El resto de las columnas se leen igual
  /// que en Supabase.
  static Manualidad _manualidadDesdeFila(
    Map<String, Object?> fila, {
    required List<Map<String, dynamic>> productos,
    required List<Map<String, dynamic>> abonos,
  }) {
    final mapa = Map<String, dynamic>.from(fila);
    mapa['imagenes'] = _imagenesDesdeJson(fila['imagenes']);
    mapa['pagado'] = (fila['pagado'] as int? ?? 0) != 0;
    mapa['productos_manualidades'] = productos;
    mapa['abonos_manualidades'] = abonos;
    return manualidadDesdeFila(mapa);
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

  /// Borra los hijos del trabajo y reinserta los del modelo. Los hijos salen
  /// del modelo y no de una lectura, porque en una edición la lectura los
  /// traería viejos.
  Future<void> _escribirHijos(
    DatabaseExecutor ejecutor,
    Manualidad manualidad,
  ) async {
    await ejecutor.delete(
      _productos,
      where: 'manualidad_id = ?',
      whereArgs: [manualidad.id],
    );
    await ejecutor.delete(
      _abonos,
      where: 'manualidad_id = ?',
      whereArgs: [manualidad.id],
    );

    for (final fila in filasDesdeProductos(manualidad)) {
      await ejecutor.insert(_productos, fila);
    }

    final abonos = filasDesdeAbonos(manualidad);
    if (abonos.isEmpty) return;

    final sellos = await siguientesCreatedAt(ejecutor, _abonos, abonos.length);
    for (var i = 0; i < abonos.length; i++) {
      await ejecutor.insert(_abonos, {...abonos[i], 'created_at': sellos[i]});
    }
  }

  /// `NULL` cuando no hay fotos, para no guardar `[]` en una columna que en
  /// Supabase es `text[]` anulable. La forma canónica la decide
  /// [imagenesCanonicas], la misma que usa el repositorio de red.
  static String? _imagenesAJson(List<String>? rutas) {
    final canonicas = imagenesCanonicas(rutas);
    return canonicas == null ? null : jsonEncode(canonicas);
  }

  static List<String>? _imagenesDesdeJson(Object? valor) {
    if (valor == null) return null;
    return leerImagenes(jsonDecode(valor as String));
  }

  /// `copyWith` no cambia el `id` —en el modelo el id es fijo, como la clave
  /// primaria— así que un alta con id nuevo se arma a mano. Es el mismo armado
  /// que hace el repositorio mock y el de red.
  static Manualidad _conId(Manualidad manualidad, String id) => Manualidad(
    id: id,
    cliente: manualidad.cliente,
    producto: manualidad.producto,
    telefono: manualidad.telefono,
    fechaEntrega: manualidad.fechaEntrega,
    estado: manualidad.estado,
    creadoPor: manualidad.creadoPor,
    createdAt: manualidad.createdAt,
    fechaCierre: manualidad.fechaCierre,
    anticipo: manualidad.anticipo,
    pagado: manualidad.pagado,
    imagenes: manualidad.imagenes,
    productos: manualidad.productos,
    abonos: manualidad.abonos,
    actualizadoEn: manualidad.actualizadoEn,
  );
}
