# AGENTS.md

## Project

Flutter app (`pedidos_apartados_app`) for product orders, custom craft orders and layaway ("apartados"). Dart SDK `^3.13.0`, lint via `flutter_lints` (`analysis_options.yaml`).

**`README.md` is the product spec**, not boilerplate: the business rules (auto "Retrasado", the 2-month apartado `vencimiento`, the 21-day historial purge, the `auth.uid()`/`created_at` audit columns) are documented only there. Read it before implementing anything.

## Status

| Module | Source of truth |
|---|---|
| Pedidos de Productos | Supabase (`SPEC 18`) |
| Pedidos de Manualidades | `lib/data/mock_manualidades.dart` (in memory) |
| Apartados | `lib/data/mock_apartados.dart` (in memory) |

- Module 1 goes through `PedidosProductosRepository`: the interface plus `PedidosProductosMockRepository` in `lib/data/pedidos_productos_repository.dart` (the mock survives only as the widgets' *default*, so the tests can pump a screen with no network); credentials in `lib/data/supabase_client.dart`; row↔model conversions in `lib/data/pedido_producto_mapeo.dart`; real writes in `lib/data/pedidos_productos_supabase_repository.dart`.
- `main()` **throws** when `SUPABASE_URL`/`SUPABASE_PUBLISHABLE_KEY` are missing. No mock fallback on purpose: a silent fallback looks exactly like a successful save. The credentials are compile-time constants, so the app only launches through `tool\run.ps1`.
- **The list screen owns every write.** Alta and detalle return the model through `Navigator.pop` and the list persists it — `_escribir(() => repositorio.crear(...))` / `.actualizar(...)`. The alta form sends `id: ''` on purpose: Supabase assigns `gen_random_uuid()` and the list shows the id that comes back.
- Layout: `lib/models/` (immutable classes + state enums), `lib/data/` (fixtures, client, repository + mapeo), `lib/screens/` (one screen per module, a `nuevo_*_screen.dart` form, and one screen per child record — `abono_pedido_screen.dart`, `producto_manualidad_screen.dart`), `lib/widgets/` (shared widgets/mixins), `lib/theme/`.

### Network is always visible or reported (`SPEC 18`)

`lib/widgets/estado_supabase.dart` owns the two pieces:

- `IndicadorGuardado` — the write veil: `AbsorbPointer` + `CircularProgressIndicator`, put over the list's `body`.
- `LecturaFallida` — a read failed: a panel with **Reintentar**, never an infinite spinner.

Rules behind them:

- `_cargar()` never throws. It sets `_pedidos = null` + `_error`, dropping the stale list on purpose.
- `_guardando` is a separate flag from `_pedidos == null`: one is the write veil, the other the first read.
- `_escribir(...)` puts the veil up, awaits, **always reloads**, drops the veil, and returns the *saved* record or `null`. A failed write shows an `AppColors.alert` snackbar and never announces an alta that did not land — the "Pedido registrado para X" snackbar only fires when `_escribir` returned a record.
- The FAB is disabled (`onPressed: null`) while writing: the Scaffold paints the FAB **above** `body`, so the veil's `AbsorbPointer` cannot stop it. The historial gets no veil for the same reason — its `_pedidos == null` already covers read + purge.
- The abonos sent to the DB come from the **form model**, never from the row the pre-write `insert`/`update` returns: that select runs *before* the delete + insert, so it carries stale children.
- `abonos_pedidos.created_at` defaults to `clock_timestamp()`, not `now()` (transaction-scoped — two abonos in one save would collide).
- Postgres serializes `numeric(10,2)` `2500.00` as JSON `2500`, which Dart decodes as `int`; parsing must accept both.
- **Not implemented:** Auth, Storage uploads, `pg_cron`, and the `auth.uid()` audit (`usuario_creador` is plain `text` from `lib/data/usuario_demo.dart`). RLS is permissive for the pilot; `set role anon` in the same SQL call is how you prove a write goes through the policies.
- To exercise a real network path from a test you need the two `--dart-define` **plus** `HttpOverrides.global = null` (the flutter_test binding's mock HTTP answers 400).

### App shell (`SPEC 16`)

`lib/main.dart` builds `MainApp` → `AppShell` (`lib/screens/app_shell.dart`): a `Scaffold` with no `AppBar`, an `IndexedStack` of the four top-level screens as `body`, and a `BottomNavigationBar` as `bottomNavigationBar`.

- Four items, in this order, all white on `AppColors.primary`, `type: fixed`: `home` "Inicio" (initial), `shopping_bag` "Productos", `shopping_cart_checkout` "Apartados", `checkroom` "Manualidades". There is no needle-and-thread glyph in `material/icons.dart` nor `cupertino/icons.dart`. The selected label is `w700` white because with four white items the color alone cannot say where you are.
- `BottomNavigationBar` and not `NavigationBar`: the classic one still measures 56px and paints no M3 indicator pill, `showSelectedShadow` is gone in this Flutter, so the flat bar is `elevation: 0`.
- The `IndexedStack` is why switching tabs keeps each module's search text, state chip, date range and scroll — a `Navigator.push` per module lost all four. Each module keeps its own inner `Scaffold` (AppBar + FAB); the flows pushed on top cover the bar.
- `_pestanas` is the single source of truth for order/labels/icons and the `switch` of `_cuerpo` is the other half (it won't compile if a destination is missing).
- `_irA(Destino)` is the no-op-if-already-there path shared by the bar's `onTap` and the Home cards. The shell's `PopScope` (root route) sends Android back to Inicio from a module, while `canPop` stays `true` at Inicio — there `Route.popDisposition` is `bubble` and the system closes the app.
- The Inicio tab is the old `HomeScreen`, which declares `enum Destino` and takes a required `onIrAModulo`. `HomeModule` swapped its `builder` for `destino` and the module→screen builders moved to the shell, so a module is reachable by one path only and `homeModules` no longer pushes routes.

## Shared code

- **Confirmations:** `lib/widgets/dialogo_confirmacion.dart` is the **only** place they are built (`confirmarAccion(...)` → `showDialog` → `DialogoConfirmacion`). Three call sites: `_eliminarAbono` and `_confirmarCambioEstado` in `pedido_producto_detalle_screen.dart`, plus `confirmarSalidaSinGuardar` in `confirmar_salida.dart`. Never add a bare `AlertDialog`. Its layout is fixed by README ("Diálogos de Confirmación"): icon badge + question title, then a **single plain message** — there is deliberately no secondary consequences block, so fold that copy into the message or drop it. `detalle` was removed from the API on purpose; don't reintroduce it.
- **Money/validation:** `lib/widgets/validacion_pedido.dart` holds the shared validators (`validarCostoSinSaldoNegativo`, `validarAnticipoSinSaldoNegativo`, `validarAbonoContrahSaldo`, `validarAbonoFechaNoPasada`, `parseMonto` which accepts `,` or `.`) and the formatters (`formatearMonto`, `formatearFecha`). Non-negative saldo is enforced on create, on detail edits (costo/anticipo) and on abonos, all against `PedidoProducto.topeAbono`; `costo == null` means no saldo and no cap. An abono's date is floored at today by `validarAbonoFechaNoPasada`, which compares **calendar days, not instants** — `showDatePicker` returns midnight, so a plain `fecha.isBefore(DateTime.now())` would reject *today* itself after 00:00; its `{DateTime? ahora}` exists for the same reason as `depurarHistorial`'s. It is a form rule, not a model invariant: `Abono` accepts any date because the mocks and tests carry abonos in the past.
- **Unsaved changes:** editable screens go `with ConfirmarSalida` (`lib/widgets/confirmar_salida.dart`), override `bool get hayCambios`, wrap their `Form` with `canPop: popScopeCanPop` / `onPopInvokedWithResult: onPopInvoked`, and close after saving with `popRoute(...)` instead of `Navigator.pop`. `Form.canPop` also vetoes programmatic pops, so a plain `pop` hangs on a dirty screen; `popRoute` waits `SchedulerBinding.instance.endOfFrame` so the rebuilt `canPop: true` applies.
- **Form errors render in place.** The general solution is `lib/widgets/decoracion_campo.dart`: `decoracionCampo(label, icon)` puts a blank `helper: SizedBox(height: altoErrorReservado)` under the field (helper and error share one subtext slot, so the error just replaces the reserved gap) and `errorReservado` is the `errorBuilder` that pins the message to the same height. One extra parameter per field is the cost; a form that shifts when it validates forgot the pair. The reserved 32px is two lines of `bodySmall` with `maxLines: 2`, stable at any width (only a large text scale still nudges it). `reservaError: false` is for fields with no validator (a read-only date, a nota) — they can never fail, so they need no gap. Exceptions, both deliberate: the manualidad products callout reserves its two lines with a `ConstrainedBox(minHeight: 38)` *around the message* (on the outer `Container` it lost 2px against the natural height), and the anticipo row sits in an `AnimatedSize` that collapses when "Pagado" goes on — a test asserts that it *does* move. The five older forms predate this and reserve one line with `helperText: helperMaxLines: 1`.
- **Child-record forms:** the child screen takes the existing record or null, returns the model with `popRoute`, and the parent owns the list. `abono_pedido_screen.dart` and `producto_manualidad_screen.dart` follow it, with one difference: an abono is create-only and its removal confirms (`_eliminarAbono` → `confirmarAccion`), while a product is edited by tapping its card and removed from a tooltip `IconButton` with **no** confirmation, like `_quitarImagen`. The prefilled edit case snapshots the controllers in `initState` and diffs them in `hayCambios`; both child screens go `with ConfirmarSalida`.
- **`abono_pedido_screen.dart` is shared by the three modules**, so a change there lands in all three at once. Its date field is floored at today twice over: `showDatePicker(firstDate:)` so no past day is reachable, and `validarAbonoFechaNoPasada` in `_guardar`'s `validate()` so the rule is not only in the picker. It is the one date field there that reserves its error (`reservaError: true` + `errorBuilder: errorReservado`), while `Monto` still uses `reservaError: false` and shifts — the pre-existing wart. `initState` also trims `_fechaInicial` to midnight so re-picking the same day does not flip `hayCambios`.

## Derived state (never stored)

- `pagado` is derived in modules 1 and 2, `retrasado` is derived read-time in all three, and an `Apartado`'s whole state is derived. Nothing derived is ever persisted.
- Ladders: `PedidoProducto.estadoEfectivo` = `cerrado > pagado > retrasado > estado`; `Manualidad.estadoEfectivo` = `cerrado > completado > pagado > retrasado > estado`. **`completado` beats `pagado`** — once production finished the money no longer decides the state, and it keeps "Marcar como completado" from looking broken. Because `saldo` is already 0 when the manual `pagado` switch is on, the switch also produces the derived state; the two paths are told apart by the "Marcaste este trabajo como pagado." vs "El trabajo está pagado por completo." avisos, not by the badge.
- `pagado` sits between `completado` and `retrasado` in `EstadoManualidad` so the chip row reads in flow order, and the chips are generated from `values` — a new state appears with no screen change.
- Getters worth knowing: `PedidoProducto` → `saldo` (null without costo), `saldoNegativo`, `topeAbono` (0 once covered, null when uncapped), `totalPagado`, `esCerrado`, `estaPagado`, `estadoEfectivo`. `Manualidad` → `totalProductos` (sum of product costos, rounded to cents; null when no product has one, the same convention as `PedidoProducto.costo == null`), `resumenProductos` (`''` / `"Vaso"` / `"Vaso y 2 más"`), `saldo` (null without costo, **0 once `pagado` is set** — an explicitly-paid work is settled outside the record, so the anticipo doesn't apply), `esPendienteVencido`. `Apartado` → `total`, `totalAbonado`, `saldo` (never negative: `max(0, total - totalAbonado)`), `resumenProductos`, `estado` (`saldo <= 0` → `liquidado`, a passed `vencimiento` → `retrasado`, else `activo`), `esCerrado` (`estado == liquidado`).
- There is no `pagado` ladder and no manual state at all on `Apartado`: its only transition is the saldo reaching zero.
- `fechaCierre` is a nullable **audit field, never derived** (copy `anticipo`/`nota`, sentinel in `copyWith`). In modules 1 and 2 it is sealed by `_confirmarCambioEstado` in the detail, not by `_guardar`, so marking a state and leaving without saving discards the close like any other edit. `Apartado` has no state button, so `_guardar` writes it the first time a save leaves the saldo at zero, gated on `_liquidadoAlAbrir` so a liquidated apartado is never re-dated — which also means a covered saldo left unsaved never reaches the historial.
- The 21-day rule is **not** on the models. It lives in `lib/models/historial.dart` as top-level `diasEnHistorial`, `vencidoEnHistorial(fechaCierre, ahora)` and `depurarHistorial<T>(registros, fechaCierreDe, {DateTime? ahora})`, generic in the *element* (each model supplies its own `fechaCierre`) so `PedidoProducto` and `Manualidad` share one implementation. A record drops only when `ahora` is **strictly** after `fechaCierre + 21 días`; a null `fechaCierre` never expires.
- Labels and colors live only in `EstadoPedidoLabel`, `EstadoManualidadLabel` and `ApartadoEstado`, so a new state is added in one place. Every badge returns `AppColors.alert`, so "Liquidado" reads exactly like "Retrasado" — the one semantic regression the palette swap introduced.

## Modules

**Pedidos de Productos** — list with text search + estado chips + date-range filter; FAB opens the create form; card opens the detail. The detail edits the fields, shows the summary (costo/anticipo/abonos/saldo, from `PedidoProducto.saldo`), adds/deletes abonos through `abono_pedido_screen.dart` (which mutates `pedido.abonos`), and triggers the manual Entregado/Cancelado transitions behind a confirmation dialog. Its `AppBar` carries an `Icons.history` action. Fields captured only in the create form still live on the model (`PedidoProducto.nota`).

**Its list header does *not* collapse.** AGENTS used to describe a pinned `SliverPersistentHeader` (180 ms `AnimationController`, opaque `ColoredBox` + `ConstraintsTransformBox(heightUnconstrained)`, a trailing spacer so a short list can scroll back up, `_altoFiltros = 16 + 8 + escala * (56 + 48 + 26)`). None of it is in the screen at HEAD: it is still a `Column` of search field, chips and list. Two tests fail because of it (see Tests) and the choice is open — re-implement the pinned header or drop the two tests.

**Manualidades** — list + create + detail over `mockManualidades`. `Manualidad.costo` is **derived, never typed**: the create form shows a read-only "Costo total" bar fed by `_costoTotal`, hands that same value to `validarAnticipoSinSaldoNegativo`, and calls `_revalidarAnticipo()` after every add/edit/remove or `pagado` toggle. `pagado: true` requires at least one product with a costo, enforced by `ProductoManualidadScreen.costoObligatorio`. The detail's `_vista` getter applies the edited `fechaEntrega` so the badge and avisos recompute live. Free text lives in each product's `nota`; there is no `especificaciones` on the model. A covered saldo hides "Agregar abono" (`_puedeAgregarAbono => !esCerrado && topeAbono != 0`) but **keeps** the delete-abono tooltip (`_puedeEliminarAbono => !pagado && !esCerrado`): deleting is the only way back out of a derived Pagado. `_agregarAbono` snapshots `estadoEfectivo` around its `setState` to decide the teal snackbar. `Completado` is not `esCerrado`, so it stays in the main list and never reaches the historial.

**Apartados** — mirrors Manualidades, plus: `vencimiento` is derived (2 months), `fechaCierre` is written by `_guardar` (see above), and there are no state buttons at all.

**Historial** (`SPEC 13`/`14`/`15`, all three modules) — read-only, purges in `initState` through `depurarHistorial`, lists `esCerrado` records by `fechaCierre` descending with nulls last, and has its own filter set: search + date range over `fechaCierre` (never `fechaSolicitada`) + estado chips for modules 1–2 (Todos/Entregado/Cancelado only — the other states cannot exist there), **no chips** for apartados (liquidado is the only terminal state). Its detail is a `StatelessWidget` mirror with no `Form`, no `ConfirmarSalida` and no controls, with its own private copies of the summary/abono rows — the same "copy, don't share" call SPEC 09/11/12 made. Because the main lists exclude closed records, their own terminal chips now return an empty list: a deliberate compromise in all three.

## Reference images

Only on the manualidad form: `image_picker` (gallery + camera, `maxWidth: 1600`, `imageQuality: 85`), local cache paths deduplicated by path before being appended to `_imagenes`, rendered by `ImagenMiniatura` through the conditional export `lib/widgets/imagen_miniatura.dart` (`.io` real file / web stub) so `dart:io` never reaches the web build, plus `retrieveLostData()` on open to recover files after an Android `Activity` kill. Nothing is uploaded — Storage comes later.

- `ControlImagenes` wraps each thumbnail in `Tooltip('Ver en grande')` + `Semantics('Ampliar imagen N de M')` + `GestureDetector`, covering both call sites without either screen knowing.
- The remove `X` wins the hit test **only on its own 24×24 corner**, because it is painted on top inside the thumbnail's own `Stack` — and it must stay that small. `IconButton.styleFrom(fixedSize: 24)` renders 40×40 (`fixedSize` alone does not cap the button; the extra 16px is its own padding), which on a 72×72 thumbnail covered the *centre*, so tapping the middle deleted the image instead of opening it. What actually measures 24×24 is `minimumSize` + `maximumSize` with `tapTargetSize: shrinkWrap`, in both `imagen_miniatura_io.dart` and `imagen_miniatura_web.dart`.
- `lib/widgets/dialogo_imagen.dart` is the only place the viewer is built: `mostrarImagen(context, imagenes:, indice:)` → `showDialog` → `Dialog.fullscreen` on `AppColors.text` (the one exception to "white is the background and nothing else" — a photo needs a backdrop that shows it off) → a `Row` with the white `X` and the `Imagen N de M` counter, the image, and a 60×64 thumbnail strip. A dialog, not a route, on purpose: it covers the barrier, so there is no tap-outside and the `X` (or Android back) is the only way out.
- The image is `ImagenCompleta` through a **second** conditional export trio (`imagen_completa.dart`/`_io`/`_web`), and its `errorBuilder` matters because these are temp cache paths that can be gone.
- Zoom is `InteractiveViewer(minScale: 1, maxScale: 5)` whose child is a `SizedBox.expand`. That wrapper is not decoration: an `Image` with no width/height sizes itself to the photo's pixel dimensions (and to **zero** while it decodes, which is what a `testWidgets` body always sees, since `FileImage` loads through `dart:io` and the fake-async zone never completes it), so without it the viewer has no area, `getCenter` lands outside the hit box and the double tap silently does nothing. `SizedBox.expand` also pins the resting scale to exactly 1, which is what makes `getMaxScaleOnAxis() > 1.01` mean "is it zoomed" (this Flutter has no `_setSize`/scale-to-fit renormalization, so the controller's value is exactly what you write into it).
- The `TransformationController` **is** the "is it zoomed" state (a getter on `getMaxScaleOnAxis()`), because a parallel `bool` desyncs from the pinch. It must never be assigned during `build`: `InteractiveViewer` listens to it and calls `setState` (`interactive_viewer.dart:1022`), so switching images instead swaps in a `_PaginaImagen` with a `ValueKey(ruta)`.
- The double tap is on a `GestureDetector` **outside** the viewer (so `TapDownDetails.localPosition` is in viewport coordinates, `toScene` converts, and `translate`-then-`scale` pins the tapped point under the finger). `onDoubleTapDown` only records the point and `onDoubleTap` acts: `onDoubleTapDown` fires on the *first* tap, so a plain single tap would zoom.
- **There is no swipe between images and that is deliberate**: `ScaleGestureRecognizer` resolves as accepted as soon as the focal point passes the pan slop (`scale.dart:746`) *without consulting `panEnabled`*, so an `InteractiveViewer` inside a `PageView` swallows the horizontal drag every time and `panEnabled: false` does not help — hence the thumbnail strip.

## Tests

348 tests, all run by `flutter test`:

- `test/validaciones_test.dart` (285) — unit tests on the model rules plus the widget groups `modelo`, `alta de pedido`, `alta de manualidad`, `producto de manualidad`, `alta de apartado`, `producto de apartado`, `lista de apartados`, `detalle del pedido`, `detalle de manualidad`, `detalle de apartado`, `abono sin costo definido`, `lista de pedidos`, `lista de manualidades`, `diálogos de confirmación`, `lista de historial`, `detalle del historial`, `historial de manualidades`, `detalle del historial de manualidades`, `historial de apartados`, `detalle del historial de apartados`, `visor de imágenes`, `barra de navegación inferior`.
- `test/confirmar_salida_test.dart` (56) — groups `nuevo pedido`, `detalle del pedido`, `nuevo pedido de manualidad`, `nuevo apartado`, `detalle de manualidad`, `producto de manualidad`, `detalle de apartado`.
- `test/estado_supabase_test.dart` (4) — the SPEC 18 network states: read failure + Reintentar, the historial's read failure, the write veil blocking the FAB, a failed write not announcing an alta.
- `test/repositorio_supabase_test.dart` (3) — the real repository against a fake `http.Client` injected in the `SupabaseClient`, so what it *asks* the DB is asserted without a network: alta sends the model's abonos and not the row's, edit replaces them, no abonos means no insert into the child table. `.single()` sends `Accept: application/vnd.pgrst.object+json`, so POST/PATCH return an object, not a list — the fake must mirror that.

**Baseline: 341 passed / 7 failed on this branch, and the 7 are not yours.** Get it before blaming a feature of your own.

| Failing test | Why |
|---|---|
| `lista de pedidos` › se ocultan los filtros y al subir vuelven sin llegar arriba | drives the pinned collapsing filter bar that is not in the screen at HEAD |
| `lista de pedidos` › el buscador conserva lo escrito al ocultarse y volver | same (the helper calls `getSize` on a `ConstraintsTransformBox` that does not exist: `Bad state: No element`) |
| `fluidez` › el detalle: escribir en la nota… / en el costo… | unfinished rebuild-counting work |
| `fluidez` › el alta de manualidad: escribir en el cliente con 8 productos | same |
| `fluidez` › el alta de manualidad: el switch de Pagado sigue colapsando | same |
| `fluidez` › el buscador de la lista no reconstruye las tarjetas | same |

Test traps:

- The manualidad form and detail are too tall for the default 800×600 surface, so `_abrirManualidad`/`_abrirDetalleManualidad` resize the view to 900×2400, and in `confirmar_salida_test.dart` you must `ensureVisible` before tapping.
- That resize also flips `showDateRangePicker` into a full-screen calendar stacking four months, so a helper that taps `find.text('1').first` then `.last` — as module 1's `aplicarRango` still does — silently picks a day in the wrong month and the range is never applied. Locate days by `find.bySemanticsLabel` + `MaterialLocalizations.formatFullDate`, which is size-independent (two date-dependent tests now pass because of this).
- The manualidad detail's badge shares its "Pagado" label with the manual switch, so its tests look the chip up with the top-level `_badge(tester, label)` helper (scoped to the `AppBar`) instead of a bare `find.text`.
- Form-error guard tests compare `_separacion` (distance between two widgets), not absolute `dy`, because `enterText` focuses the field and the caret scroll moves everything.
- `specs/NN-slug.md` is the per-feature plan of record (`01-pantalla-home` … `18-backend-supabase`), written with the `spec`/`spec-impl` skills; a feature normally lands on its own branch. Read the newest spec for a module before touching it. **The specs drift: the code and the tests are the ground truth** — SPEC 08 listed "varios productos en un mismo pedido de manualidad" as out of scope and it is implemented. No spec ticks its acceptance boxes; they are a checklist, not a status report.

The suite is the only verification that works on this machine (see `flutter analyze` below), so a feature is not done until it is green.

## Commands

- `flutter pub get` — install deps.
- `dart analyze lib test` — lint/static analysis (platform dirs are excluded in `analysis_options.yaml`). **Not** `flutter analyze`: the analysis server crashes with a `FormatException` triggered by the `á` in the original repo path.
- `flutter test` — the 348 tests above.
- `powershell -ExecutionPolicy Bypass -File tool\run.ps1` — launch the app. **Not** `flutter run`: the two `--dart-define` are compile-time constants and `main()` throws without them. `tool\leer_env.ps1` is the shared `.env` reader (dot-sourced by `tool\run.ps1` and `tool\build_apk.ps1`), so both routes fail identically when a key is missing. `-d <id>` picks the device.
- `powershell -ExecutionPolicy Bypass -File tool\build_apk.ps1` — **the only way to produce a distributable APK.** `flutter build apk --release` on its own packs arm64-v8a + armeabi-v7a + x86_64 into one file (~50 MB, 98% native `.so`); the script pins `--target-platform android-arm64` (~17 MB) and fails above 22 MB. `-TargetPlatform android-arm` builds the 32-bit fallback (~15 MB). README ("Compilación y Distribución") has the release checklist (bump `version: 0.1.0+N` in `pubspec.yaml`, or Android refuses the update).
- **Release builds only work from a pure-ASCII path.** From an accented path (`C:\Users\Pedro Ramírez\...`) `flutter build apk --release` fails at the AOT step with `Unable to read file: ...app.dill` / `AOT snapshotter exited with code 255`, deterministically, and it is **not** the project's fault: `gen_snapshot` cannot read a non-ANSI path (system code page 1252) even though the 32 MB `.dill` is on disk and opens fine from PowerShell. Three workarounds were tried and **all fail**: `chcp 65001` (the console code page is not the ANSI one Gradle passes on), a directory junction (Gradle canonicalizes it back), and `subst P:` (clears `gen_snapshot` but Kotlin's incremental compiler then dies with `Could not close incremental caches` across roots). The working copy lives at the ASCII path `C:\src\apartados-pedidos-app` and builds there.

## Conventions

- No comments unless asked; follow `flutter_lints` defaults.
- Commits are the user's call: leave the work uncommitted unless asked.
- Palette (from README, for `ThemeData`): primary `#4A154B` (ciruela: AppBar/FAB/main action), secondary `#00695C` (teal: borders, icons), surface `#FFFFFF` (screen background **and nothing else**), `superficieSuave` `#E0F2F1` (every fill inside a white card: fields, total rows, image markers), alert `#C2185B`, text `#37474F`. Confusing `surface` with `superficieSuave` leaves a white element on white — that is what the token exists for.
- All UI copy is in Spanish. Confirmation copy follows the README rule (second person plural, present tense, naming the object and its consequence); controls don't explain themselves (the "Pagado" switch has no subtitle) and a screen has exactly one save button.
- **User-facing copy never names the backend.** No "Supabase" —nor any other internal tech name— in a message, snackbar, panel or error the user can read: the vendor's name lives only in `lib/data/` names and in comments. It leaks easily through a raw exception (a postgrest error carries the whole project URL), so `_escribir` shows a fixed sentence and sends the failure to `debugPrint`.
- A confirmation dialog is reserved for what the user cannot undo (README, "Diálogos de Confirmación"): delete an abono, change a pedido's state, discard unsaved changes. Removing a product or an image is immediate, without a dialog.
- Derived totals live in a getter (`_costoTotal`), never in a field. Known wart: `validarAnticipoSinSaldoNegativo` takes `valorCosto` as a `String?` because it is shared with the pedido form, so the manualidad form hands it `_costoTotal?.toString()` and the validator re-parses it — don't spread that pattern, and widen the signature if you touch that validator.
- The repo predates the current Dart formatter, so `dart format` reflows files you never touched. **Never** run it over `lib`/`test`; format only what you edited, or the diff fills with reflow noise.