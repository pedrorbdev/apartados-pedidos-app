# SPEC 10 — Nuevo Apartado

> **Status:** Aprobado
> **Depends on:** SPEC 04 (Apartados), SPEC 08 (Nuevo Pedido de Manualidad), SPEC 09 (Detalle de Manualidad)
> **Date:** 2026-09-28
> **Objective:** El FAB del listado de Apartados abre un formulario de alta que registra el cliente, sus productos con costo obligatorio y un abono inicial opcional, con el vencimiento precargado a dos meses y corregible, y el apartado se agrega al listado en memoria.

## Scope

**In:**

- `lib/models/producto_apartado.dart` (nuevo) — `ProductoApartado {String nombre, double costo, String nota = ''}`. El costo es `double` no nulable: en un apartado el costo es obligatorio, así que el tipo ya no puede representar "sin costo definido".
- `lib/models/apartado.dart` — reescritura. `Apartado` deja de guardar `estado`, `total` y `saldo`, y gana `telefono`, `List<ProductoApartado> productos` y `List<Abono> abonos`. `vencimiento` sigue siendo un campo: es la excepción a la regla de los dos meses. Getters `total`, `totalAbonado`, `saldo`, `resumenProductos` y `estado`; statics `redondearMonto`, `resumenProductos` y `vencimientoPorDefecto`. `ApartadoEstado` gana `color` y la card lo consume.
- `lib/data/mock_apartados.dart` — reescritura: se borran `estado:`, `total:` y `saldo:` y se agregan `telefono`, `productos` y `abonos` a los 12 registros, conservando el total y el saldo actuales.
- `lib/screens/producto_apartado_screen.dart` (nuevo) — nombre, costo obligatorio y nota. Recibe el producto a editar o `null` y lo devuelve con `popRoute`.
- `lib/screens/nuevo_apartado_screen.dart` (nuevo) — el formulario de alta, con el mixin `ConfirmarSalida`.
- `lib/screens/apartados_screen.dart` — el FAB pasa del Snackbar "próximamente" a `Navigator.push<Apartado>` con `setState` sobre `mockApartados` y Snackbar de confirmación; la card gana la línea de resumen de productos y el bloque financiero con total y saldo en la misma línea.
- `test/validaciones_test.dart` y `test/confirmar_salida_test.dart` — los grupos que se detallan en Acceptance criteria.

**Out of scope (for future specs):**

- Pantalla de detalle del apartado (tocar una card) y toda edición de un registro existente.
- Registrar abonos posteriores al alta: viven en el detalle.
- Switch "Pagado" o cualquier liquidación manual en el alta.
- Nota a nivel de apartado e imágenes de referencia.
- Historial, borrado definitivo a los 21 días, `pg_cron`, Supabase y auditoría `auth.uid()` / `created_at`.
- Unificar `ProductoManualidad` y `ProductoApartado` en un tipo compartido.

## Data model

```dart
// lib/models/producto_apartado.dart
class ProductoApartado {
  final String nombre;
  final double costo;
  final String nota;

  const ProductoApartado({
    required this.nombre,
    required this.costo,
    this.nota = '',
  });
}
```

```dart
// lib/models/apartado.dart
enum ApartadoEstado {
  activo('Activo'),
  retrasado('Retrasado'),
  liquidado('Liquidado');

  const ApartadoEstado(this.label);
  final String label;

  // activo: AppColors.primary, retrasado: AppColors.alert,
  // liquidado: AppColors.secondary
  Color get color;
}

class Apartado {
  final String id;
  final String cliente;
  final String creadoPor;
  final DateTime fechaCreacion;
  final DateTime vencimiento;
  final String telefono; // nuevo; default: ''
  final List<ProductoApartado> productos; // nuevo; default: const []
  final List<Abono> abonos; // nuevo; default: const []

  const Apartado({
    required this.id,
    required this.cliente,
    required this.creadoPor,
    required this.fechaCreacion,
    required this.vencimiento,
    this.telefono = '',
    this.productos = const [],
    this.abonos = const [],
  });

  static double redondearMonto(double monto) =>
      (monto * 100).roundToDouble() / 100;

  // Regla del README: la fecha de vencimiento no se ingresa, se calcula
  // sumando exactamente 2 meses a la fecha de creación. Vive acá para que el
  // alta la precargue. Recorta contra el último día del mes destino:
  // 31/12/2026 -> 28/02/2027.
  static DateTime vencimientoPorDefecto(DateTime fechaCreacion) {
    // ... sumar 2 meses al mes/año y recortar el día
  }

  static String resumenProductos(List<ProductoApartado> productos) {
    // '' si la lista está vacía, el nombre si tiene uno,
    // '<nombre> y N más' si tiene varios. Mismo criterio que
    // Manualidad.resumenProductos.
  }

  // El total ya no se guarda: se deriva de los productos.
  double get total => /* suma de costos, redondeada a centavos */;

  double get totalAbonado =>
      abonos.fold<double>(0, (suma, abono) => suma + abono.monto);

  // Nunca negativo: un abono nunca puede superar el total, y el recorte es la
  // red que lo garantiza.
  double get saldo => /* max(0, redondearMonto(total - totalAbonado)) */;

  String get resumenProductos => Apartado.resumenProductos(productos);

  // Estado estrictamente automático (README): no se modifica a mano.
  ApartadoEstado get estado {
    if (saldo <= 0) {
      return ApartadoEstado.liquidado;
    }
    if (esDiaAnterior(vencimiento, ahoraEnZonaBase())) {
      return ApartadoEstado.retrasado;
    }
    return ApartadoEstado.activo;
  }
}
```

El getter `estado` es la "evaluación en tiempo de consulta" que pide el README para el backend, con el mismo criterio que `esPendienteVencido` de `Manualidad`. Los tres estados que la app ya pinta se conservan.

La comparación es **día contra día y por el reloj de la zona compartida** (`lib/data/reloj.dart`), no contra la medianoche con `DateTime.now().isAfter(limite)`: eso marcaba `retrasado` a todo el día vencido desde las 00:00:01. Ahora el día de vencimiento entero sigue `activo` y el atraso empieza al día siguiente.

## Formulario de alta

`NuevoApartadoScreen` sigue el esqueleto de `nuevo_pedido_manualidad_screen.dart`: `Form` con `canPop: popScopeCanPop` y `onPopInvokedWithResult: onPopInvoked`, mixin `ConfirmarSalida`, cierre con `popRoute`.

- **AppBar:** "Nuevo Apartado".
- **Cliente** (requerido, `TextCapitalization.words`) y **Teléfono** (requerido, `TextInputType.phone`), con los mismos helpers que los otros dos altas.
- **Vencimiento:** `TextFormField` `readOnly` que abre `showDatePicker` con `firstDate: ahoraEnZonaBase()`, precargado con `Apartado.vencimientoPorDefecto(ahoraEnZonaBase())` y helper "Por defecto 2 meses desde hoy". No hay campo de fecha de creación: `fechaCreacion` es `ahoraEnZonaBase()`, como en los otros dos módulos, y el usuario nunca edita una fecha de auditoría. Los tres son el reloj de la zona compartida y no `DateTime.now()`: en un dispositivo mal configurado, el "hoy" del formulario abriría el picker en el día vecino.
- **Bloque de productos:** título "Productos del apartado", botón "Agregar producto", tarjetas con nombre, nota y `formatearMonto(costo)`, toque para editar y `IconButton` de `Icons.delete_outline` para quitar, sin confirmación. El aviso de lista vacía replica el `ConstrainedBox(minHeight: 38)` del alta de manualidad: "Agrega al menos un producto al apartado" tras un intento de guardar, si no el texto neutro.
- **Barra de total:** "Total del apartado", siempre numérica. No existe el estado "Sin costo definido" porque el costo del producto es obligatorio, y por lo tanto la barra no tiene copy de error: si falta un producto, el error vive en el aviso de arriba, que ya reserva su alto.
- **Abono inicial (opcional):** `TextFormField` numérico con `_abonoKey` y helper "Ej. 500". El validador es local a la pantalla: si el campo está vacío devuelve `null`; si todavía no hay productos devuelve "Agrega un producto con su costo antes de capturar el abono"; en el resto delega en `validarAbonoContrahSaldo(valorMonto: value, saldoDisponible: _costoTotal)`, que ya formatea el mensaje con el tope. Después de cada alta, edición o baja de producto se llama `_revalidarAbono()`.
- **Guardar:** único botón de la pantalla, `FilledButton.icon` con `AppColors.primary`, igual que en los otros dos altas.

### Reglas de guardado

`_guardar` no cierra la pantalla si:

1. El `Form` tiene errores → se desplaza al primer error con `Scrollable.ensureVisible` y se avisa con Snackbar "Revisa los campos marcados antes de guardar" (`AppColors.alert`).
2. No queda ningún producto → el bloque de productos muestra el error y se desplaza hasta él.

Si pasa, construye el `Apartado` y lo devuelve con `popRoute`:

- `id: 'A-${(mockApartados.length + 1).toString().padLeft(3, '0')}'`, que mantiene el formato del mock y produce `A-013`.
- `creadoPor: usuarioDemo`, el mismo valor que usan los otros dos formularios.
- El abono inicial, si se capturó, entra como `Abono(fecha: DateTime.now(), monto: parseMonto(...))` en la lista `abonos`, y no como un campo separado: en apartados no existe el concepto de anticipo.
- `productos` y `abonos` se pasan con `List.unmodifiable`.

### Cambios sin guardar

`hayCambios` es `true` si cambió cualquiera de estos respecto al estado con el que se abrió la pantalla:

- Texto de cliente, teléfono o abono inicial.
- Lista de productos (longitud o contenido).
- Fecha de vencimiento.

Como el vencimiento viene precargado, la comparación es contra `_vencimientoInicial`: abrir el formulario y salir sin tocar nada no abre el diálogo de descarte.

## Listado (cambios mínimos)

- El FAB empuja `Navigator.push<Apartado>`; si el resultado no es `null`, `setState` sobre `mockApartados` y Snackbar de confirmación, igual que hace `ManualidadesScreen`.
- `_ApartadoCard` gana la línea `apartado.resumenProductos` cuando no está vacía, y el bloque financiero pasa a un solo `Row` con `MainAxisAlignment.spaceBetween`: "Total: `$X`" a la izquierda y "Saldo: `$Y`" a la derecha, con el saldo en negrita. Ambos usan `formatearMonto`, así que la card deja de llevar su propio `toStringAsFixed(2)`.
- `Registrado por`, `Vencimiento` y `_EstadoChip` se mantienen; el chip pasa a tomar el color de `estado.color` y su `switch` local desaparece.
- Búsqueda por cliente, chips de estado, filtro por rango de fechas, estado vacío y el color del FAB quedan intactos. Los filtros leen `apartado.estado`, `apartado.vencimiento` y `apartado.cliente`, los tres siguen existiendo con el mismo tipo, así que no se tocan.
- Tocar una card no hace nada todavía: el detalle es de la spec siguiente.

## Datos mock

`mock_apartados.dart` conserva `id`, `cliente`, `creadoPor`, `fechaCreacion` y `vencimiento` de los 12 registros. Los 12 vencimientos que ya tiene el mock son exactamente `fechaCreacion + 2 meses`, así que ese valor no cambia; lo que se borra es `estado:`, `total:` y `saldo:`, y lo que se agrega es `telefono`, `productos` y `abonos`.

| id | cliente | productos (costo) | abonos (monto) | saldo | estado que resulta |
| --- | --- | --- | --- | --- | --- |
| `A-001` | Rosa Méndez | Licuadora 750, Vaso 250, Cubiertos 200 | 400 (18/09) | 800 | Activo |
| `A-002` | Carlos Ruiz | Ventilador 500, Abanico 400 | 400 (20/07) | 500 | Retrasado |
| `A-003` | Lucía Fernández | Colchón 1500 | 750 (01/06), 750 (15/07) | 0 | Liquidado |
| `A-004` | Miguel Torres | Lavadora 1800, Sábanas 700 | 1000 (10/09) | 1500 | Activo |
| `A-005` | Sofía Herrera | Sartén 400, Olla 300 | 400 (30/05) | 300 | Retrasado |
| `A-006` | Pedro Castillo | Bicicleta 1800 | — | 1800 | Activo |
| `A-007` | Elena Vargas | Sofá 2400, Mesa 800 | 1600 (01/04), 1600 (08/05) | 0 | Liquidado |
| `A-008` | Jorge Medina | Microondas 700, Vajilla 400 | 150 (02/09) | 950 | Activo |
| `A-009` | Valeria Ríos | Celular 1400, Audífonos 600 | 800 (20/03) | 1200 | Retrasado |
| `A-010` | Andrés Salazar | Zapatos 600 | 400 (25/09) | 200 | Activo |
| `A-011` | Carla Jiménez | Bolso 500, Zapatos 450 | 950 (20/07) | 0 | Liquidado |
| `A-012` | Roberto Paredes | Licuadora 900, Sartén 500 | 400 (18/09) | 1000 | Activo |

Reglas de los datos:

- La suma de los costos de cada registro es exactamente el `total` que el mock ya tenía, y la suma de sus abonos es `total - saldo`, así que ningún registro cambia de cifra ni de chip: los doce muestran el mismo estado que antes con la derivación nueva.
- `A-006` queda como el caso "sin abonos", con saldo igual al total.
- `A-003`, `A-007` y `A-011` quedan liquidados por abonos, no por un campo de estado.
- Las fechas de los abonos caen entre la fecha de creación del registro y hoy.
- `telefono` se completa con un número ficticio por cliente. No se muestra en la card; queda disponible para el detalle.

## Implementation plan

1. Crear `lib/models/producto_apartado.dart`. `dart analyze lib` limpio.
2. Reescribir `lib/models/apartado.dart` con el modelo de arriba: quitar `estado`, `total` y `saldo`, agregar `telefono`, `productos` y `abonos`, y agregar `redondearMonto`, `vencimientoPorDefecto`, `resumenProductos`, `total`, `totalAbonado`, `saldo`, `resumenProductos`, `estado` y el `color` del enum. La app no compila todavía: `apartados_screen.dart` sigue pidiendo los campos que se fueron.
3. En `test/validaciones_test.dart`, agregar al grupo `modelo` las pruebas puras del nuevo modelo: el total se deriva de los productos, el saldo descuenta los abonos, el saldo nunca queda negativo, las tres ramas de `estado`, el recorte de mes de `vencimientoPorDefecto` y el `resumenProductos`. `flutter test` en verde confirma el contrato antes de tocar pantallas.
4. Aplicar la tabla de arriba a `lib/data/mock_apartados.dart`. Los doce registros vuelven a compilar y el listado los muestra igual que antes, ahora con productos.
5. Conectar `apartados_screen.dart` con el modelo nuevo: `_formatoFecha` pasa a `formatearFecha`, `_EstadoChip` usa `estado.color` y la card gana el resumen de productos y el bloque de total y saldo. La app arranca y la lista se ve igual salvo por las dos líneas nuevas.
6. Crear `lib/screens/producto_apartado_screen.dart`, copia de `producto_manualidad_screen.dart` sin el flag `costoObligatorio`: el costo siempre es obligatorio, así que el validador rechaza `null` y `<= 0` con "Ingresa el costo del producto" y el label es "Costo". `dart analyze lib` limpio.
7. Crear `lib/screens/nuevo_apartado_screen.dart` con cliente, teléfono, vencimiento, el bloque de productos, la barra de total, el abono inicial y el botón "Guardar" con sus reglas. La pantalla compila aunque todavía no se navegue hasta ella.
8. En `apartados_screen.dart`, reemplazar el Snackbar del FAB por `Navigator.push<Apartado>`, `setState` y Snackbar de confirmación. Prueba manual: registrar un apartado con dos productos y una seña, y ver la card nueva con su total y su saldo.
9. En `test/validaciones_test.dart`, agregar los grupos `alta de apartado`, `producto de apartado` y `lista de apartados`.
10. En `test/confirmar_salida_test.dart`, agregar el grupo `nuevo apartado` con el helper que redimensiona la vista a 900×2400.
11. Verificar con `dart analyze lib test` y `flutter test`, y aplicar `dart format` solo sobre los archivos tocados.

## Acceptance criteria

- [ ] `dart analyze lib test` no reporta errores y toda la suite de `flutter test` está en verde.
- [ ] Tocar el FAB de Apartados abre el formulario y ya no aparece el Snackbar "Agregar registro: próximamente".
- [ ] Guardar el registro lo devuelve por `popRoute` y la card nueva aparece en el listado con Snackbar de confirmación.
- [ ] El `id` generado sigue el formato del mock: el primer alta produce `A-013`.
- [ ] Cliente y teléfono vacíos muestran el error y no cierran la pantalla.
- [ ] Un producto sin costo muestra "Ingresa el costo del producto" y no se guarda.
- [ ] Guardar sin productos muestra "Agrega al menos un producto al apartado" y no cierra la pantalla, y el bloque de abajo no se desplaza.
- [ ] El vencimiento aparece precargado a dos meses desde hoy y se puede corregir tocando el campo.
- [ ] El date picker no ofrece fechas anteriores a hoy, así que ningún registro guarda un vencimiento anterior a su fecha de creación.
- [ ] El total de la barra es la suma de los costos de los productos y se recalcula al agregar, editar o quitar un producto.
- [ ] Un abono inicial mayor al total muestra el error del tope y no deja guardar.
- [ ] Un abono inicial igual al total guarda el apartado con saldo 0 y estado Liquidado.
- [ ] Un abono inicial capturado deja el saldo de la card reducido por ese monto.
- [ ] `Apartado.vencimientoPorDefecto(DateTime(2026, 12, 31))` devuelve `2027-02-28`.
- [ ] `Apartado.estado` devuelve `liquidado` con saldo 0, `retrasado` con saldo mayor a 0 y vencimiento vencido, y `activo` en el resto; ningún estado se puede cambiar a mano.
- [ ] El saldo nunca es negativo, ni con un abono que iguala el total ni con uno que lo supera.
- [ ] Los doce apartados del mock conservan su total, su saldo y su chip, y ahora muestran el resumen de sus productos.
- [ ] La card muestra total y saldo en la misma línea.
- [ ] Salir con texto, con productos o tras corregir el vencimiento pide confirmación de descarte; abrir y salir sin tocar nada cierra sin preguntar.
- [ ] La búsqueda por cliente, los chips de estado y el filtro por rango de fechas siguen filtrando igual.
- [ ] El alta de pedidos de productos y la de manualidades no cambian de comportamiento.

## Decisions

- **Sí:** `ProductoApartado` como clase propia, aunque su forma sea idéntica a `ProductoManualidad`. Un `ProductoManualidad` dentro de un `Apartado` mentiría sobre su nombre, y unificar los tres módulos mezclaría un refactor con un alta nueva. Se acepta el costo: ya existe un wart conocido con `redondearMonto` duplicado entre `Manualidad` y `PedidoProducto`, y esta copia lo suma.
- **Sí:** el costo del producto es obligatorio y no nulable. Sin costo no hay saldo, ni saldo mayor a 0 para el Retrasado, ni Liquidado por saldo 0. El tipo lo hace explícito y `total` nunca es nulo, así que `saldo` no arrastra la rama `null` que tiene `Manualidad`.
- **Sí:** `total`, `totalAbonado`, `saldo`, `resumenProductos` y `estado` derivados, y `vencimiento` guardado. Es el mismo criterio de SPEC 09: un valor guardado que se recalcula en otro lado se desincroniza. `vencimiento` es la excepción, porque el usuario puede corregirlo y una regla que se puede saltar no puede vivir en un getter.
- **Sí:** `vencimientoPorDefecto` como static del modelo y no como helper del formulario. La regla de los dos meses es del dominio, no de esta pantalla: el detalle y la spec de persistencia la van a necesitar.
- **Sí:** el saldo se recorta en 0. El README exige saldo no negativo en pedidos; aquí el recorte es una red, porque la regla de hecho la impone `validarAbonoContrahSaldo` y el alta.
- **Sí:** `estado` se evalúa en tiempo de consulta contra el reloj de la zona compartida. El README descarta el `pg_cron` como única opción y acepta la evaluación en tiempo de consulta, y es el mismo criterio que `esPendienteVencido` de `Manualidad`. **Corregido:** la comparación original era `DateTime.now().isAfter(limite)` contra la medianoche del vencimiento, con lo que `A-001` pasaba a Retrasado el mismo 18/11/2026 a las 00:00:01; ahora se comparan días con `esDiaAnterior` y el efecto buscado es que `A-001` pase a Retrasado recién el 19/11/2026, sin tocar código.
- **Sí:** sin switch "Pagado". El README dice que el estado no se modifica manualmente, y un abono inicial que cubre el total produce `Liquidado` por la regla: un control más que duplicaría la misma condición en otro lugar.
- **Sí:** el abono inicial es un `Abono` con la fecha de hoy, no un `anticipo`. El README solo habla de abonos en este módulo, y por eso el campo reusa `validarAbonoContrahSaldo` y no `validarAnticipoSinSaldoNegativo`, cuyo copy habla de anticipo.
- **Sí:** la barra de total no muestra "Sin costo definido" ni copy de error. El costo obligatorio hace inválido el primer caso, y el segundo movería el bloque de abajo: el error de producto faltante vive en el aviso, que ya reserva sus 38px con el mismo `ConstrainedBox` que el alta de manualidad.
- **Sí:** `usuarioDemo` como `creadoPor`. Los tres formularios de alta usan el mismo valor; capturarlo sería un campo más para un dato que la auditoría real va a traer de `auth.uid()`.
- **Sí:** total y saldo en la misma línea de la card, y el resumen de productos arriba. Sin el resumen, un apartado recién creado en la app se vería igual que uno vacío.
- **Sí:** una sola spec con el refactor del modelo. Registrar productos obliga a decidir qué pasa con `total` y `saldo`; dejar el modelo a medias y arreglarlo después es la forma de crear el bug que SPEC 09 ya corrigió en el módulo hermano.
- **No:** pantalla de detalle y toda edición de registros existentes. Este spec es solo el alta; el detalle es el siguiente, y es el que va a necesitar `copyWith`.
- **No:** `copyWith` en `Apartado`. No lo necesita el alta, ni el mock, ni las pruebas: agregarlo ahora sería código sin un solo call site.
- **No:** registrar abonos desde el alta más de uno. La lista de abonos existe en el modelo para que el detalle la use; en el alta se captura a lo sumo la seña inicial.
- **No:** nota a nivel de apartado. El texto libre vive en la nota de cada producto, como en `Manualidad`.
- **No:** imágenes de referencia, que son un exclusivo de manualidades.
- **No:** una fecha de creación editable. La excepción del vencimiento se resuelve por el lado del vencimiento, no falseando la fecha de auditoría.
- **No:** mover el FAB de Apartados a otra pantalla ni tocar la navegación del Home.

## Risks

| Riesgo | Mitigación |
| --- | --- |
| Derivar `saldo` rompe la card y los filtros hasta que el mock se reescriba | Modelo, pruebas puras y mock cambian en los pasos 2 a 4, antes de tocar la lista, y las pruebas del grupo `modelo` fijan el contrato nuevo. |
| Los estados del mock dependen de la fecha de hoy | Es el comportamiento pedido, pero implica que ningún test puede afirmar "A-001 está activo" sin fijar el reloj. Las pruebas de `estado` arman apartados propios con vencimientos relativos a `DateTime.now()`, y la tabla del mock se verifica una sola vez, hoy. |
| El formulario es más alto que la superficie de prueba de 800×600 | El helper de `confirmar_salida_test.dart` redimensiona la vista a 900×2400, igual que hace `_abrirManualidad`, y usa `ensureVisible` antes de cada toque. |
| `max(0, ...)` oculta un abono mal capturado en vez de delatarlo | Hoy es imposible: `validarAbonoContrahSaldo` bloquea el monto sobre el tope. Queda anotado para cuando el saldo se calcule sobre datos de Supabase. |
| Un vencimiento corregido a mano no es rastreable | Fuera de alcance sin persistencia. Cuando exista, el `created_at` del registro y su fecha de vencimiento van a poder compararse. |
| Agregar copy de error a la barra de total rompería el layout | La barra queda en una línea y sin errores por decisión; cualquier copy nuevo tiene que ir en un slot que ya reserve su alto, como el `ConstrainedBox` del aviso de productos. |

## What is **not** in this spec

- Pantalla de detalle del apartado y toda edición de un registro existente.
- `copyWith` en `Apartado`, que necesita la spec de detalle.
- Registrar abonos posteriores al alta.
- Switch "Pagado" o liquidar un apartado desde el alta.
- Nota a nivel de apartado e imágenes de referencia.
- Historial, borrado definitivo a los 21 días, `pg_cron`, Supabase y auditoría `auth.uid()` / `created_at`.
- Unificar `ProductoManualidad` y `ProductoApartado` en un tipo compartido.

Cada uno de esos, si llega, va en su propia spec.
