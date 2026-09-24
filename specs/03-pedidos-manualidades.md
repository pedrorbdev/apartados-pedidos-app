# SPEC 03 — Pantalla Lista de Pedidos de Manualidades

> **Status:** Aprobado
> **Depends on:** SPEC 01 (Home)
> **Date:** 2026-09-21
> **Objective:** Crear la pantalla de listado de "Pedidos de Manualidades", accesible al tocar su tarjeta en el Home. Registros mock, buscador y filtros funcionales. Cada registro muestra el usuario del sistema que lo registró y su estado. Sin pantalla de detalle.

## Scope

**In:**

- Navegación: la tarjeta "Pedidos de Manualidades" del Home navega a la nueva pantalla (`Navigator.push`).
- `lib/models/manualidad.dart` — modelo `Manualidad` + `enum EstadoManualidad`.
- `lib/data/mock_manualidades.dart` — lista mock (5–6 registros con usuarios y estados variados).
- `lib/screens/manualidades_screen.dart` — `ManualidadesScreen` (StatefulWidget) con AppBar, buscador (`TextField`), filtros (chips por estado) y `ListView` de registros.
- Cada registro muestra: cliente, producto, fecha de entrega, estado (badge de color) y `creadoPor` (usuario del sistema que hizo el registro).
- Búsqueda por cliente (case-insensitive) y filtro por estado, combinables entre sí.

**Out of scope (for future specs):**

- Pantalla de detalle de registro.
- Supabase / backend / persistencia.
- CRUD (crear/editar/eliminar) de registros.
- Historial.
- Los otros módulos (Pedidos de Productos, Apartados).

## Data model

Sin persistencia ni backend. Solo estructuras en memoria:

```dart
// lib/models/manualidad.dart
enum EstadoManualidad { pendiente, completado, entregado, retrasado, cancelado }

class Manualidad {
  final String id;
  final String cliente;
  final String producto;
  final DateTime fechaEntrega;
  final EstadoManualidad estado;
  final String creadoPor;   // usuario del sistema que registró el pedido (mock)
  final DateTime createdAt; // auditoría (mock)
  final double? costo;      // opcional, puede modificarse si no está pagado

  const Manualidad({
    required this.id,
    required this.cliente,
    required this.producto,
    required this.fechaEntrega,
    required this.estado,
    required this.creadoPor,
    required this.createdAt,
    this.costo,
  });
}
```

Mapa `estado -> color` para el badge (usando `AppColors`):

| Estado     | Color                 |
| ---------- | --------------------- |
| pendiente  | `AppColors.secondary` |
| completado | `AppColors.primary`   |
| entregado  | `AppColors.text`      |
| retrasado  | `AppColors.alert`     |
| cancelado  | `AppColors.alert`     |

## Implementation plan

1. Crear `lib/models/manualidad.dart` con `EstadoManualidad` y `Manualidad`.
2. Crear `lib/data/mock_manualidades.dart` con 5–6 registros mock (clientes, productos, fechas, estados y `creadoPor` variados).
3. Crear `lib/screens/manualidades_screen.dart`:
   - `ManualidadesScreen` como `StatefulWidget` con `_busqueda` (`String`), `_filtroEstado` (`EstadoManualidad?`, `null` = todos) y getter de lista filtrada (filtra por cliente + estado).
   - `TextField` de búsqueda con `onChanged` que actualiza `_busqueda`.
   - Fila de `FilterChip`s: "Todos" + uno por cada `EstadoManualidad`.
   - `ListView` de tarjetas; cada tarjeta muestra cliente, producto, fecha de entrega, badge de estado y "Registrado por: {creadoPor}".
   - Estado vacío (mensaje) cuando no hay resultados.
4. Modificar `lib/screens/home_screen.dart`: dar `onTap` a la tarjeta "Pedidos de Manualidades" que haga `Navigator.push` a `ManualidadesScreen`.
5. Verificar con `flutter analyze` y `flutter run`.

## Acceptance criteria

- [ ] Al tocar "Pedidos de Manualidades" en el Home se abre la pantalla de lista.
- [ ] La lista muestra registros mock; cada uno con cliente, producto, fecha de entrega, estado y usuario que lo registró.
- [ ] El buscador filtra en vivo por nombre de cliente (case-insensitive).
- [ ] Los filtros por estado filtran la lista y se combinan con la búsqueda.
- [ ] Los estados "Retrasado" y "Cancelado" se muestran con `AppColors.alert`.
- [ ] Se muestra un estado vacío cuando la búsqueda/filtros no arrojan resultados.
- [ ] `flutter analyze` no reporta errores.

## Decisions

- **Sí:** `StatefulWidget` con estado local (`setState`). Suficiente para mock sin backend; no se introduce librería de state management.
- **Sí:** filtro por estado con `FilterChip`s (uno por estado + "Todos"), combinable con la búsqueda.
- **Sí:** búsqueda únicamente por nombre de cliente. El resto de filtros avanzados va en specs futuras.
- **Sí:** badge de estado con color según tabla; "Retrasado" y "Cancelado" comparten `alert`.
- **No:** pantalla de detalle al tocar un registro (out of scope).
- **No:** filtros por fecha o por usuario (se pueden agregar en specs futuras).

## What is **not** in this spec

- Pantalla de detalle de registro.
- Historial.
- CRUD de registros.
- Supabase / backend / persistencia.
- Módulos de Pedidos de Productos y Apartados.

Cada uno de esos, si llega, va en su propia spec.
