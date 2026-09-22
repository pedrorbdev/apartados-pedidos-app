# SPEC 04 — Apartados: Pantalla de Listado

> **Status:** Aprovado
> **Depends on:** SPEC 01 (Home) — navegación desde la tarjeta "Apartados"
> **Date:** 2026-09-21
> **Objective:** Al tocar la tarjeta "Apartados" del Home, navegar a una pantalla de listado
> de apartados. La pantalla muestra datos mock, un buscador por nombre de cliente, filtros
> por estado y por rango de fechas (funcionales), y en cada apartado visible muestra qué
> usuario del sistema lo registró y su estado. Se excluye la pantalla de detalle.

## Scope

**In:**

- `lib/models/apartado.dart`: modelo `Apartado` y enum `ApartadoEstado` (Activo, Retrasado, Liquidado).
- `lib/data/mock_apartados.dart`: lista mock de apartados (usuarios, estados, fechas, saldos variados).
- `lib/screens/apartados_screen.dart`: `ApartadosScreen` con buscador y filtros funcionales.
- `home_screen.dart`: `onTap` en la tarjeta "Apartados" → `Navigator.push(ApartadosScreen())`.
- Buscador (TextField) funcional por nombre de cliente.
- Filtros funcionales: estado y rango de fechas, combinables con la búsqueda.
- Cada apartado muestra: cliente, usuario creador, estado (chip de color), vencimiento y saldo.

**Out of scope (future specs):**

- Pantalla de detalle del apartado.
- Registrar / editar apartados o abonos.
- Supabase / backend (datos y filtros en memoria; reglas de saldo/vencimiento solo mock).
- Historial de liquidados y borrado definitivo (21 días).
- Transición automática real de estados.

## Data model

```dart
// lib/models/apartado.dart
enum ApartadoEstado {
  activo('Activo'),
  retrasado('Retrasado'),
  liquidado('Liquidado');
  const ApartadoEstado(this.label);
  final String label;
}

class Apartado {
  final String id;
  final String cliente;
  final ApartadoEstado estado;   // automático: Activo → Retrasado / Liquidado
  final String creadoPor;        // usuario del sistema que hizo el registro
  final DateTime fechaCreacion;  // created_at
  final DateTime vencimiento;    // fechaCreacion + 2 meses (calculado, no manual)
  final double total;            // suma de costos de los productos
  final double saldo;            // total - abonos (pendiente)
  const Apartado({...});
}
```

```dart
// lib/data/mock_apartados.dart
final mockApartados = <Apartado>[
  Apartado(id: 'A-001', cliente: 'Rosa Méndez', estado: activo, creadoPor: 'María López',
    fechaCreacion: DateTime(2026, 9, 18), vencimiento: DateTime(2026, 11, 18),
    total: 1200, saldo: 800),
  Apartado(id: 'A-002', cliente: 'Carlos Ruiz', estado: retrasado, creadoPor: 'Juan Pérez',
    fechaCreacion: DateTime(2026, 6, 5), vencimiento: DateTime(2026, 8, 5),
    total: 900, saldo: 500),
  // ... ~10-12 apartados con estados, usuarios, fechas y saldos variados
];
```

## Implementation plan

1. Crear `lib/models/apartado.dart`.
2. Crear `lib/data/mock_apartados.dart` (≥10 apartados mock; `vencimiento` = `fechaCreacion` + 2 meses).
3. Crear `lib/screens/apartados_screen.dart` (`StatefulWidget`):
   - `AppBar` título "Apartados".
   - `TextField` de búsqueda (ícono + botón limpiar).
   - `FilterChip`s de estado (Activo / Retrasado / Liquidado) + botón de rango de fechas (`showDateRangePicker`) filtrando por `vencimiento`.
   - `ListView` filtrada; cada ítem: cliente, "Registrado por {creadoPor}", vencimiento, saldo y chip de estado coloreado (Retrasado en `AppColors.alert`).
   - Estado vacío ("Sin resultados") cuando no hay coincidencias.
4. Actualizar `home_screen.dart`: `onTap` en la tarjeta "Apartados".
5. Verificar con `flutter analyze`.

## Acceptance criteria

- [ ] `flutter analyze` sin errores.
- [ ] Tocar la tarjeta "Apartados" navega a `ApartadosScreen` con AppBar "Apartados".
- [ ] El buscador filtra por nombre de cliente (insensible a mayúsculas).
- [ ] Los filtros de estado y rango de fechas funcionan y se combinan con la búsqueda.
- [ ] Cada apartado visible muestra el usuario creador y su estado.
- [ ] Se muestra un estado vacío cuando no hay coincidencias.
- [ ] No existe pantalla de detalle.

## Decisions

- **Sí:** estados fijos del apartado (Activo / Retrasado / Liquidado), coherentes con el README (no editables manualmente).
- **Sí:** `vencimiento` calculado como `fechaCreacion` + 2 meses en el mock (no se ingresa manualmente).
- **Sí:** el rango de fechas filtra por `vencimiento` (fecha clave del apartado).
- **Sí:** búsqueda sobre nombre de cliente.
- **Sí:** filtros combinables (AND).
- **Sí:** navegación con `Navigator.push` (sin paquete de rutas).
- **No:** detalle, CRUD/abonos, backend, historial, transiciones automáticas reales.

## What is **not** in this spec

- Pantalla de detalle del apartado.
- Registrar/editar apartados o abonos.
- Supabase / backend, historial y borrado definitivo.
- Transición automática real de estados.
