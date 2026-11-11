# SPEC 27 — Conexión de la app a SQLite y sincronización con Supabase

**Estado:** Aprobado
**Fecha:** 2026-11-10
**Dependencias:** SPEC 26, SPEC 18, SPEC 19, SPEC 20
**Objetivo:** Cablear SQLite como fuente única de lectura y escritura (la app funciona sin internet) y añadir un motor de sincronización que, cuando hay red, sube los cambios pendientes a Supabase y baja los de otros dispositivos, resolviendo los conflictos por antigüedad con la columna `actualizado_en`.

## Alcance

### En alcance

- Cambiar `main.dart` para abrir SQLite y cablear los repositorios locales en `AppShell`; los repositorios Supabase quedan como destino del sincronizador.
- Sumar `connectivity_plus` para detectar la red.
- Añadir `actualizado_en` a los tres modelos padre (`PedidoProducto`, `Apartado`, `Manualidad`) y a sus tablas (SQLite + Supabase).
- Añadir la tabla `cambios_pendientes` (outbox) al esquema SQLite.
- Añadir un repositorio "local-first" (facade) por módulo que lee de SQLite y encola cada escritura.
- Añadir el `Sincronizador`: sube en orden, baja con last-write-wins, y se dispara al arrancar, tras cada escritura, al recuperar la red y con un temporizador periódico en primer plano.
- Añadir un aviso de "datos cambiados" en el `Sincronizador` para que las pantallas de lista se repinten cuando un pull trae novedades.
- Extender los repositorios Supabase para insertar con `id` explícito y mapear `actualizado_en`.
- Un indicador discreto en el shell: banner "Sin conexión" y contador de cambios pendientes.

### Fuera de alcance

- La gestión de usuarios (SPEC 23): sigue 100 % por red.
- La reescritura canónica de la ruta de imagen en SQLite tras el push y la limpieza de objetos huérfanos: se difiere a un spec futuro (el archivo sí se sube en el push vía el repo Supabase existente).
- Realtime/websockets/push: la bajada es por re-consulta completa, no streaming.
- Login totalmente offline: el login requiere red; el arranque sin red usa la sesión persistida.
- Merge por campo: la unidad de conflicto es el registro completo.
- Varios usuarios en el mismo dispositivo a la vez.

## Modelo de datos

**Columna nueva en los tres padres** (modelo, SQLite y Supabase):

- `actualizado_en` — `DateTime` en el modelo; TEXT ISO canónico en SQLite; `timestamptz` en Supabase. Se estampa con `ahoraEnZonaBase()` en cada alta/edición. No existe en los hijos: los hijos se reemplazan completos con el padre.

**Tabla de cola (solo SQLite):**

- `cambios_pendientes` — `id` INTEGER PK AUTOINCREMENT (orden de subida), `tipo` TEXT (`pedido`|`apartado`|`manualidad`), `registro_id` TEXT, `operacion` TEXT (`crear`|`actualizar`|`eliminar`), `payload` TEXT (JSON del modelo completo; NULL en `eliminar`), `actualizado_en` TEXT.

Convenciones:

- Toda escritura local escribe el registro en su tabla y deja (o reemplaza) su fila en `cambios_pendientes`, en la misma transacción.
- Un `eliminar` deja en la cola un `eliminar` con `payload` NULL y el `registro_id`; no hay borrado físico hasta que el push confirme (tombstone local).

## Plan de implementación

1. **Migración Supabase** — Añadir `actualizado_en timestamptz` (anulable, con default) a `pedidos_productos`, `apartados` y `manualidades`, sin romper filas existentes.
2. **Modelos** — Añadir `actualizadoEn` a los tres modelos padre (constructores, `copyWith` y mapeos ida/vuelta en `*_mapeo.dart`).
3. **Esquema SQLite v2** — Añadir `actualizado_en` a las tres tablas padre y crear `cambios_pendientes` en `base_datos_sqlite.dart`.
4. **Repositorios local-first (facades)** — `PedidosProductosLocalFirstRepository`, `ApartadosLocalFirstRepository` y `ManualidadesLocalFirstRepository`: leen delegando en el repo SQLite de SPEC 26, y en cada escritura encolan en `cambios_pendientes` y disparan el sincronizador.
5. **Repositorios Supabase** — Admitir `id` explícito en el alta (para que el id local coincida con el remoto) y mapear `actualizado_en` en lectura y escritura.
6. **Sincronizador** — `Sincronizador`: fase push (procesa `cambios_pendientes` en orden, remueve cada fila al confirmar) y fase pull (trae todo de Supabase y aplica last-write-wins por `actualizado_en`, sin pisar lo que sigue pendiente). Expone el estado (sin conexión, pendientes, sincronizando, última sincronización) y un contador `revision` que sube solo cuando el pull inserta, actualiza o borra algo, para que las listas se repinten.
7. **Disparadores** — Al arrancar, tras cada escritura, al recuperar la red (`connectivity_plus`) y con un `Timer.periodic` de 60 s activo solo en primer plano, con candado para no solapar dos sincronizaciones.
8. **Cableado** — En `main.dart`: abrir la base, construir repos SQLite + Supabase + facades, inyectar las facades en `AppShell` y arrancar el sincronizador.
9. **UX** — Banner "Sin conexión" y contador de cambios pendientes en el shell, alimentados por el estado del sincronizador.
10. **Pruebas** — Sync contra fakes (`http.Client` + base SQLite en memoria) y estados de la UI de sincronización.

## Criterios de aceptación

- [ ] En modo avión, con sesión persistida, la app abre y permite listar/alta/edición/eliminación sin error (todo contra SQLite).
- [ ] Cada escritura local deja una fila en `cambios_pendientes` y estampa `actualizado_en`.
- [ ] Al recuperar la red, el sincronizador sube los cambios en orden y los remueve del outbox.
- [ ] Un alta local sincronizada conserva el mismo `id` en Supabase que en SQLite.
- [ ] La bajada trae los registros de otros dispositivos y no sobrescribe un cambio local pendiente.
- [ ] Un registro editado en dos dispositivos queda con la versión de `actualizado_en` más reciente.
- [ ] El shell muestra "Sin conexión" y el número de cambios pendientes.
- [ ] Un dispositivo en primer plano y en línea ve los cambios de otros dispositivos en el siguiente ciclo del temporizador (60 s), sin tocar la app.
- [ ] La gestión de usuarios sigue funcionando por red sin cambios.
- [ ] Los 412 tests existentes y los nuevos de SPEC 26/27 pasan.

## Decisiones tomadas y descartadas

- **Tomada (por defecto, sin confirmación detallada):** lectura local-first. El usuario pidió continuar sin responder el cuestionario; estas opciones quedan como default y se pueden revisar.
- **Tomada:** last-write-wins por `actualizado_en` con el reloj canónico `ahoraEnZonaBase()`.
- **Tomada:** outbox único `cambios_pendientes`; borrados como tombstone local.
- **Tomada:** UX discreto (banner + contador), sin botón obligatorio.
- **Tomada:** login con red; arranque offline con sesión persistida.
- **Tomada:** `actualizado_en` vive en el modelo y en las tablas, estampado por el repositorio local (no por los formularios).
- **Tomada:** el push de un alta inserta con `id` explícito para que local y remoto compartan id.
- **Tomada:** sincronización periódica en primer plano: un `Timer.periodic` de 60 s (constante) que llama a la misma `sincronizar()` con candado para no solaparse, más un aviso de "datos cambiados" para repintar las listas. Cubre el caso de varios dispositivos en línea sin realtime.
- **Descartado:** híbrido remoto-first (dos fuentes de verdad), merge por campo, realtime, login offline, usuarios en SQLite y tombstones en el servidor.

## Riesgos identificados

- **Reloj entre dispositivos:** el last-write-wins asume relojes razonablemente sincronizados. Mitigación: se usa el reloj canónico; se acepta como compensación simple.
- **`id` explícito en el alta remota:** PostgREST acepta el id (el `gen_random_uuid()` es solo el default). Riesgo bajo; se verifica en pruebas.
- **Imágenes:** el push sube el archivo vía el repo Supabase, pero la ruta canónica no se reescribe en SQLite; una re-sincronización podría reintentar la subida. Se documenta y se limpia en un spec futuro.
- **Migración en producción:** la columna nueva es anulable con default para no romper filas existentes.
- **Borrado vs. edición entre dispositivos:** el last-write-wins compara el `actualizado_en` del borrado contra el del registro remoto; si gana el remoto, el borrado local se descarta.
