import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Nombre del archivo de la base local (SPEC 26).
///
/// Vive fuera del alcance de los repositorios para que los tres compartan una
/// sola base: la sincronización de SPEC 27 necesita escribir pedidos, apartados
/// y manualidades en la misma transacción.
const String nombreBaseDatos = 'apartados_pedidos.db';

/// Versión del esquema.
///
/// La 1 es el espejo relacional completo de SPEC 26. Subirla obliga a agregar
/// el paso correspondiente en [_actualizarEsquema]; nunca se reescribe
/// [crearEsquemaV1], porque las bases que ya existen no vuelven a pasar por él.
const int versionBaseDatos = 1;

/// Abre —y crea si hace falta— la base local.
///
/// En el dispositivo la ruta sale de `getDatabasesPath()`, que es el directorio
/// privado de la app (`sqflite` lo resuelve por plataforma). En las pruebas se
/// pasa [ruta] para abrir una base en memoria, porque `flutter test` no tiene
/// los plugins nativos y usa la fábrica FFI.
///
/// El archivo guarda las 8 tablas espejo en la versión 1 del esquema. La
/// apertura en sí es barata: `sqflite` no vuelve a correr [crearEsquemaV1] si
/// la versión ya coincide.
Future<Database> abrirBaseDatos({String? ruta}) async {
  final rutaFinal = ruta ?? p.join(await getDatabasesPath(), nombreBaseDatos);
  return openDatabase(
    rutaFinal,
    version: versionBaseDatos,
    onConfigure: _configurar,
    onCreate: crearEsquemaV1,
    onUpgrade: _actualizarEsquema,
  );
}

/// Se ejecuta en cada apertura, antes que cualquier otra cosa: sin este
/// `PRAGMA`, SQLite ignora las claves foráneas y el `ON DELETE CASCADE` no
/// borraría los hijos. El modo es por conexión, así que tiene que ir aquí y no
/// en el `CREATE TABLE`.
Future<void> _configurar(Database db) async {
  await db.execute('PRAGMA foreign_keys = ON');
}

/// Esquema v1: las 8 tablas espejo de Supabase, con los mismos nombres de
/// columna que usan los mapeos (`filaDesde*` / `*DesdeFila`).
///
/// Las fechas se guardan como TEXT con las mismas cadenas ISO que manda la red
/// (día de calendario con `diaAZonaBaseIso`, sellos con hora con
/// `toUtc().toIso8601String()`), y `imagenes` como TEXT con JSON. Así leer y
/// escribir local es idéntico a Supabase y los mapeos se reutilizan tal cual.
///
/// Las columnas hijas no llevan `created_at` de los productos: ese sello solo
/// existe en Supabase para el desempate de la consulta y el orden local lo fija
/// `posicion`. Los abonos sí lo llevan, porque dos abonos con la misma fecha se
/// desempatan por él (ver los repositorios: lo asigna un contador monotónico).
Future<void> crearEsquemaV1(Database db, int version) async {
  await db.execute('''
    CREATE TABLE pedidos_productos (
      id TEXT PRIMARY KEY,
      cliente TEXT NOT NULL,
      producto TEXT NOT NULL,
      fecha_solicitada TEXT NOT NULL,
      usuario_creador TEXT NOT NULL,
      estado TEXT NOT NULL,
      telefono TEXT,
      costo REAL,
      anticipo REAL,
      nota TEXT,
      fecha_cierre TEXT
    )
  ''');

  await db.execute('''
    CREATE TABLE abonos_pedidos (
      pedido_id TEXT NOT NULL
        REFERENCES pedidos_productos (id) ON DELETE CASCADE,
      fecha TEXT NOT NULL,
      monto REAL NOT NULL,
      created_at INTEGER NOT NULL
    )
  ''');
  await db.execute(
    'CREATE INDEX idx_abonos_pedidos_pedido ON abonos_pedidos (pedido_id)',
  );

  await db.execute('''
    CREATE TABLE apartados (
      id TEXT PRIMARY KEY,
      cliente TEXT NOT NULL,
      usuario_creador TEXT NOT NULL,
      fecha_creacion TEXT NOT NULL,
      vencimiento TEXT NOT NULL,
      telefono TEXT NOT NULL,
      fecha_cierre TEXT
    )
  ''');

  await db.execute('''
    CREATE TABLE productos_apartados (
      apartado_id TEXT NOT NULL
        REFERENCES apartados (id) ON DELETE CASCADE,
      posicion INTEGER NOT NULL,
      nombre TEXT NOT NULL,
      costo REAL NOT NULL,
      nota TEXT NOT NULL
    )
  ''');
  await db.execute(
    'CREATE INDEX idx_productos_apartados_apartado '
    'ON productos_apartados (apartado_id)',
  );

  await db.execute('''
    CREATE TABLE abonos_apartados (
      apartado_id TEXT NOT NULL
        REFERENCES apartados (id) ON DELETE CASCADE,
      fecha TEXT NOT NULL,
      monto REAL NOT NULL,
      created_at INTEGER NOT NULL
    )
  ''');
  await db.execute(
    'CREATE INDEX idx_abonos_apartados_apartado ON abonos_apartados (apartado_id)',
  );

  await db.execute('''
    CREATE TABLE manualidades (
      id TEXT PRIMARY KEY,
      cliente TEXT NOT NULL,
      producto TEXT NOT NULL,
      telefono TEXT NOT NULL,
      fecha_entrega TEXT NOT NULL,
      estado TEXT NOT NULL,
      usuario_creador TEXT NOT NULL,
      fecha_creacion TEXT NOT NULL,
      fecha_cierre TEXT,
      anticipo REAL,
      pagado INTEGER NOT NULL DEFAULT 0,
      imagenes TEXT
    )
  ''');

  await db.execute('''
    CREATE TABLE productos_manualidades (
      manualidad_id TEXT NOT NULL
        REFERENCES manualidades (id) ON DELETE CASCADE,
      posicion INTEGER NOT NULL,
      nombre TEXT NOT NULL,
      costo REAL,
      nota TEXT NOT NULL
    )
  ''');
  await db.execute(
    'CREATE INDEX idx_productos_manualidades_manualidad '
    'ON productos_manualidades (manualidad_id)',
  );

  await db.execute('''
    CREATE TABLE abonos_manualidades (
      manualidad_id TEXT NOT NULL
        REFERENCES manualidades (id) ON DELETE CASCADE,
      fecha TEXT NOT NULL,
      monto REAL NOT NULL,
      created_at INTEGER NOT NULL
    )
  ''');
  await db.execute(
    'CREATE INDEX idx_abonos_manualidades_manualidad '
    'ON abonos_manualidades (manualidad_id)',
  );
}

/// Los `created_at` que le tocan a una escritura de abonos.
///
/// SQLite no tiene el `clock_timestamp()` de Postgres, y el orden de dos abonos
/// con la misma fecha se desempata por esta columna: el segundo tiene que valer
/// más que el primero para releerse en el orden en que se escribió. Se parte
/// del mayor valor que ya tenga [tabla] —no de cero, porque una base que
/// sobrevive a varias escrituras no puede volver atrás— y se avanza un paso por
/// abono, así el contador es monotónico entre filas, escrituras y arranques.
Future<List<int>> siguientesCreatedAt(
  DatabaseExecutor ejecutor,
  String tabla,
  int cuantos,
) async {
  final maximo =
      Sqflite.firstIntValue(
        await ejecutor.rawQuery('SELECT MAX(created_at) FROM $tabla'),
      ) ??
      0;
  final ahora = DateTime.now().microsecondsSinceEpoch;
  final base = maximo > ahora ? maximo : ahora;
  return [for (var i = 0; i < cuantos; i++) base + i + 1];
}

/// La escalera de versiones.
///
/// v1 es la primera: no hay nada que migrar. Se deja el punto de entrada con un
/// fallo explícito para que subir [versionBaseDatos] sin escribir su paso no se
/// convierta en una base a medio migrar en silencio.
Future<void> _actualizarEsquema(Database db, int desde, int hasta) async {
  throw StateError(
    'No hay migración de la versión $desde a la $hasta de $nombreBaseDatos',
  );
}
