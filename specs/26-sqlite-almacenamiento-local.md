# SPEC 26 — Almacenamiento local SQLite para los tres módulos

**Estado:** Aprobado
**Fecha:** 2026-11-10
**Dependencias:** SPEC 18, SPEC 19, SPEC 20
**Objetivo:** Añadir tres repositorios locales sobre SQLite que espejen las tablas de Supabase de pedidos, apartados y manualidades (con sus productos y abonos) y pasen las mismas pruebas de ida y vuelta que los repositorios de red, sin alterar todavía el arranque de la app.

## Alcance

### En alcance

- Sumar las dependencias `sqflite`, `path` y `uuid`, y `sqflite_common_ffi` solo como `dev_dependencies` (para las pruebas).
- Crear `lib/data/base_datos_sqlite.dart`: un helper que abre la base en `getDatabasesPath()`, la versiona y aplica el esquema v1.
- Definir el esquema relacional espejo de Supabase: `pedidos_productos` + `abonos_pedidos`, `apartados` + `productos_apartados` + `abonos_apartados`, `manualidades` + `productos_manualidades` + `abonos_manualidades`, con los mismos nombres de columna.
- Crear `PedidosProductosSqliteRepository`, `ApartadosSqliteRepository` y `ManualidadesSqliteRepository` que implementan las interfaces existentes (`pedidos_productos_repository.dart`, `apartados_repository.dart`, `manualidades_repository.dart`).
- Reutilizar los mapeos existentes (`filaDesde*` / `*DesdeFila`) para que el round-trip sea idéntico al de Supabase.
- Generar IDs UUID v4 localmente en cada alta.
- Pruebas que ejercitan cada repositorio contra una base SQLite en memoria (`sqflite_common_ffi`), espejando `repositorio_supabase_test.dart`, `repositorio_apartados_supabase_test.dart` y `repositorio_manualidades_supabase_test.dart`.

### Fuera de alcance

- El motor de sincronización (cola de cambios, detección de conectividad, subida/bajada a Supabase, resolución de conflictos). Va en SPEC 27.
- Cablear SQLite en `main.dart` o cambiar qué repositorio usa la app en tiempo real. Va en SPEC 27.
- La gestión de usuarios (SPEC 23): sigue 100 % por red.
- El manejo offline del archivo de imagen de las manualidades (subir la foto local al bucket). Se difiere; SQLite guarda el campo `imagenes` tal cual.
- Decidir la estrategia de lectura (local vs. remota) cuando hay internet. Va en SPEC 27.

## Modelo de datos

Espejo relacional de las tablas de Supabase. Las fechas se guardan como TEXT con las mismas cadenas ISO que produce el mapeo (día de calendario con `diaAZonaBaseIso`, sellos con hora con `toUtc().toIso8601String()`), para que leer y escribir sea idéntico a la red. `imagenes` se guarda como TEXT con JSON.

**Pedidos**

- `pedidos_productos` — `id` TEXT PK, `cliente` TEXT NOT NULL, `producto` TEXT NOT NULL, `fecha_solicitada` TEXT NOT NULL, `usuario_creador` TEXT NOT NULL, `estado` TEXT NOT NULL, `telefono` TEXT, `costo` REAL, `anticipo` REAL, `nota` TEXT, `fecha_cierre` TEXT.
- `abonos_pedidos` — `pedido_id` TEXT FK, `fecha` TEXT, `monto` REAL, `created_at` INTEGER.

**Apartados**

- `apartados` — `id` TEXT PK, `cliente` TEXT NOT NULL, `usuario_creador` TEXT NOT NULL, `fecha_creacion` TEXT NOT NULL, `vencimiento` TEXT NOT NULL, `telefono` TEXT NOT NULL, `fecha_cierre` TEXT.
- `productos_apartados` — `apartado_id` TEXT FK, `posicion` INTEGER, `nombre` TEXT, `costo` REAL, `nota` TEXT.
- `abonos_apartados` — `apartado_id` TEXT FK, `fecha` TEXT, `monto` REAL, `created_at` INTEGER.

**Manualidades**

- `manualidades` — `id` TEXT PK, `cliente` TEXT, `producto` TEXT, `telefono` TEXT, `fecha_entrega` TEXT, `estado` TEXT, `usuario_creador` TEXT, `fecha_creacion` TEXT, `fecha_cierre` TEXT, `anticipo` REAL, `pagado` INTEGER (0/1), `imagenes` TEXT (JSON o NULL).
- `productos_manualidades` — `manualidad_id` TEXT FK, `posicion` INTEGER, `nombre` TEXT, `costo` REAL (anulable), `nota` TEXT.
- `abonos_manualidades` — `manualidad_id` TEXT FK, `fecha` TEXT, `monto` REAL, `created_at` INTEGER.

Convenciones:

- Los hijos se ordenan con `posicion` (productos) y `fecha ASC, created_at ASC` (abonos), igual que la consulta de Supabase. Como SQLite no tiene el default `clock_timestamp()`, el repositorio asigna `created_at` con un contador monotónico al escribir los abonos.
- Los hijos se guardan con borrado + reinserción (igual que los repos de red), no con un diff.
- Las claves foráneas usan `ON DELETE CASCADE`.

## Plan de implementación

1. **Dependencias** — Añadir a `pubspec.yaml`: `sqflite`, `path`, `uuid`; y `sqflite_common_ffi` en `dev_dependencies`.
2. **Helper y esquema** — Crear `lib/data/base_datos_sqlite.dart` con el nombre/versión de la base y la migración v1 que crea las 8 tablas. Expone un `Database` abierto.
3. **Repo de pedidos** — Crear `PedidosProductosSqliteRepository` (incluye `listar`, `obtener`, `crear`, `actualizar`, `eliminar`, `listarStream`), reutilizando `pedido_producto_mapeo.dart` y generando UUID en `crear`.
4. **Repo de apartados** — Crear `ApartadosSqliteRepository` (borrado + reinserción de productos y abonos), reutilizando `apartado_mapeo.dart`.
5. **Repo de manualidades** — Crear `ManualidadesSqliteRepository` (ídem, más el campo `imagenes` JSON), reutilizando `manualidad_mapeo.dart`.
6. **Pruebas** — Crear `test/repositorio_pedidos_sqlite_test.dart`, `test/repositorio_apartados_sqlite_test.dart` y `test/repositorio_manualidades_sqlite_test.dart` contra base en memoria, espejando los supabase tests: alta envía hijos, edición reemplaza, sin hijos no inserta, fechas de solo día como medianoche canónica, orden de hijos al releer.

## Criterios de aceptación

- [ ] Existen las 8 tablas espejo con los nombres de columna de Supabase.
- [ ] Cada repositorio SQLite implementa su interfaz y pasa las mismas pruebas de ida y vuelta que su repositorio Supabase (alta con hijos, edición reemplaza, sin hijos no inserta, eliminación en cascada).
- [ ] Las fechas de solo día se guardan y leen como medianoche canónica (`diaAZonaBaseIso` / `diaDeZonaBase`), idéntico a Supabase.
- [ ] Los productos y abonos conservan el orden (`posicion`, `fecha + created_at`) al releer.
- [ ] Un alta local genera un id UUID v4 (no `p001`/`A-001`/`m001`).
- [ ] El campo `imagenes` de manualidades se guarda y recupera tal cual (JSON, o NULL cuando no hay).
- [ ] Las pruebas corren con `flutter test` sin plugins nativos (base en memoria con `sqflite_common_ffi`).
- [ ] `main.dart` no se modifica y los 412 tests existentes siguen igual (sin regresiones).

## Decisiones tomadas y descartadas

- **Tomada:** `sqflite` + `sqflite_common_ffi` (solo dev) para testear en la VM de `flutter test`. **Descartado:** `drift` (requiere codegen) y `sqlite3` FFI directo (más verboso).
- **Tomada:** espejo relacional (tablas padre + hijas) y no blob JSON, para reutilizar los mapeos existentes y dejar el terreno listo para la sincronización.
- **Tomada:** IDs UUID v4 con el paquete `uuid`, compatible con `gen_random_uuid()` de Supabase.
- **Tomada:** fechas guardadas como TEXT ISO (las mismas cadenas del mapeo), no como tipos de fecha de SQLite, para un round-trip idéntico.
- **Tomada:** `imagenes` como TEXT JSON.
- **Tomada:** el repositorio recibe la `Database` ya abierta por constructor (seam de prueba); no la abre él.
- **Tomada:** no tocar `main.dart` en este spec; el cableado va en SPEC 27.
- **Descartada:** incluir la gestión de usuarios en SQLite (viven en el Auth de Supabase).
- **Descartada:** manejar el archivo de imagen offline (diferido a un spec futuro).
- **Descartada:** la estrategia de lectura local-vs-remota y la detección de conectividad (SPEC 27).

## Riesgos identificados

- **Deriva de esquema:** si las tablas de Supabase cambian, SQLite debe cambiar igual. Mitigación: reutilizar los mapeos existentes (una sola fuente para los nombres de columna) y versionar el esquema v1 en el helper.
- **`sqflite_common_ffi` en el APK:** debe quedar en `dev_dependencies` para no inflar la app; el runtime real usa `sqflite`.
- **Orden de abonos del mismo día:** sin `clock_timestamp()`, SQLite necesita su propio `created_at`; se reproduce con un contador monotónico.
