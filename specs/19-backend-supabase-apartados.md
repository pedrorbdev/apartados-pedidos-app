# SPEC 19 — Backend Supabase: Migración de Apartados

> **Status:** Aprobado
> **Depends on:** 18-backend-supabase-pedidos-productos
> **Date:** 2026-10-04
> **Objective:** Migrar el módulo **Apartados** a Supabase, siguiendo el camino que ya abrió SPEC 18 en Pedidos de Productos y sin perder ninguna de las reglas del módulo: el saldo derivado que nunca es negativo, el estado íntegramente automático (`Apartado.estado`), el orden de los productos y los abonos, y la purga de 21 días del historial. El módulo de Manualidades sigue en memoria.

## 1. Alcance

### Incluye

- **Esquema de base de datos**: tablas `apartados`, `productos_apartados` y `abonos_apartados` (dos relaciones 1:N) para reemplazar los dos `List` embebidos del modelo.
- **Migración SQL (DDL)** con claves foráneas, `CHECK`, índices, `UNIQUE`, defaults de auditoría, trigger de `updated_at` y RLS con políticas permisivas.
- **Mapeo bidireccional** entre `Apartado` + `ProductoApartado` + `Abono` (Dart) y las filas (snake_case), incluida la lectura de las dos tablas hijas embebidas.
- **Capa de datos**: `ApartadosRepository` (interfaz) + `ApartadosSupabaseRepository` (red) + `ApartadosMockRepository` (memoria, sigue siendo el default de los widgets).
- **Pantallas en modo red**: `ApartadosScreen` y `HistorialApartadosScreen` con los estados de carga, error y escritura que ya definieron `LecturaFallida` e `IndicadorGuardado`.
- **Alta con id de la base**: `NuevoApartadoScreen` deja de inventar `A-0NN` y manda `id: ''`.
- **Pruebas**: un archivo nuevo para el repositorio contra un `http.Client` falso, y los cuatro estados de red del módulo, al lado de los del módulo 1.

### Fuera de alcance

- Migrar **Manualidades**. Sigue sobre `mockManualidades`.
- **Supabase Auth**: `usuario_creador` sigue siendo `text`, no `auth.uid()`.
- **`pg_cron`**, vistas de estado, columnas calculadas para "Retrasado". Los estados siguen derivándose en Dart.
- **Storage** (imágenes). No aplica a este módulo.
- Endurecer **RLS** más allá de las políticas permisivas del piloto.
- Cambiar `historial.dart`, los validadores, los modelos o los textos de las pantallas. El cambio es de capa de datos.
- Cambiar los tests existentes: la fuente en memoria se conserva con la misma forma para que sigan pasando sin tocarse.

## 2. Qué cambia respecto del módulo 1

SPEC 18 migró una tabla con una tabla hija. Apartados no es una copia: hay cinco diferencias y conviene tenerlas presentes antes de escribir una línea.

| | Módulo 1 (pedidos) | Apartados |
|---|---|---|
| Estado | Columna `estado` con 4 valores; `pagado` derivado | **No hay columna de estado.** `activo/retrasado/liquidado` sale entero de `Apartado.estado` |
| Totales | `saldo` sale de dos columnas (`costo`, `anticipo`) | `total` sale de **sumar una tabla hija**; `saldo` sale de `total - totalAbonado` |
| Hijos | 1 tabla (`abonos_pedidos`) | **2 tablas** (`productos_apartados`, `abonos_apartados`) |
| Listado | Filtro en SQL: `.inFilter('estado', …)` | **Sin filtro posible**: el `listar()` trae todo y cada pantalla filtra en Dart |
| Vencimiento | No existe | `vencimiento` **sí se guarda** (es editable; el alta solo lo precarga) |

Consecuencias concretas que este spec asume:

- **El listado no puede ser una consulta filtrada.** Como `total` y `saldo` necesitan los hijos, cualquier lectura trae los dos embebidos de todas las filas, y `esCerrado` se evalúa en Dart. Por eso la interfaz **no** lleva `incluirCerrados`: prometer un filtro que la base no puede hacer es peor que no prometerlo.
- **El historial puede seguir purgando.** La purga decide por `fechaCierre`, no por el estado derivado, así que necesita leer todas las filas —que es justo lo que `listar()` hace— y borrar las vencidas una por una. No depende del filtro que ya no existe.
- **El aviso de "más dinero pagado que su costo" no se replica.** `Apartado.saldo` es `max(0, total - totalAbonado)`: nunca es negativo, así que no hay caso que reportar en el alta.
- **El orden de los productos es dato, no un accidente del recorrido.** `posicion` es `NOT NULL` y única por apartado: sin ella, un `delete + insert` puede devolver los productos en otro orden, y la tarjeta, el detalle y `_productosDistintos` comparan por posición.

## 3. Esquema en Supabase

### 3.1 Tabla `apartados`

| Columna | Tipo | Nulable | Default | Notas |
|---|---|---|---|---|
| `id` | `uuid` (PK) | NO | `gen_random_uuid()` | Lo pone la base. El modelo lo ve como `String`. |
| `cliente` | `text` | NO | — | Búsqueda por texto. |
| `usuario_creador` | `text` | NO | — | Viene de `usuarioDemo`. Queda preparado para `auth.users(id)` en el SPEC de Auth. |
| `fecha_creacion` | `timestamptz` | NO | — | Auditoría. La manda el alta (`DateTime.now()`). |
| `vencimiento` | `timestamptz` | NO | — | **Editable** en el detalle. El alta lo precarga con `Apartado.vencimientoPorDefecto`, que sigue siendo Dart. |
| `telefono` | `text` | NO | `''` | En el modelo es `String` no anulable con default `''`: no hay caso "sin teléfono". |
| `fecha_cierre` | `timestamptz` | SI | — | Auditoría, nunca derivada. Lo escribe `_guardar` del detalle. |
| `created_at` | `timestamptz` | NO | `now()` | Auditoría. |
| `updated_at` | `timestamptz` | NO | `now()` | Lo mantiene el trigger. |

**Constraints:** `PRIMARY KEY (id)`. Ningún `CHECK` de estado, porque no hay columna de estado.

**Índices:**
- `idx_apartados_cliente` (`cliente`)
- `idx_apartados_vencimiento` (`vencimiento`)
- `idx_apartados_fecha_cierre` (`fecha_cierre`)
- `idx_apartados_fecha_creacion` (`fecha_creacion`)

Los cuatro son de apoyo a consultas y ordenamientos; el filtrado por texto sigue siendo un `contains` en Dart, así que el índice de `cliente` no acelera la búsqueda todavía. Se crea igual porque es el que necesita el historial y las consultas por cliente.

### 3.2 Tabla `productos_apartados`

| Columna | Tipo | Nulable | Default | Notas |
|---|---|---|---|---|
| `id` | `uuid` (PK) | NO | `gen_random_uuid()` | El modelo `ProductoApartado` no tiene id. |
| `apartado_id` | `uuid` | NO | — | FK a `apartados(id)` `ON DELETE CASCADE`. |
| `posicion` | `smallint` | NO | — | **Orden de la lista.** `0` es el primero. Único por apartado. |
| `nombre` | `text` | NO | — | |
| `costo` | `numeric(10,2)` | NO | — | A diferencia de `PedidoProducto.costo`, aquí no puede ser nulo: el modelo es `double`. |
| `nota` | `text` | NO | `''` | Texto libre del producto. |
| `created_at` | `timestamptz` | NO | `clock_timestamp()` | Auditoría. No se usa para ordenar: el orden lo fija `posicion`. |

**Constraints:**
- `PRIMARY KEY (id)`
- `FOREIGN KEY (apartado_id) REFERENCES apartados(id) ON DELETE CASCADE`
- `CHECK (costo >= 0)`
- `CHECK (posicion >= 0)`
- `UNIQUE (apartado_id, posicion)`

**Índices:** el `UNIQUE (apartado_id, posicion)` **ya es** un índice sobre `apartado_id`, así que no se agrega un `idx_productos_apartados_apartado_id` encima: sería redundante.

La unicidad no es decorativa. `actualizar` borra los hijos y reinserta; si el borrado no llegara a pasar (una política que lo niegue sin error, por ejemplo), la inserción chocaría contra el `UNIQUE` y la escritura fallaría visiblemente en vez de duplicar productos en silencio.

### 3.3 Tabla `abonos_apartados`

| Columna | Tipo | Nulable | Default | Notas |
|---|---|---|---|---|
| `id` | `uuid` (PK) | NO | `gen_random_uuid()` | El modelo `Abono` no tiene id. |
| `apartado_id` | `uuid` | NO | — | FK a `apartados(id)` `ON DELETE CASCADE`. |
| `fecha` | `timestamptz` | NO | — | |
| `monto` | `numeric(10,2)` | NO | — | |
| `created_at` | `timestamptz` | NO | `clock_timestamp()` | **`clock_timestamp()` y no `now()`**: `now()` es el inicio de la transacción, así que los abonos de un mismo `INSERT` múltiple salían con el mismo sello y el desempate del orden no ordenaba nada. Es el mismo arreglo que se aplicó en `abonos_pedidos`. |

**Constraints:**
- `PRIMARY KEY (id)`
- `FOREIGN KEY (apartado_id) REFERENCES apartados(id) ON DELETE CASCADE`
- `CHECK (monto > 0)`

**Índices:**
- `idx_abonos_apartados_apartado_id` (`apartado_id`) — lo necesita el `ON DELETE CASCADE` y el `delete` del `actualizar`.
- `idx_abonos_apartados_fecha` (`fecha`)

### 3.4 Trigger `updated_at`

Solo `apartados` lleva `updated_at`. Las dos tablas hijas no: sus filas se borran y se reinsertan, no se editan.

```sql
CREATE TRIGGER update_apartados_updated_at
  BEFORE UPDATE ON apartados
  FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();
```

La función `update_updated_at_column()` **ya existe** en el proyecto (la dejó SPEC 18). La migración la repite con `CREATE OR REPLACE` para ser autosuficiente y no depender del orden en que se apliquen.

### 3.5 Row Level Security (RLS)

Igual que en SPEC 18: RLS habilitado en las tres tablas y cuatro políticas permisivas por tabla (`SELECT`, `INSERT`, `UPDATE`, `DELETE` con `USING (true)` / `WITH CHECK (true)`), creadas de forma idempotente con `DO $$ … IF NOT EXISTS (SELECT 1 FROM pg_policies …)`. Se endurecen cuando exista Auth.

### 3.6 Lo que el esquema NO tiene, y por qué

- **Columna `estado`.** `Apartado.estado` deriva de `saldo <= 0` y del `vencimiento` vencido; `esCerrado` es `estado == liquidado`. Si la columna existiera, habría que mantenerla sincronizada con dos reglas que la app ya calcula, y cualquier escritura directa la desincronizaría.
- **Columna `total`.** Suma de `productos_apartados.costo`. El getter `Apartado.total` ya redondea a centavos (`redondearMonto`); una columna equivalente tendría el mismo redondeo pero en dos lugares.
- **Columna `saldo`.** Es `max(0, total - totalAbonado)`. Derivarla significa que puede volver a ser positiva (borrar un abono de un apartado liquidado), que es exactamente lo que pasa hoy.
- **`liquidado` / `retrasado` / `activo` como texto.** No hay `CHECK` que los admita porque no se persisten. El historial de apartados ya no lleva chips de estado por esto mismo.
- **Trigger de "Retrasado" o `pg_cron`.** Sigue siendo un SPEC posterior; `Apartado.estado` lo lee en el momento de pintar.

## 4. Mapeo Dart ↔ Supabase

### 4.1 `Apartado`

| Campo Dart | Columna | Transformación |
|---|---|---|
| `id` | `id` | `uuid` → `String` (se pasa tal cual). **No viaja al escribir**: en el alta lo pone `gen_random_uuid()`, en la edición va en el `WHERE`. |
| `cliente` | `cliente` | `text` → `String` |
| `creadoPor` | `usuario_creador` | `text` → `String` |
| `fechaCreacion` | `fecha_creacion` | `timestamptz` → `DateTime` local |
| `vencimiento` | `vencimiento` | `timestamptz` → `DateTime` local |
| `telefono` | `telefono` | `text` → `String` (nunca nulo) |
| `productos` | `productos_apartados` | Lista hija, orden `posicion ASC`. Ver 4.2. |
| `abonos` | `abonos_apartados` | Lista hija, orden `fecha ASC, created_at ASC`. Ver 4.3. |
| `fechaCierre` | `fecha_cierre` | `timestamptz?` → `DateTime?` |

**No se mapean** `total`, `totalAbonado`, `saldo`, `resumenProductos`, `estado`, `esCerrado`: son getters y siguen calculándose en Dart con la misma lógica, byte por byte.

### 4.2 `ProductoApartado`

| Campo Dart | Columna | Transformación |
|---|---|---|
| (la posición en la lista) | `posicion` | Índice 0-based de `apartado.productos`. |
| `nombre` | `nombre` | `text` → `String` |
| `costo` | `costo` | `num` → `double` con `Apartado.redondearMonto` |
| `nota` | `nota` | `text` → `String` |

### 4.3 `Abono`

| Campo Dart | Columna | Transformación |
|---|---|---|
| `fecha` | `fecha` | `timestamptz` → `DateTime` local |
| `monto` | `monto` | `num` → `double` con `Apartado.redondearMonto` |

### 4.4 Notas de mapeo

- **`numeric` no siempre vuelve como `double`.** Postgres serializa `numeric(10,2)` `2500.00` como JSON `2500`, y Dart lo decodifica como `int`. Todo monto pasa por `(valor as num).toDouble()` antes de redondear, o un `TypeError` aparece solo con montos redondos.
- **`timestamptz` llega con offset**; los sellos con hora (`fecha_cierre`) y los abonos pasan por `toLocal()`, pero las fechas de solo día —`fecha_creacion` y `vencimiento`— van por `diaDeZonaBase()` en lectura y `diaAZonaBaseIso()` en escritura (ver `lib/data/reloj.dart`): el día capturado viaja como la medianoche de la zona compartida y se lee de vuelta como la misma medianoche. Con `toLocal()` a secas, un apartado capturado en un dispositivo mal configurado podía salir `retrasado` el día equivocado.
- **El orden de los hijos lo pone la consulta, no Dart.** `List.sort` no es estable y `ProductoApartado` no tiene la clave que desempata. Por eso el `select` embebido viene con `.order(…, referencedTable: …)` para `posicion`, `fecha` y `created_at`.
- **`created_at` no se escribe.** Lo pone el default de la columna; es lo que permite que dos abonos de la misma fecha regresen en el orden en que se insertaron.
- **`id` no viaja en el alta.** El `select` del insert corre **antes** de escribir los hijos, así que la fila que vuelve no trae productos ni abonos (en una edición, trae los viejos). El `id` sí sale de la base y es el que necesitan las filas hijas; los hijos salen del modelo del formulario.

## 5. Capa de datos (repositorio)

### 5.1 Interfaz

```dart
abstract class ApartadosRepository {
  /// Todos los apartados, con sus productos y abonos. Sin filtros: `esCerrado`
  /// sale de `saldo <= 0`, y `saldo` sale de sumar las dos tablas hijas, así
  /// que la base no puede decidir cuáles son. Cada pantalla filtra en Dart
  /// (la lista con `!esCerrado`, el historial con `esCerrado`).
  Future<List<Apartado>> listar();

  /// El `id` de [apartado] se ignora: lo asigna la fuente.
  Future<Apartado> crear(Apartado apartado);

  /// Localiza por [Apartado.id] y reemplaza la fila, sus productos y sus abonos.
  Future<Apartado> actualizar(Apartado apartado);

  /// Productos y abonos caen por el `ON DELETE CASCADE`.
  Future<void> eliminar(String id);
}
```

Cuatro métodos, sin `obtener`, sin `listarStream` y sin `incluirCerrados`. Los tres que existen en `PedidosProductosRepository` no los usa nadie: se omiten a propósito en vez de copiarlos como código muerto. Si alguna vez hacen falta, la interfaz se agranda.

### 5.2 `ApartadosMockRepository`

Envuelve `mockApartados` **en vivo**, sin copiarla, para que las pruebas que leen esa lista global sigan viendo los efectos. Constructor `const`, sin estado. `listar()` devuelve `mockApartados.toList()`: la misma lista de objetos, en la misma identidad, para que `FiltroLista` no reconstruya las tarjetas cuando nada cambió.

`crear()` asigna el id como lo hace hoy —`A-0NN` a partir de `mockApartados.length + 1`— porque hay pruebas que lo verifican. La generación de ids vive acá, no en el formulario: en red el id lo pone `gen_random_uuid()`.

### 5.3 `ApartadosSupabaseRepository`

```dart
class ApartadosSupabaseRepository implements ApartadosRepository {
  const ApartadosSupabaseRepository({required this.cliente});

  final SupabaseClient cliente;

  static const String _apartados = 'apartados';
  static const String _productos = 'productos_apartados';
  static const String _abonos = 'abonos_apartados';

  @override
  Future<List<Apartado>> listar() async =>
      (await _consulta()).map(apartadoDesdeFila).toList();

  PostgrestTransformBuilder<PostgrestList> _consulta() => cliente
      .from(_apartados)
      .select(selectConHijos)
      .order('posicion', referencedTable: _productos, ascending: true)
      .order('fecha', referencedTable: _abonos, ascending: true)
      .order('created_at', referencedTable: _abonos, ascending: true);

  @override
  Future<Apartado> crear(Apartado apartado) async {
    final fila = await cliente
        .from(_apartados)
        .insert(filaDesdeApartado(apartado))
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
}
```

`_guardar` es donde se decide de dónde salen los hijos:

```dart
/// El `select` de arriba corrió **antes** de escribirlos, así que la fila
/// que vuelve trae los productos y abonos que ya había —en una edición, los
/// viejos— y en un alta no trae ninguno. Los hijos salen del modelo del
/// formulario: son los que se acaban de guardar. El `id` sale de la base.
Future<Apartado> _guardar(
  Apartado desdeLaFila,
  Apartado delFormulario,
) async {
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
```

Es `delete` + `insert`, no un diff, y por el mismo motivo que en el módulo 1: el modelo no puede saber cuál de dos productos iguales es el que quedó, así que cualquier diff tendría que deducirlo de un orden que la base no garantiza.

### 5.4 Mapeo en `apartado_mapeo.dart`

Archivo nuevo, con `apartadoDesdeFila`, `filaDesdeApartado`, `filasDesdeProductos`, `filasDesdeAbonos`, `productosDesdeFila`, `abonosDesdeFila`, `leerMonto`, `leerFecha` y `leerFechaOpcional`.

Los tres helpers de lectura se **copian** de `pedido_producto_mapeo.dart` en vez de importarse. Son tres líneas cada uno y no contienen nada de negocio: importarlos ataría el módulo 3 al archivo del módulo 1, y eso es peor que la duplicación. Si el módulo 2 migra también, ese es el momento de extraerlos a un archivo compartido.

`filasDesdeProductos` numera con el índice de la lista:

```dart
List<Map<String, dynamic>> filasDesdeProductos(Apartado apartado) => [
  for (var i = 0; i < apartado.productos.length; i++)
    {
      'apartado_id': apartado.id,
      'posicion': i,
      'nombre': apartado.productos[i].nombre,
      'costo': apartado.productos[i].costo,
      'nota': apartado.productos[i].nota,
    },
];
```

## 6. Cambios en las pantallas

### 6.1 `apartados_screen.dart`

Recibe `ApartadosRepository repositorio = const ApartadosMockRepository()` y deja de tocar `mockApartados`:

- `_apartados` (`List<Apartado>?`), `_error` (`Object?`) y `_guardando` (`bool`) con el mismo significado y el mismo comentario de SPEC 18 que en el módulo 1.
- `initState` llama a `_cargar()`, que nunca propaga la excepción: deja `_apartados = null` + `_error`, tirando la lista vieja.
- `_escribir(() => repositorio.crear(…))` y `_escribir(() => repositorio.actualizar(…))` reemplazan los `setState` sobre `mockApartados`. `_escribir` pone el velo, **siempre** recarga, y devuelve el registro guardado o `null`.
- El `body` pasa a ser un `Stack` con `IndicadorGuardado` encima; el `LecturaFallida` lleva `que: 'los apartados'`.
- El FAB se deshabilita mientras escribe (`onPressed: _guardando ? null : …`), porque el `Scaffold` lo pinta **encima** del `body` y el `AbsorbPointer` del velo no lo alcanza.
- "Apartado registrado para X" solo se muestra si `_escribir` devolvió un registro.
- La acción de historial de la `AppBar` pasa `repositorio: widget.repositorio` a `HistorialApartadosScreen`.
- **El filtro no cambia**: `_calcularFiltrados` sigue descartando los cerrados con `!apartado.esCerrado`, ahora sobre `_apartados`. Es el filtro que se mudó de la base a la pantalla.

Lo que se va: el `setState(() => mockApartados.add(apartado))` del FAB y el `indexWhere` + reemplazo por id de `_abrirDetalle`. En red, recargar es lo que vale: con su uuid y con los hijos que le armó la base.

### 6.2 `historial_apartados_screen.dart`

- Igual de constructor parametrizado, con default en memoria.
- `_cargar()` **reemplaza** el `depurarHistorial(mockApartados, (a) => a.fechaCierre)` del `initState`: pide todo con `listar()`, separa con `vencidoEnHistorial` y borra los caducados uno por uno con `eliminar(id)`. Es el mismo criterio y la misma función del módulo 1, así que el texto de `historial.dart` sigue siendo el que manda.
- Gana `_apartados` + `_error` y el panel `LecturaFallida`. No lleva velo: su indicador cubre la lectura entera, purga incluida.
- El orden (por `fechaCierre` descendente, nulos al final) y los filtros quedan como están.

`depurarHistorial` no se borra de `historial.dart`: Manualidades y el historial de Manualidades siguen usándola.

### 6.3 `nuevo_apartado_screen.dart`

- `id: 'A-0${…}'` → `id: ''`, como en `nuevo_pedido_producto_screen.dart`.
- Se va el `import '../data/mock_apartados.dart'`: el formulario ya no sabe de ids de la fuente en memoria.

### 6.4 `estado_supabase.dart` (widget compartido)

`LecturaFallida` suma un parámetro `que`, con default `'los pedidos'`, y el texto pasa a ser `'No se pudieron leer $que'`. El módulo 1 y sus pruebas siguen diciendo exactamente lo mismo sin tocar una línea de su pantalla.

### 6.5 `main.dart` y `app_shell.dart`

`MainApp` suma `apartados` (mismo patrón que `repositorio`), `main()` construye `ApartadosSupabaseRepository(cliente: clienteSupabase!)` y `AppShell` lo recibe y lo pasa a `ApartadosScreen`. El default del shell sigue siendo la fuente en memoria, para que se pueda construir suelto.

`main()` **sigue tirando** si faltan las credenciales. No hay fallback en memoria: un fallback silencioso es indistinguible de "guardó bien".

### 6.6 Lo que no cambia

`ApartadoDetalleScreen`, `ApartadoHistorialDetalleScreen`, `NuevoApartadoScreen` (salvo el id), `ProductoApartadoScreen`, `HistorialApartadosScreen`'s filtros, los modelos, los validadores, `historial.dart` y los textos. El detalle y el historial devuelven o muestran el modelo tal cual; seguir leyendo la lista global era lo único que tocaba.

## 7. Migración SQL (DDL)

Migración llamada `create_apartados`, aplicada con `tools.supabase.apply_migration`.

```sql
-- gen_random_uuid (la extensión pgcrypto ya está; el IF NOT EXISTS es por si acaso)
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ---------------------------------------------------------------- apartados
CREATE TABLE IF NOT EXISTS apartados (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  cliente text NOT NULL,
  usuario_creador text NOT NULL,
  fecha_creacion timestamptz NOT NULL,
  vencimiento timestamptz NOT NULL,
  telefono text NOT NULL DEFAULT '',
  fecha_cierre timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_apartados_cliente
  ON apartados (cliente);
CREATE INDEX IF NOT EXISTS idx_apartados_vencimiento
  ON apartados (vencimiento);
CREATE INDEX IF NOT EXISTS idx_apartados_fecha_cierre
  ON apartados (fecha_cierre);
CREATE INDEX IF NOT EXISTS idx_apartados_fecha_creacion
  ON apartados (fecha_creacion);

-- -------------------------------------------------------- productos_apartados
CREATE TABLE IF NOT EXISTS productos_apartados (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  apartado_id uuid NOT NULL,
  posicion smallint NOT NULL,
  nombre text NOT NULL,
  costo numeric(10,2) NOT NULL,
  nota text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  CONSTRAINT productos_apartados_apartado_id_fkey
    FOREIGN KEY (apartado_id) REFERENCES apartados(id) ON DELETE CASCADE,
  CONSTRAINT productos_apartados_costo_nonneg_check
    CHECK (costo >= 0),
  CONSTRAINT productos_apartados_posicion_nonneg_check
    CHECK (posicion >= 0),
  -- El orden de los productos es dato: la tarjeta, el resumen y el detalle
  -- los leen por posición. Además, si el borrado del `actualizar` no llegara
  -- a pasar, el choque con esta restricción vuelve visible el fallo en vez
  -- de duplicar productos en silencio.
  CONSTRAINT productos_apartados_posicion_unico
    UNIQUE (apartado_id, posicion)
);
-- El UNIQUE (apartado_id, posicion) ya indexa apartado_id: no se agrega otro.

-- ----------------------------------------------------------- abonos_apartados
CREATE TABLE IF NOT EXISTS abonos_apartados (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  apartado_id uuid NOT NULL,
  fecha timestamptz NOT NULL,
  monto numeric(10,2) NOT NULL,
  -- clock_timestamp() y no now(): now() es el inicio de la transacción, así que
  -- los abonos de un mismo INSERT múltiple comparten sello y el desempate por
  -- created_at del orden (fecha ASC, created_at ASC) no ordena nada.
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  CONSTRAINT abonos_apartados_apartado_id_fkey
    FOREIGN KEY (apartado_id) REFERENCES apartados(id) ON DELETE CASCADE,
  CONSTRAINT abonos_apartados_monto_pos_check
    CHECK (monto > 0)
);

CREATE INDEX IF NOT EXISTS idx_abonos_apartados_apartado_id
  ON abonos_apartados (apartado_id);
CREATE INDEX IF NOT EXISTS idx_abonos_apartados_fecha
  ON abonos_apartados (fecha);

-- ------------------------------------------------------------------ updated_at
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS update_apartados_updated_at ON apartados;
CREATE TRIGGER update_apartados_updated_at
  BEFORE UPDATE ON apartados
  FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- ------------------------------------------------------------------------ RLS
ALTER TABLE apartados ENABLE ROW LEVEL SECURITY;
ALTER TABLE productos_apartados ENABLE ROW LEVEL SECURITY;
ALTER TABLE abonos_apartados ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  -- apartados
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'apartados' AND policyname = 'apartados_select_all'
  ) THEN
    CREATE POLICY apartados_select_all
      ON apartados FOR SELECT
      USING (true);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'apartados' AND policyname = 'apartados_insert_all'
  ) THEN
    CREATE POLICY apartados_insert_all
      ON apartados FOR INSERT
      WITH CHECK (true);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'apartados' AND policyname = 'apartados_update_all'
  ) THEN
    CREATE POLICY apartados_update_all
      ON apartados FOR UPDATE
      USING (true) WITH CHECK (true);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'apartados' AND policyname = 'apartados_delete_all'
  ) THEN
    CREATE POLICY apartados_delete_all
      ON apartados FOR DELETE
      USING (true);
  END IF;

  -- productos_apartados
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'productos_apartados' AND policyname = 'productos_apartados_select_all'
  ) THEN
    CREATE POLICY productos_apartados_select_all
      ON productos_apartados FOR SELECT
      USING (true);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'productos_apartados' AND policyname = 'productos_apartados_insert_all'
  ) THEN
    CREATE POLICY productos_apartados_insert_all
      ON productos_apartados FOR INSERT
      WITH CHECK (true);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'productos_apartados' AND policyname = 'productos_apartados_update_all'
  ) THEN
    CREATE POLICY productos_apartados_update_all
      ON productos_apartados FOR UPDATE
      USING (true) WITH CHECK (true);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'productos_apartados' AND policyname = 'productos_apartados_delete_all'
  ) THEN
    CREATE POLICY productos_apartados_delete_all
      ON productos_apartados FOR DELETE
      USING (true);
  END IF;

  -- abonos_apartados
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'abonos_apartados' AND policyname = 'abonos_apartados_select_all'
  ) THEN
    CREATE POLICY abonos_apartados_select_all
      ON abonos_apartados FOR SELECT
      USING (true);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'abonos_apartados' AND policyname = 'abonos_apartados_insert_all'
  ) THEN
    CREATE POLICY abonos_apartados_insert_all
      ON abonos_apartados FOR INSERT
      WITH CHECK (true);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'abonos_apartados' AND policyname = 'abonos_apartados_update_all'
  ) THEN
    CREATE POLICY abonos_apartados_update_all
      ON abonos_apartados FOR UPDATE
      USING (true) WITH CHECK (true);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'abonos_apartados' AND policyname = 'abonos_apartados_delete_all'
  ) THEN
    CREATE POLICY abonos_apartados_delete_all
      ON abonos_apartados FOR DELETE
      USING (true);
  END IF;
END $$;
```

## 8. Uso de MCP Supabase

- `tools.supabase.apply_migration({ name: 'create_apartados', query })` — aplicar el DDL.
- `tools.supabase.list_migrations()` — confirmar que quedó registrada.
- `tools.supabase.execute_sql({ query })` — verificar las tres tablas, las políticas y, si hace falta, probar el `INSERT`/`DELETE` con `set role anon` para demostrar que las políticas dejan pasar la escritura.

## 9. Pruebas

La suite está en **348 tests: 341 pasan y 7 fallan** antes de tocar nada (los 7 son de la cabecera filtrable y de fluidity, no de este módulo). Este spec suma 7 tests y no reescribe ninguno de los existentes.

### 9.1 `test/repositorio_apartados_supabase_test.dart` (nuevo, 3 tests)

Mismo esqueleto que `repositorio_supabase_test.dart`: un `http.Client` falso inyectado en `SupabaseClient(url, llave, httpClient: …)` que registra método, ruta y cuerpo, así que se verifica **lo que se le pide a la base** sin tocar la red. El cliente falso tiene que responder el `Accept: application/vnd.pgrst.object+json` que manda `.single()`, con un objeto y no con una lista.

1. **El alta manda los productos y los abonos del modelo**, no los de la fila devuelta: el `POST` a `productos_apartados` lleva `posicion` 0 y 1 con los costos del formulario, y las filas de `abonos_apartados` llevan el `apartado_id` que volvió de la base.
2. **La edición borra y reinserta las dos tablas hijas**: un `DELETE` por tabla antes de los `POST`.
3. **Sin productos ni abonos no hay inserción** en las tablas hijas: solo el `POST` a `apartados`.

### 9.2 `test/estado_supabase_test.dart` (+4 tests)

Una `_FuenteControlada` de apartados —una implementación de `ApartadosRepository` que se puede hacer esperar y tirar, igual que la del módulo 1— y los cuatro estados que ya están cubiertos para Pedidos de Productos:

1. Lectura fallida en el listado → panel con **Reintentar**, sin indicador girando para siempre; el reintento vuelve a pedir la lista.
2. Lectura fallida en el historial → lo mismo, con su propio mensaje.
3. Escritura en vuelo → el velo tapa la pantalla y **el FAB queda deshabilitado** (`onPressed == null`), porque el `Scaffold` lo pinta encima del velo.
4. Escritura fallida → snackbar en `AppColors.alert` y **nada de "Apartado registrado para X"**.

El texto del panel se verifica con el parámetro nuevo: "No se pudieron leer los apartados".

## 10. Criterios de aceptación

- [ ] Migración `create_apartados` aplicada: tres tablas, PK/FK con `ON DELETE CASCADE`, `CHECK` de `costo >= 0` y `monto > 0`, `UNIQUE (apartado_id, posicion)`, índices, trigger `updated_at` en `apartados` y RLS con políticas permisivas.
- [ ] El esquema coincide con el modelo Dart: `telefono` y `nota` no anulables, `costo` de producto no anulable, `fecha_cierre` anulable.
- [ ] No hay columna `estado`, ni `total`, ni `saldo`, ni `liquidado`/`retrasado`/`activo` guardados: `Apartado.estado`, `total`, `totalAbonado`, `saldo`, `esCerrado` y `resumenProductos` siguen siendo getters con la misma salida que hoy.
- [ ] Lectura: filas + `productos_apartados` + `abonos_apartados` → `Apartado` correcto, con productos en orden `posicion` y abonos en orden `fecha ASC, created_at ASC`, y `fechaCierre` incluido.
- [ ] Escritura: `crear` y `actualizar` persisten la fila y los dos conjuntos de hijos del modelo del formulario; sin hijos no hay inserción.
- [ ] `vencimiento` se persiste y es editable en el detalle; el alta lo precarga con `Apartado.vencimientoPorDefecto`.
- [ ] `fecha_cierre` se escribe cuando `_guardar` del detalle liquida el saldo, y un apartado ya liquidado no se re-fecha al guardar de nuevo.
- [ ] El módulo Apartados lee y escribe desde Supabase; `apartados_screen.dart` y `historial_apartados_screen.dart` ya no tocan `mockApartados`.
- [ ] El historial sigue purgando a los 21 días de `fechaCierre`, ahora borrando por `eliminar`, con el mismo criterio de `historial.dart`.
- [ ] El listado sigue mostrando solo los no liquidados y el historial solo los liquidados, sin cambiar de chips ni de textos.
- [ ] Una escritura en vuelo muestra el velo y bloquea toques, incluido el FAB; una fallida avisa por snackbar y no anuncia un alta que no se guardó.
- [ ] Una lectura fallida muestra el panel con **Reintentar** en ambos módulos, con el texto de cada uno ("los pedidos" / "los apartados").
- [ ] Sin credenciales la app no arranca: `main()` lanza. `tool\run.ps1` sigue siendo la forma soportada de levantarla.
- [ ] Manualidades no se ve afectado: sigue sobre `mockManualidades` y sus pruebas pasan sin cambios.
- [ ] `dart analyze lib test` sin errores.
- [ ] `flutter test` queda en **355 tests: 348 pasan y fallan los mismos 7 de antes**. Ninguno de los 7 falla por una razón nueva.

## 11. Decisiones

- **`ApartadosRepository` de cuatro métodos, sin `incluirCerrados`.** No hay columna de estado, así que la base no puede filtrar la lista principal. Se filtra en Dart, que es donde ya se filtraba. Una firma con un parámetro que no se puede cumplir sería una promesa falsa.
- **Sin `obtener` ni `listarStream`.** Existen en el módulo 1 y no los usa nadie. Copiar código muerto no es consistencia.
- **Productos en tabla hija con `posicion`**, no `jsonb`. El orden de la lista es un dato del dominio y una restricción única lo defiende; además deja la puerta abierta a consultar o editar un producto suelto más adelante, como se hizo con los abonos.
- **`posicion` con `UNIQUE (apartado_id, posicion)`.** Convierte un borrado fallido en un error visible en vez de productos duplicados en silencio.
- **Dos tablas hijas, no una con un discriminante.** Son cosas distintas (se editan en pantallas distintas, tienen reglas distintas) y ya hay dos pantallas de child record en el módulo.
- **`costo` y `monto` en `numeric(10,2)`, redondeados con `Apartado.redondearMonto`.** Sin floats para dinero; el mismo redondeo que ya usa el modelo.
- **El `id` lo pone la base.** El alta manda `id: ''`; el `A-0NN` queda en el repositorio en memoria, que es el único lugar donde tiene sentido.
- **El filtro `!esCerrado` se queda en la lista.** No es una mudanza: estaba en Dart y sigue ahí. Lo que cambia es de dónde vienen los datos.
- **Copia de los tres helpers de lectura** de `pedido_producto_mapeo.dart` en vez de importarlos: acoplar el módulo 3 al archivo del módulo 1 es peor que duplicar tres líneas sin lógica de negocio.
- **Ningún texto de la app nombra al backend.** El panel dice "No se pudieron leer los apartados", no el nombre del proveedor. El detalle de la excepción se manda a `debugPrint`, nunca a pantalla.
- **Sin credenciales no hay app.** `main()` tira; el mock queda solo como default de los widgets, que es lo que usan las pruebas.

## 12. Riesgos y mitigaciones

| Riesgo | Mitigación |
|---|---|
| El listado trae dos tablas hijas por fila y no hay filtro en SQL | Es el mismo costo que ya paga el módulo 1 con `abonos_pedidos`, y con volumen de piloto es aceptable. Si aparece N+1 o volumen grande, se mide antes de optimizar. |
| Que un derivado se persista por error y se desincronice | Los getters no se tocan y el esquema no tiene dónde persistirlos. La única palanca es cuidar qué columnas van en el mapa de escritura, y hay prueba de repositorio sobre eso. |
| `numeric` que vuelve como `int` rompe el mapeo de montos | Todo monto pasa por `(valor as num).toDouble()`; hay prueba de repositorio con montos redondos. |
| Zona horaria: `vencimiento` en UTC con `Apartado.estado` comparando en local | Las fechas de solo día se anclan con `diaAZonaBaseIso`/`diaDeZonaBase` y la comparación es día contra día contra `ahoraEnZonaBase()`, así el resultado no depende del reloj del dispositivo. Un apartado no debe salir "Retrasado" el día que le toca. |
| Orden de productos que se pierde en el `delete + insert` | `posicion` explícita, `UNIQUE` por apartado y `.order('posicion', referencedTable: …)` en la consulta. |
| Un borrado de hijos que no pase deja duplicados | La unicidad de `posicion` lo convierte en error de escritura. En abonos no hay unicidad posible (misma fecha y monto pueden repetirse), así que ahí depende del `DELETE`; es el mismo riesgo que ya tiene el módulo 1. |
| Cada recarga devuelve instancias nuevas y `FiltroLista` reconstruye las tarjetas | Ya es así con la fuente de red del módulo 1. Las pruebas usan la fuente en memoria, donde la identidad se conserva. No se mitiga acá. |
| RLS demasiado permisivo | Es el mismo criterio del piloto, documentado y endurecible cuando exista Auth. |
| Dos módulos escribiendo con nombres de columnas distintos (`usuarioCreador` vs `creadoPor` mapean al mismo `usuario_creador`) | Las tablas son distintas, así que no hay colisión. La convención de nombres de columna queda documentada acá. |

## 13. Notas de implementación

- **Orden sugerido**: DDL y verificación por MCP → `apartados_repository.dart` (interfaz + mock) → `apartado_mapeo.dart` → `apartados_supabase_repository.dart` → `estado_supabase.dart` (el parámetro `que`) → `apartados_screen.dart` → `historial_apartados_screen.dart` → `nuevo_apartado_screen.dart` → `main.dart` + `app_shell.dart` → pruebas → `README.md` y `AGENTS.md`.
- **Rama**: `spec-19-backend-supabase-apartados`, siguiendo el patrón de SPEC 18.
- **Las pruebas de apartados dependen de `mockApartados` en vivo.** Por eso el mock no copia la lista: si copiara, el `setUp`/`tearDown` de los grupos `lista de apartados` y `historial de apartados` dejarían de ver los efectos de las escrituras.
- **`FiltroLista` compara por identidad.** Con la fuente en memoria, recargar no reconstruye las tarjetas; con la de red, sí. Ninguna prueba depende de eso porque todas usan la fuente en memoria.
- **El `.select()` del insert y el del update corren antes de escribir los hijos.** Por eso `_guardar` combina la fila (que trae el `id` y los campos escalares) con los hijos del formulario. Tomar los hijos de la fila dejaría la base con los viejos y la pantalla mostrando los nuevos, sin ningún error visible.
- **Probar contra la base real, a mano y fuera de la suite**: `flutter test` con los dos `--dart-define` de las credenciales y `HttpOverrides.global = null` al principio del test, porque el binding de `flutter_test` sustituye `http` por un cliente que siempre responde 400. El `MissingPluginException` de `shared_preferences` que avisa `Supabase.initialize` no molesta. Ese camino, más un alta desde la UI, es lo que confirma que lo que se escribe llega a la tabla.
- **Verificación de políticas**: `set role anon;` en la misma llamada a `execute_sql` es la forma de probar que una escritura pasa por las políticas y no por un permiso de servicio.

## 14. Documentación a actualizar

- `README.md`: la tabla "Dónde viven los datos" pasa a decir que Apartados también lee y escribe de verdad, y Manualidades queda como la fase siguiente.
- `AGENTS.md`: la tabla de estado, la lista de archivos de `lib/data/` (`apartado_mapeo.dart`, `apartados_repository.dart`, `apartados_supabase_repository.dart`), la nota de que `LecturaFallida` lleva un parámetro `que`, y el conteo de tests.