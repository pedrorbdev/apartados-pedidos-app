# SPEC 13 — Historial de Pedidos de Productos (piloto)

> **Status:** Aprobado
> **Depends on:** SPEC 02 (Listado de Pedidos de Productos), SPEC 05 (Nuevo Pedido de Producto), SPEC 06 (Detalle del Pedido), SPEC 07 (Abonos y Saldo)
> **Date:** 2026-09-29
> **Objective:** Los pedidos de productos cerrados como Entregado o Cancelado salen del listado principal y viven en una vista de Historial de solo lectura, con fecha de cierre, filtros y borrado definitivo a los 21 días, como piloto reutilizable en los otros dos módulos.

## Por qué esta spec

El README exige tres cosas del historial que hoy no existen: los registros cerrados pasan a una vista de Historial, esa vista es de solo lectura, y un proceso borra definitivamente lo que lleve más de 21 días. Sin backend no hay `pg_cron`, así que el piloto resuelve la regla en el cliente con un helper puro y la ejecuta al abrir la vista.

Se hace **solo para Pedidos de Productos** por ser el módulo más completo. La spec fija el patrón (campo de auditoría, purga inyectable, vista de solo lectura) para que Manualidades y Apartados lo copien en su propia spec cuando les toque; no se crea ningún widget compartido.

## Scope

**In:**

- `lib/models/pedido_producto.dart` — campo `DateTime? fechaCierre` (constructor y `copyWith` con el centinela `_sinCambio`), la constante `diasEnHistorial`, el getter `vencidoEnHistorial(DateTime ahora)` y la función `depurarHistorial(List<PedidoProducto>, {DateTime? ahora})`.
- `lib/screens/pedido_producto_detalle_screen.dart` — `_confirmarCambioEstado` sella `fechaCierre: DateTime.now()` en la copia al confirmar Entregado o Cancelado.
- `lib/screens/historial_pedidos_screen.dart` (nuevo) — `HistorialPedidosScreen`: purga al abrir, buscador, chips Entregado/Cancelado, rango por `fechaCierre`, lista ordenada por cierre descendente, estado vacío y navegación al detalle de solo lectura.
- `lib/screens/pedido_producto_historial_detalle_screen.dart` (nuevo) — `PedidoProductoHistorialDetalleScreen`: cabecera, resumen financiero y abonos, todo de solo lectura.
- `lib/screens/pedidos_productos_screen.dart` — un `IconButton` (`Icons.history`, tooltip "Historial") en el `AppBar` que abre el historial.
- `lib/data/mock_pedidos_productos.dart` — `fechaCierre` en `p004` y `p008`, y un cierre nuevo con fecha de más de 21 días (`p011`) para ejercitar la purga.
- `test/validaciones_test.dart` — pruebas puras de `fechaCierre` y de `depurarHistorial` en el grupo `modelo`, y dos grupos nuevos: `lista de historial` y `detalle del historial`.
- `AGENTS.md` — actualizar el conteo de pruebas y mencionar el historial del módulo 1.

**Out of scope (for future specs):**

- Historial de Manualidades y de Apartados. Cada uno lo decide en su propia spec.
- Persistencia real, Supabase, `pg_cron` y la auditoría `auth.uid()` / `created_at`.
- Reabrir, editar o eliminar un registro del historial; el README lo declara inmutable.
- Mostrar `fechaCierre` en el listado principal o en el detalle editable.
- Contar en la card los días que faltan para la purga.
- Un widget de historial, una tarjeta de abonos o un badge compartido entre módulos.
- Cambios en `EstadoPedido`, en la escalera de `estadoEfectivo` o en las reglas de saldo.
- Cambios en `README.md`: ya documenta la vista de Historial y el borrado a los 21 días.
- Cambios en `lib/data/mock_manualidades.dart` y `lib/data/mock_apartados.dart`.

## Data model

```dart
// lib/models/pedido_producto.dart

const int diasEnHistorial = 21;

class PedidoProducto {
  // ... campos sin cambios

  /// Sello de auditoría: cuándo pasó al historial. Nulo mientras el pedido
  /// está abierto. No es editable ni se muestra fuera del historial.
  final DateTime? fechaCierre;

  const PedidoProducto({
    // ... parámetros sin cambios
    this.fechaCierre,
  });

  PedidoProducto copyWith({
    // ... parámetros sin cambios (fechaCierre usa _sinCambio)
    Object? fechaCierre = _sinCambio,
  });

  // `esCerrado` no cambia: sigue siendo estado == entregado | cancelado.
  // `fechaCierre` no decide el estado, solo su permanencia.

  /// `true` cuando pasaron más de [diasEnHistorial] días desde el cierre.
  /// Un cierre nulo nunca vence.
  bool vencidoEnHistorial(DateTime ahora) {
    final cierre = fechaCierre;
    if (cierre == null) return false;
    return ahora.isAfter(cierre.add(const Duration(days: diasEnHistorial)));
  }
}

/// Elimina de [registros] los cerrados que llevan más de 21 días en el
/// historial. [ahora] es inyectable para las pruebas.
void depurarHistorial(List<PedidoProducto> registros, {DateTime? ahora}) {
  final momento = ahora ?? DateTime.now();
  registros.removeWhere((p) => p.vencidoEnHistorial(momento));
}
```

Convenciones:

- `fechaCierre` usa el centinela `Object _sinCambio` en `copyWith`, como `anticipo` y `nota`, porque es anulable y debe poder limpiarse.
- El sello se pone con `DateTime.now()` en `_confirmarCambioEstado`, sobre la copia que el detalle guarda con "Guardar cambios". Salir sin guardar descarta el cierre, igual que cualquier otro cambio del detalle.
- La purga es estrictamente posterior a `fechaCierre + 21 días`: el README dice "más de 21 días", así que el día 21 no se borra.
- Un cierre nulo es un dato incompleto, no una orden de borrado: se muestra en el historial y nunca se purga.
- `diasEnHistorial` y `depurarHistorial` viven junto al modelo que operan; no se crea una capa de servicios nueva.

## Pantalla de historial

`HistorialPedidosScreen` es un espejo de `PedidosProductosScreen` con las diferencias del módulo:

- **Entrada:** `IconButton` en el `AppBar` de `PedidosProductosScreen` (`Icons.history`, tooltip "Historial") que hace `Navigator.push` a `HistorialPedidosScreen`. No se toca el Home.
- **Purga:** `initState` llama `depurarHistorial(mockPedidosProductos)` antes de leer la lista. Es el único punto de la regla de 21 días.
- **Fuente:** `mockPedidosProductos.where((p) => p.esCerrado)`. El listado principal ya excluye los cerrados, así que cerrar un pedido lo mueve sin mover datos.
- **Filtros:** buscador por cliente/producto, chips `Todos`, `Entregado`, `Cancelado` (los otros tres estados no pueden aparecer) y rango de fechas con `showDateRangePicker`, con el mismo bloque de fecha activa y su botón de limpiar.
- **Rango:** filtra por `fechaCierre` (`DateUtils.dateOnly`), no por `fechaSolicitada`.
- **Orden:** `fechaCierre` descendente; los cierres nulos van al final.
- **Card:** el mismo contenido del listado (cliente, producto, "Registrado por", chip de estado y saldo) más una línea "Cerrado el DD/MM/AAAA" con `formatearFecha`, o "Sin fecha de cierre" cuando es nulo.
- **Estado vacío:** dos copies, como el listado: "Todavía no hay pedidos en el historial" / "Usa este espacio para revisar los pedidos cerrados", y "Ningún pedido coincide con los filtros" con el botón "Quitar filtros".
- **Navegación:** tocar una card abre `PedidoProductoHistorialDetalleScreen`. El historial no modifica registros, así que no hay reemplazo por `id` al volver.

## Detalle de solo lectura

`PedidoProductoHistorialDetalleScreen` reutiliza la estructura visual del detalle editable pero sin `Form`, sin `ConfirmarSalida` y sin ningún control:

- **AppBar:** "Detalle del historial" con el chip del estado terminal a la derecha.
- **Cabecera** (card blanca): cliente, producto, teléfono (o "Sin teléfono"), "Registrado por: `<usuarioCreador>`" y una línea apagada `p004 · Cerrado el DD/MM/AAAA`, o `p004 · Sin fecha de cierre`.
- **Resumen financiero** (card): los mismos rótulos y avisos del detalle editable —costo, anticipo, total abonado, saldo, "Saldo a favor del cliente", "El pedido está pagado por completo.", "El pedido no tiene costo definido, los abonos solo se acumulan."—, todos de solo lectura.
- **Abonos** (card): título "Abonos (N)", una fila por abono con fecha y monto, ordenadas de la más reciente a la más antigua, estado vacío "Sin abonos registrados". **Sin** botón "Agregar abono" y **sin** íconos de eliminar.
- No hay `_EstadoBadge`, `_ResumenFinancieroCard` ni `_FilaAbono` compartidos: se copian como widgets privados de la pantalla nueva, igual que decidieron SPEC 09, SPEC 11 y SPEC 12.

## Implementation plan

1. En `lib/models/pedido_producto.dart`, agregar `fechaCierre` (constructor + `copyWith` con centinela), `diasEnHistorial`, `vencidoEnHistorial` y `depurarHistorial`. `dart analyze lib` limpio y la app igual: todavía nadie setea la fecha.
2. En `test/validaciones_test.dart`, grupo `modelo`: `copyWith` setea, conserva y limpia `fechaCierre`; la purga borra a más de 21 días, conserva exactamente 21, conserva los más nuevos, conserva los abiertos y conserva los de cierre nulo. `flutter test` en verde fija el contrato antes de tocar pantallas.
3. En `pedido_producto_detalle_screen.dart`, `_confirmarCambioEstado` pasa `fechaCierre: DateTime.now()` en el `copyWith` del estado. Prueba manual: marcar Entregado, guardar y ver que el pedido sale del listado.
4. En `lib/data/mock_pedidos_productos.dart`, poner `fechaCierre` reciente a `p004` y `p008` y agregar `p011`, cancelado con cierre de más de 21 días.
5. Crear `historial_pedidos_screen.dart` en solo lectura: purga en `initState`, lista de cerrados ordenada por cierre descendente, card con "Cerrado el" y estado vacío. La pantalla compila aunque todavía no se navegue a ella.
6. Agregar al historial el buscador, los chips Entregado/Cancelado y el rango por `fechaCierre`.
7. En `pedidos_productos_screen.dart`, agregar el `IconButton` de historial al `AppBar` y empujar la pantalla.
8. Crear `pedido_producto_historial_detalle_screen.dart` y enlazarla desde la card del historial.
9. En `test/validaciones_test.dart`, grupos `lista de historial` (incluye la navegación desde el `AppBar`, la purga con un registro viejo insertado y restaurado, el rango por fecha de cierre y la ausencia de abiertos) y `detalle del historial` (contenido, avisos y ausencia de controles).
10. Actualizar en `AGENTS.md` el conteo de pruebas y la descripción del módulo 1.
11. Verificar con `dart analyze lib test` y `flutter test`, y aplicar `dart format` solo sobre los archivos tocados.

## Acceptance criteria

- [ ] `dart analyze lib test` no reporta errores y toda la suite de `flutter test` está en verde.
- [ ] `PedidoProducto` tiene `fechaCierre` y su `copyWith` puede setearla, conservarla y limpiarla.
- [ ] El listado principal y el detalle editable no muestran la fecha de cierre.
- [ ] Marcar Entregado o Cancelado en el detalle sella la fecha de cierre del día.
- [ ] Guardar el detalle de un pedido cerrado lo saca del listado principal.
- [ ] Marcar el estado y salir sin guardar descarta el cierre: el pedido sigue en el listado principal.
- [ ] El botón "Historial" del `AppBar` del listado abre `HistorialPedidosScreen`.
- [ ] El historial lista los cerrados (Entregado y Cancelado) y ningún pedido abierto.
- [ ] El historial ordena por fecha de cierre descendente y deja al final los cierres nulos.
- [ ] La card muestra "Cerrado el DD/MM/AAAA" y, sin fecha, "Sin fecha de cierre".
- [ ] El buscador del historial filtra por cliente y producto.
- [ ] Los chips del historial son Todos, Entregado y Cancelado, y filtran por estado.
- [ ] El rango de fechas del historial filtra por `fechaCierre` y no por `fechaSolicitada`.
- [ ] Abrir el historial elimina los registros con más de 21 días de cierre y conserva los de 21 días o menos.
- [ ] Un cerrado con `fechaCierre` nulo se muestra y no se purga.
- [ ] El historial vacío o sin coincidencias muestra su copy y, con filtros, el botón "Quitar filtros".
- [ ] Tocar una card abre el detalle de solo lectura con cabecera, resumen financiero y abonos.
- [ ] El detalle de solo lectura no tiene campos editables, ni "Agregar abono", ni eliminar abono, ni botones de estado, ni diálogo de descarte.
- [ ] El resumen del detalle de solo lectura replica los avisos del detalle editable (saldo a favor, pagado por completo, sin costo definido).
- [ ] El conteo de pruebas y la descripción del módulo 1 en `AGENTS.md` quedan actualizados.

## Decisions

- **Sí:** `fechaCierre` como campo de auditoría, no derivado. Es lo único que dice cuándo entró al historial y lo que hace calculable el borrado a los 21 días.
- **Sí:** el sello se pone en `_confirmarCambioEstado` (sobre la copia), no en `_guardar`. La fecha es la del momento en que el usuario confirma la transición, y viaja con el resto de los cambios; salir sin guardar la descarta, como cualquier edición del detalle.
- **Sí:** el historial lee `mockPedidosProductos` filtrando `esCerrado`. Una sola fuente de verdad; el listado principal ya excluye los cerrados, así que cerrar un pedido lo mueve sin tocar datos.
- **Sí:** pantalla de detalle nueva y separada. Reusar el detalle editable con un flag llenaría de condicionales un archivo grande y el README exige inmutabilidad.
- **Sí:** purga en `initState` con helper puro con `ahora` inyectable. Sin backend no hay `cron`; el único punto de entrada del historial es el lugar natural, y la inyección permite probar el borde sin depender del reloj.
- **Sí:** `fechaCierre` nulable con centinela en `copyWith`. Mantiene el patrón de `anticipo`/`nota` y permite limpiarla.
- **Sí:** purgar cuando `ahora` es estrictamente posterior a `fechaCierre + 21 días`. El README dice "más de 21 días"; el día 21 no se borra.
- **Sí:** un cierre nulo se muestra y no se purga. Un dato incompleto no es una orden de borrado, y ocultarlo lo volvería invisible para siempre.
- **Sí:** chips restringidos a Entregado y Cancelado. Los otros tres estados no pueden existir en el historial.
- **Sí:** orden por cierre descendente, con los nulos al final. Es el orden natural de una vista de historial.
- **Sí:** el piloto es específico del módulo 1, sin widget ni helper compartido con manualidades o apartados. Mismo criterio que SPEC 09, SPEC 11 y SPEC 12; cada módulo decidirá su mecanismo cuando llegue.
- **Sí:** la purga es silenciosa y la card no muestra cuenta regresiva. El borrado es una regla de aseo, no una tarea del usuario.
- **No:** mostrar `fechaCierre` en el listado o en el detalle editable. Solo existe para el historial.
- **No:** reabrir, editar o eliminar a mano. El README marca el historial como inmutable y la purga es la única salida.
- **No:** cambiar `EstadoPedido`, `estadoEfectivo` o las reglas de saldo.
- **No:** tocar el Home, `mock_manualidades.dart` o `mock_apartados.dart`.
- **No:** un botón "Purgar ahora" ni un contador de días restantes.
- **No:** cambios en `README.md`: ya documenta la vista y el borrado a los 21 días.

## Risks

| Riesgo | Mitigación |
| --- | --- |
| El registro viejo del mock se borra la primera vez que se abre el historial | Es el comportamiento buscado. Los grupos de prueba que tocan el mock guardan y restauran la lista en `setUp`/`tearDown`, como ya hacen los otros. |
| El detalle sella la fecha pero la persiste solo al guardar | Es el flujo actual del detalle y `ConfirmarSalida` ya avisa del descarte; el cierre viaja con el resto de los cambios. |
| `DateTime.now()` no es inyectable en la pantalla | El borde de 21 días se prueba con el helper puro y `ahora` inyectado; los widget tests usan fechas relativas a `DateTime.now()`. |
| El badge y el resumen se duplican desde el detalle editable | Es la decisión de no compartir entre pantallas; si el copy diverge, se corrige en la pantalla del historial y no afecta al detalle editable. |
| La purga muta la lista global desde una pantalla | `mockPedidosProductos` sigue siendo el dueño de los datos hasta que exista Supabase, igual que el resto de la app. |

## What is **not** in this spec

- Historial de Manualidades y de Apartados.
- Persistencia real, Supabase, `pg_cron` y la auditoría `auth.uid()` / `created_at`.
- Reabrir, editar o eliminar a mano un registro del historial.
- Mostrar la fecha de cierre en el listado principal o en el detalle editable.
- Contar los días restantes para la purga en la interfaz.
- Un widget de historial, una tarjeta de abonos o un badge compartido entre módulos.
- Cambios en `EstadoPedido`, en `estadoEfectivo`, en las reglas de saldo o en el Home.
- Cambios en los mocks de manualidades y apartados.

Cada uno de esos, si llega, va en su propia spec.
