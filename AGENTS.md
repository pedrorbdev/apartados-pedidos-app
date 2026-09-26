# AGENTS.md

## Project

Flutter app (`pedidos_apartados_app`) for managing product orders, custom craft orders, and layaway ("apartados"). Dart SDK `^3.13.0`, lint via `flutter_lints` (`analysis_options.yaml`).

## Status / architecture

- The app is UI-only over **in-memory mock data** — there is no persistence layer yet. `lib/main.dart` builds `MainApp` → `HomeScreen`, which lists the three modules from `homeModules` (`lib/screens/home_screen.dart`).
- Layout: `lib/models/` (immutable data classes + state enums), `lib/data/mock_*.dart` (global mutable `List` fixtures), `lib/screens/` (one screen per module, plus a `nuevo_*_screen.dart` form), `lib/widgets/` (shared widgets/mixins, e.g. the `ConfirmarSalida` unsaved-changes guard in `confirmar_salida.dart`), `lib/theme/` (`app_colors.dart`, `app_theme.dart`).
- Module state: Pedidos de Productos is the most complete (list with text search + estado chips + date-range filter, and a working create form returning the model via `Navigator.pop` → appended to the mock list). Manualidades and Apartados are list-only; their FABs just show a "próximamente" snackbar.
- Fields captured only in the create form and intentionally not rendered in lists still live on the model (e.g. `PedidoProducto.nota`, added in `lib/models/pedido_producto.dart`).
- There is a `test/` directory with widget tests for the unsaved-changes flow (`test/confirmar_salida_test.dart`); `flutter test` runs it.
- **`README.md` is the product spec**, not boilerplate. It defines three modules (Pedidos de Productos, Pedidos de Manualidades, Apartados), their state machines, saldo rules, and a fixed color palette for `ThemeData`. Read it before implementing any feature — the business rules (auto "Retrasado" transitions, 2-month apartado vencimiento, 21-day hard delete from historial, `auth.uid()`/`created_at` audit columns) are only documented there.
- Supabase (PostgreSQL + Auth + Storage) is the intended backend per README, but **is not yet a dependency** in `pubspec.yaml`. Do not assume it is wired up. None of the automatic state transitions, historial, or audit rules are implemented yet.

## Commands

- `flutter pub get` — install deps
- `flutter analyze` — lint/static analysis (platform dirs `android/`, `ios/`, etc. are excluded in `analysis_options.yaml`)
- `flutter test` — run tests (`test/confirmar_salida_test.dart`)
- `flutter run` — launch the app

## Conventions

- No comments unless asked; follow `flutter_lints` defaults.
- Palette (from README, for `ThemeData`): primary `#0E7C7B`, secondary `#17BEBB`, surface/background `#D4F4DD`, alert `#D62246`, text/contrast `#4B1D3F`.
