# SPEC 14 — Historial de Pedidos de Manualidades

> **Status:** Aprobado
> **Depends on:** SPEC 03 (Listado de Pedidos de Manualidades), SPEC 09 (Detalle de Manualidad), SPEC 12 (Pagado derivado), SPEC 13 (Historial de Pedidos de Productos)
> **Date:** 2026-09-29
> **Objective:** Los trabajos de manualidad cerrados como Entregado o Cancelado salen del listado principal y viven en una vista de Historial de solo lectura, con fecha de cierre, filtros y borrado definitivo a los 21 días, igual que el módulo 1 pero con la regla de los 21 días compartida.

## Por qué esta spec

SPEC 13 resolvió el historial solo para Pedidos de Productos y dejó escrito que Manualidades y Apartados lo copiarían en su propia spec. Esta es esa spec para el módulo 2.

El módulo 2 tiene dos diferencias que cambian el diseño respecto al piloto:

- **El listado principal hoy no excluye los cerrados.** `ManualidadesScreen._filtradas` filtra `mockManualidades` sin mirar `esCerrado`, así que `m004` (entregado) y `m006` (cancelado) siguen apareciendo entre los trabajos activos. El README dice que un trabajo entregado o cancelado "desaparece del listado principal y pasa al historial", así que cerrar un trabajo todavía no mueve nada: hay que hacerlo.
- **El costo es derivado y el estado Pagado también.** El costo sale de la suma de los productos y `pagado` nunca se guarda en `estado`, así que el historial no puede usar el `costo` de `PedidoProducto` ni su escalera de estados: tiene que leer `costoCalculado` y `estadoEfectivo`, y su detalle de solo lectura tiene que replicar los cuatro avisos del detalle editable, no los tres del módulo 1.

La regla de los 21 días sí es la misma del README para los tres módulos, y ya no conviene duplicarla: con el nombre que usa hoy (`diasEnHistorial` y `depurarHistorial`, ambos top-level) una segunda copia en `manualidad.dart` rompe `test/validaciones_test.dart`, que importa los dos modelos y llama los dos nombres sin prefijo. Por eso esta spec saca la regla a un archivo compartido y convierte la purga en una función genérica.

## Scope

**In:**

- `lib/models/historial.dart` (nuevo) — `diasEnHistorial`, `vencidoEnHistorial(DateTime? fechaCierre, DateTime ahora)` y `depurarHistorial<T>(List<T> registros, DateTime? Function(T) fechaCierreDe, {DateTime? ahora})`. La regla de 21 días y la purga dejan de vivir en `pedido_producto.dart` y pasan a estar aquí, una sola vez para todos los módulos.
- `lib/models/pedido_producto.dart` — se borran `diasEnHistorial`, el método de instancia `vencidoEnHistorial(DateTime)` y la función `depurarHistorial(List<PedidoProducto>)`. `fechaCierre` no se toca.
- `lib/models/manualidad.dart` — campo `DateTime? fechaCierre` (constructor y `copyWith` con el centinela `_sinCambio`).
- `lib/screens/manualidad_detalle_screen.dart` — `_confirmarCambioEstado` sella `fechaCierre: DateTime.now()` solo en las transiciones terminales (Entregado, Cancelado). Marcar como Completado no sella.
- `lib/screens/historial_manualidades_screen.dart` (nuevo) — `HistorialManualidadesScreen`: purga al abrir, buscador por cliente y producto, chips Todos/Entregado/Cancelado, rango por `fechaCierre`, lista ordenada por cierre descendente, estado vacío y navegación al detalle de solo lectura.
- `lib/screens/manualidad_historial_detalle_screen.dart` (nuevo) — `ManualidadHistorialDetalleScreen`: cabecera, resumen financiero, abonos y productos, todo de solo lectura.
- `lib/screens/manualidades_screen.dart` — `_filtradas` excluye `esCerrado`, y un `IconButton` (`Icons.history`, tooltip "Historial") en el `AppBar` que abre el historial.
- `lib/data/mock_manualidades.dart` — `fechaCierre` en `m004` y un cierre viejo nuevo (`m008`) para ejercitar la purga.
- `test/validaciones_test.dart` — el grupo `modelo` se adapta a la purga compartida y suma las pruebas de `fechaCierre` de `Manualidad`; dos grupos nuevos: `historial de manualidades` y `detalle del historial de manualidades`.
- `AGENTS.md` — actualizar el conteo de pruebas, la lista de getters de `PedidoProducto` y la descripción del módulo 2.

**Out of scope (for future specs):**

- Historial de Apartados. Su transición a historial es automática (Liquidado), no manual, así que su spec tiene que decidir otra cosa: dónde se sella la fecha de cierre si nadie marca nada.
- Persistencia real, Supabase, `pg_cron` y la auditoría `auth.uid()` / `created_at`.
- Reabrir, editar o eliminar un registro del historial; el README lo declara inmutable.
- Mostrar `fechaCierre` en el listado principal o en el detalle editable.
- Las imágenes de referencia en el detalle de solo lectura. El historial tiene que ser legible de un vistazo, y las fotos son lo primero que se puede dejar para cuando exista Storage.
- Contar en la card los días que faltan para la purga, o un botón "Purgar ahora".
- Un widget de historial, una card de productos, un badge o una pantalla compartida con el módulo 1. Solo se comparte la regla pura de los 21 días.
- Cambios en `EstadoManualidad`, en la escalera de `estadoEfectivo`, en las reglas de saldo, en `pagado` o en el switch "Pagado".
- Cambios en el listado principal de manualidades más allá de excluir los cerrados y abrir el historial: sus `FilterChip` teal, su estado vacío "Sin resultados" y su card se quedan como están.
- Cambios en `README.md`: ya documenta la vista de Historial y el borrado a los 21 días.
- Cambios en `lib/data/mock_pedidos_productos.dart`, `lib/data/mock_apartados.dart` y `historial_pedidos_screen.dart` más allá del ajuste mechanical de la llamada a la purga.

## Data model

```dart
// lib/models/historial.dart

/// Días que un registro cerrado permanece en el historial antes de la purga.
const int diasEnHistorial = 21;

/// `true` cuando pasaron más de [diasEnHistorial] días desde [fechaCierre].
/// Un cierre nulo nunca vence: es un dato incompleto, no una orden de borrado.
bool vencidoEnHistorial(DateTime? fechaCierre, DateTime ahora) {
  if (fechaCierre == null) return false;
  return ahora.isAfter(fechaCierre.add(const Duration(days: diasEnHistorial)));
}

/// Elimina de [registros] los que llevan más de [diasEnHistorial] días en el
/// historial. [fechaCierreDe] lee el sello de cada registro y [ahora] es
/// inyectable para las pruebas.
void depurarHistorial<T>(
  List<T> registros,
  DateTime? Function(T registro) fechaCierreDe, {
  DateTime? ahora,
}) {
  final momento = ahora ?? DateTime.now();
  registros.removeWhere((r) => vencidoEnHistorial(fechaCierreDe(r), momento));
}
```

```dart
// lib/models/manualidad.dart — el mismo campo que ya tiene PedidoProducto

class Manualidad {
  // ... campos sin cambios

  /// Sello de auditoría: cuándo pasó al historial. Nulo mientras el trabajo
  /// está abierto. No es editable ni se muestra fuera del historial.
  final DateTime? fechaCierre;

  const Manualidad({
    // ... parámetros sin cambios
    this.fechaCierre,
  });

  Manualidad copyWith({
    // ... parámetros sin cambios (fechaCierre usa _sinCambio)
    Object? fechaCierre = _sinCambio,
  });

  // `esCerrado` no cambia: sigue siendo estado == entregado | cancelado.
  // `Completado` no es terminal y `Pagado` es derivado: ninguno sella fecha.
  // `costoCalculado` y `estadoEfectivo` tampoco cambian.
}
```

```dart
// lib/screens/*.dart — la llamada en cada historial
depurarHistorial(mockPedidosProductos, (p) => p.fechaCierre);
depurarHistorial(mockManualidades, (m) => m.fechaCierre);
```

Convenciones:

- El helper es genérico en el elemento, no en la lista: cada modelo aporta su propio `fechaCierre` y la función no necesita saber de qué módulo viene el registro. Así el test la ejercita con `Manualidad` sin duplicar la regla, y `test/validaciones_test.dart` sigue llamando `depurarHistorial(...)` y `diasEnHistorial` sin prefijo.
- `vencidoEnHistorial` es top-level y recibe la fecha, no el registro: si fuera un método, dentro de la clase el nombre resolvería al miembro y la llamada se volvería recursión.
- `fechaCierre` usa el centinela `Object _sinCambio` en `copyWith`, como `anticipo` y `pagado`, porque es anulable y debe poder limpiarse.
- La purga es estrictamente posterior a `fechaCierre + 21 días`: el README dice "más de 21 días", así que el día 21 no se borra.
- Un cierre nulo es un dato incompleto, no una orden de borrado: se muestra en el historial y nunca se purga.
- El sello se pone con `DateTime.now()` en `_confirmarCambioEstado`, sobre la copia que el detalle guarda con "Guardar cambios". Salir sin guardar descarta el cierre, igual que cualquier otro cambio del detalle.
- `pedido_producto.dart` deja de importar la regla y se queda solo con el campo; el modelo no sabe nada de purgas, como los demás.

## Listado principal: los cerrados salen

`ManualidadesScreen._filtradas` suma `!m.esCerrado` a la condición, igual que hace `PedidosProductosScreen._filtrados`. Sin esto el historial no mueve nada: un trabajo entregado seguiría en el listado y además aparecería en el historial.

Los chips del listado principal se generan de `EstadoManualidad.values` y **no se tocan**: los chips Entregado y Cancelado quedan ahí, devolviendo una lista vacía. Es exactamente lo que ya hace el listado de pedidos, y el filtro útil vive en el historial, que tiene sus propios chips restringidos.

## Pantalla de historial

`HistorialManualidadesScreen` es un espejo de `ManualidadesScreen` con la fuente invertida, y a la vez un hermano de `HistorialPedidosScreen`:

- **Entrada:** `IconButton` en el `AppBar` de `ManualidadesScreen` (`Icons.history`, tooltip "Historial") que hace `Navigator.push` a `HistorialManualidadesScreen`. No se toca el Home.
- **Purga:** `initState` llama `depurarHistorial(mockManualidades, (m) => m.fechaCierre)` antes de leer la lista. Es el único punto de la regla de 21 días.
- **Fuente:** `mockManualidades.where((m) => m.esCerrado)`. El listado principal ya excluye los cerrados, así que cerrar un trabajo lo mueve sin mover datos.
- **Buscador:** por cliente y por producto, con el hint "Buscar por cliente o producto". El campo `producto` de una manualidad es el resumen derivado de sus productos, así que "Vaso" o "Vaso y 2 más" siguen encontrando el trabajo.
- **Chips:** `Todos`, `Entregado`, `Cancelado`, con `ChoiceChip` como en `HistorialPedidosScreen` — los otros cuatro estados no pueden existir en el historial. El listado principal conserva su `FilterChip` teal: son dos pantallas distintas.
- **Rango:** `showDateRangePicker` con el mismo bloque de fecha activa y su botón de limpiar, filtrando por `fechaCierre` (`DateUtils.dateOnly`), **no** por `fechaEntrega`. Un cierre nulo queda fuera del rango.
- **Orden:** `fechaCierre` descendente; los cierres nulos van al final.
- **Card:** el mismo contenido del listado de manualidades (cliente, resumen de productos, "Entrega: DD/MM/AAAA", "Registrado por") más una línea apagada "Cerrado el DD/MM/AAAA" con `formatearFecha`, o "Sin fecha de cierre" cuando es nulo. **Sin** chip de saldo: el listado de manualidades no lo tiene, y el saldo sí aparece completo en el detalle.
- **Estado vacío:** dos copies con el vocabulario del módulo: "Todavía no hay trabajos en el historial" / "Usa este espacio para revisar los trabajos cerrados", y "Ningún trabajo coincide con los filtros" / "Prueba con otro cliente, producto o estado." con el botón "Quitar filtros".
- **Navegación:** tocar una card abre `ManualidadHistorialDetalleScreen`. El historial no modifica registros, así que no hay reemplazo por `id` al volver.

## Detalle de solo lectura

`ManualidadHistorialDetalleScreen` es un `StatelessWidget` que replica la estructura visual del detalle editable sin `Form`, sin `ConfirmarSalida` y sin ningún control. Sus `_CabeceraCard`, `_ResumenFinancieroCard`, `_AbonosCard`, `_ProductosCard`, `_FilaResumen`, `_FilaAbono`, `_FilaProducto`, `_AvisoResumen` y `_EstadoBadge` son copias privadas de las del detalle editable, como decidieron SPEC 09, SPEC 11, SPEC 12 y SPEC 13.

- **AppBar:** "Detalle del historial" con el chip del estado terminal a la derecha.
- **Cabecera** (card blanca): cliente, `Manualidad.resumenProductos`, teléfono (o "Sin teléfono"), "Registrado por: `<creadoPor>`" y una línea apagada `m004 · Cerrado el DD/MM/AAAA`, o `m004 · Sin fecha de cierre`.
- **Resumen financiero** (card): los mismos rótulos y los cuatro avisos del detalle editable —costo derivado, anticipo, total abonado, saldo ("Saldo a favor del cliente" / "Estado de cuenta" / "Saldo pendiente"), "Hay más dinero pagado que el costo del pedido. Ajusta el costo, el anticipo o elimina abonos para cuadrarlo.", "El trabajo está pagado por completo.", "El trabajo no tiene costo definido, los abonos solo se acumulan." y "Marcaste este trabajo como pagado."—, todos de solo lectura.
- **Abonos** (card): título "Abonos (N)", una fila por abono con fecha y monto, ordenadas de la más reciente a la más antigua, estado vacío "Sin abonos registrados". **Sin** botón "Agregar abono" y **sin** íconos de eliminar.
- **Productos del trabajo** (card): título "Productos (N)" y una fila por producto con el mismo formato de la card del detalle editable (nombre en negrita, nota apagada, costo a la derecha o "Sin costo"). Es la diferencia de fondo con el historial de pedidos: en una manualidad el costo total no es un número guardado sino la suma de estos productos, así que sin ellos el resumen no se puede auditar. El costo derivado se lee en el resumen, no se repite aquí.
- Sin `_Form`, sin "Guardar cambios", sin los botones de estado, sin el switch "Pagado", sin imágenes y sin diálogo de descarte: `pageBack` cierra la pantalla sin preguntar nada.

## Implementation plan

1. Crear `lib/models/historial.dart`; en `pedido_producto.dart` borrar `diasEnHistorial`, `vencidoEnHistorial` y su `depurarHistorial`; ajustar la llamada de `historial_pedidos_screen.dart` y las 8 pruebas de `modelo` que los usaban. `dart analyze lib test` limpio y `flutter test` en verde: la regla no cambia, solo se mudó de archivo.
2. En `manualidad.dart`, agregar `fechaCierre` (constructor + `copyWith` con centinela). Grupo `modelo`: `copyWith` sella, conserva y limpia la fecha. Nada cambia todavía en la app.
3. En `manualidad_detalle_screen.dart`, `_confirmarCambioEstado` sella en Entregado y Cancelado y preserva el sello actual en Completado. Pruebas: marcar entregado, guardar y leer `fechaCierre`; marcar completado, guardar y confirmar que sigue nulo.
4. En `mock_manualidades.dart`, poner `fechaCierre` reciente en `m004` y agregar `m008`, cancelado con cierre de hace más de 21 días.
5. Crear `historial_manualidades_screen.dart` en solo lectura: purga en `initState`, lista de cerrados ordenada por cierre descendente, card con "Cerrado el", estados vacíos. La pantalla compila aunque todavía no se navegue a ella.
6. Agregar al historial el buscador, los chips Entregado/Cancelado y el rango por `fechaCierre`.
7. En `manualidades_screen.dart`, excluir `esCerrado` de `_filtradas` y agregar el `IconButton` de historial al `AppBar`.
8. Crear `manualidad_historial_detalle_screen.dart` y enlazarla desde la card del historial.
9. En `test/validaciones_test.dart`, grupos `historial de manualidades` (navegación desde el `AppBar`, el listado principal ya sin cerrados, `Completado` que sigue en el listado, la purga con un registro viejo insertado y restaurado, orden, buscador, chips, rango por fecha de cierre, ausencia de abiertos, estados vacíos) y `detalle del historial de manualidades` (cabecera, resumen, abonos, productos, los cuatro avisos y ausencia de controles).
10. Actualizar en `AGENTS.md` el conteo de pruebas, la lista de getters de `PedidoProducto` (queda `fechaCierre` y `vencidoEnHistorial` pasa a ser la función compartida) y la descripción del módulo 2.
11. Verificar con `dart analyze lib test` y `flutter test`, y aplicar `dart format` solo sobre los archivos tocados.

## Acceptance criteria

- [ ] `dart analyze lib test` no reporta errores y toda la suite de `flutter test` está en verde.
- [ ] `diasEnHistorial`, `vencidoEnHistorial` y `depurarHistorial` viven en `lib/models/historial.dart`, y `pedido_producto.dart` ya no los declara.
- [ ] La purga se sigue disparando al abrir el historial de pedidos y su comportamiento no cambió.
- [ ] `Manualidad` tiene `fechaCierre` y su `copyWith` puede setearla, conservarla y limpiarla.
- [ ] El listado principal y el detalle editable de manualidades no muestran la fecha de cierre.
- [ ] El listado principal de manualidades ya no muestra los trabajos entregados ni cancelados.
- [ ] Marcar Entregado o Cancelado en el detalle sella la fecha de cierre del día; marcar Completado no la sella.
- [ ] Guardar el detalle de un trabajo cerrado lo saca del listado principal.
- [ ] Marcar el estado y salir sin guardar descarta el cierre: el trabajo sigue en el listado principal.
- [ ] El botón "Historial" del `AppBar` del listado de manualidades abre `HistorialManualidadesScreen`.
- [ ] El historial lista los cerrados (Entregado y Cancelado) y ningún trabajo abierto ni `Completado`.
- [ ] El historial ordena por fecha de cierre descendente y deja al final los cierres nulos.
- [ ] La card muestra el resumen de productos, "Entrega: DD/MM/AAAA" y "Cerrado el DD/MM/AAAA", y, sin fecha, "Sin fecha de cierre".
- [ ] El buscador del historial filtra por cliente y por producto.
- [ ] Los chips del historial son Todos, Entregado y Cancelado, y filtran por estado.
- [ ] El rango de fechas del historial filtra por `fechaCierre` y no por `fechaEntrega`, y excluye los cierres nulos.
- [ ] Abrir el historial elimina los registros con más de 21 días de cierre y conserva los de 21 días o menos.
- [ ] Un cerrado con `fechaCierre` nulo se muestra y no se purga.
- [ ] El historial vacío o sin coincidencias muestra su copy y, con filtros, el botón "Quitar filtros".
- [ ] Tocar una card abre el detalle de solo lectura con cabecera, resumen financiero, abonos y productos.
- [ ] El detalle de solo lectura no tiene campos editables, ni "Agregar abono", ni eliminar abono, ni botones de estado, ni switch "Pagado", ni diálogo de descarte.
- [ ] El resumen del detalle de solo lectura replica los cuatro avisos del detalle editable, incluido "Marcaste este trabajo como pagado.".
- [ ] El conteo de pruebas y la descripción del módulo 2 en `AGENTS.md` quedan actualizados.

## Decisions

- **Sí:** extraer la regla de 21 días a `lib/models/historial.dart` con la purga genérica. El README define los 21 días para los tres módulos y los nombres top-level que usa el módulo 1 no se pueden duplicar en `manualidad.dart` sin romper el test que ya los llama. Una regla del producto, un solo lugar.
- **Sí:** `depurarHistorial` es genérica en el elemento y recibe `fechaCierreDe`. Es la línea mínima que comparten los dos módulos y evita inventar una interfaz o un mixin para dos implementaciones.
- **Sí:** `fechaCierre` como campo de auditoría, no derivado, con el centinela en `copyWith`. Mantiene el patrón de `anticipo`/`pagado` y permite limpiarlo.
- **Sí:** el sello se pone en `_confirmarCambioEstado` (sobre la copia), no en `_guardar`. La fecha es la del momento en que el usuario confirma la transición, y sale sin guardar la descarta, como cualquier edición del detalle.
- **Sí:** solo `Entregado` y `Cancelado` entran al historial, vía `esCerrado`. `Completado` es producción terminada, no un trabajo entregado: sigue en el listado con sus botones de estado. `Pagado` es derivado y nunca terminal.
- **Sí:** el listado principal pasa a excluir los cerrados. Sin esto el historial no mueve nada y el README queda incumplido.
- **Sí:** los chips del listado principal no se tocan, aunque Entregado y Cancelado queden vacíos. Es el mismo compromiso que ya hizo el listado de pedidos.
- **Sí:** `ChoiceChip` en el historial (como `HistorialPedidosScreen`) y `FilterChip` teal en el listado. Las dos vistas de un módulo se distinguen, y los dos historiales se parecen entre sí.
- **Sí:** el historial lee `mockManualidades` filtrando `esCerrado`. Una sola fuente de verdad; cerrar un trabajo lo mueve sin tocar datos.
- **Sí:** pantalla de detalle nueva y separada, con copias privadas de las cards. Reusar el detalle editable con un flag llenaría de condicionales un archivo de más de mil líneas y el README exige inmutabilidad.
- **Sí:** card de productos en el detalle de solo lectura. El costo de una manualidad es la suma de sus productos; sin la lista, el "Resumen financiero" no se puede auditar.
- **Sí:** pantalla de detalle nueva y sin `Form`. `Form.canPop` junto con `ConfirmarSalida` son lo único que hace transitable un detalle; sin `Form` el `pageBack` sale limpio y no hay copy de descarte que mantener.
- **Sí:** purgar cuando `ahora` es estrictamente posterior a `fechaCierre + 21 días`, y tratar un cierre nulo como dato incompleto que se muestra y no se purga.
- **Sí:** chips restringidos a Entregado y Cancelado, y orden por cierre descendente con los nulos al final. Es el orden natural de una vista de historial.
- **No:** las imágenes de referencia en el historial. El historial se lee de un vistazo; las fotos llegan cuando exista Storage.
- **No:** un chip de saldo en la card del historial. El listado de manualidades no lo tiene y el saldo ya está completo en el detalle; además el copy "Pagado por completo" del módulo 1 choca con el switch manual de la manualidad.
- **No:** mostrar `fechaCierre` en el listado o en el detalle editable. Solo existe para el historial.
- **No:** reabrir, editar o eliminar a mano. El README marca el historial como inmutable y la purga es la única salida.
- **No:** cambiar `EstadoManualidad`, `estadoEfectivo`, `pagado`, `estaPagado` o las reglas de saldo.
- **No:** tocar `confirmar_salida_test.dart`. El sello siempre viaja con un cambio de estado, que `hayCambios` ya detecta por `_manualidad.estado != _estadoInicial`.
- **No:** cambiar `README.md`, los mocks de pedidos y apartados, ni el resto del listado de manualidades.
- **No:** un contador de días restantes ni un botón "Purgar ahora". La purga es una regla de aseo, no una tarea del usuario.

## Risks

| Riesgo | Mitigación |
| --- | --- |
| La purga muta la lista global desde una pantalla y borra registros del mock que otros grupos de prueba usan | Los grupos `historial de manualidades` y `detalle del historial de manualidades` guardan y restauran `mockManualidades` completo en `setUp`/`tearDown`, no solo los `tmp-`. |
| `m004` tiene `fechaCierre` de septiembre de 2026 y dejará de estar en el historial a partir del 13 de octubre de 2026, igual que `p004` en el módulo 1 | Ninguna prueba del historial afirma sobre `m004`: los fixtures son registros `tmp-` con fechas relativas a `DateTime.now()`. El único registro del mock que usan es `m006`, cancelado y sin fecha, que nunca se purga. |
| Sacar los cerrados del listado principal cambia lo que ven las pruebas existentes de manualidades | Las pruebas de `lista de manualidades` y `detalle de manualidad` solo nombran `m001`, `m002`, `m003` y `m005`, ninguno cerrado. La suite en verde lo confirma en el paso 7. |
| `depurarHistorial` cambia de firma y la usan dos pantallas más el test | El cambio es de un solo argumento en dos lugares, y el paso 1 deja la suite en verde antes de tocar el módulo 2. |
| El copy de las cards del detalle de solo lectura se desincroniza del detalle editable | Es la decisión de no compartir entre pantallas; si el copy diverge, se corrige en la pantalla del historial y no afecta al detalle editable. |
| Borrar `PedidoProducto.vencidoEnHistorial` rompe algo que no encontramos | Solo lo usaban su propia `depurarHistorial` y las pruebas del grupo `modelo`; `dart analyze lib test` lo confirma en el paso 1. |

## What is **not** in this spec

- Historial de Apartados (y su transición automática a Liquidado, que todavía no tiene dónde sellar la fecha).
- Persistencia real, Supabase, `pg_cron` y la auditoría `auth.uid()` / `created_at`.
- Reabrir, editar o eliminar a mano un registro del historial.
- Mostrar la fecha de cierre en el listado principal o en el detalle editable.
- Las imágenes de referencia en el detalle de solo lectura.
- Contar los días restantes para la purga en la interfaz.
- Un widget de historial, una card de productos o un badge compartido con el módulo 1: solo se comparte la regla pura de los 21 días.
- Cambios en `EstadoManualidad`, en `estadoEfectivo`, en `pagado`, en las reglas de saldo o en el resto del listado de manualidades.
- Cambios en `README.md` y en los mocks de pedidos y apartados.

Cada uno de esos, si llega, va en su propia spec.
