# SPEC 18 — Backend Supabase: Migración de Pedidos de Productos (Piloto)

> **Status:** Aprobado
> **Depends on:** 17-transicion-fluido
> **Date:** 2026-10-04
> **Objective:** Migrar únicamente el módulo **Pedidos de Productos** para leer/escribir desde Supabase, validando el esquema, el mapeo Dart ↔ Supabase y el uso de MCP, sin romper la suite de tests existente. Los módulos de Manualidades y Apartados seguirán usando mocks en memoria.

## 1. Alcance

### Incluye

- **Esquema de base de datos** en Supabase: tabla `pedidos_productos` y tabla hija `abonos_pedidos` (relación 1:N) para reemplazar `List<Abono>` embebido en el modelo.
- **Migración SQL (DDL)** para crear tablas, claves foráneas, índices, `CHECK` constraints, timestamps y trigger para `updated_at`.
- **Mapeo de modelo**: conversión bidireccional entre `PedidoProducto` + `Abono` (Dart) y filas en Supabase (snake_case).
- **Capa de datos**: abstracción + implementación para Supabase que sustituya el acceso directo a `mockPedidosProductos` en el módulo piloto.
- **Lógica derivada**: mantener `estadoEfectivo`, `estaPagado`, `saldo`, `topeAbono`, `esCerrado`, `esPendienteVencido`, `totalAbonado`, `totalPagado` como **getters derivados en Dart** (misma lógica actual). No se persisten estados derivados.
- **Fechas**: mapeo de `DateTime` (Dart) a `timestamptz` en PostgreSQL. `fechaCierre` sigue siendo nulo mientras el pedido está abierto (campo de auditoría).
- **Orden de abonos**: al leer, los abonos se devuelven ordenados por `fecha` ascendente y, en caso de empate, por `created_at` ascendente.

### Fuera de alcance (fase piloto)

- Migrar Manualidades o Apartados.
- Implementar Supabase Auth (se dejará para un SPEC posterior). `usuario_creador` permanece como `text` (tal como en mocks).
- Storage (imágenes). No aplica a este módulo.
- Edge Functions, cron, pg_cron.
- Endurecimiento de RLS (se habilitará RLS con políticas permisivas para desarrollo). Se documentará su endurecimiento en fases posteriores.
- Modificar los tests existentes. Se buscará mantener el comportamiento actual.

## 2. Esquema en Supabase

### 2.1 Tabla `pedidos_productos`

| Columna | Tipo | Nulable | Default | Notas |
|---|---|---|---|---|
| `id` | `uuid` (PK) | NO | `gen_random_uuid()` | Recomendación: UUID nativo. No se asume formato legible (`p001`). |
| `cliente` | `text` | NO | — | |
| `producto` | `text` | NO | — | |
| `fecha_solicitada` | `timestamptz` | NO | — | Coincide con `DateTime` (se conserva hora 00:00 tal como se usa). |
| `usuario_creador` | `text` | NO | — | Se mantiene como texto por ahora (coherente con mocks). Migrará a `uuid` (auth.users) en SPEC posterior. |
| `estado` | `text` | NO | — | Valores permitidos: `pendiente`, `retrasado`, `entregado`, `cancelado`. |
| `telefono` | `text` | SI | — | |
| `costo` | `numeric(10,2)` | SI | — | Evita precisión float para montos. |
| `anticipo` | `numeric(10,2)` | SI | — | |
| `nota` | `text` | SI | — | Coincide con `PedidoProducto.nota`. |
| `fecha_cierre` | `timestamptz` | SI | — | Campo de auditoría (solo en historial). |
| `created_at` | `timestamptz` | NO | `now()` | Auditoría. |
| `updated_at` | `timestamptz` | NO | `now()` | Actualizado por trigger. |

**Constraints:**
- `PRIMARY KEY (id)`
- `CHECK (estado IN ('pendiente','retrasado','entregado','cancelado'))`
- `CHECK (costo IS NULL OR costo >= 0)`
- `CHECK (anticipo IS NULL OR anticipo >= 0)`

**Índices:**
- `idx_pedidos_productos_estado` (`estado`)
- `idx_pedidos_productos_fecha_solicitada` (`fecha_solicitada`)
- `idx_pedidos_productos_fecha_cierre` (`fecha_cierre`) (útil para consultas de historial)
- `idx_pedidos_productos_cliente_producto` (`cliente`, `producto`) (soporte a búsqueda)

### 2.2 Tabla `abonos_pedidos`

| Columna | Tipo | Nulable | Default | Notas |
|---|---|---|---|---|
| `id` | `uuid` (PK) | NO | `gen_random_uuid()` | Nuevo (el modelo Dart no tiene id de abono). |
| `pedido_id` | `uuid` | NO | — | FK a `pedidos_productos.id`. |
| `fecha` | `timestamptz` | NO | — | |
| `monto` | `numeric(10,2)` | NO | — | |
| `created_at` | `timestamptz` | NO | `clock_timestamp()` | Auditoría (para desempate de orden). **`now()` no sirve**: es el inicio de la transacción, así que todos los abonos de un mismo `INSERT` múltiple salían con el mismo sello y el desempate no ordenaba. |

**Constraints:**
- `PRIMARY KEY (id)`
- `FOREIGN KEY (pedido_id) REFERENCES pedidos_productos(id) ON DELETE CASCADE`
- `CHECK (monto > 0)` (regla de negocio: un abono debe ser mayor a 0)

**Índices:**
- `idx_abonos_pedidos_pedido_id` (`pedido_id`)
- `idx_abonos_pedidos_fecha` (`fecha`)

### 2.3 Trigger `updated_at`

Función y trigger para mantener `updated_at` automáticamente:

```sql
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER update_pedidos_productos_updated_at
  BEFORE UPDATE ON pedidos_productos
  FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();
```

### 2.4 Row Level Security (RLS)

- Habilitar RLS en `pedidos_productos` y `abonos_pedidos`: `ALTER TABLE ... ENABLE ROW LEVEL SECURITY`.
- Políticas **permisivas para desarrollo** (piloto): permitir `SELECT/INSERT/UPDATE/DELETE` a roles con acceso al proyecto (p.ej. `anon`/servicio según configuración del proyecto Supabase). Esto evita bloquear el desarrollo mientras no existe Auth.
- **Nota:** Endurecer políticas cuando se incorpore Supabase Auth (SPEC posterior), restringiendo por `usuario_creador`/`auth.uid()` según corresponda.

## 3. Mapeo Dart ↔ Supabase

### PedidoProducto

| Campo Dart | Columna Supabase | Transformación |
|---|---|---|
| `id` (String) | `id` (uuid) | uuid → String (o mantener string). Se lee como `id` y se pasa como string al modelo. |
| `cliente` | `cliente` | text → String |
| `producto` | `producto` | text → String |
| `fechaSolicitada` | `fecha_solicitada` | `timestamptz` → `DateTime` (local/UTC coherente con app). |
| `usuarioCreador` | `usuario_creador` | text → String |
| `estado` (enum) | `estado` (text) | `EstadoPedido` ←→ valores `pendiente/retrasado/entregado/cancelado` |
| `telefono` | `telefono` | text? → String? |
| `costo` (double?) | `costo` (numeric) | `num`/`decimal` → `double?` (redondeo a centavos coherente con `redondearMonto`) |
| `anticipo` (double?) | `anticipo` (numeric) | numeric → `double?` |
| `nota` | `nota` | text? → String? |
| `abonos` (List<Abono>) | `abonos_pedidos` (join) | Mapeados por separado (ver abajo). Orden: `fecha` ASC, `created_at` ASC. |
| `fechaCierre` | `fecha_cierre` | `timestamptz?` → `DateTime?` |

### Abono

| Campo Dart | Columna Supabase | Transformación |
|---|---|---|
| `fecha` | `fecha` | `timestamptz` → `DateTime` |
| `monto` | `monto` | numeric → `double` |

**Importante:** `estadoEfectivo`, `estaPagado`, `saldo`, `saldoNegativo`, `topeAbono`, `esCerrado`, `esPendienteVencido`, `totalAbonado`, `totalPagado` **no se persisten**. Se calculan exclusivamente en getters del modelo Dart (misma lógica que hoy). Esto evita divergencia entre reglas de negocio y tests.

## 4. Capa de datos (Repositorio)

Para minimizar impacto en UI y mantener flexibilidad, se introduce una abstracción:

### 4.1 Interfaz

```dart
abstract class PedidosProductosRepository {
  Future<List<PedidoProducto>> listar({bool incluirCerrados = false});
  Future<PedidoProducto?> obtener(String id);
  Future<PedidoProducto> crear(PedidoProducto pedido);
  Future<PedidoProducto> actualizar(PedidoProducto pedido);
  Future<void> eliminar(String id);
  Stream<List<PedidoProducto>> listarStream({bool incluirCerrados = false});
}
```

Notas:
- `incluirCerrados` permite reutilizar lógica para listados vs historial (coherente con `esCerrado`).
- `listarStream` opcional para futuras reactividades, no bloqueante para UI actual basada en Future/setState.

### 4.2 Implementaciones

- **`PedidosProductosSupabaseRepository` (nueva):** fuente única de datos para el módulo piloto. Lee/escribe vía cliente Supabase (Dart). Al leer pedidos, carga sus abonos asociados (join o consulta anidada por `pedido_id`). Ordena abonos por `fecha ASC, created_at ASC`.
- **`PedidosProductosMockRepository` (existente/compatibilidad):** envuelve `mockPedidosProductos` (lista mutable global actual). No se elimina, pero **no se usa** en el módulo piloto tras este cambio.

### 4.3 Estrategia de reemplazo

- **Cambio directo en el módulo piloto.** `pedidos_productos_screen.dart` (y cualquier otro punto que lea `mockPedidosProductos` directamente) dejará de acceder a la lista mock global y usará `PedidosProductosRepository` (implementación Supabase).
- No se añade un flag de entorno temporal. El reemplazo es directo y aislado al módulo 1.
- Otros módulos (Manualidades, Apartados) **no** tocan esta abstracción ni su fuente de datos (continúan con mocks).

### 4.4 Consideraciones de escritura

- **Creación:** insertar fila en `pedidos_productos` (con UUID generado por BD o cliente; usar UUID nativo). Insertar abonos hijos si existen (transaccional cuando sea posible).
- **Actualización:** actualizar campos de `pedidos_productos`. Para abonos: estrategia simple y segura (piloto): eliminar abonos existentes del pedido y reinsertar la lista actual (coherente con `List<Abono>` inmutable del modelo y con casos de add/delete). Alternativa: diff, pero este enfoque reduce complejidad y evita órdenes inconsistentes.
- **Eliminación:** `ON DELETE CASCADE` borra abonos automáticamente.
- **Fechas:** preservar horas tal como vienen de Dart (`DateTime`). Usar `timestamptz` sin truncar a `date` (coherente con modelo y tests).

## 5. Migración SQL (DDL)

Crear migración nombrada, p.ej. `20261004120000_create_pedidos_productos.sql`, aplicable vía MCP.

**Contenido propuesto:**

```sql
-- Habilitar extensión para gen_random_uuid si no existe
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- Tabla pedidos_productos
CREATE TABLE IF NOT EXISTS pedidos_productos (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  cliente text NOT NULL,
  producto text NOT NULL,
  fecha_solicitada timestamptz NOT NULL,
  usuario_creador text NOT NULL,
  estado text NOT NULL,
  telefono text,
  costo numeric(10,2),
  anticipo numeric(10,2),
  nota text,
  fecha_cierre timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT pedidos_productos_estado_check
    CHECK (estado IN ('pendiente','retrasado','entregado','cancelado')),
  CONSTRAINT pedidos_productos_costo_nonneg_check
    CHECK (costo IS NULL OR costo >= 0),
  CONSTRAINT pedidos_productos_anticipo_nonneg_check
    CHECK (anticipo IS NULL OR anticipo >= 0)
);

-- Índices pedidos_productos
CREATE INDEX IF NOT EXISTS idx_pedidos_productos_estado
  ON pedidos_productos (estado);
CREATE INDEX IF NOT EXISTS idx_pedidos_productos_fecha_solicitada
  ON pedidos_productos (fecha_solicitada);
CREATE INDEX IF NOT EXISTS idx_pedidos_productos_fecha_cierre
  ON pedidos_productos (fecha_cierre);
CREATE INDEX IF NOT EXISTS idx_pedidos_productos_cliente_producto
  ON pedidos_productos (cliente, producto);

-- Tabla abonos_pedidos
CREATE TABLE IF NOT EXISTS abonos_pedidos (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  pedido_id uuid NOT NULL,
  fecha timestamptz NOT NULL,
  monto numeric(10,2) NOT NULL,
  -- clock_timestamp() y no now(): now() es el inicio de la transacción, así que
  -- los abonos de un mismo INSERT múltiple compartían sello y el desempate por
  -- created_at del orden (fecha ASC, created_at ASC) no ordenaba nada.
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  CONSTRAINT abonos_pedidos_pedido_id_fkey
    FOREIGN KEY (pedido_id) REFERENCES pedidos_productos(id) ON DELETE CASCADE,
  CONSTRAINT abonos_pedidos_monto_pos_check
    CHECK (monto > 0)
);

-- Índices abonos_pedidos
CREATE INDEX IF NOT EXISTS idx_abonos_pedidos_pedido_id
  ON abonos_pedidos (pedido_id);
CREATE INDEX IF NOT EXISTS idx_abonos_pedidos_fecha
  ON abonos_pedidos (fecha);

-- Función y trigger updated_at
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS update_pedidos_productos_updated_at
  ON pedidos_productos;
CREATE TRIGGER update_pedidos_productos_updated_at
  BEFORE UPDATE ON pedidos_productos
  FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- RLS
ALTER TABLE pedidos_productos ENABLE ROW LEVEL SECURITY;
ALTER TABLE abonos_pedidos ENABLE ROW LEVEL SECURITY;

-- Políticas permisivas para desarrollo (piloto)
DO $$
BEGIN
  -- pedidos_productos
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'pedidos_productos' AND policyname = 'pedidos_productos_select_all'
  ) THEN
    CREATE POLICY pedidos_productos_select_all
      ON pedidos_productos FOR SELECT
      USING (true);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'pedidos_productos' AND policyname = 'pedidos_productos_insert_all'
  ) THEN
    CREATE POLICY pedidos_productos_insert_all
      ON pedidos_productos FOR INSERT
      WITH CHECK (true);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'pedidos_productos' AND policyname = 'pedidos_productos_update_all'
  ) THEN
    CREATE POLICY pedidos_productos_update_all
      ON pedidos_productos FOR UPDATE
      USING (true) WITH CHECK (true);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'pedidos_productos' AND policyname = 'pedidos_productos_delete_all'
  ) THEN
    CREATE POLICY pedidos_productos_delete_all
      ON pedidos_productos FOR DELETE
      USING (true);
  END IF;

  -- abonos_pedidos
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'abonos_pedidos' AND policyname = 'abonos_pedidos_select_all'
  ) THEN
    CREATE POLICY abonos_pedidos_select_all
      ON abonos_pedidos FOR SELECT
      USING (true);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'abonos_pedidos' AND policyname = 'abonos_pedidos_insert_all'
  ) THEN
    CREATE POLICY abonos_pedidos_insert_all
      ON abonos_pedidos FOR INSERT
      WITH CHECK (true);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'abonos_pedidos' AND policyname = 'abonos_pedidos_update_all'
  ) THEN
    CREATE POLICY abonos_pedidos_update_all
      ON abonos_pedidos FOR UPDATE
      USING (true) WITH CHECK (true);
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE tablename = 'abonos_pedidos' AND policyname = 'abonos_pedidos_delete_all'
  ) THEN
    CREATE POLICY abonos_pedidos_delete_all
      ON abonos_pedidos FOR DELETE
      USING (true);
  END IF;
END $$;
```

**Aplicación:** usar `tools.supabase.apply_migration` con `name` (snake_case) y este `query`. Verificar con `tools.supabase.list_migrations` si es necesario.

## 6. Uso de MCP Supabase (referencia)

Se aprovecharán herramientas ya conectadas:

- `tools.supabase.apply_migration({ name, query })` — aplicar DDL anterior.
- `tools.supabase.list_migrations()` — confirmar estado de migraciones.
- `tools.supabase.get_project_url()` / `tools.supabase.get_publishable_keys()` — para configurar cliente Supabase en Flutter (fase de implementación). No forman parte de este spec.
- `tools.supabase.generate_typescript_types()` — referencia opcional (tipos). App es Dart.

## 7. Criterios de aceptación

- [ ] Existe migración SQL aplicada (vía `apply_migration`) que crea `pedidos_productos` y `abonos_pedidos` con PK/FK, checks, índices, trigger `updated_at`, RLS habilitado y políticas permisivas.
- [ ] Esquema coincide con modelo Dart (tipos, nullabilidad, campos requeridos).
- [ ] Mapping de lectura: filas + abonos anidados → `PedidoProducto` correcto. Abonos ordenados por `fecha ASC, created_at ASC`. Incluye `fechaCierre`, `nota`, `telefono`.
- [ ] Mapping de escritura: crear/actualizar pedidos y sus abonos funciona correctamente (estrategia delete+insert para abonos es coherente).
- [ ] Lógica derivada (`estadoEfectivo`, `estaPagado`, `saldo`, `topeAbono`, `esCerrado`, `esPendienteVencido`, `totalAbonado`, `totalPagado`) produce resultados idénticos a mocks (reglas inmutables).
- [ ] Módulo Pedidos de Productos lee/escribe desde Supabase. Acceso directo a `mockPedidosProductos` ha sido sustituido por repositorio en ese módulo.
- [ ] Otros módulos (Manualidades, Apartados) **no** resultan afectados por este cambio.
- [ ] Sin credenciales la app no arranca: `main()` lanza en vez de caer al mock. `tool\run.ps1` y `tool\build_apk.ps1` leen `.env` y exigen las dos.
- [ ] Una escritura en vuelo muestra el velo y bloquea toques (incluido el FAB, que el Scaffold pinta encima del `body`); una fallida avisa por snackbar y no dice "Pedido registrado".
- [ ] Una lectura fallida muestra el panel con Reintentar y deja de girar el indicador.
- [ ] `dart analyze` (lib + test) no reporta errores.
- [ ] `flutter test` mantiene el mismo estado de baseline (sin regresiones introducidas por el cambio de capa de datos).

## 8. Decisiones

- **UUID nativo** (`gen_random_uuid()`) para `id`. No se mantienen IDs legibles (`p001`) en BD. El mapeo a String en Dart es transparente.
- **Lógica derivada 100% en Dart.** No se persiste `estadoEfectivo`/`estaPagado`. Evita drift entre reglas y tests.
- **Abonos en tabla hija 1:N.** Normalizado. `ON DELETE CASCADE` al eliminar pedido.
- **Orden de abonos**: `fecha ASC, created_at ASC`. Garantiza orden estable (desempate por auditoría).
- **`numeric(10,2)`** en lugar de float. Más adecuado para montos.
- **RLS ON + políticas permisivas (piloto).** Seguridad por diseño, sin bloquear desarrollo. Endurecimiento post-Auth.
- **Reemplazo directo (sin flag).** Cambio aislado al módulo piloto para simplificar.
- **Estrategia delete+insert para abonos en updates.** Simple, segura y coherente con modelo inmutable.
- **Sin credenciales no hay app.** `main()` tira si falta `SUPABASE_URL` o `SUPABASE_PUBLISHABLE_KEY`; el mock queda solo como default de los widgets (lo que usan las pruebas), nunca como plan B de producción. La razón es que un fallback silencioso es indistinguible de "guardó bien": se pierde el trabajo escrito a mano y no hay forma de saberlo.
- **`clock_timestamp()` en `abonos_pedidos.created_at`.** Corrección sobre el DDL inicial (`now()`), que rompe el desempate del orden de abonos tal como está documentado arriba.
- **Toda ida a la red se ve o se reporta.** Escrituras: velo con `CircularProgressIndicator` + `AbsorbPointer` mientras vuela, y snackbar en `AppColors.alert` si falla, sin anunciar un alta que no se guardó. Lecturas: la pantalla no gira para siempre, muestra un panel con **Reintentar** y tira la lista vieja (tras una escritura fallida lo que se ve ya no es lo que hay en la base).

## 9. Riesgos y mitigaciones

| Riesgo | Mitigación |
|---|---|
| Divergencia futura moviendo lógica derivada a SQL | Documentado: lógica derivada permanece en dominio (Dart). |
| Precisión numérica (numeric → double) | Usar 2 decimales y `redondearMonto` existente. Tests usan doubles. |
| TZ/fechas (`timestamptz`) | Mantener coherencia con `DateTime`. No truncar a `date`. |
| RLS demasiado restrictivo en piloto | Políticas permisivas documentadas. Plan de endurecimiento con Auth. |
| Complejidad de diff de abonos | Estrategia delete+insert reduce complejidad en piloto. Reevaluar si crece volumen. |

## 10. Notas de implementación

- La lectura de pedido + abonos: preferir consulta con join o cargar abonos por `pedido_id` (ordenados). Evitar N+1 innecesario.
- Al mapear `numeric` desde Supabase, convertir a `double` cuidando redondeo (coincidir con `redondearMonto`).
- Preservar `fechaCierre` tal cual (audit field). No derivarlo.
- `usuario_creador` se mantiene `text` por ahora. Queda preparado para migrar a FK `auth.users(id)` en SPEC posterior de Auth.
- No se modifica `historial.dart` ni lógica de depuración en esta fase; el cambio es estrictamente de capa de datos del módulo 1.
- Las credenciales viajan como `--dart-define` (constantes de compilación, no hay runtime): `tool\leer_env.ps1` es el lector de `.env` compartido y `tool\run.ps1` la forma soportada de levantar la app. `flutter run` a secas no levanta nada.
- El historial lee por su cuenta y por eso también necesita su propio estado de error, pero no lleva velo: `_pedidos == null` ya cubre la lectura entera, purga incluida.
- El `select` del alta y el de la edición corren **antes** de escribir los abonos, así que la fila que vuelve trae los abonos viejos (o ninguno en un alta). Los hijos se toman siempre del modelo del formulario: si se tomaran de la fila, en una edición la base se quedaría con los abonos viejos mientras la pantalla muestra los nuevos, sin ningún errorVisible. `test/repositorio_supabase_test.dart` fija esa secuencia con un `http.Client` falso inyectado en el `SupabaseClient` (`SupabaseClient(url, llave, httpClient: …)`), así que se verifica lo que se **pide** a la base sin tocar la red.
- Cómo probar contra la base real desde una prueba (no es parte de la suite, se hace a mano y se borra): `flutter test` con `--dart-define` de las credenciales, y `HttpOverrides.global = null` al inicio del test, porque el binding de `flutter_test` sustituye http por un cliente que siempre responde 400. `Supabase.initialize` igual avisa de un `MissingPluginException` de `shared_preferences` (el almacenamiento del PKCE) que no molesta: el `http` ya funciona. Ese camino más el alta desde la UI sobre el emulador es lo que confirmó que lo que se escribe llega a la tabla.
