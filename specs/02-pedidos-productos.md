# SPEC 02 — Pantalla Pedidos de Productos (listado)

> **Status:** Draft
> **Depends on:** 01-pantalla-home
> **Date:** 2026-09-21
> **Objective:** Desde el Home, al tocar "Pedidos de Productos", navegar a una pantalla con el listado de pedidos (datos mock en memoria) con buscador y filtros (estado + rango de fechas) funcionales. Cada registro muestra el usuario del sistema que lo registró y su estado.

## Scope

**In:**

- `lib/models/pedido_producto.dart` — `enum EstadoPedido { pendiente, retrasado, entregado, cancelado }` y modelo `PedidoProducto` (id, cliente, producto, fechaSolicitada, usuarioCreador, estado).
- `lib/data/mock_pedidos_productos.dart` — lista en memoria de ~10 registros mock variados.
- `lib/screens/pedidos_productos_screen.dart` — `PedidosProductosScreen` (StatefulWidget) con buscador, filtros y lista.
- `home_screen.dart` — agregar `WidgetBuilder? builder` a `HomeModule` y `onTap` en la tarjeta para navegar solo al módulo de productos (los otros dos siguen sin acción).

**Out of scope (for future specs):**

- Screen de detalle de un registro.
- Crear/editar/eliminar pedidos.
- Historial y reglas de transición automática de estados (Cron/backend).
- Supabase / backend / persistencia.

## Data model

```dart
enum EstadoPedido { pendiente, retrasado, entregado, cancelado }

class PedidoProducto {
  final String id;
  final String cliente;
  final String producto;
  final DateTime fechaSolicitada;
  final String usuarioCreador;   // usuario del sistema que registró el pedido (mock)
  final EstadoPedido estado;
}
```

Mock: ~10 registros con clientes/productos/fechas variadas (algunas pasadas para ejercitar "Retrasado" y el filtro por fechas) y 3–4 usuarios creadores distintos (p.ej. María López, Juan Pérez, Ana Gómez).

## Filtros y búsqueda (funcionales, combinables con AND)

- **Buscador**: `TextField` que filtra por `cliente` y `producto` (substring, case-insensitive).
- **Filtro por estado**: `ChoiceChip`/`FilterChip` — Todos, Pendiente, Retrasado, Entregado, Cancelado.
- **Filtro por rango de fechas**: botón que abre `showDateRangePicker`; filtra `fechaSolicitada` dentro del rango (inclusive).
- Combinación: búsqueda + estado + rango se aplican juntos sobre la lista; si no hay resultados, se muestra un estado vacío ("Sin resultados").

## UI por registro (card)

- Título: cliente.
- Subtítulo: producto · fecha (dd/MM/yyyy).
- Fila inferior: "Registrado por: <usuarioCreador>" (icono de persona).
- Badge de estado con color:
  - Pendiente → `AppColors.secondary`
  - Retrasado → `AppColors.alert`
  - Entregado → `AppColors.primary`
  - Cancelado → `AppColors.alert`

## Implementation plan

1. Crear `lib/models/pedido_producto.dart` (enum + modelo).
2. Crear `lib/data/mock_pedidos_productos.dart` (lista mock).
3. Crear `lib/screens/pedidos_productos_screen.dart` (buscador + filtros + lista + estado vacío).
4. Modificar `lib/screens/home_screen.dart` (agregar `builder` a `HomeModule`, `onTap` con `Navigator.push` solo para el módulo de productos).
5. Verificar con `flutter analyze` y `flutter run`.

## Acceptance criteria

- [ ] `flutter analyze` no reporta errores.
- [ ] Tocar "Pedidos de Productos" en el Home navega a la screen; las otras dos tarjetas siguen inertes.
- [ ] Se listan los ~10 registros mock, cada uno mostrando cliente, producto, fecha, usuario creador y estado.
- [ ] El buscador filtra en vivo por cliente y producto.
- [ ] El filtro por estado muestra solo los registros de ese estado (con "Todos" por defecto).
- [ ] El filtro por rango de fechas filtra por `fechaSolicitada`.
- [ ] Búsqueda + estado + rango se combinan correctamente (AND).
- [ ] Estado vacío se muestra cuando no hay coincidencias.
- [ ] Los badges de estado usan la paleta del README.

## Decisions

- **Sí:** datos mock en memoria (`lib/data/`), sin Supabase todavía.
- **Sí:** `builder` opcional en `HomeModule` para navegación; evita lógica por `title` y mantiene inertes los módulos sin builder.
- **Sí:** filtros por estado y rango de fechas (elegido por el usuario).
- **Sí:** búsqueda por cliente y producto (substring, case-insensitive).
- **No:** screen de detalle, CRUD, historial, transiciones automáticas de estado, backend.

## What is **not** in this spec

- Screen de detalle del registro.
- Crear/editar/eliminar pedidos.
- Historial y automatización de estados (Retrasado/Entregado/Cancelado automáticos).
- Supabase / persistencia.
