# SPEC 12 — Estado Pagado en Pedidos de Manualidades

> **Status:** Aprobado
> **Depends on:** SPEC 09 (Detalle de manualidad), SPEC 03 (Pedidos de manualidades)
> **Date:** 2026-09-29
> **Objective:** Un trabajo de manualidad cuyo saldo llega a $0 por anticipo o abonos pasa a "Pagado" en el instante, sin que nadie lo marque a mano, y vuelve atrás solo si se deshace el pago. Es el mismo estado derivado que ya usa `PedidoProducto`, con la diferencia de que en manualidad "Completado" le gana.

## Scope

**In:**

- `lib/models/manualidad.dart` — `EstadoManualidad.pagado` (nuevo valor del enum), su `label` y su `color` en `EstadoManualidadLabel`, el getter `estaPagado` y la escalera de `estadoEfectivo`.
- `lib/screens/manualidad_detalle_screen.dart` — `_abonosBloqueados` se parte en `_puedeAgregarAbono` y `_puedeEliminarAbono`; `_agregarAbono` avisa cuando el abono liquidó el trabajo; `_mostrarAvisoExito` acepta un color.
- `README.md` — la línea de Pagado en el flujo de estados del módulo 2.
- `test/validaciones_test.dart` — siete pruebas puras en el grupo `modelo`, dos en el grupo `detalle de manualidad` y una en el grupo `lista de manualidades`; el conteo de `FilterChip` pasa de 6 a 7.

**Out of scope (for future specs):**

- Persistir `pagado` en la base o mandarlo desde el backend: el estado es derivado, se recalcula siempre desde el saldo.
- Mostrar "Pagado" y "Completado" a la vez: el chip del listado y el del AppBar muestran un solo estado.
- Retirar los trabajos pagados del listado o mandarlos al historial: no existe historial todavía.
- Editar el monto o la fecha de un abono ya registrado.
- Un chip de saldo o una tarjeta de abonos compartida en `lib/widgets/` entre los tres módulos.
- Cambios en `lib/data/mock_manualidades.dart`: los siete registros ya cubren pagado por anticipo (`m002`), pagado por switch (`m005`), pagado y completado (`m003`) y sin costo (`m007`).

## Data model

```dart
// lib/models/manualidad.dart
enum EstadoManualidad {
  pendiente,
  completado,
  pagado,
  retrasado,
  entregado,
  cancelado,
}

class Manualidad {
  // ... campos sin cambios

  // El estado Pagado nunca se guarda en el campo `estado`.
  bool get estaPagado {
    final saldoActual = saldo;
    return !esCerrado && saldoActual != null && saldoActual <= 0;
  }

  EstadoManualidad get estadoEfectivo {
    if (esCerrado) return estado;
    if (estado == EstadoManualidad.completado) return estado;
    if (estaPagado) return EstadoManualidad.pagado;
    return esPendienteVencido ? EstadoManualidad.retrasado : estado;
  }
}
```

Convenciones:

- El getter es un espejo de `PedidoProducto.estaPagado`: no necesita un campo nuevo porque `saldo` ya descuenta anticipo y abonos, ya devuelve 0 cuando el switch manual está encendido y ya devuelve `null` cuando ningún producto define costo.
- `pagado` no se guarda en el `enum` como un valor alcanzable desde los controles: no hay ningún botón ni switch que lo asigne, y `copyWith(estado: EstadoManualidad.pagado)` no se usa en ninguna parte. Vive en el enum para que `EstadoManualidadLabel` le pueda dar label y color, igual que `EstadoPedido.pagado`.
- La escalera es `cerrado > completado > pagado > retrasado > estado`. Los dos estados terminales ya ganaban por `esCerrado`, así que la regla nueva solo decide entre `completado`, `pagado` y `retrasado`.
- `esPendienteVencido` no se toca: sigue normalizando solo desde `pendiente`, que es exactamente el mismo criterio que aplica ahora contra `pagado`.
- El color de `pagado` es `AppColors.text` (Ciruela Oscuro #4B1D3F). Los otros cuatro de la paleta ya estaban tomados —`pendiente` secondary, `completado` primary, `entregado` y `retrasado`/`cancelado`— y `pagado` comparte tono con `entregado`: los dos describen un trabajo ya cerrado en la parte que les corresponde y nunca se muestran a la vez.
- El enum declara `pagado` entre `completado` y `retrasado` para que la fila de chips del listado se lea en el orden del flujo. El chip sale solo de `EstadoManualidad.values`, no hay que registrarlo en la pantalla.

## Pantalla de detalle

- **Badge:** el chip del AppBar ya leía `_vista.estadoEfectivo`, así que el Pagado derivado aparece sin tocar el widget. `_vista` aplica la `fechaEntrega` editada, así que destapar la fecha de un trabajo liquidado también lo recalcula en vivo, sin guardar.
- **"Agregar abono":** se oculta con el saldo cubierto, igual que en `pedido_producto_detalle_screen.dart:75`. Sin costo definido `topeAbono` es `null` y el botón sigue disponible; con el switch manual encendido `topeAbono` ya era 0, así que el caso no necesita una condición aparte.
- **Eliminar abono:** el ícono **no** se oculta con el saldo cubierto, solo con el switch manual o con un estado terminal. Borrar el abono es justamente lo que devuelve el trabajo a su estado, y en el detalle de pedido pasa lo mismo.
- **Snackbar:** `_agregarAbono` captura `estadoEfectivo` antes del `setState` y compara después. Si el abono cruzó el umbral, avisa "Abono de $X registrado. El trabajo quedó pagado por completo." en `AppColors.primary`; si no, mantiene "Abono de $X registrado" sin color. El aviso "El trabajo está pagado por completo." del resumen financiero ya estaba gateado en `saldo == 0 && !(pagado ?? false)`, así que no se toca.
- **`hayCambios`:** el estado derivado no es un cambio. La comparación de `abonos` con `listEquals` ya marca la pantalla como sucia cuando se agrega o se borra uno, que es la forma en que el usuario vuelve atrás de un trabajo liquidado.

## Implementation plan

1. En `lib/models/manualidad.dart`, agregar `pagado` al enum, su `label` y su `color`, y el getter `estaPagado` espejo de `PedidoProducto.estaPagado`. `dart analyze lib` limpio: el switch de `EstadoManualidadLabel` es exhaustivo, así que sin el `case` el analizador avisa.
2. Reescribir `estadoEfectivo` como la escalera de cinco peldaños y documentar por qué `completado` gana.
3. En `test/validaciones_test.dart`, agregar al grupo `modelo` las siete pruebas puras: saldo cubierto, saldo a favor, pagado le gana a retraso, entregado y cancelado le ganan, completado le gana, sin costo nunca queda pagado y el switch manual también produce Pagado. `flutter test` en verde fija el contrato antes de tocar pantallas.
4. En `manualidad_detalle_screen.dart`, partir `_abonosBloqueados` en `_puedeAgregarAbono` y `_puedeEliminarAbono` y pasarlos a `_AbonosCard`.
5. En el mismo archivo, hacer que `_agregarAbono` detecte el cruce del saldo y extender `_mostrarAvisoExito` con un color. Prueba manual: abrir un trabajo con saldo, registrar un abono que lo cubra y ver el chip cambiar a Pagado con el snackbar teal.
6. En `test/validaciones_test.dart`, agregar las dos pruebas de widget del grupo `detalle de manualidad` con el helper `_badge`, que busca el chip dentro del AppBar porque el switch manual también se titula "Pagado", y la del chip Pagado en el grupo `lista de manualidades`. Actualizar el conteo de `FilterChip` a 7.
7. Actualizar el flujo de estados del módulo 2 en `README.md`.
8. Verificar con `dart analyze lib test` y `flutter test`, y aplicar `dart format` solo sobre los archivos tocados.

## Acceptance criteria

- [ ] `dart analyze lib test` no reporta errores y toda la suite de `flutter test` está en verde.
- [ ] `EstadoManualidad` incluye `pagado` con label "Pagado" y su color.
- [ ] Un trabajo con el saldo cubierto en $0 muestra el chip Pagado sin que nadie marque nada, y el campo `estado` sigue guardando el valor anterior.
- [ ] Un saldo a favor del cliente también produce el estado Pagado.
- [ ] Un trabajo pendiente y liquidado cuyo atraso ya venció muestra Pagado, no Retrasado.
- [ ] Un trabajo Completado y liquidado muestra Completado, no Pagado.
- [ ] Un trabajo Entregado o Cancelado y liquidado conserva su estado terminal.
- [ ] Un trabajo sin costo definido nunca queda Pagado, aunque tenga anticipo o abonos.
- [ ] Un trabajo con el switch manual de Pagado encendido muestra el chip Pagado.
- [ ] Registrar el abono que cubre el saldo cambia el chip a Pagado en la misma pantalla y avisa "Abono de $X registrado. El trabajo quedó pagado por completo." en `AppColors.primary`.
- [ ] Con el saldo cubierto el detalle no muestra "Agregar abono" y sí permite eliminar un abono.
- [ ] Eliminar el abono que liquidó el trabajo devuelve el chip a Pendiente, vuelve la etiqueta "Saldo pendiente" y regresa el botón "Agregar abono".
- [ ] El resumen financiero del trabajo liquidado muestra "Estado de cuenta" y el aviso "El trabajo está pagado por completo.".
- [ ] Destapar la fecha de entrega de un trabajo liquidado y vencido recalcula el chip en la misma pantalla, sin guardar.
- [ ] El chip Pagado del listado lista los trabajos con el saldo cubierto y no lista los que solo están completados o con saldo.
- [ ] El listado sigue mostrando los siete registros mock y ahora ofrece siete chips de estado.
- [ ] Agregar o eliminar un abono sigue marcando cambios pendientes para el diálogo de descarte.
- [ ] El flujo de estados del módulo 2 en `README.md` menciona el Pagado automático.

## Decisions

- **Sí:** `pagado` derivado, no un valor que se guarde. Es el criterio que ya fijó `PedidoProducto` y el que hace que volver atrás sea automático: borrar un abono, subir el costo de un producto o destapar la fecha de entrega devuelven el trabajo a su estado sin que nadie tenga que corregir nada a mano.
- **Sí:** `completado` le gana a `pagado`. Es el mismo criterio con el que `esPendienteVencido` ya le gana a `completado`: si la producción terminó, el dinero deja de decidir el estado. Además es lo que hace que "Marcar como completado" siempre mueva el chip, en lugar de dejar al usuario pulsando un botón sin ver reacción. El costo es que un trabajo liquidado y completado se lee como Completado; el saldo en 0 sigue visible en el resumen y en el aviso.
- **Sí:** el switch manual se mantiene y también produce el estado Pagado. `saldo` ya devuelve 0 cuando está encendido, así que el getter derivado lo cubre sin código extra, y la alternativa —un trabajo liquidado a mano que se siga leyendo como Pendiente en el listado— se contradice con el aviso "Marcaste este trabajo como pagado." del resumen. Los dos caminos se siguen distinguiendo por ese aviso.
- **Sí:** "Agregar abono" se oculta con el saldo cubierto. SPEC 09 ya decidió que un trabajo liquidado no admite cobros; hasta ahora solo se cumplía a medias, con el switch manual, y un trabajo liquidado por abonos mostraba un botón cuyo formulario solo respondía "Este pedido ya no admite abonos, su saldo está cubierto".
- **No:** ocultar también el ícono de eliminar abono con el saldo cubierto. Es la única salida de un trabajo Pagado: no hay estado manual al que volver, y sin ese ícono el registro quedaría en solo lectura con el saldo en 0 y sin forma de deshacer el abono mal capturado. El detalle de pedido ya agrupa los dos íconos bajo el mismo criterio.
- **No:** renombrar el switch manual. Colorea distinto y los dos se distinguen por el resumen, pero renombrarlo tocaría el copy y las pruebas de un control que ya funciona, y el texto "Pagado" es el que el usuario busca.
- **No:** guardar el estado en la base ni mandarlo al backend. El README lo define como automático; persistirlo reintroduciría el problema de que quede pegado en el registro.
- **No:** agregar una etiqueta de saldo pagada a la card del listado, como la que tiene el listado de productos. El chip ya dice Pagado y una segunda línea repetiría el dato.
- **No:** un `_EstadoBadge` compartido entre el detalle y el listado, ni un `_AbonosCard` compartida. Se decidió igual en SPEC 09 y SPEC 11: cada módulo tiene su propio enum y su propia forma de bloquear los abonos.
- **No:** tocar `mock_manualidades.dart`. Los siete registros ya dan un pagado por anticipo, uno por switch, uno pagado y completado, y uno sin costo.
- **No:** cambiar el aviso "El trabajo está pagado por completo." ni la etiqueta "Estado de cuenta": los dos ya existen y describen exactamente este caso.

## Risks

| Riesgo | Mitigación |
| --- | --- |
| Un trabajo Completado y liquidado deja de leerse como Pagado | Es la decisión explícita de la escalera, y el saldo en 0 sigue en el resumen con su aviso. La alternativa —Pagado le gana— hacía que "Marcar como completado" no moviera el chip. |
| El chip del AppBar y el switch manual se llaman igual | Son piezas distintas con distinto color y rol. Las pruebas usan `_badge`, que busca el chip dentro del AppBar, para no mezclar los dos. |
| El trabajo queda en solo lectura al cubrirse el saldo | El ícono de eliminar abono sobrevive al saldo cubierto, así que deshacer el abono devuelve saldo y estado. Es el mismo criterio del detalle de pedido. |
| `pagado` queda en el enum y alguien lo usa como destino de una transición manual | `estadoEfectivo` nunca devuelve el `estado` sin pasar por la escalera, así que un `copyWith(estado: EstadoManualidad.pagado)` se leería como Pagado pero se guardaría como Pagado en el registro, que es exactamente lo que se quiere evitar. Hoy ningún control lo asigna y la prueba del grupo `modelo` fija que `estado` no cambia. |
| El detalle no avisa al usuario del cambio de estado si no compara antes y después | `_agregarAbono` captura `estadoEfectivo` antes del `setState`; el cruce se detecta en la misma pantalla, sin depender del listado. |

## What is **not** in this spec

- Persistir el estado Pagado o mandarlo desde el backend.
- Mostrar dos estados a la vez en el chip.
- Historial, retiro de los trabajos pagados del listado y el borrado definitivo a los 21 días.
- Corregir el monto o la fecha de un abono ya registrado.
- Un chip de saldo o una tarjeta de abonos compartida en `lib/widgets/`.
- Cambios en el mock de manualidades.
- La paleta del tema: `Pagado` reutiliza el Ciruela Oscuro, no se agrega ningún color.

Cada uno de esos, si llega, va en su propia spec.
