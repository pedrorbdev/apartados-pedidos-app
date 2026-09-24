# SPEC 05 — Nuevo Pedido de Producto (formulario de alta)

> **Status:** Aprobado
> **Depends on:** SPEC 02 (Pedidos de Productos — listado)
> **Date:** 2026-09-23
> **Objective:** Desde la pantalla de Pedidos de Productos, el botón `+` navega a un formulario para registrar un nuevo pedido (cliente, teléfono, producto, fecha solicitada, costo y anticipo); al guardar, el pedido se agrega al listado en memoria con estado Pendiente.

## Scope

**In:**

- `lib/models/pedido_producto.dart` — extender `PedidoProducto` con campos opcionales nullable (`telefono`, `costo`, `anticipo`) y getter `saldo` (`costo − anticipo`). Los registros mock y las cards no cambian (campos con default `null`).
- `lib/screens/nuevo_pedido_producto_screen.dart` — `NuevoPedidoProductoScreen` (`StatefulWidget` con `Form`): captura los campos del README, valida y retorna un `PedidoProducto` nuevo vía `Navigator.pop`.
- `lib/screens/pedidos_productos_screen.dart` — solo el FAB: `onPressed` hace `Navigator.push<PedidoProducto>`; al volver, agrega el pedido a `mockPedidosProductos` + `setState` + SnackBar.

**Out of scope (for future specs):**

- Modificar el listado ni las cards de pedidos (se mantienen exactamente igual).
- Abonos, edición/eliminación de pedidos, historial y transiciones automáticas de estado.
- Supabase / backend / persistencia real (solo memoria).
- UI para mostrar teléfono/costo/saldo en el listado.

## Data model

```dart
// lib/models/pedido_producto.dart
enum EstadoPedido { pendiente, retrasado, entregado, cancelado }

class PedidoProducto {
  final String id;
  final String cliente;
  final String producto;
  final DateTime fechaSolicitada;
  final String usuarioCreador;
  final EstadoPedido estado;
  final String? telefono; // capturado en el form; opcional en el modelo existente
  final double? costo;    // opcional
  final double? anticipo; // opcional

  const PedidoProducto({
    required this.id,
    required this.cliente,
    required this.producto,
    required this.fechaSolicitada,
    required this.usuarioCreador,
    required this.estado,
    this.telefono,
    this.costo,
    this.anticipo,
  });

  double? get saldo {
    if (costo == null) return null;
    return costo! - (anticipo ?? 0);
  }
}
```

Los 10 registros mock de `mock_pedidos_productos.dart` no se tocan: como los nuevos campos son opcionales con default, el constructor `const` existente sigue compilando sin cambios.

Formulario:

- **Obligatorios:** cliente, teléfono, producto, fecha solicitada (selector `showDatePicker`, por defecto hoy).
- **Opcionales:** costo, anticipo (numéricos, ≥ 0; si ambos presentes, `anticipo ≤ costo`).
- **Fijos (no editables):** `estado: EstadoPedido.pendiente`, `usuarioCreador: 'Susy Torres'` (constante `usuarioDemo`, sin auth todavía).
- **`id`:** auto-generado secuencial sobre la longitud del mock (`'p' + (len+1).padLeft(3,'0')`).

## Implementation plan

1. Extender `PedidoProducto` con `telefono`, `costo`, `anticipo` y getter `saldo`. Sin cambios en mock ni listado.
2. Crear `lib/screens/nuevo_pedido_producto_screen.dart`: AppBar "Nuevo Pedido", `Form` con los campos y validadores descritos, botón "Guardar" que valida, construye el `PedidoProducto` y hace `Navigator.pop(context, pedido)`.
3. En `pedidos_productos_screen.dart`, reemplazar el `onPressed` del FAB: esperar `Navigator.push<PedidoProducto>` y, si retorna un pedido, `setState(() => mockPedidosProductos.add(pedido))` + SnackBar de confirmación.
4. Verificar con `flutter analyze` y prueba manual con `flutter run`.

## Acceptance criteria

- [ ] `flutter analyze` no reporta errores.
- [ ] Tocar el FAB `+` abre `NuevoPedidoProductoScreen` (ya no aparece el SnackBar "Agregar registro: próximamente").
- [ ] El form captura cliente, teléfono, producto y fecha (obligatorios) y costo/anticipo (opcionales numéricos).
- [ ] Guardar con campos obligatorios vacíos muestra errores de validación y no navega.
- [ ] El nuevo pedido se crea con `estado` Pendiente y `usuarioCreador` "María López".
- [ ] Guardar correcto regresa a la lista, muestra SnackBar y el nuevo pedido aparece en el listado.
- [ ] Las 10 cards mock existentes se ven idénticas (sin cambios de UI en el listado).
- [ ] `anticipo > costo` (con ambos presentes) no permite guardar.

## Decisions

- **Sí:** extender el modelo con campos opcionales nullable en vez de tocar el mock o las cards; el listado queda intacto por decisión explícita del usuario.
- **Sí:** capturar en el form todos los campos del README (cliente, teléfono, producto, fecha, costo, anticipo), aunque su UI de listado vaya en una spec futura.
- **Sí:** `usuarioCreador` como constante 'María López' hasta que exista auth.
- **Sí:** `Navigator.pop` retorna el `PedidoProducto`; la lista lo agrega a `mockPedidosProductos` + `setState` (persistencia en memoria de sesión).
- **Sí:** estado Pendiente fijo e invisible en el form (estado inicial del README).
- **Sí:** `id` secuencial sobre la longitud del mock.
- **No:** abonos (solo `anticipo` inicial; `saldo = costo − anticipo` sin acumular abonos).
- **No:** editar/eliminar, historial, transiciones automáticas, Supabase.
- **No:** mostrar teléfono/costo/saldo en las cards del listado.

## Risks

| Riesgo                                  | Mitigación                                                               |
| --------------------------------------- | ------------------------------------------------------------------------ |
| El pedido se pierde al reiniciar la app | Esperado: sin backend todavía; documentado en Decisions.                 |
| Campos capturados sin UI en el listado  | Se registra explícitamente su UI como spec futura para evitar sorpresas. |

## What is **not** in this spec

- Modificar el listado/cards de Pedidos de Productos.
- Captura o UI de abonos y saldo con abonos.
- Editar/eliminar pedidos, historial, transiciones automáticas.
- Supabase / backend / persistencia real.

Cada uno de esos, si llega, va en su propia spec.
