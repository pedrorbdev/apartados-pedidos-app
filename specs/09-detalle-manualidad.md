# SPEC 09 — Detalle de Pedido de Manualidad

> **Status:** Aprobado
> **Depends on:** SPEC 03 (Pedidos de Manualidades), SPEC 06 (Detalle de Pedido de Producto), SPEC 07 (Abonos y saldo), SPEC 08 (Nuevo Pedido de Manualidad)
> **Date:** 2026-09-28
> **Objective:** Al tocar una card del listado de Pedidos de Manualidades se abre el detalle del trabajo con toda su información, editable en línea, con abonos (monto y fecha), saldo recalculado en tiempo real y las transiciones manuales a Completado, Entregado y Cancelado.

## Scope

**In:**

- `lib/models/manualidad.dart` — `costo` deja de ser un campo guardado y pasa a ser un getter derivado de `productos`; se agregan `List<Abono> abonos`, `copyWith`, `redondearMonto` y los getters `totalAbonado`, `totalPagado`, `saldo`, `topeAbono`, `esCerrado`, `esPendienteVencido` y `estadoEfectivo`.
- `lib/data/mock_manualidades.dart` — reescrito: cada registro recibe `productos` (cuya suma conserva el costo actual), `telefono` y, según el caso, `anticipo`, `abonos` y `pagado`. Se agrega un séptimo registro sin costo definido para poder ver el caso "sin tope".
- `lib/screens/manualidad_detalle_screen.dart` (nuevo) — `ManualidadDetalleScreen({required Manualidad manualidad})`: cabecera, resumen financiero, tarjeta de abonos, formulario inline, control de imágenes y los tres botones de estado. Devuelve la `Manualidad` por `popRoute`.
- `lib/widgets/control_imagenes.dart` (nuevo) — extrae de `nuevo_pedido_manualidad_screen.dart` la zona de imágenes con borde punteado, el bottom sheet de origen, la tira de miniaturas, la deduplicación por ruta y el `retrieveLostData()`. Lo usan el alta y el detalle.
- `lib/screens/nuevo_pedido_manualidad_screen.dart` — borra `costo: _costoTotal` de la construcción del modelo y reemplaza su bloque de imágenes por `ControlImagenes`.
- `lib/screens/manualidades_screen.dart` — la card se vuelve clickeable; al volver con resultado, el registro se reemplaza en `mockManualidades` localizado por `id`.
- `test/validaciones_test.dart` — tres pruebas puras en el grupo `modelo` y un grupo nuevo `detalle de manualidad`.
- `test/confirmar_salida_test.dart` — grupo nuevo `detalle de manualidad`.

**Out of scope (for future specs):**

- Editar el anticipo desde el detalle: se captura en el alta y el detalle solo lo muestra.
- Pantalla de Historial y el retiro de los estados terminales del listado.
- Selector de estado, estado reversible y retorno de Entregado a Pendiente.
- `especificaciones`: el campo quedó vestigial, nada lo captura ni lo muestra.
- Subir las imágenes a Supabase Storage o copiarlas a un almacenamiento permanente.
- Persistencia real, Supabase, `pg_cron` y auditoría `auth.uid()` / `created_at`.
- El módulo de Apartados.

## Data model

```dart
// lib/models/manualidad.dart
class Manualidad {
  // ... campos sin cambios: id, cliente, producto, fechaEntrega, estado,
  // creadoPor, createdAt, telefono, especificaciones, pagado, imagenes
  final List<ProductoManualidad> productos;
  final List<Abono> abonos; // nuevo; default: const []

  const Manualidad({
    // ... parámetros existentes, sin el campo costo
    this.productos = const [],
    this.abonos = const [],
  });

  // El costo ya no se guarda: se deriva de los productos.
  double? get costo => totalProductos(productos);

  static double redondearMonto(double monto) =>
      (monto * 100).roundToDouble() / 100;

  static double? totalProductos(List<ProductoManualidad> productos) {
    // ... igual que hoy
  }

  static String resumenProductos(List<ProductoManualidad> productos) {
    // ... igual que hoy
  }

  double get totalAbonado =>
      abonos.fold<double>(0, (suma, abono) => suma + abono.monto);

  double get totalPagado => (anticipo ?? 0) + totalAbonado;

  // null cuando ningún producto define costo: no hay saldo ni tope.
  double? get saldo {
    final costoTotal = costo;
    if (costoTotal == null) {
      return null;
    }
    return redondearMonto(costoTotal - totalPagado);
  }

  // 0 cuando el trabajo está pagado o el saldo ya está cubierto;
  // null cuando no hay costo definido, en cuyo caso no hay tope.
  double? get topeAbono {
    if (pagado) {
      return 0;
    }
    final saldoActual = saldo;
    if (saldoActual == null) {
      return null;
    }
    return saldoActual > 0 ? saldoActual : 0;
  }

  // Estado terminal: no admite cambios de estado ni abonos.
  bool get esCerrado =>
      estado == EstadoManualidad.entregado ||
      estado == EstadoManualidad.cancelado;

  // El README define Retrasado como automático al superar la fecha de entrega.
  bool get esPendienteVencido {
    if (estado != EstadoManualidad.pendiente) {
      return false;
    }
    final limite = DateTime(fechaEntrega.year, fechaEntrega.month, fechaEntrega.day);
    return DateTime.now().isAfter(limite);
  }

  EstadoManualidad get estadoEfectivo =>
      esPendienteVencido ? EstadoManualidad.retrasado : estado;

  Manualidad copyWith({
    String? cliente,
    String? telefono,
    String? producto,
    DateTime? fechaEntrega,
    EstadoManualidad? estado,
    Object? anticipo = _sinCambio,
    bool? pagado,
    List<String>? imagenes,
    List<ProductoManualidad>? productos,
    List<Abono>? abonos,
  });
}
```

Convenciones:

- `costo` desaparece como parámetro del constructor. En el mismo commit se borra `costo: _costoTotal` del alta y los seis `costo:` del mock, reemplazados por `productos:`. No queda ningún `costo:` en el código.
- `producto` **sigue siendo un campo guardado**: es el resumen `"Vaso y 2 más"` que pinta la card del listado. El detalle lo recalcula con `Manualidad.resumenProductos(_productos)` al guardar. Solo `costo` se deriva, porque de él dependen el saldo, el tope de abono y las validaciones.
- `copyWith` usa el mismo centinela `Object _sinCambio` de `PedidoProducto` para el campo anulable `anticipo`. `creadoPor` y `createdAt` no son parametrizables: son de auditoría.
- `abonos` y `productos` se guardan con `List.unmodifiable`, igual que en el alta.
- `Abono` no cambia: se reutiliza `lib/models/abono.dart` tal cual, con `fecha` y `monto` y sin `id` ni `usuario`.
- `AbonoPedidoScreen` no cambia: ya recibe `saldoDisponible` y sus tres mensajes de saldo (sin costo definido, liquidado, saldo pendiente) son válidos para una manualidad.

## Pantalla de detalle

- **AppBar:** "Detalle del pedido" con el badge de estado a la derecha, usando las extensiones `EstadoManualidad.label` y `EstadoManualidad.color`, que ya existen.
- **Cabecera** (card blanca, espejo de la del detalle de pedido): cliente, resumen de productos, teléfono y "Registrado por: `<creadoPor>`". `creadoPor` y `createdAt` son de solo lectura.
- **Resumen financiero** (card, espejo de `_ResumenFinancieroCard`):
  - Costo, Anticipo, Total abonado y **Saldo** destacado.
  - Sin costo definido: "Sin costo definido" en `AppColors.alert` y solo el total abonado, sin línea de saldo.
  - Etiqueta del saldo: `saldo < 0` → "Saldo a favor del cliente"; `saldo == 0` → "Estado de cuenta"; `saldo > 0` → "Saldo pendiente".
  - Avisos: saldo negativo → el mismo texto del detalle de pedido; `saldo == 0` con costo definido → "El trabajo está pagado por completo." en `AppColors.primary`; sin costo definido con abonos → "El trabajo no tiene costo definido, los abonos solo se acumulan."
  - Con `pagado == true` se muestra además "Marcaste este trabajo como pagado." en `AppColors.primary`, para que se distinga de un saldo que se cubre solo.
- **Abonos** (card): una fila por abono con `formatearFecha(abono.fecha)`, `formatearMonto(abono.monto)` y `Icons.delete_outline`, ordenada de la más reciente a la más antigua; estado vacío "Sin abonos registrados". Botón "Agregar abono" (`OutlinedButton.icon`, `AppColors.secondary`) que empuja `AbonoPedidoScreen(saldoDisponible: manualidad.topeAbono)`; al volver, `setState` con `copyWith(abonos: [...abonos, abono])` y SnackBar "Abono de $X registrado". Si el monto superara el `topeAbono` (no debería, el formulario lo bloquea), se avisa con SnackBar en `AppColors.alert` y el abono no se registra. Eliminar un abono pide confirmación con `confirmarAccion` (título "¿Eliminar este abono?", mensaje con monto y fecha, "Sí, eliminar") y avisa con SnackBar.
- **Abonos bloqueados:** con `pagado == true` o `esCerrado`, se ocultan "Agregar abono" y los `IconButton` de eliminar; la lista queda en solo lectura.
- **Formulario inline** (`Form` con `canPop: popScopeCanPop` y `onPopInvokedWithResult: onPopInvoked`, mixin `ConfirmarSalida`): cliente (requerido), teléfono (requerido) y fecha de entrega (readOnly + `showDatePicker`, rango 2020–2030).
- **Productos:** el mismo bloque del alta — tarjetas con nombre, nota y costo, toque para editar, `X` para quitar, botón "Agregar producto" y la barra de "Costo total" — alimentado por una copia de la lista del registro y por `ProductoManualidadScreen(costoObligatorio: _pagado)`. Quitar un producto es inmediato, sin diálogo, como en el alta.
- **Switch "Pagado":** `SwitchListTile` igual que en el alta, sin subtítulo. Encenderlo exige que el costo total sea mayor que 0 y descarta el anticipo (`anticipo: null`); volver a apagarlo restituye el anticipo que traía el registro.
- **Imágenes:** `ControlImagenes` con la lista del registro. Quitar una imagen es inmediato, sin diálogo.
- **Guardar cambios** (`FilledButton.icon`, `AppColors.primary`): único botón de guardado de la pantalla. Llama a `popRoute(manualidad.copyWith(...))` pasando `producto: Manualidad.resumenProductos(_productos)`.
- **Estados** (debajo del botón de guardado, `OutlinedButton.icon`, `vertical: 16` como en el detalle de pedido): "Marcar como completado" (`Icons.task_alt`, `AppColors.primary`), "Marcar como entregado" (`Icons.check_circle_outline`, `AppColors.primary`) y "Marcar como cancelado" (`Icons.cancel_outlined`, `AppColors.alert`). Cada uno pasa por `confirmarAccion` con título en forma de pregunta y un mensaje en segunda persona del plural que nombra el trabajo y su consecuencia ("El trabajo de Lucía quedará como completado."). Los tres se ocultan cuando `esCerrado`.

## Reglas de guardado

`_guardar` no cierra la pantalla si:

1. El `Form` tiene errores → se desplaza al primer error con `Scrollable.ensureVisible` y se avisa con SnackBar "Revisa los campos marcados antes de guardar" (`AppColors.alert`).
2. No queda ningún producto → el bloque de productos muestra "Agrega al menos un producto al pedido" y se desplaza hasta él.
3. `pagado == true` con costo total 0 o indefinido → la barra de "Costo total" muestra "Ingresa el costo de al menos un producto".
4. El costo total queda menor a lo ya pagado (`anticipo + abonos`) → la barra de "Costo total" muestra "El costo no cubre lo ya pagado" y un SnackBar da el detalle. Se evalúa con `validarCostoSinSaldoNegativo`, pasando `valorCosto: _costoTotal?.toString()`, `valorAnticipo: _manualidad.anticipo?.toString()` y `totalAbonado: _manualidad.totalAbonado`.

Los dos errores de la barra son de una línea y solo aparecen tras un intento de guardar, con el mismo patrón `_intentoGuardar` del alta: la barra reserva su alto para no desplazar los botones de estado, y el `ConstrainedBox(minHeight: 38)` del aviso de productos se replica para que el texto de dos líneas no mueva el formulario.

## Cambios sin guardar

`hayCambios` es `true` si cambió cualquiera de estos respecto al estado con el que se abrió la pantalla:

- Texto de cliente o teléfono.
- Fecha de entrega.
- `pagado`.
- Lista de productos (longitud o contenido).
- Lista de imágenes.
- Lista de abonos (`listEquals` contra la lista inicial).
- `estado`.

El detalle trabaja sobre su propia versión del registro: agregar o quitar productos, imágenes y abonos, y cambiar el estado, se aplican con `copyWith` sobre esa copia. "Guardar cambios" la devuelve al listado; el botón atrás con cambios pendientes pide confirmación de descarte.

## Control de imágenes compartido

```dart
// lib/widgets/control_imagenes.dart
class ControlImagenes extends StatefulWidget {
  const ControlImagenes({
    super.key,
    required this.imagenes,
    required this.onChanged,
  });

  final List<String> imagenes;
  final ValueChanged<List<String>> onChanged; // recibe la lista completa
}
```

- Es el bloque de imágenes de `nuevo_pedido_manualidad_screen.dart` movido tal cual: la zona punteada, sus dos estados (vacía y compacta), la tira de miniaturas, el `showModalBottomSheet` de origen y el `CustomPainter` del borde pasan a este archivo como widgets privados.
- El control es dueño del `ImagePicker`: galería con `pickMultiImage`, cámara con `pickImage`, `maxWidth: 1600` e `imageQuality: 85`, la deduplicación por ruta y el `retrieveLostData()` del `initState`.
- `onChanged` se dispara siempre con la lista completa, para que el padre la reemplace en un `setState` y `hayCambios` la compare contra su instantánea inicial.
- El alta y el detalle dejan de mantener lógica del `image_picker`; ambos conservan su lista en un `List<String>`.

## Listado (cambios mínimos)

- `_ManualidadCard` se envuelve en un `InkWell` que emite la `Manualidad` que recibe; el `Card` conserva elevación, color y paddings.
- El `onTap` hace `Navigator.push<Manualidad>` al detalle. Si el resultado no es `null`, `setState(() => mockManualidades[indice] = resultado)` donde el índice sale de `indexWhere((m) => m.id == id)` con el `id` capturado en el closure, igual que hace el listado de productos. No se usa el índice de la lista visible: `_filtradas` es una copia y sus posiciones no coinciden con las de `mockManualidades`.
- Búsqueda por cliente, chips de los cinco estados, filtro por rango de fechas, estado vacío y FAB quedan intactos. Entregado y Cancelado se siguen listando.

## Datos mock

`mock_manualidades.dart`: los registros conservan cliente, `fechaEntrega`, `estado`, `creadoPor` y `createdAt`. Se reemplaza cada `costo:` por `productos:` y se agregan `telefono`, `anticipo`, `abonos` y `pagado` según esta tabla. Los ids pasan de `'1'`…`'6'` a `'m001'`…`'m007'`, para que el `'m###'` que genera el alta no sea el único con ese formato; el siguiente id generado por el alta pasa a ser `m008`.

| id | cliente | estado | costo total | anticipo | abonos | pagado | qué muestra |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `m001` | Ana Torres | pendiente | 450 | 150 | 1 × 100 | no | saldo 200 con tope |
| `m002` | Carlos Mendoza | retrasado | 320 | 320 | — | no | liquidado por anticipo |
| `m003` | Lucía Fernández | completado | 280 | — | 1 × 280 | no | liquidado por abono |
| `m004` | Pedro Gutiérrez | entregado | 120 | 120 | — | no | terminal, sin acciones |
| `m005` | Elena Castro | pendiente | 390 | — | — | sí | pagado, sin abonos |
| `m006` | Ricardo Salas | cancelado | 600 | 200 | 1 × 150 | no | terminal con saldo 250 |
| `m007` | Rosa Delgado | pendiente | sin definir | — | — | no | sin tope, admite abonos |

Reglas de los productos:

- La suma de los costos de cada registro con costo definido es exactamente el `costo` que el mock ya tenía (450, 320, 280, 120, 390, 600), para que la lista y el detalle muestren las mismas cifras.
- Cada producto lleva nombre y, cuando aporta algo, nota; el nombre del producto principal es el texto que hoy está en `producto`, de modo que el resumen de la card se parece lo más posible al actual.
- `m007` tiene dos productos **sin** costo, que es lo que deja el total del pedido indefinido.
- Los abonos usan fechas de 2026 anteriores a la fecha de entrega de cada registro.

## Implementation plan

1. En `lib/models/manualidad.dart`, quitar el parámetro `costo` del constructor y agregar el getter `costo`, `redondearMonto`, el campo `abonos`, `copyWith` y los getters derivados. En el mismo paso borrar `costo: _costoTotal` del alta y los `costo:` del mock, dándoles `productos:` que sumen lo mismo. `dart analyze lib` limpio y la app arranca.
2. En `test/validaciones_test.dart`, agregar al grupo `modelo` tres pruebas puras: el costo se deriva de los productos, el saldo descuenta anticipo y abonos, y el tope de abono es 0 con `pagado` y nulo sin costo definido. `flutter test` en verde confirma que el modelo no rompió nada.
3. Enriquecer `mock_manualidades.dart` con `productos`, `telefono`, `anticipo`, `abonos` y `pagado` según la tabla, y agregar el registro `m007`. El listado muestra las mismas siete cards, ahora con productos reales.
4. Crear `lib/widgets/control_imagenes.dart` con el bloque de imágenes extraído y convertir el alta para usarlo con `onChanged`. `dart analyze lib` limpio y el alta sigue agregando y quitando imágenes igual que antes.
5. Crear `lib/screens/manualidad_detalle_screen.dart` en solo lectura: AppBar con el badge, cabecera, resumen financiero y lista de abonos con su estado vacío. La pantalla compila aunque todavía no se navegue hasta ella.
6. En el detalle, agregar el formulario inline (cliente, teléfono, fecha de entrega), el bloque de productos, el switch "Pagado", `ControlImagenes` y el botón "Guardar cambios" con `popRoute`. Prueba manual: editar el cliente, guardar y ver el cambio en la lista.
7. En el detalle, conectar "Agregar abono" con `AbonoPedidoScreen` y el borrado con `confirmarAccion`, y ocultar ambas acciones con `pagado` o `esCerrado`.
8. En el detalle, agregar los tres botones de estado con `confirmarAccion` y ocultarlos con `esCerrado`.
9. En el detalle, aplicar las reglas de guardado (producto vacío, `pagado` sin costo y costo menor a lo ya pagado) con el `_intentoGuardar` de la barra de "Costo total".
10. En `manualidades_screen.dart`, hacer la card clickeable, navegar al detalle y reemplazar el registro en `mockManualidades` por `id`. Prueba manual: abrir un pedido, marcarlo como completado, guardar y ver el badge en la card.
11. En `test/validaciones_test.dart`, agregar el grupo `detalle de manualidad` con las pruebas de saldo, abonos, estado terminal y reglas de guardado.
12. En `test/confirmar_salida_test.dart`, agregar el grupo `detalle de manualidad` con el guardia de cambios sin guardar.
13. Verificar con `dart analyze lib test` y `flutter test`.

## Acceptance criteria

- [ ] `dart analyze lib test` no reporta errores y toda la suite de `flutter test` está en verde.
- [ ] Tocar una card de `ManualidadesScreen` abre `ManualidadDetalleScreen`.
- [ ] El detalle muestra cliente, resumen de productos, teléfono, estado, "Registrado por" y los read-only `creadoPor` y `createdAt`.
- [ ] El resumen financiero muestra costo, anticipo, total abonado y saldo, y el saldo baja exactamente por el monto de cada abono sin reiniciar la app.
- [ ] Con `pagado: true` el resumen lo distingue de un saldo cubierto solo y no aparecen "Agregar abono" ni los botones de eliminar abono.
- [ ] Un trabajo entregado o cancelado no muestra los tres botones de estado.
- [ ] Un trabajo con fecha de entrega vencida y estado Pendiente se muestra como Retrasado en el detalle, y guardar persiste ese estado.
- [ ] Editar un producto desde el detalle recalcula la barra de "Costo total" en el momento.
- [ ] Quitar el último producto y pulsar "Guardar cambios" muestra el error y no cierra la pantalla.
- [ ] Encender "Pagado" con el costo total en 0 muestra el error en la barra de "Costo total" y no guarda.
- [ ] Bajar el costo total por debajo de lo ya pagado muestra el error y no guarda.
- [ ] Guardar con cliente o teléfono vacíos muestra el error y no cierra la pantalla.
- [ ] "Agregar abono" abre `AbonoPedidoScreen` con la fecha de hoy y el saldo pendiente en su tarjeta.
- [ ] Un abono mayor al saldo pendiente muestra el error y no se registra.
- [ ] El abono registrado aparece en la lista con su fecha y monto, y el saldo se actualiza en la misma pantalla.
- [ ] La lista de abonos está ordenada de la más reciente a la más antigua.
- [ ] Eliminar un abono pide confirmación y, al confirmar, desaparece de la lista y el saldo vuelve a subir.
- [ ] Un trabajo sin abonos muestra "Sin abonos registrados".
- [ ] Un trabajo sin costo definido muestra "Sin costo definido" y el total abonado, sin línea de saldo, y admite un abono de cualquier monto.
- [ ] "Marcar como completado" pide confirmación y, al confirmar, el badge pasa a Completado.
- [ ] "Marcar como entregado" y "Marcar como cancelado" piden confirmación y cambian el estado del mismo modo.
- [ ] Editar productos o cambiar el estado desde el detalle se refleja al volver al listado, incluido el resumen de productos de la card.
- [ ] Agregar o quitar una imagen desde el detalle se refleja al volver a la lista, y quitarla no pide confirmación.
- [ ] Volver atrás con cambios sin guardar pide confirmación de descarte y el registro del listado queda intacto.
- [ ] "Guardar cambios" cierra sin diálogo y devuelve la manualidad actualizada al listado.
- [ ] El listado sigue mostrando los siete registros mock con los cinco estados, sus chips, la búsqueda y el filtro por fechas.
- [ ] El alta de manualidad sigue funcionando igual: mismos campos, mismo `producto` resumido y `id` generado `m008`.
- [ ] Las imágenes del alta y del detalle comparten `ControlImagenes` y se comportan igual que antes de la extracción.

## Decisions

- **Sí:** `costo` como getter derivado de `productos`. Era una copia congelada que ningún widget leía; con abonos y productos editables, un valor guardado se desincronizaría del saldo. Toca modelo, alta y mocks y elimina la clase de bug.
- **Sí:** `abonos` dentro de `Manualidad` y los getters espejo de `PedidoProducto` (`totalAbonado`, `totalPagado`, `saldo`, `topeAbono`). El saldo se recalcula en el mismo frame porque los getters leen de la lista.
- **Sí:** `redondearMonto` como static en `Manualidad`, con el mismo cuerpo de una línea de `PedidoProducto`. Importar el modelo de productos desde el de manualidades para redondear sería una dependencia falsa; mover el helper a `lib/widgets/validacion_pedido.dart` lo mezclaría con los validadores y se difiere.
- **Sí:** `pagado` bloquea los abonos. `topeAbono` devuelve 0 y se ocultan "Agregar abono" y el eliminar: es el mismo criterio que ya usa el detalle de pedido cuando el saldo llega a cero, y un trabajo liquidado no admite cobros.
- **Sí:** el switch "Pagado" sí se edita en el detalle, pero el anticipo no. Al encenderlo el anticipo se descarta (`anticipo: null`) igual que en el alta, y al apagarlo vuelve el que traía el registro, para que la acción sea reversible.
- **Sí:** tres botones de estado con `confirmarAccion`, sin selector y sin reversa. `esCerrado` los oculta. Decir exactamente qué va a pasar es más claro que un menú con cuatro opciones.
- **Sí:** `esPendienteVencido` solo normaliza `pendiente` → `retrasado`, como `PedidoProducto`. Un trabajo completado con la fecha vencida sigue completado: la producción terminó y el retraso ya no cambia nada.
- **Sí:** los estados terminales **siguen en el listado**. No existe Historial, así que ocultarlos dejaría fuera de la vista los cuatro registros de `m004` a `m007` sin ninguna pantalla adonde llegar.
- **Sí:** el detalle trabaja sobre una copia y "Guardar cambios" la devuelve, como en el detalle de pedido. Un abono se pierde si el usuario sale sin guardar; es el comportamiento ya asumido en el módulo hermano y el guardia de `ConfirmarSalida` avisa.
- **Sí:** los dos errores de la barra de "Costo total" son de una línea y solo aparecen tras el intento de guardar. Así no se desplaza el bloque de botones ni se rompe el test que compara la posición del switch antes y después de guardar.
- **Sí:** `validarCostoSinSaldoNegativo` se reutiliza para el costo derivado, pasándole `_costoTotal?.toString()`. Es el mismo wart que ya arrastra el alta; la firma del validador no se toca en esta spec.
- **Sí:** extraer `ControlImagenes` a `lib/widgets/control_imagenes.dart`. El bloque del alta tiene el `CustomPainter` del borde, el bottom sheet, la deduplicación y `retrieveLostData`: duplicarlo en el detalle serían unas 150 líneas copiadas, y el `CustomPainter` ya estaba marcado para extracción cuando apareciera un segundo call site.
- **Sí:** el mock se reescribe con productos, anticipos y abonos repartidos, más un séptimo registro sin costo definido, para poder ver saldo pendiente, liquidado, pagado, terminal y sin tope sin capturar datos a mano.
- **Sí:** una sola spec y no dos, al contrario que 06/07. El resumen financiero, el switch "Pagado" y el tope de abonos se definen juntos: partir la funcionalidad dejaría un detalle a medio hacer y una segunda spec que edita las mismas líneas.
- **No:** editar el anticipo desde el detalle. Se captura en el alta; hacerlo editable obligaría a decidir qué pasa con la regla "no puede superar el costo" en una pantalla donde el costo es derivado y no es un campo.
- **No:** selector de estado ni retorno de Entregado a Pendiente. La reversa exige decidir qué ocurre con el saldo y con los abonos de un trabajo ya entregado.
- **No:** un badge de estado compartido en `lib/widgets/`. El detalle de manualidad lleva su propio `_EstadoBadge` privado con las extensiones `label` y `color`; el de productos ya tiene el suyo con otro enum, y unificar los dos es otro refactor.
- **No:** `especificaciones`. Nada lo captura ni lo muestra; la nota libre vive en cada producto.
- **No:** pantalla de Historial ni retiro de estados terminales del listado.
- **No:** subir imágenes a Storage ni copiar los archivos fuera de la caché.
- **No:** persistencia, Supabase, `pg_cron` y auditoría real.

## Risks

| Riesgo | Mitigación |
| --- | --- |
| Un abono se pierde si el usuario sale sin guardar | Es el comportamiento ya asumido en el detalle de pedido. El guardia de `ConfirmarSalida` avisa antes de descartar y el `SnackBar` deja claro que quedó registrado en la pantalla. |
| El saldo en memoria queda desfasado si se edita el costo y no se guarda | Se acepta, igual que en el detalle de pedido: el listado solo cambia al volver con resultado. |
| Convertir `costo` en getter rompe el alta y el mock | Modelo, alta y mock cambian en el mismo paso, y las tres pruebas puras del grupo `modelo` fijan el contrato nuevo. |
| El detalle es más alto que la superficie de prueba de 800×600 | El helper de tests redimensiona la vista a 900×2400, igual que hace `_abrirManualidad` con el alta. |
| `ControlImagenes` mueve lógica que hoy funciona | El control entrega la misma lista que antes; la suite existente y `dart analyze` cubren el resto del formulario. |
| `retrieveLostData()` del control marca el detalle como sucio al abrirlo | Solo ocurre si Android mató la `Activity` durante una captura; pedir confirmación de descarte es justo lo que corresponde en ese caso. |
| `especificaciones` sigue en el modelo sin uso | Fuera de alcance y documentado: una spec de datos puede quitarla cuando se conecte la persistencia. |

## What is **not** in this spec

- Editar el anticipo desde el detalle.
- Selector de estado, estado reversible y retorno de Entregado a Pendiente.
- Pantalla de Historial y el retiro de los estados terminales del listado.
- `especificaciones`, que sigue siendo un campo vestigial.
- Subir las imágenes a Supabase Storage o copiarlas a un almacenamiento permanente.
- Persistencia real, Supabase, `pg_cron` y auditoría `auth.uid()` / `created_at`.
- El módulo de Apartados.

Cada uno de esos, si llega, va en su propia spec.
