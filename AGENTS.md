# AGENTS.md

## Project

Flutter app (`pedidos_apartados_app`) for managing product orders, custom craft orders, and layaway ("apartados"). Dart SDK `^3.13.0`, lint via `flutter_lints` (`analysis_options.yaml`).

## Status / architecture

- The app is UI-only over **in-memory mock data** — there is no persistence layer yet. `lib/main.dart` builds `MainApp` → `HomeScreen`, which lists the three modules from `homeModules` (`lib/screens/home_screen.dart`).
- Layout: `lib/models/` (immutable data classes + state enums), `lib/data/mock_*.dart` (global mutable `List` fixtures), `lib/screens/` (one screen per module, plus a `nuevo_*_screen.dart` form), `lib/widgets/` (shared widgets/mixins, e.g. `dialogo_confirmacion.dart` and the `ConfirmarSalida` unsaved-changes guard in `confirmar_salida.dart`), `lib/theme/` (`app_colors.dart`, `app_theme.dart`).
- Confirmations: `lib/widgets/dialogo_confirmacion.dart` is the **only** place confirmation dialogs are built (`confirmarAccion(...)` → `showDialog` → `DialogoConfirmacion`). All three call sites in the app route through it: `_eliminarAbono` and `_confirmarCambioEstado` in `pedido_producto_detalle_screen.dart`, plus `confirmarSalidaSinGuardar` in `confirmar_salida.dart`. Never add a bare `AlertDialog` in a screen. Its layout is fixed by README ("Diálogos de Confirmación"): icon badge + question title in the header, then a **single plain message** — there is deliberately no secondary "detail"/consequences block, so consequence copy must be folded into the message or dropped. `detalle` was removed from the API on purpose; don't reintroduce it.
- Money/validation: `lib/widgets/validacion_pedido.dart` holds the shared validators (`validarCostoSinSaldoNegativo`, `validarAnticipoSinSaldoNegativo`, `validarAbonoContrahSaldo`, `parseMonto` which accepts `,` or `.` decimals) and the formatters (`formatearMonto`, `formatearFecha`). Non-negative saldo is enforced on create, on detail edits (costo/anticipo) and on abonos, all against `PedidoProducto.topeAbono`. `costo == null` means no saldo and no cap.
- Module state: Pedidos de Productos is the most complete. The list (`pedidos_productos_screen.dart`) has text search + estado chips + date-range filter, and its FAB opens a working create form that returns the model via `Navigator.pop` → appended to the mock list. Tapping a card opens `pedido_producto_detalle_screen.dart`, which edits the fields, shows the financial summary (costo/anticipo/abonos/saldo, derived by `PedidoProducto.saldo`), adds/deletes abonos through `abono_pedido_screen.dart` (returns an `Abono` via `Navigator.pop` and mutates `pedido.abonos`), and triggers the manual Entregado/Cancelado transitions behind a confirmation dialog. Manualidades and Apartados are list-only; their FABs just show a "próximamente" snackbar.
- `PedidoProducto` getters worth knowing: `saldo` (null when there is no costo), `saldoNegativo`, `topeAbono` (0 once covered, null when uncapped), `totalPagado`, `esCerrado`, `estadoEfectivo`.
- Fields captured only in the create form and intentionally not rendered in lists still live on the model (e.g. `PedidoProducto.nota`, added in `lib/models/pedido_producto.dart`).
- Unsaved changes: editable screens `with ConfirmarSalida` (`lib/widgets/confirmar_salida.dart`), override `bool get hayCambios`, wrap their `Form` with `canPop: popScopeCanPop` / `onPopInvokedWithResult: onPopInvoked`, and close after saving with `popRoute(...)` instead of `Navigator.pop`. `Form.canPop` also vetoes programmatic pops, so a plain `Navigator.pop` would hang on a dirty screen; `popRoute` waits `SchedulerBinding.instance.endOfFrame` so the rebuilt `canPop: true` applies.
- There is a `test/` directory with widget tests for the unsaved-changes flow (`test/confirmar_salida_test.dart`, 10 tests) and for the validation/money rules plus the confirmation-dialog copy (`test/validaciones_test.dart`, 23 tests); `flutter test` runs both (33 total).
- **`README.md` is the product spec**, not boilerplate. It defines three modules (Pedidos de Productos, Pedidos de Manualidades, Apartados), their state machines, saldo rules, and a fixed color palette for `ThemeData`. Read it before implementing any feature — the business rules (auto "Retrasado" transitions, 2-month apartado vencimiento, 21-day hard delete from historial, `auth.uid()`/`created_at` audit columns) are only documented there.
- Supabase (PostgreSQL + Auth + Storage) is the intended backend per README, but **is not yet a dependency** in `pubspec.yaml`. Do not assume it is wired up. The only "Retrasado" logic so far is read-time: `PedidoProducto.esPendienteVencido` drives the list badge, and the detail screen normalizes a vencido `pendiente` to `retrasado` when it opens. Historial, `pg_cron`, storage uploads and the `auth.uid()`/`created_at` audit rules are not implemented.

## Commands

- `flutter pub get` — install deps
- `flutter analyze` — lint/static analysis (platform dirs `android/`, `ios/`, etc. are excluded in `analysis_options.yaml`)
- `flutter test` — run tests (`test/confirmar_salida_test.dart`, `test/validaciones_test.dart`)
- `flutter run` — launch the app

## Conventions

- No comments unless asked; follow `flutter_lints` defaults.
- Palette (from README, for `ThemeData`): primary `#0E7C7B`, secondary `#17BEBB`, surface/background `#D4F4DD`, alert `#D62246`, text/contrast `#4B1D3F`.
- The repo predates the current Dart formatter, so `dart format` reflows files you never touched. Format only the files you actually changed, or the diff fills up with unrelated reflow noise.
