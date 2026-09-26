# SPEC 06 — Detalle de Pedido de Producto (editar y cambiar estado)

> **Status:** Aprobado
> **Depends on:** SPEC 02 (Pedidos de Productos — listado), SPEC 05 (Nuevo Pedido de Producto)
> **Date:** 2026-09-25
> **Objective:** Al tocar una card del listado de Pedidos de Productos se abre el detalle del pedido con toda su información editable inline, y desde ahí se puede cambiar el estado a Entregado o Cancelado (transiciones terminales), con el cálculo de Retrasado aplicado en memoria.

## Scope

**In:**

- `lib/models/pedido_producto.dart` — añadir `copyWith`, el getter `esCerrado` (entregado o cancelado) y el getter `esPendienteVencido` (`fechaSolicitada` anterior a hoy). No se agregan campos nuevos: `telefono`, `costo`, `anticipo` y `nota` ya existen desde SPEC 05.
- `lib/screens/pedido_producto_detalle_screen.dart` (nuevo) — `PedidoProductoDetalleScreen` (`StatefulWidget`): muestra la información completa del pedido, permite editarla inline con un botón "Guardar cambios" y expone dos acciones de estado ("Marcar como entregado" / "Marcar como cancelado") con `AlertDialog` de confirmación.
- `lib/screens/pedidos_productos_screen.dart` — `_PedidoCard` recibe `onTap` y navega al detalle; al volver, si el resultado no es `null`, `setState` reemplaza el pedido en `mockPedidosProductos` por índice; `_filtrados` excluye los estados cerrados; el badge muestra Retrasado cuando `esPendienteVencido`.

**Out of scope (for future specs):**

- Abonos (registro, lista, saldo en tiempo real) — SPEC 07.
- Pantalla de Historial (solo lectura) y el borrado definitivo a 21 días.
- Persistencia real / Supabase: todo sigue en memoria.
- Transición Retrasado definitiva (cron job / backend): aquí solo se calcula al abrir el detalle.
- Editar o eliminar pedidos completos, y cambiar el saldo de la card del listado.

## Data model

Este spec **no introduce estructuras nuevas**: reutiliza `PedidoProducto` de SPEC 02/05 y solo agrega miembros auxiliares al modelo.

```dart
// lib/models/pedido_producto.dart
class PedidoProducto {
  // ... campos existentes sin cambios (id, cliente, producto, fechaSolicitud,
  // usuarioCreador, estado, telefono, costo, anticipo, nota)

  PedidoProducto copyWith({
    String? cliente,
    String? telefono,
    String? producto,
    DateTime? fechaSolicitada,
    EstadoPedido? estado,
    double? costo,
    double? anticipo,
    String? nota,
  });

  // Estado terminal: ya no admite cambios de estado ni abonos.
  bool get esCerrado =>
      estado == EstadoPedido.entregado || estado == EstadoPedido.cancelado;

  // El README define Retrasado como automático si la fecha actual supera
  // la fecha solicitada. Se evalúa en memoria al momento de abrir el detalle.
  bool get esPendienteVencido =>
      estado == EstadoPedido.pendiente &&
      DateTime.now().isAfter(DateTime(
        fechaSolicitada.year,
        fechaSolicitada.month,
        fechaSolicitada.day,
      ));
}
```

Convención de `copyWith`: replica el patrón habitual de nullable — los parámetros omitidos conservan el valor actual. Por eso, para borrar la `nota` el detalle debe pasar `nota: null` mediante un parámetro sentinela o reasignar la nota vacía a `null` al construir; el detalle se encarga de normalizar `''` → `null` antes de llamar a `copyWith`.

El getter `saldo` **no se toca en este spec** (`costo − anticipo`); SPEC 07 le resta los abonos.

## Pantalla de detalle

- **AppBar:** título "Detalle del pedido" y el badge de estado a la derecha.
- **Cabecera:** cliente, producto y "Registrado por: <usuarioCreador>".
- **Formulario inline** con los mismos campos y validadores que `nuevo_pedido_producto_screen.dart`:
  - Obligatorios: cliente, teléfono, producto, fecha solicitada (`showDatePicker`).
  - Opcionales: costo, anticipo (numéricos ≥ 0), nota (multilínea, hasta 3 líneas).
  - Regla de costo: no se puede guardar si el costo nuevo es menor a lo ya pagado (`anticipo`); con abonos (SPEC 07) la regla pasa a ser `costo ≥ anticipo + abonos`. El texto del validador menciona "lo ya pagado".
- **Botón "Guardar cambios"** (`FilledButton`, `AppColors.primary`): valida y hace `Navigator.pop(context, pedidoActualizado)`.
- **Acciones de estado:** dos botones solo visibles si `!esCerrado`.
  - "Marcar como entregado" → `AlertDialog` de confirmación → `estado = EstadoPedido.entregado`.
  - "Marcar como cancelado" → `AlertDialog` de confirmación → `estado = EstadoPedido.cancelado`.
  - No hay selector/dropdown de estado: `pendiente` es el estado inicial y `retrasado` es automático.
- **Estado Retrasado:** al abrir el detalle, si `esPendienteVencido` es `true`, el pedido se trabaja internamente como Retrasado (badge y card de la lista lo muestran) sin escribir el cambio de forma permanente; al guardar o cambiar de estado se persiste el estado resultante.

## Listado (cambios mínimos)

- `_PedidoCard` se vuelve clickeable (`InkWell` con `onTap`) y emite el `PedidoProducto` que recibe.
- El `onTap` de la lista hace `Navigator.push<PedidoProducto>` al detalle; si el resultado no es `null`, `setState(() => mockPedidosProductos[indice] = resultado)`.
- `_filtrados` filtra también por `!p.esCerrado`, de modo que los pedidos entregados o cancelados desaparecen del listado (README: pasan al historial, SPEC futura).
- El badge de estado evalúa primero `esPendienteVencido` antes que `estado == pendiente`.

## Implementation plan

1. En `lib/models/pedido_producto.dart`, añadir `copyWith`, `esCerrado` y `esPendienteVencido`. Sin cambios en el mock ni en el listado: `flutter analyze` sigue limpio.
2. Crear `lib/screens/pedido_producto_detalle_screen.dart` en modo solo lectura: AppBar, cabecera, badge de estado y los valores actuales de todos los campos en una lista de filas. Botón "Guardar cambios" deshabilitado por ahora. Prueba manual: abrir desde el listado todavía no navega; la screen se compila.
3. Convertir las filas de solo lectura en `TextFormField` precargados con los mismos validadores de `nuevo_pedido_producto_screen.dart`; implementar "Guardar cambios" con `Navigator.pop(context, pedido.copyWith(...))`.
4. Añadir al detalle los botones "Marcar como entregado" y "Marcar como cancelado" con `AlertDialog` de confirmación; ocultarlos cuando `esCerrado`.
5. En `pedidos_productos_screen.dart`, hacer la card clickeable, navegar al detalle y reemplazar el registro en `mockPedidosProductos` por índice al volver.
6. En `_filtrados`, excluir estados cerrados; en el badge, evaluar `esPendienteVencido` antes que `pendiente`. Prueba manual: marcar un pedido como entregado desaparece del listado.
7. Verificar con `flutter analyze` y recorrido manual con `flutter run`.

## Acceptance criteria

- [ ] `flutter analyze` no reporta errores.
- [ ] Tocar una card de `PedidosProductosScreen` abre `PedidoProductoDetalleScreen`.
- [ ] El detalle muestra cliente, teléfono, producto, fecha solicitada, costo, anticipo, nota, estado y usuario creador.
- [ ] Editar cliente, teléfono, producto, fecha o nota y pulsar "Guardar cambios" devuelve al listado con los valores nuevos visibles en la card.
- [ ] Guardar con cliente, teléfono o producto vacíos muestra los errores de validación y no navega.
- [ ] No se puede guardar un `costo` menor a lo ya pagado (el validador bloquea y no navega).
- [ ] "Marcar como entregado" pide confirmación y, al confirmar, el estado pasa a Entregado.
- [ ] "Marcar como cancelado" pide confirmación y, al confirmar, el estado pasa a Cancelado.
- [ ] Una vez en Entregado o Cancelado, los dos botones de estado desaparecen y el estado no puede cambiarse.
- [ ] El detalle no ofrece un selector de estado: solo las dos acciones manuales.
- [ ] Un pedido con `fechaSolicitada` anterior a hoy y estado Pendiente se muestra como Retrasado en el detalle y en su card.
- [ ] Tras volver de un estado terminal, el pedido ya no aparece en el listado.
- [ ] Los filtros de búsqueda, estado y rango de fechas del listado siguen funcionando.
- [ ] La card del listado mantiene su diseño actual (no muestra saldo ni abonos).

## Decisions

- **Sí:** dividir la petición original en dos specs (esta y SPEC 07) para que cada una sea commiteable y verificable por separado.
- **Sí:** `copyWith` + reemplazo por índice en `mockPedidosProductos`; mantiene la inmutabilidad que ya usa el modelo y no obliga a tocar el patrón de SPEC 05.
- **Sí:** el detalle devuelve el `PedidoProducto` actualizado por `Navigator.pop` y la lista hace `setState`; reutiliza el patrón de propagación de SPEC 05.
- **Sí:** edición inline en el detalle en vez de una pantalla aparte; el caso común es corregir un campo y no cambia de pantalla.
- **Sí:** los pedidos cerrados desaparecen del listado (README), sin implementar todavía el historial.
- **Sí:** Entregado y Cancelado son terminales, sin reversa; un pedido entregado o cancelado queda inmutable.
- **Sí:** Retrasado se calcula en memoria al abrir el detalle (`esPendienteVencido`), no se persiste hasta que el usuario guarde o cambie el estado.
- **Sí:** reglas de validadores replicadas de `nuevo_pedido_producto_screen.dart` en vez de extraerlas a un helper compartido; la duplicación es pequeña y el refactor queda para otra spec.
- **No:** un selector de estado con los cuatro valores. El usuario corrigió este punto: Pendiente es inicial automático, Retrasado es automático y solo Entregado/Cancelado son seleccionables.
- **No:** editar o eliminar el pedido completo; solo se editan sus campos.
- **No:** abonos ni saldo en tiempo real (SPEC 07), historial, Supabase, refactor de validadores.

## Risks

| Riesgo                                                        | Mitigación                                                                                |
| ------------------------------------------------------------- | ----------------------------------------------------------------------------------------- |
| `copyWith` con parámetros nullable no permite borrar un campo | El detalle normaliza `''` a `null` antes de llamar a `copyWith`.                          |
| El Retrasado calculado se pierde al salir sin guardar         | Se acepta: es lógica de presentación; la automatización real llega con el backend.        |
| El índice usado para reemplazar el pedido queda desfasado     | El índice se captura en el closure del `onTap` de la card concreta, no se busca por `id`. |
| La card pierde su ripple/estilo al volverse clickeable        | Se envuelve el `Card` en `InkWell` conservando elevación, color y paddings.               |

## What is **not** in this spec

- Abonos, lista de abonos y saldo en tiempo real (SPEC 07).
- Pantalla de Historial y el borrado definitivo a 21 días.
- Transición Retrasado con cron job / Supabase.
- Editar o eliminar pedidos, mostrar saldo en la card del listado.
- Supabase / persistencia real.

Cada uno de esos, si llega, va en su propia spec.
