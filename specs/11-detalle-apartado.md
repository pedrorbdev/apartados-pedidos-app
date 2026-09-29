# SPEC 11 — Detalle de Apartado

> **Status:** Aprobado
> **Depends on:** SPEC 04 (Apartados), SPEC 10 (Nuevo Apartado)
> **Date:** 2026-09-28
> **Objective:** Al tocar una card del listado de Apartados se abre el detalle del registro con toda su información —cliente, teléfono, productos, abonos, total, saldo y estado— editable en línea, con abonos limitados al saldo pendiente, y el apartado actualizado vuelve al listado al guardar.

## Scope

**In:**

- `lib/models/apartado.dart` — `copyWith({cliente, telefono, vencimiento, productos, abonos})`. El resto del modelo no se toca: `total`, `totalAbonado`, `saldo`, `resumenProductos` y `estado` siguen siendo derivados, y el `estado` sigue siendo automático.
- `lib/screens/apartado_detalle_screen.dart` (nuevo) — `ApartadoDetalleScreen({required Apartado apartado})`: AppBar con el chip de estado, cabecera, resumen financiero con sus avisos, tarjeta de abonos, formulario inline de cliente/teléfono/vencimiento, bloque de productos con la barra de total y "Guardar cambios". Devuelve el `Apartado` por `popRoute`.
- `lib/screens/apartados_screen.dart` — la card se vuelve clickeable; al volver con resultado, el registro se reemplaza en `mockApartados` localizado por `id`.
- `test/validaciones_test.dart` — dos pruebas puras de `copyWith` en el grupo `modelo` y un grupo nuevo `detalle de apartado`.
- `test/confirmar_salida_test.dart` — grupo nuevo `detalle de apartado`.

**Out of scope (for future specs):**

- Corregir el monto o la fecha de un abono ya registrado: los abonos solo se agregan y se eliminan.
- Historial, retiro de los liquidados del listado, `pg_cron` y el borrado definitivo a los 21 días.
- Persistencia real, Supabase y la auditoría `auth.uid()` / `created_at`.
- Nota a nivel de apartado e imágenes de referencia.
- Editar el `id` del registro y cualquier estado de auditoría (`creadoPor`, `fechaCreacion`).
- Unificar `ProductoApartado` y `ProductoManualidad` en un tipo compartido.
- Un badge de estado o una tarjeta de abonos compartida en `lib/widgets/`.
- Cambios en `lib/data/mock_apartados.dart`: los doce registros ya traen productos, abonos y teléfono, y cubren los casos que hacen falta.

## Data model

```dart
// lib/models/apartado.dart
class Apartado {
  // ... campos sin cambios: id, cliente, creadoPor, fechaCreacion,
  // vencimiento, telefono, productos, abonos

  Apartado copyWith({
    String? cliente,
    String? telefono,
    DateTime? vencimiento,
    List<ProductoApartado>? productos,
    List<Abono>? abonos,
  });
}
```

Convenciones:

- `id`, `creadoPor` y `fechaCreacion` no son parametrizables: son de auditoría. El `id` además es la clave con la que el listado reemplaza el registro cuando el detalle devuelve uno nuevo, así que poder cambiarlo rompería esa localización.
- Ningún campo de `Apartado` es anulable, así que `copyWith` no necesita el centinela `Object _sinCambio` que usa `PedidoProducto` para su `anticipo`. Es el mismo criterio que el `copyWith` de `Manualidad` sin el campo anulable.
- El tope de un abono es el propio `saldo`, así que **no se agrega `topeAbono`** al modelo. `Apartado.saldo` nunca es nulo —el costo del producto es obligatorio— ni negativo, y por eso las ramas `null` y `0` de `PedidoProducto.topeAbono` y `Manualidad.topeAbono` no aplican aquí. `AbonoPedidoScreen` recibe `saldoDisponible: _apartado.saldo` y su tarjeta muestra el saldo pendiente tal cual.
- `Abono` no cambia: se reutiliza `lib/models/abono.dart` tal cual, con `fecha` y `monto` y sin `id` ni `usuario`.

## Pantalla de detalle

Es el espejo de `manualidad_detalle_screen.dart`, con las diferencias que impone el módulo: no hay estado manual, no hay switch "Pagado" y no hay anticipo.

- **AppBar:** "Detalle del apartado" con el chip de estado a la derecha, usando `ApartadoEstado.label` y `ApartadoEstado.color`, que ya existen. El chip se recalcula en vivo: si un abono cubre el saldo, pasa a Liquidado en la misma pantalla.
- **Cabecera** (card blanca): cliente, `resumenProductos` recalculado sobre la copia del registro, teléfono, "Registrado por: `<creadoPor>`" y una línea apagada con el folio y la fecha de creación: `A-001 · Creado el 18/09/2026`. `creadoPor` y `fechaCreacion` son de solo lectura.
- **Resumen financiero** (card): Total, Total abonado y **Saldo** destacado, con `formatearMonto`. Etiqueta del saldo: `saldo == 0` → "Estado de cuenta"; `saldo > 0` → "Saldo pendiente". No existe la etiqueta "Saldo a favor del cliente" del detalle de manualidad: `saldo` se recorta en 0, así que ese caso no se puede dar.
  - **Avisos** (una línea cada uno, al final del resumen):
    - Liquidado: "El apartado está liquidado." en `AppColors.primary` con `Icons.check_circle_outline`.
    - Retrasado: "Venció el DD/MM/AAAA y todavía tiene saldo pendiente." en `AppColors.alert` con `Icons.warning_amber_rounded`, nombrando `vencimiento`.
    - Activo: ningún aviso.
- **Abonos** (card): título "Abonos (N)", una fila por abono con `formatearFecha(abono.fecha)`, `formatearMonto(abono.monto)` e `Icons.delete_outline`, ordenada de la más reciente a la más antigua; estado vacío "Sin abonos registrados".
  - "Agregar abono" (`OutlinedButton.icon`, `AppColors.secondary`) empuja `AbonoPedidoScreen(saldoDisponible: _apartado.saldo)`; al volver, `setState` con `copyWith(abonos: [...abonos, abono])` y Snackbar "Abono de $X registrado". Si el monto superara el saldo (no debería, el formulario lo bloquea), se avisa con Snackbar en `AppColors.alert` y el abono no se registra.
  - Con `saldo == 0` se oculta "Agregar abono": un apartado liquidado no admite cobros nuevos. Los `IconButton` de eliminar **siguen visibles**: deshacer un abono mal capturado devuelve saldo y el estado vuelve a Activo o Retrasado por la regla.
  - Eliminar un abono pide confirmación con `confirmarAccion` (título "¿Eliminar este abono?", mensaje con monto y fecha, "Sí, eliminar", `Icons.delete_outline`) y avisa con Snackbar.
- **Formulario inline** (`Form` con `canPop: popScopeCanPop` y `onPopInvokedWithResult: onPopInvoked`, mixin `ConfirmarSalida`): cliente (requerido), teléfono (requerido) y vencimiento (`readOnly` + `showDatePicker`).
  - El date picker usa `initialDate: _apartado.vencimiento`, `lastDate: DateTime(2030)` y `firstDate: _apartado.fechaCreacion`, con un piso de seguridad: si la fecha de creación fuera posterior al vencimiento —un registro inconsistente—, `firstDate` cae al vencimiento, porque `showDatePicker` falla si `initialDate` es anterior a `firstDate`.
  - Helper "Por defecto 2 meses desde la creación", el mismo copy del alta.
- **Productos:** el mismo bloque del alta — tarjetas con nombre, nota y `formatearMonto(costo)`, toque para editar, `Icons.delete_outline` para quitar sin confirmación, botón "Agregar producto" y la barra de "Total del apartado" — alimentado por una copia de la lista del registro y por `ProductoApartadoScreen`. El aviso de lista vacía replica el `ConstrainedBox(minHeight: 38)` del alta, con "Agrega al menos un producto al apartado" tras un intento de guardar y el texto neutro antes.
- **Guardar cambios** (`FilledButton.icon`, `AppColors.primary`): único botón de guardado de la pantalla. Llama a `popRoute(_apartado.copyWith(cliente: ..., telefono: ..., vencimiento: ..., productos: List.unmodifiable(...), abonos: List.unmodifiable(...)))`.

No hay botones de estado, ni selector, ni switch "Pagado": el README dice que el estado del apartado no se modifica a mano.

## Reglas de guardado

`_guardar` no cierra la pantalla si:

1. El `Form` tiene errores → se desplaza al primer error con `Scrollable.ensureVisible` y se avisa con Snackbar "Revisa los campos marcados antes de guardar" (`AppColors.alert`).
2. No queda ningún producto → el bloque de productos muestra el error y se desplaza hasta él.
3. El total queda por debajo de lo ya abonado → la barra de "Total del apartado" muestra "El costo no cubre lo ya pagado" y un Snackbar da el detalle. Se evalúa con `validarCostoSinSaldoNegativo`, pasando `valorCosto: _apartado.total.toString()`, `valorAnticipo: null` y `totalAbonado: _apartado.totalAbonado`: en apartados no existe el concepto de anticipo —la seña entra como abono—, así que la regla se reduce a "el total no puede bajar de lo abonado".

El error de la barra es de una línea y solo aparece tras el intento de guardar, con el mismo patrón `_intentoGuardar` del alta: la barra reserva su alto para no desplazar el botón de guardado, y el `ConstrainedBox(minHeight: 38)` del aviso de productos se replica para que el texto de dos líneas no mueva el formulario.

## Cambios sin guardar

`hayCambios` es `true` si cambió cualquiera de estos respecto al estado con el que se abrió la pantalla:

- Texto de cliente o teléfono.
- Fecha de vencimiento.
- Lista de productos (longitud o contenido).
- Lista de abonos (`listEquals` contra la lista inicial).

El detalle trabaja sobre su propia versión del registro: agregar, editar o quitar productos, y agregar o eliminar abonos, se aplican con `copyWith` sobre esa copia. "Guardar cambios" la devuelve al listado; el botón atrás con cambios pendientes pide confirmación de descarte.

## Listado (cambios mínimos)

- `_ApartadoCard` se envuelve en un `InkWell` que emite el `Apartado` que recibe; el `Card` conserva elevación, color y paddings.
- El `onTap` hace `Navigator.push<Apartado>` al detalle. Si el resultado no es `null`, `setState(() => mockApartados[indice] = resultado)` donde el índice sale de `indexWhere((a) => a.id == id)` con el `id` capturado en el closure, igual que hace el listado de productos y el de manualidades. No se usa el índice de la lista visible: `_apartadosFiltrados` es una copia y sus posiciones no coinciden con las de `mockApartados`.
- Búsqueda por cliente, chips de estado, filtro por rango de fechas, estado vacío, FAB y contenido de la card quedan intactos. Los liquidados se siguen listando: no existe Historial.

## Implementation plan

1. Agregar `copyWith({cliente, telefono, vencimiento, productos, abonos})` a `Apartado` en `lib/models/apartado.dart`, dejando `id`, `creadoPor` y `fechaCreacion` fuera. `dart analyze lib` limpio y la app arranca sin cambios.
2. En `test/validaciones_test.dart`, agregar al grupo `modelo` dos pruebas puras: `copyWith` cambia solo lo que recibe y conserva `id`, `creadoPor` y `fechaCreacion`. `flutter test` en verde fija el contrato antes de tocar pantallas.
3. Crear `lib/screens/apartado_detalle_screen.dart` en solo lectura: AppBar con el chip, cabecera, resumen financiero con sus dos avisos y la lista de abonos con su estado vacío. La pantalla compila aunque todavía no se navegue hasta ella.
4. En el detalle, agregar el formulario inline (cliente, teléfono, vencimiento) y el botón "Guardar cambios" con `popRoute` y las reglas de guardado. Prueba manual: editar el cliente, guardar y ver el cambio en la lista.
5. En el detalle, agregar el bloque de productos con la barra de "Total del apartado" y `ProductoApartadoScreen`, y conectar "Agregar abono" con `AbonoPedidoScreen` y el borrado con `confirmarAccion`, ocultando "Agregar abono" con saldo 0.
6. En `apartados_screen.dart`, hacer la card clickeable, navegar al detalle y reemplazar el registro en `mockApartados` por `id`. Prueba manual: abrir `A-001`, registrar un abono que cubra el saldo, guardar y ver el chip Liquidado en la card.
7. En `test/validaciones_test.dart`, agregar el grupo `detalle de apartado` con las pruebas de información, avisos de estado, abonos, edición de productos y reglas de guardado.
8. En `test/confirmar_salida_test.dart`, agregar el grupo `detalle de apartado` con el helper que redimensiona la vista a 900×2400.
9. Verificar con `dart analyze lib test` y `flutter test`, y aplicar `dart format` solo sobre los archivos tocados.

## Acceptance criteria

- [ ] `dart analyze lib test` no reporta errores y toda la suite de `flutter test` está en verde.
- [ ] Tocar una card de `ApartadosScreen` abre `ApartadoDetalleScreen`.
- [ ] El detalle muestra cliente, resumen de productos, teléfono, folio, fecha de creación, "Registrado por", total, total abonado, saldo y el chip de estado.
- [ ] El resumen de productos de la cabecera y la barra de "Total del apartado" se recalculan en el momento al agregar, editar o quitar un producto.
- [ ] El saldo baja exactamente por el monto de cada abono y sube cuando se elimina uno, sin reiniciar la app.
- [ ] Un apartado liquidado muestra "El apartado está liquidado." en `AppColors.primary` en el resumen.
- [ ] Un apartado con saldo y vencimiento vencido muestra "Venció el DD/MM/AAAA y todavía tiene saldo pendiente." en `AppColors.alert`.
- [ ] Un apartado activo no muestra aviso de estado, solo el chip.
- [ ] El chip del AppBar pasa a Liquidado en la misma pantalla en el momento en que un abono cubre el saldo, y vuelve a Activo o Retrasado si ese abono se elimina.
- [ ] Ningún control de la pantalla cambia el estado a mano.
- [ ] "Agregar abono" abre `AbonoPedidoScreen` con el saldo pendiente en su tarjeta.
- [ ] Un abono mayor al saldo pendiente muestra el error y no se registra.
- [ ] El abono registrado aparece en la lista con su fecha y monto, y el saldo se actualiza en la misma pantalla.
- [ ] La lista de abonos está ordenada de la más reciente a la más antigua.
- [ ] Eliminar un abono pide confirmación y, al confirmar, desaparece de la lista y el saldo vuelve a subir.
- [ ] Un apartado sin abonos muestra "Sin abonos registrados".
- [ ] Un apartado liquidado no muestra "Agregar abono" pero sí permite eliminar un abono.
- [ ] Editar un producto desde el detalle recalcula la barra de "Total del apartado" en el momento.
- [ ] Quitar el último producto y pulsar "Guardar cambios" muestra el error y no cierra la pantalla, y el bloque de abajo no se desplaza.
- [ ] Bajar el total por debajo de lo abonado muestra "El costo no cubre lo ya pagado" en la barra y no guarda.
- [ ] Guardar con cliente o teléfono vacíos muestra el error y no cierra la pantalla.
- [ ] El vencimiento se puede corregir tocando el campo y el date picker no ofrece fechas anteriores a la fecha de creación del registro.
- [ ] Corregir el vencimiento recalcula el estado en la misma pantalla, sin reiniciar la app.
- [ ] Editar productos, vencimientos o abonos desde el detalle se refleja al volver al listado, incluido el resumen de productos de la card.
- [ ] "Guardar cambios" cierra sin diálogo y devuelve el apartado actualizado al listado, que reemplaza el registro por `id` y no por posición.
- [ ] Volver atrás con cambios sin guardar pide confirmación de descarte y el registro del listado queda intacto.
- [ ] Abrir el detalle y salir sin tocar nada cierra sin preguntar.
- [ ] El listado sigue mostrando los doce registros mock con sus chips, la búsqueda por cliente y el filtro por rango de fechas.
- [ ] El alta de apartado sigue funcionando igual, incluido el `id` `A-013` del primer registro nuevo.
- [ ] `Apartado.copyWith` no puede cambiar el `id`, el `creadoPor` ni la `fechaCreacion`.

## Decisions

- **Sí:** `copyWith` en `Apartado`, sin centinela. Ningún campo es anulable, así que no hace falta el centinela `Object _sinCambio` que usa `PedidoProducto` para su `anticipo`. SPEC 10 lo dejó explícitamente para esta spec: es el detalle quien lo necesita, porque el modelo es inmutable.
- **Sí:** `id`, `creadoPor` y `fechaCreacion` fuera de `copyWith`. Los dos últimos son de auditoría, como en `Manualidad`; el `id` además es la clave con la que el listado localiza el registro al volver, así que hacerlo editable rompería el reemplazo por `id`.
- **Sí:** el detalle trabaja sobre una copia del registro y "Guardar cambios" la devuelve, como en el detalle de pedido y de manualidad. Un abono se pierde si el usuario sale sin guardar; es el comportamiento ya asumido en los otros dos módulos y `ConfirmarSalida` avisa.
- **Sí:** no agregar `topeAbono` al modelo. `Apartado.saldo` nunca es nulo —el costo del producto es obligatorio— ni negativo, así que el tope de un abono es el propio saldo y `AbonoPedidoScreen` lo recibe tal cual. Un getter alias sería un nombre nuevo para el mismo valor.
- **Sí:** "Agregar abono" se oculta con saldo 0, pero la X de eliminar un abono sigue visible. Un apartado liquidado no admite cobros nuevos, y un abono mal capturado es justo lo que hay que poder deshacer: borrarlo devuelve saldo y el estado vuelve a Activo o Retrasado por la regla. La alternativa —ocultar las dos acciones— dejaría el registro en solo lectura sin salida, porque no hay ningún estado manual que se pueda reversar.
- **Sí:** se bloquea el guardado cuando el total queda por debajo de lo abonado, con `validarCostoSinSaldoNegativo` y `valorAnticipo: null`. Sin este bloqueo, `saldo` recortaría el negativo a 0 y un total mal capturado quedaría escondido detrás de un saldo que parece correcto. Se conserva el wart de la firma `String?`: la barra recibe `_apartado.total.toString()` y el validador lo reparsea.
- **Sí:** el vencimiento es editable con `firstDate: fechaCreacion`. En el alta se podía corregir solo hacia adelante, porque el registro acababa de crearse; en el detalle el piso lógico es la fecha de creación —un apartado no puede vencer antes de existir— y ese rango además permite corregir hacia atrás, que en el alta no se podía.
- **Sí:** piso de seguridad en `firstDate` cuando `fechaCreacion` fuera posterior al `vencimiento`. No hay ningún dato así en el mock, pero `showDatePicker` lanza una aserción si `initialDate` es anterior a `firstDate`, y un dato importado de Supabase podría traerlo.
- **Sí:** los abonos solo se agregan y se eliminan; no se editan. Es el criterio ya asumido en el detalle de pedido y de manualidad, y corregir el monto o la fecha de un abono con la X de eliminar y uno nuevo da el mismo resultado con menos código y sin una pantalla más.
- **Sí:** dos avisos en el resumen financiero, uno para Liquidado y otro para Retrasado. El estado es automático y el chip no explica nada: sin el aviso, un apartado en Retrasado no dice desde cuándo. El aviso nombra la fecha concreta, que es el dato con el que el usuario tiene que trabajar.
- **Sí:** el folio y la fecha de creación en una línea apagada de la cabecera. "Ver la información del registro" incluye saber cuál es el folio y cuándo se abrió; sin eso no hay forma de trazarlo mientras no exista persistencia.
- **No:** repetir el vencimiento en la cabecera. Ya está en el campo editable y, cuando importa, en el aviso de retraso; mostrarlo dos veces sería duplicar un dato editable en una card de solo lectura.
- **No:** la etiqueta "Saldo a favor del cliente" ni el aviso de saldo negativo del detalle de manualidad. `Apartado.saldo` se recorta en 0, así que ninguna de las dos situaciones existe.
- **No:** reutilizar `nuevo_apartado_screen.dart` como pantalla de edición con un `Apartado?` inicial. La forma del formulario es distinta: el alta captura un abono inicial y no tiene lista de abonos, ni saldo, ni las reglas de guardado del detalle. Una pantalla parametrizada mezclaría dos flujos detrás del mismo botón de guardado.
- **No:** cambios en `AbonoPedidoScreen`. Su tarjeta de saldo ya avisa "el pedido está liquidado" y "no tiene costo definido", y ninguno de los dos casos se puede dar en un apartado: el botón se oculta con saldo 0 y el costo del producto es obligatorio. Queda anotado que su copy dice "pedido" y no "apartado", por si en algún momento se unifica el alta de abono entre los tres módulos.
- **No:** un `_EstadoBadge` compartido en `lib/widgets/`, ni un `_AbonosCard` compartida con la de manualidad. Ya se decidió igual en SPEC 09 por el enum distinto, y aquí el bloque de abonos va a diferir igual: el botón se oculta por saldo, no por `pagado` ni por `esCerrado`.
- **No:** tocar `mock_apartados.dart`. Los doce registros ya traen productos, abonos y teléfono, y entre `A-003`, `A-007` y `A-011` (liquidados) y `A-006` (sin abonos) cubren los casos que necesitan las pruebas, sin depender de la fecha de hoy.
- **No:** cambiar el contenido, los colores o el orden de la card del listado.

## Risks

| Riesgo | Mitigación |
| --- | --- |
| Bajar el costo de un producto deja el total por debajo de los abonos y el recorte a 0 lo esconde | El guardado se bloquea con `validarCostoSinSaldoNegativo` y la barra muestra el error de una línea, igual que en el detalle de pedido y de manualidad. |
| El estado se recalcula solo al volver a abrir la pantalla | El detalle trabaja sobre una copia y el chip, el resumen y los avisos leen de ella, así que se actualizan en el mismo frame. El listado cambia al volver con resultado, como en los otros dos módulos. |
| `showDatePicker` lanza una aserción si `initialDate` es anterior a `firstDate` | `firstDate` usa `fechaCreacion` con un piso de seguridad en `vencimiento` para el caso de un registro inconsistente. |
| Los estados del mock dependen de la fecha de hoy | Ninguna prueba afirma "A-001 está activo": las pruebas de estado arman apartados propios con vencimientos relativos a `DateTime.now()`, igual que en SPEC 10. |
| El detalle es más alto que la superficie de prueba de 800×600 | El helper de `confirmar_salida_test.dart` redimensiona la vista a 900×2400, como `_abrirDetalleManualidad`, y usa `ensureVisible` antes de cada toque. |
| Agregar copy de error a la barra de total rompería el layout | La barra queda en una línea y su copy de error es de una línea; el error de productos faltantes vive en el `ConstrainedBox(minHeight: 38)` del aviso, igual que en el alta. |
| Borrar un abono de un apartado liquidado parece una acción destructiva sin confirmación | Pasa por `confirmarAccion` con monto y fecha en el mensaje, como cualquier eliminación de abono. |

## What is **not** in this spec

- Corregir el monto o la fecha de un abono ya registrado.
- Cualquier control que cambie el estado del apartado a mano, incluido liquidarlo.
- Historial, retiro de los liquidados del listado y el borrado definitivo a los 21 días.
- Persistencia real, Supabase, `pg_cron` y la auditoría `auth.uid()` / `created_at`.
- Nota a nivel de apartado e imágenes de referencia.
- Editar el `id`, el `creadoPor` o la `fechaCreacion` del registro.
- Unificar `ProductoApartado` y `ProductoManualidad` en un tipo compartido.
- Un badge de estado o una tarjeta de abonos compartida en `lib/widgets/`.
- Cambios en el mock de apartados.

Cada uno de esos, si llega, va en su propia spec.
