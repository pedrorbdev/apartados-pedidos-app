# SPEC 15 — Historial de Apartados

> **Status:** Aprobado
> **Depends on:** SPEC 04 (Apartados: Pantalla de Listado), SPEC 10 (Nuevo Apartado), SPEC 11 (Detalle de Apartado), SPEC 13 (Historial de Pedidos de Productos), SPEC 14 (Historial de Pedidos de Manualidades)
> **Date:** 2026-09-29
> **Objective:** Los apartados cuyo saldo llega a $0 salen del listado principal y viven en una vista de Historial de solo lectura, con fecha de cierre, buscador, rango de fechas y borrado definitivo a los 21 días, igual que los módulos 1 y 2 pero con una transición al historial que nadie marca a mano.

## Por qué esta spec

SPEC 13 resolvió el historial de Pedidos de Productos como piloto, sacando la regla de los 21 días a `lib/models/historial.dart`; SPEC 14 la aplicó a Manualidades y dejó escrito que Apartados tenía que decidir "otra cosa: dónde se sella la fecha de cierre si nadie marca nada". Esta es esa spec.

El módulo 3 tiene tres diferencias que cambian el diseño respecto a los otros dos:

- **La transición es automática.** `Apartado.estado` se deriva del saldo (`saldo <= 0` → `liquidado`) y el README dice que el estado de un apartado no se modifica a mano. No hay botón de estado, ni diálogo de confirmación, ni acción del usuario que pueda ser el punto del sello: el paso al historial ocurre el día que el saldo toca cero. El sello se escribe entonces en el único momento en que la app persiste algo —el "Guardar cambios" del detalle—, y solo la primera vez, para no re-datar un apartado que ya venía liquidado.
- **El listado principal hoy no excluye los liquidados.** `_ApartadosScreenState._apartadosFiltrados` filtra `mockApartados` sin mirar el estado, así que `A-003`, `A-007` y `A-011` aparecen entre los apartados activos. El README dice que un apartado liquidado pasa al historial, así que cerrar uno todavía no mueve nada: hay que hacerlo.
- **El total es derivado de los productos.** `Apartado.total` es la suma de los `ProductoApartado`, igual que el costo de una manualidad es la suma de sus productos. Por eso el detalle de solo lectura necesita la card de productos, con el mismo argumento que decidió SPEC 14. La diferencia menor es que `ProductoApartado.costo` es un `double` obligatorio y no un `double?`: no existe el caso "Sin costo" que la card de manualidades sí tiene.

La regla de los 21 días no se toca: `lib/models/historial.dart` ya es la implementación compartida y esta spec solo la consume, igual que lo hicieron los otros dos módulos.

## Scope

**In:**

- `lib/models/apartado.dart` — campo `DateTime? fechaCierre` (constructor y `copyWith` con el centinela `_sinCambio`) y el getter `esCerrado` (`estado == ApartadoEstado.liquidado`).
- `lib/screens/apartado_detalle_screen.dart` — `_liquidadoAlAbrir` en `initState`, el getter `_fechaCierreAlGuardar` y `fechaCierre:` en el `copyWith` de `_guardar`.
- `lib/screens/historial_apartados_screen.dart` (nuevo) — `HistorialApartadosScreen`: purga al abrir, buscador por cliente y producto, rango por `fechaCierre` con su bloque de fecha activa, lista ordenada por cierre descendente, estado vacío y navegación al detalle de solo lectura. Sin chips de estado.
- `lib/screens/apartado_historial_detalle_screen.dart` (nuevo) — `ApartadoHistorialDetalleScreen`: cabecera, resumen financiero, abonos y productos, todo de solo lectura.
- `lib/screens/apartados_screen.dart` — `_apartadosFiltrados` excluye `esCerrado`, y un `IconButton` (`Icons.history`, tooltip "Historial") en el `AppBar` que abre el historial.
- `lib/data/mock_apartados.dart` — `fechaCierre` reciente en `A-003`; `A-007` y `A-011` se quedan sin sello.
- `test/validaciones_test.dart` — el grupo `modelo` suma las pruebas de `fechaCierre` y `esCerrado` de `Apartado`; `lista de apartados` adapta `los chips de estado siguen filtrando`; dos grupos nuevos: `historial de apartados` y `detalle del historial de apartados`.
- `AGENTS.md` — actualizar el conteo de pruebas, la descripción del módulo 3 y los getters de `Apartado`.

**Out of scope (for future specs):**

- Persistencia real, Supabase, `pg_cron` y la auditoría `auth.uid()` / `created_at`.
- Reabrir, editar o eliminar un registro del historial; el README lo declara inmutable.
- Mostrar `fechaCierre` en el listado principal o en el detalle editable.
- Hacer que el detalle editable de un apartado liquidado siga siendo alcanzable. Como el liquidado sale de la lista, deja de abrirse desde ningún lado: es el mismo compromiso que asumieron los módulos 1 y 2 con Entregado y Cancelado.
- Contar en la card los días que faltan para la purga, o un botón "Purgar ahora".
- Un widget de historial, una card de productos, un badge o una pantalla compartida con los módulos 1 y 2. Solo se consume la regla pura de los 21 días que ya está en `historial.dart`.
- Cambios en `ApartadoEstado`, en la escalera de `estado`, en `total`, `saldo` o `resumenProductos`, ni en la regla de vencimiento a 2 meses.
- Cambios en el listado principal de apartados más allá de excluir los liquidados y abrir el historial: sus `FilterChip` teal, su campo de búsqueda con botón de limpiar, su estado vacío "Sin resultados" y su card se quedan como están.
- Cambios en `README.md`: ya documenta la vista de Historial, la auditoría de solo lectura y el borrado a los 21 días.
- Cambios en `lib/data/mock_pedidos_productos.dart`, `lib/data/mock_manualidades.dart`, `historial.dart` y en los dos historiales ya implementados.

## Data model

```dart
// lib/models/apartado.dart

const Object _sinCambio = Object();

class Apartado {
  // ... campos sin cambios

  /// Sello de auditoría: cuándo pasó al historial. Nulo mientras el apartado
  /// tiene saldo pendiente. No es editable ni se muestra fuera del historial.
  final DateTime? fechaCierre;

  const Apartado({
    // ... parámetros sin cambios
    this.fechaCierre,
  });

  Apartado copyWith({
    String? cliente,
    String? telefono,
    DateTime? vencimiento,
    List<ProductoApartado>? productos,
    List<Abono>? abonos,
    Object? fechaCierre = _sinCambio,
  });

  // `estado` no cambia: sigue siendo saldo <= 0 ? liquidado
  // : vencido ? retrasado : activo. `total`, `totalAbonado`, `saldo` y
  // `resumenProductos` tampoco cambian.

  /// `true` cuando el saldo llegó a 0 y el apartado ya está en el historial.
  bool get esCerrado => estado == ApartadoEstado.liquidado;
}
```

```dart
// lib/screens/apartado_detalle_screen.dart

late final bool _liquidadoAlAbrir; // initState: _apartado.esCerrado

/// El sello se escribe una sola vez: el día en que el saldo pasa de un valor
/// pendiente a cero. Un apartado que ya venía liquidado al abrir conserva el
/// sello que tenía, o su ausencia, y no se re-data.
DateTime? get _fechaCierreAlGuardar {
  final sello = _apartado.fechaCierre;
  if (sello != null) return sello;
  if (_liquidadoAlAbrir || !_apartado.esCerrado) return null;
  return DateTime.now();
}

// _guardar
await popRoute(
  _apartado.copyWith(
    // ... parámetros sin cambios
    fechaCierre: _fechaCierreAlGuardar,
  ),
);
```

```dart
// lib/screens/historial_apartados_screen.dart — la llamada de la purga
depurarHistorial(mockApartados, (a) => a.fechaCierre);
```

Convenciones:

- `fechaCierre` usa el centinela `Object _sinCambio` en `copyWith`, como `anticipo` en `PedidoProducto` y `Manualidad`, porque es anulable y tiene que poder limpiarse.
- `esCerrado` es un getter derivado, no un campo: en un apartado el estado nunca se guarda, y el historial tiene que usar el mismo criterio que el listado y el badge. Es el equivalente de `PedidoProducto.esCerrado` y `Manualidad.esCerrado`, con la diferencia de que su única fuente es el saldo.
- El sello vive en el `copyWith` de `_guardar`, no en el `setState` de `_agregarAbono`: es el único punto por el que pasan todas las rutas que pueden dejar el saldo en cero (agregar abono, eliminar abono, quitar producto) y el único momento en que la app persiste el registro.
- Agregar el abono que liquida y salir sin guardar descarta el cierre **y el abono**: el saldo nunca llegó a cero en la lista, así que el apartado sigue activo. No hace falta un aviso propio, el de `ConfirmarSalida` ya cubre toda la pantalla, y `hayCambios` ya detecta el abono nuevo con `!listEquals(_abonosInicial, _apartado.abonos)`.
- Un apartado que ya venía liquidado al abrir no se re-data. Si su sello es nulo, sigue nulo: la ausencia de sello es un dato incompleto, no una invitación a inventar la fecha.
- La purga es estrictamente posterior a `fechaCierre + 21 días`: el README dice "más de 21 días", así que el día 21 no se borra. Es la regla de `historial.dart`, sin cambios.

## Listado principal: los liquidados salen

`_ApartadosScreenState._apartadosFiltrados` suma `!apartado.esCerrado` a la condición, igual que hacen `PedidosProductosScreen._filtrados` y `ManualidadesScreen._filtradas`. Sin esto el historial no mueve nada: un apartado liquidado seguiría en el listado y además aparecería en el historial.

Los chips del listado principal se generan de `ApartadoEstado.values` y **no se tocan**: el chip "Liquidado" queda ahí devolviendo una lista vacía. Es exactamente lo que ya hizo el listado de pedidos con Entregado y Cancelado y lo que hizo el de manualidades en SPEC 14; el filtro útil de estado vive en el historial, que en este módulo ni siquiera lo necesita.

## Pantalla de historial

`HistorialApartadosScreen` es un espejo de `ApartadosScreen` con la fuente invertida y, a la vez, un hermano menor de `HistorialPedidosScreen` y `HistorialManualidadesScreen`:

- **Entrada:** `IconButton` en el `AppBar` de `ApartadosScreen` (`Icons.history`, tooltip "Historial") que hace `Navigator.push` a `HistorialApartadosScreen`. No se toca el Home.
- **Purga:** `initState` llama `depurarHistorial(mockApartados, (a) => a.fechaCierre)` antes de leer la lista. Es el único punto de la regla de 21 días.
- **Fuente:** `mockApartados.where((a) => a.esCerrado)`. El listado principal ya excluye los liquidados, así que liquidar un apartado lo mueve sin mover datos.
- **Buscador:** por cliente y por producto, con el hint "Buscar por cliente o producto". Busca sobre `resumenProductos`, así que "Licuadora" o "Licuadora y 2 más" encuentran el apartado. Usa un `String _query` simple, sin `TextEditingController` ni botón de limpiar, como los otros dos historiales: son dos pantallas distintas y la copia de la búsqueda del listado principal no aplica.
- **Chips:** ninguno. Solo hay un estado terminal, así que un chip de estado sería un filtro de un solo valor; el estado ya está en el chip de cada card.
- **Rango:** `showDateRangePicker` con el mismo bloque de fecha activa y su botón de limpiar, filtrando por `fechaCierre` (`DateUtils.dateOnly`), **no** por `vencimiento` ni por `fechaCreacion`. Un cierre nulo queda fuera del rango. El botón `Filtrar por fechas` ocupa sola la fila que en los otros dos historiales llena la tira de chips, con el mismo padding horizontal.
- **Orden:** `fechaCierre` descendente; los cierres nulos van al final.
- **Card:** el mismo contenido del listado de apartados —cliente, `resumenProductos`, "Registrado por `<creadoPor>`", "Vencimiento: DD/MM/AAAA", "Total: …" / "Saldo: …" y el chip de estado— más una línea apagada "Cerrado el DD/MM/AAAA" con `formatearFecha`, o "Sin fecha de cierre" cuando es nulo.
- **Estado vacío:** dos copies con el vocabulario del módulo: "Todavía no hay apartados en el historial" / "Usa este espacio para revisar los apartados liquidados", y "Ningún apartado coincide con los filtros" / "Prueba con otro cliente o producto." con el botón "Quitar filtros". El mensaje de filtros **no** menciona el estado, porque esta pantalla no tiene chips.
- **Navegación:** tocar una card abre `ApartadoHistorialDetalleScreen`. El historial no modifica registros, así que no hay reemplazo por `id` al volver.

## Detalle de solo lectura

`ApartadoHistorialDetalleScreen` es un `StatelessWidget` que replica la estructura visual del detalle editable sin `Form`, sin `ConfirmarSalida` y sin ningún control. Sus `_CabeceraCard`, `_ResumenFinancieroCard`, `_AbonosCard`, `_ProductosCard`, `_FilaResumen`, `_FilaAbono`, `_FilaProducto`, `_AvisoResumen` y `_EstadoBadge` son copias privadas de las del detalle editable, como decidieron SPEC 09, SPEC 11, SPEC 12, SPEC 13 y SPEC 14.

- **AppBar:** "Detalle del historial" con el chip del estado a la derecha.
- **Cabecera** (card blanca): cliente, `Apartado.resumenProductos`, teléfono (o "Sin teléfono"), "Vencimiento: DD/MM/AAAA", "Registrado por: `<creadoPor>`" y las dos líneas de auditoría: `A-003 · Creado el 18/09/2026` y, apagada, "Cerrado el 25/09/2026" o "Sin fecha de cierre". Se conservan las dos porque en un apartado la fecha de creación es la que fija el vencimiento a dos meses: sin ella no se puede auditar la ventana del crédito.
- **Resumen financiero** (card): los mismos rótulos y el aviso del detalle editable —"Total", "Total abonado", "Estado de cuenta" (el saldo siempre es 0 en el historial, así que el rótulo nunca es "Saldo pendiente") y "El apartado está liquidado."—, todos de solo lectura. El aviso de vencido ("Venció el … y todavía tiene saldo pendiente.") no se replica: es inalcanzable en el historial, porque `estado` resuelve `liquidado` antes que `retrasado`.
- **Abonos** (card): título "Abonos (N)", una fila por abono con fecha y monto, ordenadas de la más reciente a la más antigua, estado vacío "Sin abonos registrados". **Sin** botón "Agregar abono" y **sin** íconos de eliminar.
- **Productos del apartado** (card): título "Productos (N)" y una fila por producto con el mismo formato de la card del detalle editable (nombre en negrita, nota apagada, costo a la derecha). `ProductoApartado.costo` es obligatorio, así que no hay el "Sin costo" de la card de manualidades. El total derivado se lee en el resumen, no se repite aquí. **Sin** ícono de quitar y **sin** botón "Agregar producto".
- Sin `_Form`, sin "Guardar cambios", sin los campos de cliente, teléfono y vencimiento, sin la barra "Total del apartado" del bloque de productos, sin el diálogo de descarte: `pageBack` cierra la pantalla sin preguntar nada.

## Implementation plan

1. En `lib/models/apartado.dart`, agregar `fechaCierre` (constructor + `copyWith` con centinela) y `esCerrado`. `dart analyze lib` limpio y la app igual: `esCerrado` todavía no filtra nada.
2. En `test/validaciones_test.dart`, grupo `modelo`: `copyWith` sella, conserva y limpia `fechaCierre`, y `esCerrado` refleja `liquidado` y no `activo`. `flutter test` en verde fija el contrato antes de tocar pantallas.
3. En `apartado_detalle_screen.dart`, `_liquidadoAlAbrir` en `initState`, el getter `_fechaCierreAlGuardar` y `fechaCierre:` en el `copyWith` de `_guardar`. Prueba manual: abrir un apartado con saldo, agregar el abono que lo deja en cero, guardar y ver que el registro sale del listado.
4. En `mock_apartados.dart`, poner `fechaCierre` reciente en `A-003`; `A-007` y `A-011` se quedan sin sello.
5. Crear `historial_apartados_screen.dart` en solo lectura: purga en `initState`, lista de liquidados ordenada por cierre descendente, card con "Cerrado el" y estados vacíos. La pantalla compila aunque todavía no se navegue a ella.
6. Agregar al historial el buscador por cliente y producto y el rango por `fechaCierre` con su bloque de fecha activa. Sin chips de estado.
7. En `apartados_screen.dart`, excluir `esCerrado` de `_apartadosFiltrados` y agregar el `IconButton` de historial al `AppBar`. Adaptar en `test/validaciones_test.dart` el test `los chips de estado siguen filtrando`, que hoy afirma sobre el chip "Liquidado" y pasa a esperar la lista vacía. Suite en verde antes de seguir.
8. Crear `apartado_historial_detalle_screen.dart` y enlazarla desde la card del historial.
9. En `test/validaciones_test.dart`, grupos `historial de apartados` (navegación desde el `AppBar`, el listado principal ya sin liquidados, la purga con un registro viejo insertado y restaurado, orden, buscador, rango por fecha de cierre, ausencia de apartados con saldo, cierre nulo que no se purga, estados vacíos) y `detalle del historial de apartados` (cabecera, resumen con el aviso de liquidado, abonos, productos y ausencia de controles).
10. Actualizar en `AGENTS.md` el conteo de pruebas (hoy 282), la descripción del módulo 3 y los getters de `Apartado`.
11. Verificar con `dart analyze lib test` y `flutter test`, y aplicar `dart format` solo sobre los archivos tocados.

## Acceptance criteria

- [ ] `dart analyze lib test` no reporta errores y toda la suite de `flutter test` está en verde.
- [ ] `Apartado` tiene `fechaCierre` y su `copyWith` puede setearla, conservarla y limpiarla.
- [ ] `Apartado.esCerrado` es `true` solo cuando el estado es `liquidado`.
- [ ] El listado principal y el detalle editable no muestran la fecha de cierre.
- [ ] Agregar el abono que deja el saldo en cero y guardar sella `fechaCierre` con el día de hoy.
- [ ] Editar un apartado que ya venía liquidado y guardar no le cambia la fecha de cierre, ni se la pone si no la tenía.
- [ ] Agregar el abono que liquida y salir sin guardar no sella nada: el apartado sigue en el listado principal.
- [ ] Guardar un apartado que sigue con saldo no sella la fecha de cierre.
- [ ] El listado principal de apartados ya no muestra los liquidados, y sus chips, buscador, card y estado vacío quedan como estaban.
- [ ] El botón "Historial" del `AppBar` del listado de apartados abre `HistorialApartadosScreen`.
- [ ] El historial lista solo los liquidados y ningún apartado con saldo pendiente, ni siquiera los vencidos.
- [ ] El historial ordena por fecha de cierre descendente y deja al final los cierres nulos.
- [ ] La card muestra el resumen de productos, "Vencimiento", el total, el saldo y "Cerrado el DD/MM/AAAA", y, sin fecha, "Sin fecha de cierre".
- [ ] El buscador del historial filtra por cliente y por producto.
- [ ] El historial no tiene chips de estado.
- [ ] El rango de fechas del historial filtra por `fechaCierre` y no por `vencimiento`, y excluye los cierres nulos.
- [ ] Abrir el historial elimina los registros con más de 21 días de cierre y conserva los de 21 días o menos.
- [ ] Un liquidado con `fechaCierre` nulo se muestra y no se purga.
- [ ] El historial vacío o sin coincidencias muestra su copy y, con filtros, el botón "Quitar filtros".
- [ ] Tocar una card abre el detalle de solo lectura con cabecera, resumen financiero, abonos y productos.
- [ ] El detalle de solo lectura no tiene campos editables, ni "Guardar cambios", ni "Agregar abono", ni eliminar abono, ni "Agregar producto", ni quitar producto, ni diálogo de descarte.
- [ ] El resumen del detalle de solo lectura muestra "Estado de cuenta" y el aviso "El apartado está liquidado.", y no el aviso de vencido.
- [ ] El conteo de pruebas, la descripción del módulo 3 y los getters de `Apartado` en `AGENTS.md` quedan actualizados.

## Decisions

- **Sí:** `fechaCierre` como campo de auditoría anulable, con el centinela en `copyWith`. Es lo único que dice cuándo entró al historial y lo que hace calculable el borrado a los 21 días, y mantiene el patrón de los otros dos módulos.
- **Sí:** el sello se escribe en el `copyWith` de `_guardar`, no en el `setState` que registra el abono. No hay acción de usuario que marque el cierre, y `_guardar` es el único punto por el que pasan todas las rutas que pueden dejar el saldo en cero; parchear `_agregarAbono`, `_eliminarAbono` y `_quitarProducto` sería tres lugares donde olvidarse uno.
- **Sí:** el sello se escribe una sola vez, comparando contra si el apartado ya venía liquidado al abrir. Un apartado que ya estaba en el historial no se re-data con la fecha de una edición posterior.
- **Sí:** liquidar requiere guardar. Agregar el abono que cierra el saldo y salir sin guardar no mueve el registro, y es lo correcto: el abono tampoco se guardó, así que el saldo nunca llegó a cero en la lista.
- **Sí:** `esCerrado` derivado (`estado == liquidado`), no un campo. El estado de un apartado nunca se guarda y el historial tiene que leerlo del mismo lugar que el listado y el badge.
- **Sí:** un cierre nulo se muestra y no se purga. Misma regla que SPEC 13 y 14: un dato incompleto no es una orden de borrado, y ocultarlo lo volvería invisible para siempre.
- **Sí:** el listado principal pasa a excluir los liquidados. Sin esto el historial no mueve nada y el README queda incumplido.
- **Sí:** los chips del listado principal no se tocan, aunque "Liquidado" quede vacío. Es el mismo compromiso que hicieron los listados de los módulos 1 y 2, y el test que lo cubría se adapta.
- **Sí:** el historial no tiene chips de estado. Solo hay un estado terminal, así que el filtro sería de un solo valor; el estado ya se lee en el chip de cada card.
- **Sí:** el buscador del historial es por cliente y producto, como el de los otros dos historiales, y usa un `String _query` sin botón de limpiar. Las dos vistas de un módulo se distinguen.
- **Sí:** el historial lee `mockApartados` filtrando `esCerrado`, y la purga corre en `initState` con el helper genérico de `historial.dart`. Una sola fuente de verdad y la misma regla de aseo de los otros módulos.
- **Sí:** pantalla de detalle nueva y separada, `StatelessWidget` y sin `Form`, con copias privadas de las cards. Reusar el detalle editable con un flag llenaría de condicionales un archivo de más de 900 líneas y el README exige inmutabilidad.
- **Sí:** card de productos en el detalle de solo lectura. El total de un apartado es la suma de sus productos; sin la lista, el "Total" del resumen no se puede auditar.
- **Sí:** la cabecera conserva `Creado el` y `Vencimiento` además de `Cerrado el`. En un apartado la ventana de crédito se mide desde la creación, así que sin esas dos fechas el registro no se puede auditar.
- **Sí:** el detalle de solo lectura replica el rótulo "Estado de cuenta" y el aviso "El apartado está liquidado.", y no el de vencido, que en el historial es inalcanzable.
- **No:** sellar la fecha dentro de `_agregarAbono`, `_eliminarAbono` o `_quitarProducto`. Son tres caminos y el sello se perdería igual al descartar, sin ganar nada.
- **No:** derivar `fechaCierre` de la fecha del último abono. Contaría los 21 días desde el abono y no desde que el usuario liquidó, y con los abonos de mayo a julio del mock el historial se abriría vacío.
- **No:** re-datar un apartado que ya venía liquidado al abrir. La fecha de cierre es un hecho del pasado, no de la última edición.
- **No:** mostrar `fechaCierre` en el listado o en el detalle editable. Solo existe para el historial.
- **No:** reabrir, editar o eliminar a mano. El README marca el historial como inmutable y la purga es la única salida.
- **No:** cambiar `ApartadoEstado`, la escalera de `estado`, `total`, `saldo`, `resumenProductos` o la regla de vencimiento a 2 meses.
- **No:** tocar `confirmar_salida_test.dart`. El sello solo se escribe junto a un cambio real, y `hayCambios` ya detecta el abono nuevo y los productos editados.
- **No:** un contador de días restantes ni un botón "Purgar ahora". La purga es una regla de aseo, no una tarea del usuario.
- **No:** cambiar `README.md`, `historial.dart`, los mocks de los otros módulos ni los dos historiales ya implementados.

## Risks

| Riesgo | Mitigación |
| --- | --- |
| Sacar los liquidados del listado rompe el test `los chips de estado siguen filtrando`, que hoy espera tres clientes al filtrar por "Liquidado" | El paso 7 actualiza ese test en el mismo commit que cambia el filtro, y deja la suite en verde antes de seguir. `los doce del mock conservan total y saldo` afirma sobre el modelo, no sobre la lista renderizada, así que no se toca. |
| `A-003` tiene `fechaCierre` de septiembre de 2026 y dejará de estar en el historial a partir del 16 de octubre de 2026 | Ninguna prueba del historial afirma sobre `A-003`: los fixtures de orden, purga y rango son registros `tmp-` con fechas relativas a `DateTime.now()`, igual que en el grupo de manualidades. El sello nulo de `A-007` y `A-011` no vence nunca, así que el historial siempre tiene contenido. |
| La purga muta la lista global desde una pantalla y borra registros que otros grupos de prueba usan | Los grupos `historial de apartados` y `detalle del historial de apartados` guardan y restauran `mockApartados` completo en `setUp`/`tearDown`, como ya hacen `lista de apartados` y `detalle de apartado`. |
| Sellar en `_guardar` puede sonar como que el historial se actualiza solo | La purga no depende del sello para decidir qué entra: entra por `esCerrado`. El sello solo ordena la lista, la muestra y arranca la cuenta de 21 días. |
| El copy de las cards del detalle de solo lectura se desincroniza del detalle editable | Es la decisión de no compartir entre pantallas; si el copy diverge, se corrige en la pantalla del historial y no afecta al detalle editable. |
| Un apartado liquidado ya no tiene detalle editable en ningún lado de la app | Es el mismo cierre que asumieron los módulos 1 y 2 con Entregado y Cancelado, y el README declara el historial inmutable. Reabrirlo, si alguna vez hace falta, es su propia spec. |

## What is **not** in this spec

- Persistencia real, Supabase, `pg_cron` y la auditoría `auth.uid()` / `created_at`.
- Reabrir, editar o eliminar a mano un registro del historial.
- Mostrar la fecha de cierre en el listado principal o en el detalle editable.
- Contar los días restantes para la purga en la interfaz.
- Un widget de historial, una card de productos o un badge compartido con los módulos 1 y 2: solo se consume la regla pura de los 21 días que ya vive en `historial.dart`.
- Cambios en `ApartadoEstado`, en `estado`, en las reglas de saldo, en el vencimiento a 2 meses o en el resto del listado de apartados.
- Cambios en `README.md`, en `historial.dart` y en los mocks de pedidos y manualidades.

Cada uno de esos, si llega, va en su propia spec.
