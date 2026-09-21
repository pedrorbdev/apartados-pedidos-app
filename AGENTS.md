# AGENTS.md

## Project

Flutter app (`pedidos_apartados_app`) for managing product orders, custom craft orders, and layaway ("apartados"). Dart SDK `^3.13.0`, lint via `flutter_lints` (`analysis_options.yaml`).

## Status / architecture

- The app is a **scaffold** — the only Dart source is `lib/main.dart`, which is a placeholder (`Text('¿Qué rollo?')`). There is no `test/` directory and no feature code yet.
- **`README.md` is the product spec**, not boilerplate. It defines three modules (Pedidos de Productos, Pedidos de Manualidades, Apartados), their state machines, saldo rules, and a fixed color palette for `ThemeData`. Read it before implementing any feature — the business rules (auto "Retrasado" transitions, 2-month apartado vencimiento, 21-day hard delete from historial, `auth.uid()`/`created_at` audit columns) are only documented there.
- Supabase (PostgreSQL + Auth + Storage) is the intended backend per README, but **is not yet a dependency** in `pubspec.yaml`. Do not assume it is wired up.

## Commands

- `flutter pub get` — install deps
- `flutter analyze` — lint/static analysis (platform dirs `android/`, `ios/`, etc. are excluded in `analysis_options.yaml`)
- `flutter test` — run tests (none exist yet)
- `flutter run` — launch the app

## Conventions

- No comments unless asked; follow `flutter_lints` defaults.
- Palette (from README, for `ThemeData`): primary `#0E7C7B`, secondary `#17BEBB`, surface/background `#D4F4DD`, alert `#D62246`, text/contrast `#4B1D3F`.
