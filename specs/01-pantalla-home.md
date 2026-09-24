# SPEC 01 — Pantalla Home / Inicio

> **Status:** Approved
> **Depends on:** —
> **Date:** 2026-09-20
> **Objective:** Crear la pantalla Home con un menú vertical de tarjetas para los tres módulos (Pedidos de Productos, Pedidos de Manualidades, Apartados), sin navegación, usando el ThemeData con la paleta del README.

## Scope

**In:**

- `lib/theme/app_colors.dart` con las 5 constantes de color del README.
- `lib/theme/app_theme.dart` con `ThemeData` que consume esos colores.
- `lib/screens/home_screen.dart` con `HomeScreen` (AppBar + lista vertical de 3 tarjetas).
- `main.dart` cableado a `theme` + `home: HomeScreen()` (reemplaza el placeholder `¿Qué rollo?`).
- Lista `const` de módulos (título, ícono, subtítulo) que recorre la Home.

**Out of scope (for future specs):**

- Navegación a las screens de cada módulo.
- Screens de cada módulo.
- Supabase / backend.
- Widgets interactivos (FAB, filtros, etc.).

## Data model

No hay persistencia ni estructuras nuevas en backend. Solo estructuras en memoria:

```dart
// lib/theme/app_colors.dart
class AppColors {
  static const Color primary = Color(0xFF0E7C7B);
  static const Color secondary = Color(0xFF17BEBB);
  static const Color surface = Color(0xFFD4F4DD);
  static const Color alert = Color(0xFFD62246);
  static const Color text = Color(0xFF4B1D3F);
}
```

```dart
// lib/screens/home_screen.dart
class HomeModule {
  final String title;
  final String subtitle;
  final IconData icon;
  const HomeModule({required this.title, required this.subtitle, required this.icon});
}

const homeModules = <HomeModule>[
  HomeModule(title: 'Pedidos de Productos', subtitle: 'Ventas con fecha de entrega', icon: Icons.shopping_cart),
  HomeModule(title: 'Pedidos de Manualidades', subtitle: 'Trabajos personalizados', icon: Icons.brush),
  HomeModule(title: 'Apartados', subtitle: 'Pagos parciales con vencimiento', icon: Icons.layers),
];
```

## Implementation plan

1. Crear `lib/theme/app_colors.dart` con las 5 constantes de color.
2. Crear `lib/theme/app_theme.dart` con `buildAppTheme()` consumiendo `AppColors`.
3. Crear `lib/screens/home_screen.dart` con `HomeScreen`, `HomeModule` y `homeModules`.
4. Cablear `main.dart` (`theme: buildAppTheme()`, `home: const HomeScreen()`).
5. Verificar con `flutter analyze` y `flutter run`.

## Acceptance criteria

- [ ] `flutter analyze` no reporta errores.
- [ ] La app muestra la pantalla Home (AppBar con título) en lugar del placeholder `¿Qué rollo?`.
- [ ] Se muestran 3 tarjetas (una por módulo) en lista vertical, cada una con ícono, título y subtítulo.
- [ ] Tocar una tarjeta no navega ni produce acción alguna.
- [ ] Los 5 colores del README están definidos en `app_colors.dart` y se reflejan en la UI.

## Decisions

- **Sí:** colores centralizados en `lib/theme/app_colors.dart`. Facilita cambiarlos sin tocar la UI.
- **Sí:** `ThemeData` en `lib/theme/app_theme.dart` separado de los colores.
- **Sí:** lista `const` de módulos (`homeModules`). Agregar un módulo luego es solo un elemento más.
- **Sí:** tarjetas en lista vertical, sin acción (`onTap` sin navegación).
- **No:** grid de tarjetas. La lista vertical es más clara para 3 módulos.
- **No:** Historial como entrada del menú. Va dentro de cada módulo en specs futuras.

## What is **not** in this spec

- Navegación hacia las screens de cada módulo.
- Historial como entrada del menú.
- Screens de Pedidos de Productos, Manualidades y Apartados.
- Supabase / backend.

Cada uno de esos, si llega, va en su propia spec.
