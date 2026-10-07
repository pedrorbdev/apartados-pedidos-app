# SPEC 20 — Backend Supabase: Migración de Manualidades (con Storage)

> **Status:** Aprobado
> **Depends on:** 19-backend-supabase-apartados
> **Date:** 2026-10-04
> **Objective:** Migrar el último módulo que queda en memoria —**Pedidos de Manualidades**— a Supabase, y de paso conectar **Storage**, que hasta ahora era la única pieza del backend que ningún módulo había tocado. Al terminar, los tres módulos leen y escriben de verdad y las fotos de referencia de los trabajos se suben a la base en vez de vivir en la caché temporal del teléfono, con la que Android puede borrarlas cuando le place.

## 1. Alcance

### Incluye

- **Esquema de base de datos**: tablas `manualidades`, `productos_manualidades` y `abonos_manualidades` (dos relaciones 1:N) para reemplazar los dos `List` embebidos del modelo.
- **Bucket de Storage** `manualidades` con sus políticas sobre `storage.objects`, que hoy no existen en el proyecto (ver 3.4).
- **Migración SQL (DDL)** con claves foráneas, `CHECK`, índices, `UNIQUE`, defaults de auditoría, trigger de `updated_at` y RLS con políticas permisivas.
- **Migración de datos**: un segundo script con los 8 registros de `mock_manualidades.dart`, para que la app real no arranque vacía.
- **Mapeo bidireccional** entre `Manualidad` + `ProductoManualidad` + `Abono` (Dart) y las filas (snake_case), incluida la lectura de las dos tablas hijas embebidas y la de `imagenes text[]`.
- **El tope de tres imágenes de referencia por trabajo**, aplicado en las tres capas que lo necesitan: el control que las elige, el repositorio que las sube y la columna, que lo vuelve a exigir con un `CHECK`.
- **Subida y borrado de imágenes** dentro del repositorio, con sustitución de rutas locales por URLs públicas y limpieza de los objetos que el guardado ya no referencia.
- **Rama en los widgets de imagen** para pintar `Image.network` cuando la ruta es una URL, conservando `Image.file` para la foto recién tomada y todavía sin guardar.
- **Capa de datos**: `ManualidadesRepository` (interfaz + implementación en memoria) y `ManualidadesSupabaseRepository`.
- **Pantallas** (`manualidades_screen.dart`, `historial_manualidades_screen.dart`) con los estados de red de SPEC 18: velo de escritura, panel de lectura fallida con **Reintentar**, y la escritura con la pantalla lista.
- **Cableado** en `main.dart` y `app_shell.dart`.
- **Pruebas** de repositorio contra un `http.Client` falso y de los estados de red para el módulo 2.

### Fuera de alcance

- **Auth**: `usuario_creador` sigue siendo `text` plano desde `lib/data/usuario_demo.dart`. No hay sesión, así que **no hay bucket privado** (ver 11).
- **`pg_cron`**: los estados derivados siguen calculándose en Dart al leer.
- **Limpieza de huérfanos en Storage** (ver 12): no hay barrido automático de objetos sin fila.
- **Firmas en las imágenes**: `getPublicUrl` y sin parámetros de transformación. Cuando haya Auth, `TransformOptions` (ancho/redimensión en el servidor) es el siguiente paso natural.
- **Los productos y abonos no se editan sueltos**: siguen entrando por sus pantallas hijas y llegando en la lista del formulario, como en los módulos 1 y 3.

## 2. Qué cambia respecto de los módulos 1 y 3

Manualidades se parece más al módulo 3 (Apartados) que al 1, porque también tiene productos y abonos. Las diferencias que **no** son copiables de `apartado_mapeo.dart` sin pensar:

| | Apartados (módulo 3) | Manualidades (este spec) |
|---|---|---|
| `costo` del producto | `numeric(10,2) NOT NULL` | **`numeric(10,2)` NULL**, con `CHECK (costo IS NULL OR costo >= 0)`. `ProductoManualidad.costo` es `double?` y `null` significa "el precio todavía no se define" (m007 del seed tiene sus dos productos así). |
| `productos` en el modelo | `List<ProductoApartado>` no anulable | `List<ProductoManualidad>?` **anulable**. La lectura de la tabla devuelve `[]` cuando no hay filas, y `null` y `[]` se comportan igual en `totalProductos`, `resumenProductos` y en las pantallas, así que el mapeo puede devolver `[]`. |
| `estado` persistido | no existe: el estado es `liquidado`/`retrasado`/`activo`, todo derivado | **sí existe**, con 5 valores admitidos, y es el único campo de estado que se guarda. |
| `pagado` | no existe (el saldo lo dice) | **`pagado boolean` sí se persiste**: es el switch manual de "trabajo pagado por fuera del registro", no un derivado. El `Pagado` del chip sigue sin guardarse. |
| `producto` | no existe | **`producto text NOT NULL`**: la etiqueta que muestra la card. |
| `vencimiento` | derivado (2 meses) | no existe. Lo pone `esPendienteVencido` contra `fecha_entrega`. |
| `imagenes` | no existe | **`text[]` anulable** con URLs de Storage, `NULL` o de 1 a 3 elementos (ver 4.4). |
| `costo` del encabezado | no existe (se deriva) | tampoco: se deriva de los productos. |

Lo que **sí** es calcado del módulo 3: la forma del repositorio (cinco viajes por guardado: fila, `delete` ×2, `insert` ×2), el `posicion` con `UNIQUE`, el `clock_timestamp()` en las tablas hijas, y la regla de que los hijos van desde el modelo del formulario.

## 3. Esquema en Supabase

### 3.1 Tabla `manualidades`

| Columna | Tipo | Nulo | Default | Origen en el modelo |
|---|---|---|---|---|
| `id` | `uuid` | NO | `gen_random_uuid()` | `id` |
| `cliente` | `text` | NO | — | `cliente` |
| `producto` | `text` | NO | — | `producto` |
| `telefono` | `text` | NO | `''` | `telefono` (`String?`, nunca nulo en la práctica) |
| `fecha_entrega` | `timestamptz` | NO | — | `fechaEntrega` |
| `estado` | `text` | NO | `'pendiente'` | `estado` (5 valores, ver abajo) |
| `usuario_creador` | `text` | NO | — | `creadoPor` |
| `fecha_creacion` | `timestamptz` | NO | **sin default** | `createdAt` |
| `fecha_cierre` | `timestamptz` | **SÍ** | — | `fechaCierre` |
| `anticipo` | `numeric(10,2)` | **SÍ** | — | `anticipo` (`double?`) |
| `pagado` | `boolean` | NO | `false` | `pagado` (`bool?`, ver 4.1) |
| `imagenes` | `text[]` | **SÍ** | — | `imagenes` (`List<String>?`), máximo 3 elementos |
| `created_at` | `timestamptz` | NO | `now()` | — |
| `updated_at` | `timestamptz` | NO | `now()` | — |

Restricciones:

- `CHECK (estado IN ('pendiente','completado','retrasado','entregado','cancelado'))`
- `CHECK (anticipo IS NULL OR anticipo >= 0)`
- `CHECK (imagenes IS NULL OR cardinality(imagenes) BETWEEN 1 AND 3)`

El `CHECK` de `imagenes` es a la vez **tope y forma canónica**. El `BETWEEN 1 AND 3` en vez de un `<= 3` es deliberado: `cardinality('{}')` es 0, así que la columna admite exactamente dos estados —`NULL` (sin imágenes de referencia) o de una a tres— y rechaza tanto la cuarta foto como una lista vacía. La app nunca manda `{}` porque el mapeo normaliza lista vacía a `NULL` (ver 4.4), así que la restricción no estorba: convierte en error de escritura cualquier fila que se construya a mano en el panel con una forma que la app no puede producir.

`pagado` **no** está en el `CHECK`: sale de `estadoEfectivo`, no de la columna, y no puede persistirse nunca.

`retrasado` sí está en el `CHECK` aunque hoy no se escriba: es el mismo criterio del módulo 1, que lo admite para que una fila editada a mano en el panel no reviente.

`fecha_creacion` sin default a propósito: es el mismo campo que rompió el alta de Apartados cuando se olvidó. `NOT NULL` sin default obliga a que la app mande la fecha real del alta, que es lo que la auditoría necesita.

Índices: `cliente` (la búsqueda es un `contains` en Dart, no un `ilike` en SQL, así que es un btree normal), `fecha_entrega` (el filtro de rango), `fecha_cierre` (el orden del historial) y `fecha_creacion`.

### 3.2 Tabla `productos_manualidades`

| Columna | Tipo | Nulo | Default |
|---|---|---|---|
| `id` | `uuid` | NO | `gen_random_uuid()` |
| `manualidad_id` | `uuid` | NO | — |
| `posicion` | `smallint` | NO | — |
| `nombre` | `text` | NO | — |
| `costo` | `numeric(10,2)` | **SÍ** | — |
| `nota` | `text` | NO | `''` |
| `created_at` | `timestamptz` | NO | `clock_timestamp()` |

Restricciones:

- `FOREIGN KEY (manualidad_id) REFERENCES manualidades(id) ON DELETE CASCADE`
- `CHECK (costo IS NULL OR costo >= 0)` — el `IS NULL` es la diferencia con el módulo 3 y es el motivo de que `leerMonto` sea **anulable** en este mapeo.
- `CHECK (posicion >= 0)`
- `UNIQUE (manualidad_id, posicion)` — convierte un borrado fallido en error de escritura en vez de productos duplicados en silencio.

El `UNIQUE` ya indexa `manualidad_id`: no se agrega otro índice.

### 3.3 Tabla `abonos_manualidades`

Idéntica a `abonos_apartados`, con el prefijo de la otra tabla:

| Columna | Tipo | Nulo | Default |
|---|---|---|---|
| `id` | `uuid` | NO | `gen_random_uuid()` |
| `manualidad_id` | `uuid` | NO | — |
| `fecha` | `timestamptz` | NO | — |
| `monto` | `numeric(10,2)` | NO | — |
| `created_at` | `timestamptz` | NO | `clock_timestamp()` |

Restricciones: `FOREIGN KEY (manualidad_id) … ON DELETE CASCADE` y `CHECK (monto > 0)`. Índices en `manualidad_id` y `fecha`.

`clock_timestamp()` y no `now()`: `now()` es el inicio de la transacción, así que los abonos de un mismo `insert` múltiple comparten sello y el orden `fecha ASC, created_at ASC` deja de desempatar.

### 3.4 Storage: el bucket `manualidades`

**Estado verificado del proyecto al escribir este spec**: no existe ningún bucket (`select … from storage.buckets` devuelve vacío), `storage.objects` tiene RLS **activo** y **cero políticas**. Con eso, la llave publicable no puede ni leer ni subir una imagen. Crear el bucket **y** las políticas no es un extra: sin ambos el módulo no arranca.

- **Bucket `manualidades`, `public = true`.** Sin Auth no hay sesión, y un bucket privado exige URL firmada; nadie podría ver las fotos. Es la concesión explícita de la fase piloto (ver 11 y 12).
- `file_size_limit = 5242880` (5 MB). `image_picker` ya recorta a 1600 px y calidad 85, así que lo normal son 200–500 KB; el límite solo atrapa un archivo raro.
- `allowed_mime_types = {image/jpeg, image/png, image/webp, image/heic}`. **`image/heic` no es opcional**: con `imageQuality` puesto, iOS recodifica a HEIC y sin ese valor la subida falla en iPhone.

**Un bucket creado por SQL no recibe las políticas por defecto** que sí pone el panel de Supabase. Hay que escribirlas a mano sobre `storage.objects`, y las que cargan el peso son `INSERT` y `DELETE`: `uploadBinary` y `remove` pasan por RLS. La de `SELECT` no es necesaria para el flujo de la app (que guarda URLs completas y nunca lista el bucket), pero se crea para que `list()`/`download()` funcionen y para no dejar el bucket en un estado raro. No se crea política de `UPDATE`: la app nunca renombra un objeto.

Si al probar la subida aparece `permission denied for schema storage`, es que al rol `anon` le falta el `USAGE` sobre el esquema `storage`; se corrige con `grant usage on schema storage to anon, authenticated;` (en un proyecto de Supabase nuevo ya viene dado).

### 3.5 Trigger `updated_at`

Idéntico al de los módulos 1 y 3, con su nombre propio (`update_manualidades_updated_at`) sobre `manualidades`.

### 3.6 Row Level Security (RLS)

Permisiva para las tres tablas, con el mismo `DO $$ … IF NOT EXISTS (pg_policies) …` de SPEC 19: cuatro políticas por tabla (`select_all`, `insert_all`, `update_all`, `delete_all`). Es el criterio del piloto y se endurece cuando exista Auth.

### 3.7 Lo que el esquema NO tiene, y por qué

- **Sin columna de costo total.** `Manualidad.costoCalculado`, `totalProductos`, `totalAbonado`, `totalPagado`, `saldo`, `topeAbono`, `esCerrado`, `estaPagado`, `esPendienteVencido`, `estadoEfectivo`, `costoObligatorio`, `puedeAgregarAbono`, `puedeEliminarAbono` y `resumenProductos` son getters o funciones y se calculan en Dart, sin cambios. Persistir un derivado es la forma más rápida de que la pantalla y la base digan cosas distintas.
- **Sin `estado_pagado` ni `estado_retrasado`.** `estadoEfectivo` los decide en lectura a partir del saldo y de `fecha_entrega`. La columna `estado` solo guarda lo que una persona elige con un botón.
- **Sin `especificaciones`.** No existe en el modelo: el texto libre de un producto va en su `nota`.
- **Sin la ruta del archivo dentro de la tabla.** `imagenes` guarda la URL pública completa (ver 4.4), no el nombre del objeto.

## 4. Mapeo Dart ↔ Supabase

### 4.1 `Manualidad`

| Campo Dart | Columna | Transformación |
|---|---|---|
| `id` | `id` | `uuid` → `String`. **No viaja al escribir**: en el alta lo pone `gen_random_uuid()`, en la edición va en el `WHERE`. |
| `cliente` | `cliente` | `text` → `String` |
| `producto` | `producto` | `text` → `String`, verbatim |
| `telefono` | `telefono` | `text` → `String`, `''` cuando viene nulo |
| `fechaEntrega` | `fecha_entrega` | `timestamptz` → `DateTime` local |
| `estado` | `estado` | `text` ↔ `EstadoManualidad`. `pagado` **lanza** al escribir |
| `creadoPor` | `usuario_creador` | `text` → `String` |
| `createdAt` | `fecha_creacion` | `timestamptz` → `DateTime` local |
| `fechaCierre` | `fecha_cierre` | `timestamptz?` → `DateTime?` |
| `anticipo` | `anticipo` | `num?` → `double?` con `Manualidad.redondearMonto` |
| `pagado` | `pagado` | `bool?` → `bool`, con `?? false` |
| `imagenes` | `imagenes` | `text[]?` → `List<String>?` |
| `productos` | `productos_manualidades` | Lista hija, orden `posicion ASC` |
| `abonos` | `abonos_manualidades` | Lista hija, orden `fecha ASC, created_at ASC` |

**Sobre `pagado`**: el modelo lo declara `bool?` pero nada escribe `null` — los dos formularios mandan el valor del switch y `copyWith(pagado: …)` solo recibe `true`/`false`. Por eso la columna es `NOT NULL DEFAULT false` y la lectura aplica `?? false`. Se deja el `?? false` porque `Manualidad.saldo` y `topeAbono` ya comparan `pagado ?? false`, y no tiene sentido endurecer un lado y aflojar el otro en el mismo getter.

### 4.2 `ProductoManualidad`

| Campo Dart | Columna | Transformación |
|---|---|---|
| (la posición en la lista) | `posicion` | Índice 0-based de `manualidad.productos` |
| `nombre` | `nombre` | `text` → `String` |
| `costo` | `costo` | `num?` → `double?`, **`null` se conserva** |
| `nota` | `nota` | `text` → `String` |

### 4.3 `Abono`

| Campo Dart | Columna | Transformación |
|---|---|---|
| `fecha` | `fecha` | `timestamptz` → `DateTime` local |
| `monto` | `monto` | `num` → `double` con `Manualidad.redondearMonto` |

### 4.4 `imagenes`: la regla local ↔ remota

Este es el punto que no existe en los otros dos módulos, así que va por escrito.

**La regla de negocio**: un trabajo tiene **ninguna** imagen de referencia, o tiene **hasta tres**. No hay otros estados. El tope de 3 no estaba escrito en el README ni implementado en `ControlImagenes` —la zona decía "N imágenes · Agregar más" sin tope y `pickMultiImage` no recibía `limit`—, así que este spec lo introduce como regla y no solo lo documenta.

El campo `Manualidad.imagenes` es `List<String>?` y **contiene dos clases de valor según dónde esté el registro**:

| Estado del registro | Qué contiene | Cómo lo pinta el widget |
|---|---|---|
| En el formulario, todavía sin guardar | Rutas de archivo de la caché del teléfono (`/data/user/0/…/cache/image_picker123.jpg`) | `Image.file` |
| Ya guardado, releído de la base | URLs públicas de Storage (`https://…supabase.co/storage/v1/object/public/manualidades/…`) | `Image.network` |

La distinción entre local y remota es un predicado y solo uno. Las tres reglas de las imágenes de referencia viven juntas en un archivo nuevo, `lib/widgets/ruta_imagen.dart`, sin `dart:io` para que también lo usen los stubs web y el mapeo:

```dart
/// Máximo de imágenes de referencia por trabajo. Vive acá y no en el widget
/// porque lo necesitan tres capas —el control que las elige, el repositorio que
/// las sube y la columna, que lo vuelve a exigir con un `CHECK`— y tres copias
/// de un número se desincronizan solas.
const int maxImagenesManualidad = 3;

/// Una imagen guardada es una URL de Storage; una recién tomada es una ruta de
/// la caché del teléfono. `image_picker` siempre devuelve una ruta absoluta de
/// archivo, así que el prefijo no se confunde con el de una URL.
bool esRutaRemota(String ruta) => ruta.startsWith('http');

/// Une [nuevas] a [actuales] sin repetir rutas y sin pasar de [maximo]. Corta en
/// cuanto llega al tope: si entran cuatro archivos con dos imágenes, se quedan
/// las dos y se descartan los otros dos, que es lo que el usuario quiere cuando
/// elige más de los que caben.
List<String> anexarImagenes(
  List<String> actuales,
  Iterable<String> nuevas, {
  int maximo = maxImagenesManualidad,
}) {
  final resultado = List<String>.from(actuales);
  for (final ruta in nuevas) {
    if (resultado.contains(ruta) || resultado.length >= maximo) continue;
    resultado.add(ruta);
  }
  return resultado;
}
```

`anexarImagenes` es una función pura a propósito: es el único pedazo de la lógica del tope que se puede probar sin `image_picker`, que en `testWidgets` es un platform channel y no devuelve nada. La prueba del tope es una prueba de esta función, no del `InkWell`.

**Forma canónica en la base**: `NULL` o de 1 a 3 URLs. Nunca `{}`. El modelo usa `imagenes = const []` como default porque en memoria `[]` es cómodo, así que el repositorio **normaliza lista vacía a `NULL` al escribir** (`if (rutas == null || rutas.isEmpty) return null;`). Con eso, "este trabajo no tiene imágenes de referencia" tiene una sola respuesta en la base, y las dos pantallas, que normalizan con `?? []` en `initState`, no ven la diferencia.

**No se crea un tipo nuevo** para la imagen. Se evaluaron `ImagenReferencia` y un wrapper, y el costo (atravesar el campo del modelo, las dos pantallas, `control_imagenes.dart`, `dialogo_imagen.dart`, los cuatro archivos del export condicional y los dos call sites de `ControlImagenes` en las pruebas) no compra nada que este `bool` no cubra:

- Los dos modos de fallo son **el mismo**: una ruta de caché ya borrada y una URL que responde 404 se pintan con el mismo marcador `_ImagenNoDisponible` que ya existe en `imagen_completa_io.dart`.
- El mapeo **no puede** dejar de aceptar locales, porque es justamente quien las recibe y las convierte. El tipo no evitaría que una ruta local llegara a la base; lo que lo evita es que la sustitución ocurra dentro de `_escribir` y nowhere más.

**Invariante**: en la fila de `manualidades`, `imagenes` contiene `NULL` o de una a tres URLs. Nunca una ruta local. Las locales existen solo en memoria y mueren al terminar el guardado.

**Tripwire anotado**: cuando entren Auth y bucket privado, las URLs tendrán expiración y el campo necesitará "objeto + caducidad". Ese es el momento de introducir el tipo; la migración es mecánica porque la base ya guarda una sola forma canónica.

### 4.5 Notas de mapeo

- **`numeric` no siempre vuelve como `double`.** Postgres serializa `numeric(10,2)` `2500.00` como JSON `2500`, y Dart lo decodifica como `int`. Todo monto pasa por `(valor as num).toDouble()` antes de redondear.
- **`timestamptz` llega con offset**; los sellos con hora (`fecha_cierre`) y los abonos pasan por `toLocal()`, pero las fechas de solo día —`fecha_entrega` y `fecha_creacion`— van por `diaDeZonaBase()` en lectura y `diaAZonaBaseIso()` en escritura (ver `lib/data/reloj.dart`): el día capturado viaja como la medianoche de la zona compartida y se lee de vuelta como la misma medianoche, en cualquier dispositivo. `esPendienteVencido` compara además día contra día contra `ahoraEnZonaBase()`, así que un trabajo sigue "a tiempo" durante toda su fecha de entrega y `Retrasado` empieza recién al día siguiente.
- **`text[]` acepta un array JSON tal cual.** El cliente y el de Dart hablan el mismo PostgREST, así que `imagenes` se manda como `List<String>` sin construir un literal de array de Postgres. En lectura vuelve como `List<dynamic>` de `String`, o `null`.
- **El orden de los hijos lo pone la consulta, no Dart.** `List.sort` no es estable y `ProductoManualidad` no tiene la clave que desempata. El `select` embebido viene con `.order(…, referencedTable: …)` para `posicion`, `fecha` y `created_at`.
- **`created_at` no se escribe.** Lo pone el default de la columna; es lo que permite que dos abonos de la misma fecha regresen en el orden en que se insertaron.
- **`id` no viaja en el alta.** El `select` del insert corre **antes** de subir las imágenes y de escribir los hijos, así que la fila que vuelve no trae productos ni abonos (en una edición, trae los viejos). El `id` sí sale de la base; los hijos y las imágenes salen del modelo del formulario.

## 5. Capa de datos (repositorio)

### 5.1 Interfaz

```dart
abstract class ManualidadesRepository {
  /// Todos los trabajos, con sus productos, abonos e imágenes. Sin filtros:
  /// cada pantalla decide en Dart (la lista con `!esCerrado`, el historial con
  /// `esCerrado`), igual que en los módulos 1 y 3.
  Future<List<Manualidad>> listar();

  /// El `id` de [manualidad] se ignora: lo asigna la fuente.
  Future<Manualidad> crear(Manualidad manualidad);

  /// Localiza por [Manualidad.id] y reemplaza la fila, sus productos, sus
  /// abonos y sus imágenes.
  Future<Manualidad> actualizar(Manualidad manualidad);

  /// Productos y abonos caen por el `ON DELETE CASCADE`.
  Future<void> eliminar(String id);
}
```

Cuatro métodos, como `ApartadosRepository`: sin `obtener`, sin `listarStream`, sin `incluirCerrados`. Los tres que existen en `PedidosProductosRepository` no los usa nadie y se omiten a propósito en vez de copiarse como código muerto.

`eliminar` existe aunque ninguna pantalla lo llame hoy: **el historial lo necesita**. `depurarHistorial` purga borrando registros, y en un `List` en memoria eso es quitar el elemento; en red es una llamada. Sin este método, la purga de 21 días del historial de Manualidades no se puede portar.

### 5.2 `ManualidadesMockRepository`

Envuelve `mockManualidades` **en vivo**, sin copiarla, por la misma razón que en el módulo 3: los grupos `detalle de manualidad`, `lista de manualidades`, `historial de manualidades` y `detalle del historial de manualidades` hacen `insert`/`removeWhere` sobre esa lista global y si el mock copiara dejarían de ver los efectos. Constructor `const`, sin estado.

`listar()` devuelve `mockManualidades.toList()`: mismos objetos, misma identidad, para que `FiltroLista` no reconstruya las tarjetas.

El id de `crear()` sigue siendo `m00N` a partir de `mockManualidades.length + 1`, porque hay pruebas que lo verifican. La generación de ids vive acá, no en el formulario: en red lo pone `gen_random_uuid()`.

`crear`/`actualizar` en memoria **no tocan Storage**: las imágenes del modelo en memoria son rutas locales y no hay a dónde subirlas. Es la única diferencia de comportamiento con la implementación de red, y es correcta.

### 5.3 `ManualidadesSupabaseRepository`

```dart
class ManualidadesSupabaseRepository implements ManualidadesRepository {
  const ManualidadesSupabaseRepository({required this.cliente});

  final SupabaseClient cliente;

  static const String _manualidades = 'manualidades';
  static const String _productos = 'productos_manualidades';
  static const String _abonos = 'abonos_manualidades';
  static const String _bucket = 'manualidades';

  @override
  Future<List<Manualidad>> listar() async =>
      (await _consulta()).map(manualidadDesdeFila).toList();

  PostgrestTransformBuilder<PostgrestList> _consulta() => cliente
      .from(_manualidades)
      .select(selectConHijos)
      .order('posicion', referencedTable: _productos, ascending: true)
      .order('fecha', referencedTable: _abonos, ascending: true)
      .order('created_at', referencedTable: _abonos, ascending: true);

  @override
  Future<Manualidad> crear(Manualidad manualidad) async {
    final fila = await cliente
        .from(_manualidades)
        .insert(filaDesdeManualidad(manualidad))
        .select(selectConHijos)
        .single();
    return _guardar(manualidadDesdeFila(fila), manualidad, imagenesSubidas: []);
  }

  @override
  Future<Manualidad> actualizar(Manualidad manualidad) async {
    final imagenesPrevias = await _imagenesGuardadas(manualidad.id);
    final fila = await cliente
        .from(_manualidades)
        .update(filaDesdeManualidad(manualidad))
        .eq('id', manualidad.id)
        .select(selectConHijos)
        .single();
    final guardada = await _guardar(
      manualidadDesdeFila(fila),
      manualidad,
      imagenesPrevias: imagenesPrevias,
    );
    await _borrarImagenesHuérfanas(imagenesPrevias, guardada.imagenes);
    return guardada;
  }

  @override
  Future<void> eliminar(String id) async {
    await cliente.from(_manualidades).delete().eq('id', id);
  }
}
```

`_guardar` es donde se decide de dónde salen los hijos y las imágenes:

```dart
/// El `select` de arriba corrió **antes** de subir las imágenes y de escribir los
/// hijos, así que la fila que vuelve trae los productos, abonos e imágenes que ya
/// había —en una edición, los viejos— y en un alta no trae ninguno. Todo eso sale
/// del modelo del formulario: es lo que se acaba de guardar. El `id` sale de la
/// base.
Future<Manualidad> _guardar(
  Manualidad desdeLaFila,
  Manualidad delFormulario, {
  required List<String> imagenesPrevias,
  required List<String> imagenesSubidas,
}) async {
  final imagenes = await _subirImagenes(delFormulario.imagenes);
  final guardado = desdeLaFila.copyWith(
    productos: List.unmodifiable(delFormulario.productos ?? const []),
    abonos: List.unmodifiable(delFormulario.abonos),
    imagenes: imagenes,
  );
  await cliente.from(_productos).delete().eq('manualidad_id', guardado.id);
  await cliente.from(_abonos).delete().eq('manualidad_id', guardado.id);
  final productos = filasDesdeProductos(guardado);
  if (productos.isNotEmpty) {
    await cliente.from(_productos).insert(productos);
  }
  final abonos = filasDesdeAbonos(guardado);
  if (abonos.isNotEmpty) {
    await cliente.from(_abonos).insert(abonos);
  }
  await _actualizarImagenes(guardado);
  return guardado;
}
```

La fila se escribe **dos veces** en `crear`/`actualizar`: la primera sin imágenes fiables y la segunda con la lista definitiva de URLs. Es un viaje extra y compra dos cosas: que el `select` que devuelve la fila no compita con las subidas por el mismo `await`, y que la columna quede con la lista final aunque una subida falle (en cuyo caso `_escribir` no anuncia el alta de todos modos). Con una sola pasada habría que subir las imágenes **antes** de conocer el `id`, y el id solo existe después del insert.

Es `delete` + `insert`, no un diff, y por el mismo motivo que en los módulos 1 y 3: el modelo no puede saber cuál de dos productos iguales es el que quedó, así que cualquier diff tendría que deducirlo de un orden que la base no garantiza.

### 5.4 Las imágenes en el repositorio

Cuatro métodos privados, todos en `manualidades_supabase_repository.dart`:

```dart
/// Sube solo lo local. Una entrada que ya es URL se queda como está: son fotos
/// de una edición anterior que ya están en el bucket.
///
/// Devuelve `null` —no una lista vacía— cuando no queda ninguna foto, porque
/// `null` es la forma canónica de "sin imágenes de referencia" en la base y el
/// `CHECK` de la columna rechaza `{}`.
Future<List<String>?> _subirImagenes(List<String>? rutas) async {
  if (rutas == null || rutas.isEmpty) return null;
  if (rutas.length > maxImagenesManualidad) {
    // No debería llegar acá: `ControlImagenes` no deja pasar de tres. Es la
    // segunda de las tres capas, y la que hace que un bug futuro del control
    // falle antes de subir cuatro objetos al bucket y no después de dejar la
    // fila a medias. `ArgumentError` porque la lista es un argumento inválido,
    // no un estado imposible del sistema.
    throw ArgumentError.value(
      rutas.length,
      'imagenes',
      'un trabajo admite hasta $maxImagenesManualidad imágenes de referencia',
    );
  }
  final api = cliente.storage.from(_bucket);
  final resultado = <String>[];
  for (final ruta in rutas) {
    if (esRutaRemota(ruta)) {
      resultado.add(ruta);
      continue;
    }
    final archivo = File(ruta);
    final path = _rutaDeObjeto(ruta);
    await api.uploadBinary(
      path,
      await archivo.readAsBytes(),
      fileOptions: FileOptions(contentType: _mimeDe(ruta), upsert: false),
    );
    resultado.add(api.getPublicUrl(path));
  }
  return List.unmodifiable(resultado);
}
```

- **El `ArgumentError` lo captura `_escribir`**, que muestra el snackbar fijo de fallo y no anuncia el alta. Para quien lo ve queda como un error de guardado genérico, y está bien: es un bug del control, no algo que el usuario pueda provocar. La prueba de repositorio lo fija para que no se pueda relajar.
- **`getPublicUrl` es sincrónico** (`String getPublicUrl(String path, …)`, no `Future`) en `storage_client`. Compone la URL sin tocar la red, así que no hace falta `await`.
- **La ruta del objeto no lleva el `id` de la fila.** Es `manualidades/{microsegundos}-{8 caracteres aleatorios}.{ext}`, con la extensión tomada del archivo de origen (limpia a `[a-z0-9]{1,5}`, por defecto `jpg`) y `contentType` derivado de ella. La razón: en el alta el formulario manda `id: ''` y `gen_random_uuid()` responde después del insert, así que una ruta con el id solo se podría armar en un segundo viaje. Con una ruta aleatoria, subir y guardar son independientes y no hay ida extra.
- **Las subidas son secuenciales**, no `Future.wait`. Un `Future.wait` sobre N subidas falla completa si una falla, y con el velo de `IndicadorGuardado` de por medio no hay nada que ganar por ir en paralelo: son unos pocos cientos de KB.
- **`_borrarImagenesHuérfanas(anteriores, nuevas)`** calcula `anteriores \ nuevas` y llama `api.remove([...])` sobre esa diferencia. Es lo que evita que el bucket crezca sin límite cuando alguien quita una foto y guarda. Se llama **después** de que la fila quedó escrita: si la escritura falla, la foto sigue en la fila y no se borra.
- **`_actualizarImagenes`** hace el `PATCH` de la columna con la lista final, que es un viaje extra frente a escribirla en la primera pasada (ver 5.3).

### 5.5 Mapeo en `manualidad_mapeo.dart`

Archivo nuevo con `columnasProducto`, `columnasAbono`, `selectConHijos`, `manualidadDesdeFila`, `filaDesdeManualidad`, `filasDesdeProductos`, `filasDesdeAbonos`, `productosDesdeFila`, `abonosDesdeFila`, `textoDeEstado`, `leerMonto`, `leerMontoOpcional`, `leerFecha`, `leerFechaOpcional` y `leerImagenes`.

**Los helpers se copian por tercera vez** desde `pedido_producto_mapeo.dart`, con una variante cada uno: `leerMonto` es **no anulable** (como en el módulo 1) y `leerMontoOpcional` es la primera vez que hace falta. Esta es la última migración: los tres archivos se quedan con copias y extraer a un `mapeo_comun.dart` es un refactor aparte, con sus propias pruebas. No se hace acá porque el alcance de este spec es que Manualidades deje la memoria, no reordenar `lib/data/`.

`filasDesdeProductos` numera con el índice de la lista, tolerando el `null`:

```dart
List<Map<String, dynamic>> filasDesdeProductos(Manualidad manualidad) {
  final productos = manualidad.productos ?? const <ProductoManualidad>[];
  return [
    for (var i = 0; i < productos.length; i++)
      {
        'manualidad_id': manualidad.id,
        'posicion': i,
        'nombre': productos[i].nombre,
        'costo': productos[i].costo,
        'nota': productos[i].nota,
      },
  ];
}
```

`textoDeEstado` lanza `StateError` para `EstadoManualidad.pagado`, igual que `textoDeEstado` del módulo 1 con `EstadoPedido.pagado`: es un estado derivado y si llegara a la escritura sería un bug que la base no debería poder absorber.

## 6. Cambios en las pantallas

### 6.1 `manualidades_screen.dart`

Recibe `ManualidadesRepository repositorio = const ManualidadesMockRepository()` y deja de tocar `mockManualidades`:

- `_manualidades` (`List<Manualidad>?`), `_error` (`Object?`) y `_guardando` (`bool`) con el mismo significado y el mismo comentario de SPEC 18 que en el módulo 1.
- `initState` llama a `_cargar()`, que nunca propaga la excepción: deja `_manualidades = null` + `_error`, tirando la lista vieja.
- `_escribir(() => repositorio.crear(…))` y `_escribir(() => repositorio.actualizar(…))` reemplazan los `setState` sobre `mockManualidades`.
- El `body` pasa a ser un `Stack` con `IndicadorGuardado` encima; el `LecturaFallida` lleva `que: 'los trabajos'` (no "las manualidades": la app ya las llama **trabajos** en todos los textos del módulo, y el panel tiene que sonar como el resto).
- El FAB se deshabilita mientras escribe (`onPressed: _guardando ? null : …`), porque el `Scaffold` lo pinta **encima** del `body` y el `AbsorbPointer` del velo no lo alcanza.
- "Pedido registrado para X" solo se muestra si `_escribir` devolvió un registro.
- La acción de historial de la `AppBar` pasa `repositorio: widget.repositorio` a `HistorialManualidadesScreen`.
- **El filtro no cambia**: `_calcularFiltradas` sigue descartando los cerrados con `!m.esCerrado`, ahora sobre `_manualidades`. Es el filtro que se mudó de la base a la pantalla.

Lo que se va: el `setState(() => mockManualidades.add(manualidad))` del FAB y el `indexWhere` + reemplazo por id de `_abrirDetalle`. En red, recargar es lo que vale: con su uuid y con los hijos que le armó la base.

El buscador que se construye una sola vez (`_buscador`, SPEC 17) sobrevive intacto: sigue sin depender de nada que cambie.

### 6.2 `historial_manualidades_screen.dart`

- Igual de constructor parametrizado, con default en memoria.
- `_cargar()` **reemplaza** el `depurarHistorial(mockManualidades, (m) => m.fechaCierre)` del `initState`: pide todo con `listar()`, separa con `vencidoEnHistorial` y borra los caducados uno por uno con `eliminar(id)`. Es el mismo criterio y la misma función de `historial.dart`.
- Gana `_manualidades` + `_error` y el panel `LecturaFallida`, con su propio `que`. No lleva velo: su indicador cubre la lectura entera, purga incluida.
- El orden (por `fechaCierre` descendente, nulos al final) y los filtros quedan como están.

`depurarHistorial` no se borra de `historial.dart`: sigue usándola el historial del módulo 1.

### 6.3 `nuevo_pedido_manualidad_screen.dart`

- `id: 'm00${…}'` → `id: ''`, como en los otros dos módulos.
- Se va el `import '../data/mock_manualidades.dart'`: el formulario ya no sabe de ids de la fuente en memoria.
- **Nada más.** En particular `imagenes: List.unmodifiable(_imagenes)` sigue igual: al popping, lo que vuelve es un modelo con rutas locales, y es el repositorio quien las sube y devuelve el modelo con URLs.

### 6.4 `manualidad_detalle_screen.dart`

Sin cambios de estructura: sigue editando el modelo, sigue devolviéndolo con `popRoute`, y sigue sin tocar la fuente. Lo único que se le Documenta es que las imágenes que trae pueden ser URLs (si viene de la base) o locales (recién tomadas), y que por eso los widgets tienen el predicado. `hayCambios` no cambia: compara `_imagenes` contra `_imagenesInicial`, y como el guardado devuelve el modelo con URLs el `Navigator.pop` ya reemplaza la lista antes de que se pueda abrir otra vez.

### 6.5 Los widgets de imagen

`lib/widgets/ruta_imagen.dart` (nuevo, con `esRutaRemota`, `maxImagenesManualidad` y `anexarImagenes`, ver 4.4) más una ramificación en los cuatro archivos del export condicional:

- **`imagen_miniatura_io.dart`**: `esRutaRemota(ruta) ? Image.network(ruta, …) : Image.file(File(ruta), …)`, con el mismo `width/height/fit/cacheWidth` en los dos casos.
- **`imagen_completa_io.dart`**: igual, y ya tiene `errorBuilder` con `_ImagenNoDisponible`.
- **`imagen_miniatura_web.dart`** y **`imagen_completa_web.dart`**: pasan a pintar el marcador con `esRutaRemota`, porque en web no hay `File`.

**`ImagenMiniatura` (io) gana un `errorBuilder`**, que hoy no tiene: una URL caída se pintaría como un error de Flutter sin manejar en vez de como el marcador del visor. Es el mismo `_ImagenNoDisponible` de `imagen_completa_io.dart`, extraído a un archivo compartido para que los dos lo usen.

**`ControlImagenes` sí cambia**, en tres puntos, porque es la primera de las tres capas del tope:

1. **`_agregarImagenes` pasa por `anexarImagenes`** en vez de su propio bucle `for`, y avisa por snackbar cuando el tope recortó la selección: `'Solo caben $maxImagenesManualidad imágenes por trabajo.'`, en el `_avisar` que ya existe (snackbar en `AppColors.alert`, sin diálogo: quitar o no poner una foto es inmediato y reversible, y la confirmación está reservada a lo que no se puede deshacer).
2. **`_elegirDeGaleria` pasa el `limit` a `pickMultiImage`**, que en `image_picker` 1.2.3 lo acepta: `limit: maxImagenesManualidad - widget.imagenes.length`. Con dos trampas documentadas: **`limit` menor que 1 lanza `ArgumentError`**, así que solo se pasa cuando queda al menos un hueco y nunca con el tope ya lleno; y **la plataforma puede ignorar el límite** (la documentación lo dice: "may be ignored by platforms that cannot support it"), así que el `anexarImagenes` del punto 1 es el que manda de verdad y el `limit` solo mejora la experiencia en las plataformas que lo respetan. La cámara no lleva `limit` porque `pickImage` devuelve una sola foto.
3. **`_zonaConImagenes` deja de ofrecer "Agregar más" en el tope.** Hoy el texto es `'$total ${total == 1 ? 'imagen' : 'imágenes'} · Agregar más'` y el `InkWell` siempre abre la hoja de origen. Con tres imágenes pasa a ser `'3 imágenes · máximo por trabajo'` y el `InkWell` queda con `onTap: null`, sin chevron. Un control que dice "Agregar más" y después se niega es un callejón sin salida; quitar una foto con su `X` y volver a abrir es el camino. El `onTap: null` también es lo que evita que `pickMultiImage` se llame con `limit: 0`.

`ControlImagenes` y `dialogo_imagen.dart` **siguen recibiendo `List<String>` y un `String` por ruta**, sin cambio de tipo. El `ValueKey(ruta)` del visor sigue funcionando porque una URL es tan estable como una ruta de archivo, y con URLs dos imágenes distintas nunca colisionan igual que no lo hacen dos rutas. El visor no necesita el tope: solo puede mostrar lo que el control le pasó.

### 6.6 `main.dart` y `app_shell.dart`

`MainApp` suma `manualidades` (mismo patrón que `pedidosProductos` y `apartados`), `main()` construye `ManualidadesSupabaseRepository(cliente: clienteSupabase!)` y `AppShell` lo recibe y lo pasa a `ManualidadesScreen`. El default del shell sigue siendo la fuente en memoria, para que se pueda construir suelto.

`main()` **sigue tirando** si faltan las credenciales. Sin fallback en memoria: un fallback silencioso es indistinguible de "guardó bien".

### 6.7 Lo que no cambia

`ManualidadHistorialDetalleScreen`, `ProductoManualidadScreen`, `AbonoPedidoScreen`, los validadores, `historial.dart`, `FiltroLista`, los modelos (salvo la nota de `imagenes`) y todos los textos que no son de imágenes. El historial de Manualidades **no muestra imágenes** —el detalle del historial es un espejo de solo lectura sin fotos—, así que la fila de la base con `imagenes` no aparece en ninguna pantalla de consulta de ese lado.

## 7. Migración SQL (DDL)

Dos migraciones, aplicadas en orden. La segunda es opcional y aparte para poder probar el esquema vacío.

### 7.1 `create_manualidades`

```sql
-- gen_random_uuid (la extensión pgcrypto ya está; el IF NOT EXISTS es por si acaso)
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- -------------------------------------------------------------- manualidades
CREATE TABLE IF NOT EXISTS manualidades (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  cliente text NOT NULL,
  producto text NOT NULL,
  telefono text NOT NULL DEFAULT '',
  fecha_entrega timestamptz NOT NULL,
  estado text NOT NULL DEFAULT 'pendiente',
  usuario_creador text NOT NULL,
  -- Sin default a propósito: es lo que escribió el alta y nada más. Con default,
  -- un alta que se olvidara de mandarla dejaría una fecha de auditoría falsa.
  fecha_creacion timestamptz NOT NULL,
  fecha_cierre timestamptz,
  anticipo numeric(10,2),
  pagado boolean NOT NULL DEFAULT false,
  -- Las URLs de Storage, en el orden de la lista. Anulable, y con dos estados
  -- solamente: NULL (el trabajo no tiene imágenes de referencia) o de 1 a 3
  -- URLs. El archivo vive en el bucket `manualidades`; acá solo su dirección.
  -- El CHECK de abajo rechaza `{}`, así que el repositorio tiene que normalizar
  -- la lista vacía a NULL antes de escribir.
  imagenes text[],
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  -- `pagado` no está y no puede estar: sale del saldo (estadoEfectivo) y jamás
  -- se persiste. `retrasado` sí se admite para no reventar una fila editada a
  -- mano desde el panel.
  CONSTRAINT manualidades_estado_check
    CHECK (estado IN ('pendiente','completado','retrasado','entregado','cancelado')),
  CONSTRAINT manualidades_anticipo_nonneg_check
    CHECK (anticipo IS NULL OR anticipo >= 0),
  -- El tope de tres imágenes de referencia. BETWEEN y no `<= 3` porque
  -- cardinality('{}') es 0 y así la columna admite exactamente las dos formas
  -- que la app produce: NULL, o de una a tres URLs. Una fila con `{}` escrita a
  -- mano desde el panel rebota acá en vez de quedar en una forma que ninguna
  -- pantalla sabe leer.
  CONSTRAINT manualidades_imagenes_maximo_check
    CHECK (imagenes IS NULL OR cardinality(imagenes) BETWEEN 1 AND 3)
);

CREATE INDEX IF NOT EXISTS idx_manualidades_cliente
  ON manualidades (cliente);
CREATE INDEX IF NOT EXISTS idx_manualidades_fecha_entrega
  ON manualidades (fecha_entrega);
CREATE INDEX IF NOT EXISTS idx_manualidades_fecha_cierre
  ON manualidades (fecha_cierre);
CREATE INDEX IF NOT EXISTS idx_manualidades_fecha_creacion
  ON manualidades (fecha_creacion);

-- ------------------------------------------------------- productos_manualidades
CREATE TABLE IF NOT EXISTS productos_manualidades (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  manualidad_id uuid NOT NULL,
  posicion smallint NOT NULL,
  nombre text NOT NULL,
  -- Anulable a diferencia de productos_apartados: `null` es "el precio todavía
  -- no se define", que es un estado real de un trabajo (un arcoíris de macramé
  -- se mide antes de cotizar). Con `costo` nulo, `totalProductos` devuelve null
  -- y el trabajo no tiene saldo ni tope de abono.
  costo numeric(10,2),
  nota text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  CONSTRAINT productos_manualidades_manualidad_id_fkey
    FOREIGN KEY (manualidad_id) REFERENCES manualidades(id) ON DELETE CASCADE,
  CONSTRAINT productos_manualidades_costo_nonneg_check
    CHECK (costo IS NULL OR costo >= 0),
  CONSTRAINT productos_manualidades_posicion_nonneg_check
    CHECK (posicion >= 0),
  -- El orden de los productos es dato: la tarjeta, el resumen y el detalle lo
  -- leen por posición. Además, si el borrado del `actualizar` no llegara a
  -- pasar, el choque con esta restricción vuelve visible el fallo en vez de
  -- duplicar productos en silencio.
  CONSTRAINT productos_manualidades_posicion_unico
    UNIQUE (manualidad_id, posicion)
);
-- El UNIQUE (manualidad_id, posicion) ya indexa manualidad_id: no se agrega otro.

-- ---------------------------------------------------------- abonos_manualidades
CREATE TABLE IF NOT EXISTS abonos_manualidades (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  manualidad_id uuid NOT NULL,
  fecha timestamptz NOT NULL,
  monto numeric(10,2) NOT NULL,
  -- clock_timestamp() y no now(): now() es el inicio de la transacción, así que
  -- los abonos de un mismo INSERT múltiple comparten sello y el desempate por
  -- created_at del orden (fecha ASC, created_at ASC) no ordena nada.
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  CONSTRAINT abonos_manualidades_manualidad_id_fkey
    FOREIGN KEY (manualidad_id) REFERENCES manualidades(id) ON DELETE CASCADE,
  CONSTRAINT abonos_manualidades_monto_pos_check
    CHECK (monto > 0)
);

CREATE INDEX IF NOT EXISTS idx_abonos_manualidades_manualidad_id
  ON abonos_manualidades (manualidad_id);
CREATE INDEX IF NOT EXISTS idx_abonos_manualidades_fecha
  ON abonos_manualidades (fecha);

-- ------------------------------------------------------------------- Storage
-- El bucket va en la misma migración a propósito: hoy storage.objects tiene RLS
-- activo sin ninguna política, así que un bucket sin estas políticas no lo puede
-- usar ni la llave publicable.
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'manualidades',
  'manualidades',
  true,
  5242880,
  ARRAY['image/jpeg', 'image/png', 'image/webp', 'image/heic']
)
ON CONFLICT (id) DO NOTHING;

-- ------------------------------------------------------------------ updated_at
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS update_manualidades_updated_at ON manualidades;
CREATE TRIGGER update_manualidades_updated_at
  BEFORE UPDATE ON manualidades
  FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- ------------------------------------------------------------------------ RLS
ALTER TABLE manualidades ENABLE ROW LEVEL SECURITY;
ALTER TABLE productos_manualidades ENABLE ROW LEVEL SECURITY;
ALTER TABLE abonos_manualidades ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  -- manualidades
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'manualidades' AND policyname = 'manualidades_select_all'
  ) THEN
    CREATE POLICY manualidades_select_all
      ON manualidades FOR SELECT
      USING (true);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'manualidades' AND policyname = 'manualidades_insert_all'
  ) THEN
    CREATE POLICY manualidades_insert_all
      ON manualidades FOR INSERT
      WITH CHECK (true);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'manualidades' AND policyname = 'manualidades_update_all'
  ) THEN
    CREATE POLICY manualidades_update_all
      ON manualidades FOR UPDATE
      USING (true) WITH CHECK (true);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'manualidades' AND policyname = 'manualidades_delete_all'
  ) THEN
    CREATE POLICY manualidades_delete_all
      ON manualidades FOR DELETE
      USING (true);
  END IF;

  -- productos_manualidades
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'productos_manualidades' AND policyname = 'productos_manualidades_select_all'
  ) THEN
    CREATE POLICY productos_manualidades_select_all
      ON productos_manualidades FOR SELECT
      USING (true);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'productos_manualidades' AND policyname = 'productos_manualidades_insert_all'
  ) THEN
    CREATE POLICY productos_manualidades_insert_all
      ON productos_manualidades FOR INSERT
      WITH CHECK (true);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'productos_manualidades' AND policyname = 'productos_manualidades_update_all'
  ) THEN
    CREATE POLICY productos_manualidades_update_all
      ON productos_manualidades FOR UPDATE
      USING (true) WITH CHECK (true);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'productos_manualidades' AND policyname = 'productos_manualidades_delete_all'
  ) THEN
    CREATE POLICY productos_manualidades_delete_all
      ON productos_manualidades FOR DELETE
      USING (true);
  END IF;

  -- abonos_manualidades
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'abonos_manualidades' AND policyname = 'abonos_manualidades_select_all'
  ) THEN
    CREATE POLICY abonos_manualidades_select_all
      ON abonos_manualidades FOR SELECT
      USING (true);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'abonos_manualidades' AND policyname = 'abonos_manualidades_insert_all'
  ) THEN
    CREATE POLICY abonos_manualidades_insert_all
      ON abonos_manualidades FOR INSERT
      WITH CHECK (true);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'abonos_manualidades' AND policyname = 'abonos_manualidades_update_all'
  ) THEN
    CREATE POLICY abonos_manualidades_update_all
      ON abonos_manualidades FOR UPDATE
      USING (true) WITH CHECK (true);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'abonos_manualidades' AND policyname = 'abonos_manualidades_delete_all'
  ) THEN
    CREATE POLICY abonos_manualidades_delete_all
      ON abonos_manualidades FOR DELETE
      USING (true);
  END IF;

  -- storage.objects: sin esto el bucket que se acaba de crear es inaccesible.
  -- Las que cargan el peso son INSERT y DELETE, porque uploadBinary y remove
  -- pasan por RLS; la de SELECT está para que list()/download() funcionen.
  -- No hay política de UPDATE: la app nunca renombra un objeto.
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'storage' AND tablename = 'objects'
      AND policyname = 'manualidades_storage_select'
  ) THEN
    CREATE POLICY manualidades_storage_select
      ON storage.objects FOR SELECT
      USING (bucket_id = 'manualidades');
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'storage' AND tablename = 'objects'
      AND policyname = 'manualidades_storage_insert'
  ) THEN
    CREATE POLICY manualidades_storage_insert
      ON storage.objects FOR INSERT
      WITH CHECK (bucket_id = 'manualidades');
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'storage' AND tablename = 'objects'
      AND policyname = 'manualidades_storage_delete'
  ) THEN
    CREATE POLICY manualidades_storage_delete
      ON storage.objects FOR DELETE
      USING (bucket_id = 'manualidades');
  END IF;
END $$;
```

### 7.2 `seed_manualidades` (opcional)

Los 8 registros de `mock_manualidades.dart`, con `uuid` fijos para que la app real muestre lo mismo que las pruebas.

**El offset `-06:00` es deliberado.** Los fixtures usan `DateTime(2026, 9, 25)`, que es medianoche **local**, y el día de entrega se compara día contra día con el reloj de la zona compartida (`desfaseZonaBase = -06:00` en `lib/data/reloj.dart`). Si las fechas se sembraran sin offset, Postgres las interpretaría en el `TimeZone` del servidor (UTC) y al releerlas con `diaDeZonaBase` caerían en el día anterior, con lo que un trabajo podría salir "Retrasado" el día anterior al que le toca. `-06:00` es Ciudad de México, que es lo que sugieren los `+52 55` de los teléfonos, no tiene horario de verano desde 2022 y es exactamente el ancla con la que `diaAZonaBaseIso` escribe la medianoche de cada día. Si el piloto corre en otra zona, el offset se cambia en una línea.

`imagenes` va en `NULL` en los ocho: los fixtures no traen imágenes, así que el bucket arranca vacío y la primera foto real es la que se sube desde el teléfono.

```sql
INSERT INTO manualidades (
  id, cliente, producto, telefono, fecha_entrega, estado,
  usuario_creador, fecha_creacion, fecha_cierre, anticipo, pagado, imagenes
) VALUES
  ('a0000000-0000-4000-8000-000000000001', 'Ana Torres', 'Bolso tejido a crochet',
   '+52 55 1234 5678', '2026-09-25T00:00:00-06:00', 'pendiente',
   'María López', '2026-09-18T12:00:00-06:00', NULL, 150.00, false, NULL),
  ('a0000000-0000-4000-8000-000000000002', 'Carlos Mendoza', 'Maceta de cerámica personalizada',
   '+52 55 2345 6789', '2026-09-15T00:00:00-06:00', 'pendiente',
   'Jorge Ruiz', '2026-09-01T12:00:00-06:00', NULL, 320.00, false, NULL),
  ('a0000000-0000-4000-8000-000000000003', 'Lucía Fernández', 'Álbum de fotos decorado',
   '+52 55 3456 7890', '2026-09-30T00:00:00-06:00', 'completado',
   'María López', '2026-09-10T12:00:00-06:00', NULL, NULL, false, NULL),
  ('a0000000-0000-4000-8000-000000000004', 'Pedro Gutiérrez', 'Llavero bordado a mano',
   '+52 55 4567 8901', '2026-09-20T00:00:00-06:00', 'entregado',
   'Sofía Herrera', '2026-09-05T12:00:00-06:00', '2026-09-22T12:00:00-06:00', 120.00, false, NULL),
  ('a0000000-0000-4000-8000-000000000005', 'Elena Castro', 'Cojín tejido con iniciales',
   '+52 55 5678 9012', '2026-10-05T00:00:00-06:00', 'pendiente',
   'Jorge Ruiz', '2026-09-12T12:00:00-06:00', NULL, NULL, true, NULL),
  ('a0000000-0000-4000-8000-000000000006', 'Ricardo Salas', 'Lámpara de madera tallada',
   '+52 55 6789 0123', '2026-09-08T00:00:00-06:00', 'cancelado',
   'Sofía Herrera', '2026-08-28T12:00:00-06:00', NULL, 200.00, false, NULL),
  ('a0000000-0000-4000-8000-000000000007', 'Rosa Delgado', 'Arcoíris de macramé',
   '+52 55 7890 1234', '2026-10-10T00:00:00-06:00', 'pendiente',
   'María López', '2026-09-20T12:00:00-06:00', NULL, NULL, false, NULL),
  ('a0000000-0000-4000-8000-000000000008', 'Héctor Nieto', 'Bandeja de madera',
   '+52 55 8901 2345', '2026-08-10T00:00:00-06:00', 'cancelado',
   'María López', '2026-07-28T12:00:00-06:00', '2026-08-20T12:00:00-06:00', NULL, false, NULL);

INSERT INTO productos_manualidades
  (id, manualidad_id, posicion, nombre, costo, nota) VALUES
  ('b0000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000001', 0, 'Bolso tejido a crochet', 300.00, ''),
  ('b0000000-0000-4000-8000-000000000002', 'a0000000-0000-4000-8000-000000000001', 1, 'Forro de algodón', 150.00, 'Forro a juego, color beige'),
  ('b0000000-0000-4000-8000-000000000003', 'a0000000-0000-4000-8000-000000000002', 0, 'Maceta de cerámica personalizada', 320.00, 'Esmalte mate con el nombre grabado'),
  ('b0000000-0000-4000-8000-000000000004', 'a0000000-0000-4000-8000-000000000003', 0, 'Álbum de fotos decorado', 280.00, ''),
  ('b0000000-0000-4000-8000-000000000005', 'a0000000-0000-4000-8000-000000000004', 0, 'Llavero bordado a mano', 120.00, ''),
  ('b0000000-0000-4000-8000-000000000006', 'a0000000-0000-4000-8000-000000000005', 0, 'Cojín tejido con iniciales', 240.00, ''),
  ('b0000000-0000-4000-8000-000000000007', 'a0000000-0000-4000-8000-000000000005', 1, 'Funda de lino', 150.00, 'Funda lavable, se entrega aparte'),
  ('b0000000-0000-4000-8000-000000000008', 'a0000000-0000-4000-8000-000000000006', 0, 'Lámpara de madera tallada', 600.00, 'Incluye foco cálido'),
  -- Los dos productos sin costo son el caso que `costo` tiene que admitir en
  -- null: el trabajo todavía no se ha cotizado.
  ('b0000000-0000-4000-8000-000000000009', 'a0000000-0000-4000-8000-000000000007', 0, 'Arcoíris de macramé', NULL, 'El precio se define cuando se mide la pared'),
  ('b0000000-0000-4000-8000-000000000010', 'a0000000-0000-4000-8000-000000000007', 1, 'Llavero de hilos', NULL, ''),
  ('b0000000-0000-4000-8000-000000000011', 'a0000000-0000-4000-8000-000000000008', 0, 'Bandeja de madera', 450.00, '');

INSERT INTO abonos_manualidades (id, manualidad_id, fecha, monto) VALUES
  ('c0000000-0000-4000-8000-000000000001', 'a0000000-0000-4000-8000-000000000001', '2026-09-20T12:00:00-06:00', 100.00),
  ('c0000000-0000-4000-8000-000000000002', 'a0000000-0000-4000-8000-000000000003', '2026-09-22T12:00:00-06:00', 280.00),
  ('c0000000-0000-4000-8000-000000000003', 'a0000000-0000-4000-8000-000000000006', '2026-09-03T12:00:00-06:00', 150.00);
```

Dos detalles del seed que parecen raros y son los fixtures:

- **m003 (`completado`) y m006 (`cancelado`) tienen `fecha_cierre` en `NULL`.** Así están en el mock. Como el historial filtra por `esCerrado` (el estado), y no por `fecha_cierre`, los dos igual aparecen en el historial, con la fecha al final porque el orden pone los nulos al final. No se "corrige" el seed: el historial tiene que comportarse como con los datos de las pruebas.
- **m007 tiene los dos productos sin costo**, así que `totalProductos` devuelve `null`, no hay saldo y no hay tope de abono. Es el caso para el que existe el `costo` anulable.

## 8. Uso de MCP Supabase

- `tools.supabase.apply_migration({ name: 'create_manualidades', query })` — aplicar el DDL.
- `tools.supabase.list_migrations()` — confirmar que quedaron registradas las dos.
- `tools.supabase.execute_sql({ query })` — verificar las tres tablas, las políticas de las tablas y las de `storage.objects`, y que el bucket exista con `public = true`.
- `tools.supabase.apply_migration({ name: 'seed_manualidades', query })` — el seed, si se quiere arrancar con datos.
- `tools.supabase.execute_sql({ query: 'set role anon; insert into manualidades (…) values (…)' })` — probar que las políticas dejan pasar la escritura **y** que un `INSERT` en `storage.objects` con `bucket_id = 'manualidades'` también pasa, que es la parte que hoy está en cero.

## 9. Pruebas

La suite está en **355 tests: 348 pasan y 7 fallan** antes de tocar nada (los 7 son de la cabecera filtrable y de fluidez, no de este módulo). Este spec suma 13 y no reescribe ninguno de los existentes.

### 9.1 `test/repositorio_manualidades_supabase_test.dart` (nuevo, 6 tests)

Mismo esqueleto que `repositorio_apartados_supabase_test.dart`: un `http.Client` falso inyectado en `SupabaseClient(url, llave, httpClient: …)` que registra método, ruta y cuerpo. El cliente falso tiene que responder el `Accept: application/vnd.pgrst.object+json` que manda `.single()`, con un objeto y no con una lista, y **tiene que contestar también las peticiones del bucket**, que van a `…/storage/v1/object/manualidades/…` y son `POST`/`DELETE` sobre otro host.

1. **El alta manda los productos y los abonos del modelo**, no los de la fila devuelta: el `POST` a `productos_manualidades` lleva `posicion` 0 y 1 con los costos del formulario, y las filas de `abonos_manualidades` llevan el `manualidad_id` que volvió de la base.
2. **La edición borra y reinserta las dos tablas hijas**: un `DELETE` por tabla antes de los `POST`.
3. **Sin productos ni abonos no hay inserción** en las tablas hijas: solo el `POST` a `manualidades`.
4. **Las imágenes locales se suben y vuelven como URL**: el `POST` al bucket va a una ruta bajo `manualidades/`, y el modelo que devuelve `crear` trae la **URL pública** en vez de la ruta local. Una entrada que ya es URL no genera ninguna subida.
5. **Una imagen que se quitó se borra del bucket**: el `DELETE` al bucket lleva solo la diferencia entre las URLs que había y las que quedaron.
6. **Una lista vacía se escribe como `null`**: el `POST` a `manualidades` lleva `imagenes: null` y no `[]`, porque la columna rechaza `{}`. Y **una cuarta imagen se rechaza antes de subir nada**: `crear` tira `ArgumentError` y el cliente falso **no registra ningún `POST`** al bucket, ni al de la fila. Es la prueba que dice que el tope no es solo cosmético.

### 9.2 `test/estado_supabase_test.dart` (+4 tests)

Una `_FuenteControlada` de manualidades —una implementación de `ManualidadesRepository` que se puede hacer esperar y tirar, igual que las de los módulos 1 y 3— y los cuatro estados que ya están cubiertos para los otros dos módulos:

1. Lectura fallida en el listado → panel con **Reintentar**, sin indicador girando para siempre; el reintento vuelve a pedir la lista.
2. Lectura fallida en el historial → lo mismo, con su propio mensaje.
3. Escritura en vuelo → el velo tapa la pantalla y **el FAB queda deshabilitado** (`onPressed == null`).
4. Escritura fallida → snackbar en `AppColors.alert` y **nada de "Pedido registrado para X"**.

Con el módulo 2 el archivo lleva tres fuentes controladas y tres textos: "los pedidos", "los apartados" y **"los trabajos"**.

### 9.3 `test/validaciones_test.dart` (+3 tests, grupo `imágenes de referencia`)

- **Una imagen que ya es URL se pinta con `NetworkImage` y no con `FileImage`**: se bombea un `ControlImagenes` con una ruta `https://…` y se comprueba el `ImageProvider` del `Image` resultante, sin esperar a que la red conteste. Es la prueba que ataría el predicado, porque un `File('https://…')` fallaría recién en runtime.
- **`anexarImagenes` no pasa de tres**: es una prueba de la función pura, no del widget, porque la lógica del tope no se puede alcanzar por un `InkWell` en `testWidgets` (`image_picker` es un platform channel). Cubre las tres formas: cinco rutas contra una vacía se quedan en tres; cuatro contra dos se quedan en tres; y tres contra tres no cambian. Más la deduplicación: agregar una ruta que ya está no cuenta como imagen nueva ni como una que se descartó.
- **Con tres imágenes la zona dice "máximo por trabajo" y no abre el selector**: se bombea `ControlImagenes` con tres rutas y se comprueba el texto y que el `InkWell` quedó sin `onTap`. Es lo que evita el callejón sin salida de "Agregar más" seguido de un rechazo.

## 10. Criterios de aceptación

- [ ] Migración `create_manualidades` aplicada: tres tablas, PK/FK con `ON DELETE CASCADE`, `CHECK` de `costo IS NULL OR costo >= 0`, `anticipo >= 0` y `monto > 0`, `UNIQUE (manualidad_id, posicion)`, índices, trigger `updated_at` en `manualidades` y RLS con políticas permisivas.
- [ ] La columna `imagenes` admite **`NULL` o de 1 a 3 URLs** y rechaza tanto `{}` como un cuarto elemento: lo verifica el `CHECK` con un `insert` de prueba que se espera que falle.
- [ ] El tope de tres se aplica en las tres capas: el control no deja elegir más, el repositorio tira `ArgumentError` antes de subir, y la columna lo rechaza. Subirlo a 4 es cambiar una constante y el `CHECK`.
- [ ] El bucket `manualidades` existe con `public = true`, y `storage.objects` tiene las tres políticas. **Sin esto el módulo no sube ninguna foto.**
- [ ] `allowed_mime_types` incluye `image/heic`, que es lo que devuelve iOS con `imageQuality` puesto.
- [ ] El esquema coincide con el modelo: `costo` de producto anulable, `anticipo` anulable, `fecha_cierre` anulable, `imagenes` anulable, `pagado` y `telefono` no anulables.
- [ ] No hay columna de costo total, ni `saldo`, ni `estado_pagado`/`estado_retrasado`: `costoCalculado`, `totalProductos`, `totalAbonado`, `totalPagado`, `saldo`, `topeAbono`, `esCerrado`, `estaPagado`, `esPendienteVencido`, `estadoEfectivo` y `resumenProductos` siguen siendo getters con la misma salida que hoy.
- [ ] `textoDeEstado` lanza `StateError` con `EstadoManualidad.pagado`; la columna no lo admite.
- [ ] Lectura: filas + `productos_manualidades` + `abonos_manualidades` → `Manualidad` correcto, con productos en orden `posicion`, abonos en `fecha ASC, created_at ASC`, y `imagenes` con `null` cuando la columna es `NULL`.
- [ ] Escritura: `crear` y `actualizar` persisten la fila y los dos conjuntos de hijos del modelo del formulario; sin hijos no hay inserción.
- [ ] **En la fila guardada, `imagenes` son de 1 a 3 URLs o `null`, nunca rutas locales ni `[]`.** Las pruebas 4 y 6 del repositorio lo verifican.
- [ ] Con tres imágenes la zona de referencia dice "máximo por trabajo" y no ofrece agregar más; con menos, sigue diciendo "N imágenes · Agregar más" y abre el selector. Agregar más de los que caben avisa por snackbar y guarda las que sí cupieron.
- [ ] `pickMultiImage` recibe `limit` con el número de huecos que quedan, nunca `0` ni un valor negativo, y la deduplicación por ruta se sigue aplicando.
- [ ] Una foto quitada y guardada desaparece del bucket (`DELETE` sobre la diferencia).
- [ ] Una imagen remota se pinta con `Image.network` y una local con `Image.file`, y ninguna de las dos deja un error de Flutter sin manejar.
- [ ] El módulo Manualidades lee y escribe desde Supabase; `manualidades_screen.dart` y `historial_manualidades_screen.dart` ya no tocan `mockManualidades`.
- [ ] El historial sigue purgando a los 21 días de `fechaCierre`, ahora borrando por `eliminar`, con el mismo criterio de `historial.dart`.
- [ ] El listado sigue mostrando solo los no cerrados y el historial solo los cerrados, sin cambiar de chips ni de textos.
- [ ] Una escritura en vuelo muestra el velo y bloquea toques, incluido el FAB; una fallida avisa por snackbar y no anuncia un alta que no se guardó.
- [ ] Una lectura fallida muestra el panel con **Reintentar** en los tres módulos, con el texto de cada uno ("los pedidos" / "los apartados" / "los trabajos").
- [ ] Sin credenciales la app no arranca: `main()` lanza. `tool\run.ps1` sigue siendo la forma soportada de levantarla.
- [ ] `dart analyze lib test` sin errores.
- [ ] `flutter test` queda en **368 tests: 361 pasan y fallan los mismos 7 de antes**. Ninguno de los 7 falla por una razón nueva.

## 11. Decisiones

- **`imagenes` anulable (`text[]` sin `NOT NULL`).** Un trabajo sin fotos tiene `null` y no una lista vacía. El modelo ya lo declara `List<String>?` y las dos pantallas ya normalizan con `?? []` en `initState`, así que mantener la nulabilidad no cuesta nada. Es **decisión explícita**, no un descuido: la alternativa (`NOT NULL DEFAULT '{}'`) era viable y se descartó.
- **`NULL` o de 1 a 3, y nunca `{}`.** La regla de negocio es "ninguna imagen de referencia o hasta tres", así que la columna admite exactamente esas dos formas y el `CHECK` usa `BETWEEN 1 AND 3` para rechazarlas las demás. Como el modelo usa `[]` como default en memoria, el repositorio normaliza `[] → NULL` al escribir; sin esa normalización la app rompería su propia restricción en el caso más común de todos, que es un trabajo sin fotos. El costo es una línea y una regla más que `"imagenes es una lista de hasta tres URLs o nada"`, que es más difícil de leer que `nullable`.
- **El tope vive en una constante y en tres capas.** `maxImagenesManualidad` en `ruta_imagen.dart` la usan el control y el repositorio, y el `CHECK` la replica en SQL porque no puede leer una constante de Dart. Las tres son necesarias: el control da la buena experiencia, el repositorio impide subir cuatro objetos si el control falla, y la columna impide que una fila inválida exista aunque nadie pase por la app. Subir el tope a 4 es cambiar la constante y el `CHECK`, y el README.
- **El tope se aplica en el `InkWell`, no en un diálogo de confirmación.** Al llegar a tres, la zona deja de ser tappable y su texto cambia a "3 imágenes · máximo por trabajo". Un control que ofrece "Agregar más" y después rechaza es un callejón sin salida, y además el rechazo no es una decisión que el usuario pueda deshacer: por la regla del README no lleva diálogo.
- **`imagenes` guarda URLs, no rutas de objeto.** El widget necesita una URL para pintar y componerla en cada lectura ataría la columna al layout del bucket: renombrar el bucket o cambiar de región rompería todas las filas sin que nadie lo note. El costo es que un futuro bucket privado con URLs firmadas necesita una migración de datos en vez de un cambio de código, y ese trade está anotado en 4.4.
- **Sin tipo nuevo para la imagen.** `esRutaRemota` en un archivo, y el resto igual. Ver el análisis de 4.4: el costo de atravesar 10 archivos no compra nada que el predicado no cubra, y los dos modos de fallo se pintan igual.
- **La ruta del objeto no lleva el id de la fila.** El alta manda `id: ''` y el uuid lo pone `gen_random_uuid()` después del insert; una ruta con el id solo se armaría en un segundo viaje. Con una ruta aleatoria, subir y guardar son independientes.
- **Bucket público.** Sin Auth no hay sesión, y un bucket privado exige URL firmada: nadie vería las fotos. Es la concesión de la fase piloto y la primera cosa que hay que cerrar cuando entre Auth.
- **`estado` sí se persiste, `pagado` y `retrasado` no.** `estado` es lo que una persona elige con un botón; los otros dos los decide el saldo y la fecha, y por eso están en `estadoEfectivo`. La columna `pagado` (el switch manual) sí se guarda, porque es una decisión y no un derivado.
- **`costo` de producto anulable.** `null` es un estado real ("el precio se define cuando se mide la pared"), y con `costo` nulo `totalProductos` devuelve `null`: no hay saldo ni tope. Con `NOT NULL` ese trabajo no se podría guardar.
- **`producto` como columna, no derivado de `resumenProductos`.** Los formularios ya lo llenan con el resumen, así que la columna es redundante en producción; pero los fixtures tienen los dos valores distintos (m001 dice "Bolso tejido a crochet", el resumen daría "… y 1 más") y hay pruebas que assertan esas cadenas. Derivarlo en lectura cambiaría lo que muestra la card con los datos que ya difieren. Se persiste verbatim y queda documentado.
- **`posicion` con `UNIQUE (manualidad_id, posicion)`.** Convierte un borrado fallido en un error visible en vez de productos duplicados en silencio.
- **Dos tablas hijas, no una con un discriminante.** Son cosas distintas, se editan en pantallas distintas y ya hay dos pantallas de child record en el módulo.
- **La fila se escribe dos veces.** La primera sin imágenes fiables, la segunda con la lista definitiva de URLs. Cuesta un viaje y evita competir por el mismo `await` con las subidas y deja la columna coherente aunque una subida falle.
- **`eliminar` sí está en la interfaz aunque nadie lo llame.** El historial lo necesita para portar la purga de 21 días; sin él, `depurarHistorial` no puede borrar en red.
- **Ningún texto de la app nombra al backend.** El panel dice "No se pudieron leer los trabajos", no el nombre del proveedor. El detalle de la excepción va a `debugPrint`.
- **Sin credenciales no hay app.** `main()` tira; el mock queda solo como default de los widgets, que es lo que usan las pruebas.

## 12. Riesgos y mitigaciones

| Riesgo | Mitigación |
|---|---|
| **El bucket es público y las fotos quedan expuestas** | Concesión consciente de la fase piloto, porque sin Auth no hay bucket privado utilizable. Se cierra con Auth: bucket privado + `createSignedUrl`. Es el riesgo más grande de este spec y el primero que hay que atacar. |
| Un bucket creado por SQL sin políticas deja el módulo sin fotos | Las políticas van **en la misma migración** que el bucket, y los criterios de aceptación lo piden explícitamente. |
| La subida falla con `permission denied for schema storage` | Falta el `USAGE` del rol `anon` sobre el esquema `storage`. Se anota el `grant` en 3.4 para no tener que diagnosticar en el teléfono. |
| iOS devuelve HEIC y el bucket lo rechaza | `image/heic` está en `allowed_mime_types` desde el principio. Agregar un tipo después es una migración. |
| Un alta sube las fotos y falla después: quedan objetos sin fila | Aceptado para la fase piloto; no hay `pg_cron` todavía que los barra. Se limpian a mano desde el panel de Storage. `_borrarImagenesHuérfanas` sí cubre el caso normal, que es quitar una foto y guardar. |
| Las rutas del bucket se acumulan porque quitar una foto no borra el objeto | `actualizar` lee las URLs previas y borra la diferencia. Sin eso el bucket crecería sin límite. |
| Una foto remota que desaparece rompe la miniatura | `ImagenMiniatura` gana el `errorBuilder` que le faltaba, con el mismo marcador que ya usa el visor. |
| El `limit` de `pickMultiImage` no lo respeta la plataforma o el usuario elige de más | La propia documentación de `image_picker` avisa que el límite "may be ignored". `anexarImagenes` recorta igual, así que el tope no depende del plugin; el `limit` solo mejora la experiencia donde sí funciona. |
| `limit: 0` al abrir el selector con el tope lleno | `ArgumentError` del propio plugin. Se evita por construcción: con tres imágenes el `InkWell` queda con `onTap: null`, así que `pickMultiImage` no se llama. |
| La normalización `[] → NULL` se olvida en algún camino de escritura y la columna rechaza la fila | Es un fallo ruidoso y temprano (error de escritura en el `PATCH` de la fila, no una corrupción), y la prueba 6 del repositorio lo ata. |
| El listado trae dos tablas hijas por fila y no hay filtro en SQL | Es el mismo costo que ya pagan los módulos 1 y 3. Con volumen de piloto es aceptable; si aparece N+1, se mide antes de optimizar. |
| `numeric` que vuelve como `int` rompe el mapeo de montos | Todo monto pasa por `(valor as num).toDouble()`; hay prueba de repositorio con montos redondos. |
| Zona horaria: `fecha_entrega` en UTC con `esPendienteVencido` comparando en local | `diaAZonaBaseIso`/`diaDeZonaBase` anclan las fechas de solo día en la zona compartida, y `esPendienteVencido` compara día contra día contra `ahoraEnZonaBase()`, no contra el reloj del dispositivo. Un trabajo no debe salir "Retrasado" el día anterior, ni el mismo día de su entrega. |
| Que un derivado se persista por error | Los getters no se tocan y el esquema no tiene dónde persistirlos. La única palanca es el mapa de escritura, y hay prueba de repositorio. |
| Un borrado de hijos que no pase deja duplicados | La unicidad de `posicion` lo convierte en error de escritura. En abonos no hay unicidad posible, así que ahí depende del `DELETE`; es el mismo riesgo de los otros dos módulos. |
| Cada recarga devuelve instancias nuevas y `FiltroLista` reconstruye las tarjetas | Ya es así en los módulos 1 y 3. Las pruebas usan la fuente en memoria, donde la identidad se conserva. |
| RLS demasiado permisivo | Mismo criterio del piloto, documentado y endurecible cuando exista Auth. |
| Copia de los helpers de mapeo por tercera vez | Documentado. Los tres módulos ya están en Supabase, así que extraer un `mapeo_comun.dart` es el refactor que sigue, con sus propias pruebas. |

## 13. Notas de implementación

- **Orden sugerido**: DDL y verificación por MCP → `manualidades_repository.dart` (interfaz + mock) → `manualidad_mapeo.dart` → `ruta_imagen.dart` → `manualidades_supabase_repository.dart` → `manualidades_screen.dart` → `historial_manualidades_screen.dart` → `nuevo_pedido_manualidad_screen.dart` → `main.dart` + `app_shell.dart` → widgets de imagen → pruebas → `README.md` y `AGENTS.md`.
- **Rama**: `spec-20-backend-supabase-manualidades`, siguiendo el patrón de SPEC 18 y 19.
- **Los widgets de imagen se cambian antes que la pantalla.** Si `ManualidadesScreen` ya lee de la red y devuelve URLs, los widgets tienen que saber pintarlas o el detalle muestra miniaturas rotas. El orden inverso compila igual y falla en pantalla.
- **`File` no puede tocar el build web.** Los `File(...)` viven únicamente en `*_io.dart`. El predicado `esRutaRemota` va en un archivo compartido sin `dart:io`, para que los stubs web también puedan usarlo.
- **La lógica del tope va en una función pura.** `anexarImagenes` es top-level en `ruta_imagen.dart` justamente para que `testWidgets` la pueda probar: `image_picker` es un platform channel y en una prueba no devuelve nada, así que probar el tope pulsando la zona no es posible. La alternativa —leer un archivo de `/proc` o el `cacheWidth` de la miniatura— probaría el síntoma, no la regla.
- **Probar la restricción de la base con un `insert` que debe fallar**: un `update` de la fila semilla con `imagenes = ARRAY['a','b','c','d']` tiene que dar error de `CHECK`, y otro con `imagenes = '{}'` también. Los dos casos negativos se prueban por MCP; el positivo (1, 2 y 3 elementos) se prueba en la app.
- **Al cambiar el tope hay que tocar tres cosas**: `maxImagenesManualidad`, el `BETWEEN 1 AND 3` del DDL y la línea 69 del README. El `CHECK` no puede leer la constante de Dart, así que la desincronización es posible y el README la documenta como el tercer lugar.
- **`uploadBinary` y `remove` van por el cliente de Storage**, no por PostgREST: eso significa que en las pruebas con `http.Client` falso hay que responder también esas rutas, o el repositorio se cuelga esperando.
- **Las pruebas de manualidades dependen de `mockManualidades` en vivo.** Por eso el mock no copia la lista: si copiara, el `tearDown` de los grupos `lista de manualidades` y `historial de manualidades` dejaría de ver los efectos de las escrituras.
- **`FiltroLista` compara por identidad.** Con la fuente en memoria, recargar no reconstruye las tarjetas; con la de red, sí. Ninguna prueba depende de eso porque todas usan la fuente en memoria.
- **Probar contra la base real, a mano y fuera de la suite**: `flutter test` con los dos `--dart-define` de las credenciales y `HttpOverrides.global = null` al principio del test, porque el binding de `flutter_test` sustituye `http` por un cliente que siempre responde 400. Ese camino, más un alta desde la UI con dos fotos, es lo que confirma que lo que se sube llega al bucket.
- **Verificación de políticas**: `set role anon;` en la misma llamada a `execute_sql` es la forma de probar que una escritura pasa por las políticas y no por un permiso de servicio. Para Storage, un `INSERT` en `storage.objects` con `bucket_id = 'manualidades'` bajo `anon`.
- **Si aparece un `TypeError` raro de PostgREST al mandar `imagenes`**, el primer sospechoso es el array. La alternativa es `jsonb`, que acepta el array JSON tal cual y es un `ALTER TABLE` de una línea; queda anotada en 4.5 como plan B.

## 14. Documentación a actualizar

- `README.md`: la tabla "Dónde viven los datos" pasa a decir que los tres módulos leen y escriben de verdad; la línea "De las directrices de backend falta … la carga de imágenes a Storage" se acorta porque Storage ya no falta (sigue faltando Auth, `pg_cron` y las **firmas** de las imágenes); y **la línea 69, "Opcionales: imágenes de referencia (varias, desde la galería o la cámara)", pasa a decir hasta tres**, porque es el tercer lugar donde vive el tope (ver 13) y hoy no dice ningún número. La sección 2 de Manualidades se revisa contra el código, que es el que manda.
- `AGENTS.md`: la tabla de estado (Manualidades pasa a Supabase), la lista de archivos de `lib/data/` (`manualidad_mapeo.dart`, `manualidades_repository.dart`, `manualidades_supabase_repository.dart`), la de `lib/widgets/` (`ruta_imagen.dart`), la sección de imágenes —que hoy dice "Nada se sube — Storage viene después" y deja de ser cierto, y que además no menciona el tope de tres—, el `que` de `LecturaFallida` con su tercer valor, el conteo de tests y el estado del filtro colapsable de la lista de pedidos, que es un tema abierto de SPEC 17 y no de este spec.
## Correcci�n
Este spec fue corregido por SPEC 21 para ajustar los tests de estado de red manualidades a un doble de repositorio sin HTTP/SupabaseClient y cubrir requisitos del repositorio de manualidades.

## Nota — SPEC 22 (2026-10-06)

La fila **El bucket es público y las fotos quedan expuestas** de §12 quedó cerrada: SPEC 22 privó el bucket y las fotos se sirven firmadas (`createSignedUrl`). El riesgo no debe leerse dos veces como abierto. La verificación está en SPEC 22 §8 y §9.
