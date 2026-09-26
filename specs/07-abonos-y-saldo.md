# SPEC 07 — Abonos y saldo en tiempo real

> **Status:** Aprobado
> **Depends on:** SPEC 06 (Detalle de Pedido de Producto)
> **Date:** 2026-09-25
> **Objective:** Desde el detalle de un pedido de producto se registran abonos (fecha + monto) y se ven listados, con el saldo recalculado en tiempo real según la fórmula del README: costo − anticipo − abonos.

## Scope

**In:**

- `lib/models/abono.dart` (nuevo) — clase `Abono` con `fecha` y `monto`.
- `lib/models/pedido_producto.dart` — campo `List<Abono> abonos` (default `const []`), getter `totalAbonado` y `saldo` pasa a ser `costo − anticipo − totalAbonado` (sigue siendo `null` si `costo == null`).
- `lib/screens/abono_pedido_screen.dart` (nuevo) — `AbonoPedidoScreen`: formulario con fecha (selector `showDatePicker`, por defecto hoy) y monto (requerido, > 0); retorna el `Abono` vía `Navigator.pop`.
- `lib/screens/pedido_producto_detalle_screen.dart` — tarjeta de resumen financiero (costo, anticipo, total abonado, saldo), lista de abonos con fecha y monto, acción "Agregar abono" y acción de eliminar abono con confirmación. Todo bloqueado si el pedido está cerrado.
- `lib/data/mock_pedidos_productos.dart` — enriquecer 4-5 registros con `costo`, `anticipo` y abonos, para poder ver la UI sin capturar datos a mano.

**Out of scope (for future specs):**

- Editar un abono ya registrado (solo agregar y eliminar).
- Saldo en la card del listado, filtros o búsqueda por abono.
- Venta de varios productos en un mismo ticket (solo aplica al módulo de Manualidades).
- Supabase / persistencia real: los abonos viven en memoria junto al pedido.
- Historial de pedidos e historial de auditoría de abonos.

## Data model

```dart
// lib/models/abono.dart
class Abono {
  final DateTime fecha;
  final double monto;

  const Abono({required this.fecha, required this.monto});
}
```

```dart
// lib/models/pedido_producto.dart
class PedidoProducto {
  // ... campos existentes
  final List<Abono> abonos; // default: const []

  double get totalAbonado =>
      abonos.fold<double>(0, (suma, abono) => suma + abono.monto);

  // null cuando el pedido no tiene costo definido: los abonos solo se acumulan.
  double? get saldo {
    if (costo == null) return null;
    return costo! - (anticipo ?? 0) - totalAbonado;
  }
}
```

Convenciones:

- `monto` siempre > 0. No se guardan abonos de $0 ni negativos.
- `fecha` por defecto es hoy; el usuario puede elegir otra dentro del rango 2020–2030, igual que el resto de la app.
- Sin `id` ni `usuario`: la auditoría (`auth.uid()`, `created_at`) es del backend, no de este mock.
- `copyWith` de SPEC 06 debe aceptar `List<Abono>? abonos` para poder reemplazar la lista tras agregar o eliminar.

## Formulario de abono

- **Campos:** fecha (readOnly + `showDatePicker`, default hoy) y monto (`TextInputType.numberWithOptions(decimal: true)`).
- **Validadores:** monto requerido ("Este campo es obligatorio"), numérico ("Ingresa un número válido") y mayor que 0 ("Debe ser mayor a 0").
- **Botón "Guardar"** (`FilledButton`, `AppColors.primary`): valida y hace `Navigator.pop(context, Abono(fecha: fecha, monto: monto))`.

## UI en el detalle

- **Tarjeta de resumen financiero** (arriba del formulario de edición):
  - Con `costo` definido: Costo, Anticipo, Total abonado y **Saldo** (destacado; color `AppColors.alert` si el saldo es ≤ 0, `AppColors.primary` si es > 0).
  - Sin `costo`: se muestra "Sin costo definido" + "Total abonado" acumulado, sin línea de saldo (README: "Si no hay costo definido, los abonos solo se acumulan").
- **Lista de abonos** (debajo de la tarjeta): una fila por abono con `dd/MM/yyyy`, monto y botón de eliminar (icono `Icons.delete_outline`). Orden: del más reciente al más antiguo. Estado vacío: "Sin abonos registrados".
- **Agregar abono:** botón que empuja `AbonoPedidoScreen`; al volver, si el resultado no es `null`, `setState` con `copyWith(abonos: [...pedido.abonos, abono])` y SnackBar de confirmación. El saldo se recalcula en el mismo frame porque los getters leen de la lista.
- **Eliminar abono:** `AlertDialog` de confirmación; al confirmar, `setState` con `copyWith(abonos: [...] filtrado)` y SnackBar.
- **Pedidos cerrados:** si `esCerrado`, el botón de agregar abono y los botones de eliminar se ocultan o deshabilitan; la lista de abonos se muestra en solo lectura.

## Datos mock

`mock_pedidos_productos.dart`: agregar `costo`, `anticipo` y abonos a 4-5 de los 10 registros (por ejemplo `p001`, `p003`, `p005`, `p007`, `p009`), de forma que al menos uno tenga saldo en $0, uno tenga saldo positivo y uno se quede sin costo definido. Los 5 restantes no se tocan.

## Implementation plan

1. Crear `lib/models/abono.dart` con la clase `Abono`. `flutter analyze` sigue limpio.
2. Añadir `List<Abono> abonos` a `PedidoProducto` (con `const []` por defecto), `totalAbonado` y la nueva fórmula de `saldo`; extender `copyWith` con el parámetro `abonos`. Todos los registros existentes siguen compilando sin cambios.
3. Crear `lib/screens/abono_pedido_screen.dart`: AppBar "Nuevo Abono", `Form` con fecha y monto, validadores y `Navigator.pop(context, abono)`.
4. En `pedido_producto_detalle_screen.dart`, añadir la tarjeta de resumen con costo/anticipo/total abonado/saldo, y la lista de abonos con estado vacío.
5. En el detalle, conectar "Agregar abono" con `Navigator.push<Abono>` y actualizar el pedido con `copyWith`; confirmar con SnackBar.
6. En el detalle, conectar el borrado de abono con `AlertDialog` de confirmación y actualizar la lista con `copyWith`.
7. En el detalle, deshabilitar agregar/eliminar abonos cuando el pedido esté cerrado.
8. Enriquecer 4-5 registros de `mock_pedidos_productos.dart` con costo, anticipo y abonos.
9. Verificar con `flutter analyze` y recorrido manual con `flutter run`.

## Acceptance criteria

- [ ] `flutter analyze` no reporta errores.
- [ ] El detalle muestra costo, anticipo, total abonado y saldo del pedido.
- [ ] Con `costo == null` el detalle muestra "Sin costo definido" y el total abonado, y no muestra la línea de saldo.
- [ ] "Agregar abono" abre `AbonoPedidoScreen` con la fecha de hoy por defecto.
- [ ] Guardar un abono con monto vacío, no numérico o ≤ 0 muestra el error correspondiente y no navega.
- [ ] Tras agregar un abono, el saldo baja exactamente por el monto del abono en la misma pantalla, sin reiniciar la app.
- [ ] El abono recién registrado aparece en la lista de abonos con su fecha y monto.
- [ ] La lista de abonos está ordenada del más reciente al más antiguo.
- [ ] Un pedido sin abonos muestra "Sin abonos registrados".
- [ ] Eliminar un abono pide confirmación; al confirmar, desaparece de la lista y el saldo vuelve a subir.
- [ ] Un pedido entregado o cancelado no permite agregar ni eliminar abonos.
- [ ] Los 4-5 registros mock enriquecidos se ven con saldo y abonos sin capturar datos a mano.
- [ ] La card del listado no muestra saldo ni número de abonos.
- [ ] Los filtros de búsqueda, estado y rango de fechas del listado siguen funcionando.

## Decisions

- **Sí:** `List<Abono>` dentro de `PedidoProducto` en vez de una lista global por `pedidoId`. Mantiene `saldo` como getter de una línea y migra después a una tabla Supabase con `pedido_id`.
- **Sí:** agregar y eliminar abonos, pero no editarlos. Eliminar cubre el error de captura; editar un abono se registra como simple agregarlo.
- **Sí:** saldo `null` (y texto "Sin costo definido") cuando el pedido no tiene costo, siguiendo el README literal.
- **Sí:** bloquear el `costo` por debajo de lo ya pagado (`anticipo + abonos`), coherente con la regla de SPEC 06 que hoy solo mira el anticipo.
- **Sí:** `Abono` sin `id` ni `usuario`; la auditoría es responsabilidad del backend.
- **Sí:** los abonos se agregan a la lista del pedido con `copyWith` y el detalle mantiene una copia de trabajo mientras está abierto.
- **Sí:** enriquecer el mock para poder validar la UI sin captura manual.
- **No:** un `id` incremental para cada abono; no aporta nada sin persistencia.
- **No:** saldo o contador de abonos en la card del listado (SPEC 05 decidió dejarla intacta).
- **No:** editar abonos, agrupar varios productos en un ticket, Supabase, historial de auditoría.

## Risks

| Riesgo                                                        | Mitigación                                                                                             |
| ------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------ |
| Acumulación de errores de punto flotante con muchos abonos    | Se suman `double`; si aparece ruido de centavos, SPEC futura revisa si hace falta `int` en centavos.   |
| La lista de abonos queda desincronizada de la lista principal | Ambas comparten la misma instancia en `mockPedidosProductos`; el detalle solo trabaja sobre una copia. |
| Eliminar abonos es difícil de revertir                        | `AlertDialog` de confirmación obligatorio antes de quitar.                                             |
| `saldo` cambia de contrato y rompe consumidores previos       | Solo lo consume el detalle; el listado nunca lo usa.                                                   |

## What is **not** in this spec

- Editar abonos ya registrados.
- Saldo en la card del listado, filtros o búsqueda por abono.
- Venta de varios productos en un mismo ticket.
- Historial de pedidos, historial de auditoría de abonos, Supabase / persistencia real.

Cada uno de esos, si llega, va en su propia spec.
