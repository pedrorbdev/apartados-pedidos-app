380 tests, all run by `flutter test`:

- `test/validaciones_test.dart` (286) — unit tests on the model rules plus the widget groups `modelo`, `alta de pedido`, `alta de manualidad`, `producto de manualidad`, `alta de apartado`, `producto de apartado`, `lista de apartados`, `detalle del pedido`, `detalle de manualidad`, `detalle de apartado`, `abono sin costo definido`, `lista de pedidos`, `lista de manualidades`, `diálogos de confirmación`, `lista de historial`, `detalle del historial`, `historial de manualidades`, `detalle del historial de manualidades`, `historial de apartados`, `detalle del historial de apartados`, `visor de imágenes`, `barra de navegación inferior`. SPEC 22 added one to `alta de apartado`: with a simulated session the alta reports the session's name, not `usuarioDemo`.
- `test/confirmar_salida_test.dart` (56) — groups `nuevo pedido`, `detalle del pedido`, `nuevo pedido de manualidad`, `nuevo apartado`, `detalle de manualidad`, `producto de manualidad`, `detalle de apartado`.
- `test/estado_supabase_test.dart` (8) — the network states, once per module that has a real source: read failure + Reintentar, the historial's read failure, the write veil blocking the FAB, a failed write not announcing an alta. Module 1's group keeps saying "los pedidos" and module 3's "los apartados" off the same `LecturaFallida.que`.
- `test/repositorio_supabase_test.dart` (3) — the real repository against a fake `http.Client` injected in the `SupabaseClient`, so what it *asks* the DB is asserted without a network: alta sends the model's abonos and not the row's, edit replaces them, no abonos means no insert into the child table. `.single()` sends `Accept: application/vnd.pgrst.object+json`, so POST/PATCH return an object, not a list — the fake must mirror that.
- `test/repositorio_apartados_supabase_test.dart` (3) — the same skeleton for module 3, whose save is five trips (alta, delete ×2, insert ×2): alta sends the form model's products (with `posicion` as the list index) and abonos, not the row's stale children; edit deletes and reinserts both child tables; with no products and no abonos the two inserts are skipped but the deletes still go.
- `test/repositorio_manualidades_supabase_test.dart` (5) — the real repository against a fake `http.Client` injected in the `SupabaseClient`: alta sends the form model's products and abonos, edit replaces children, no children means inserts skipped but deletes still go. SPEC 22 added two: the alta stores object routes in `imagenes` (no request to the table carries a URL), and removing a photo deletes the object from the bucket with a `{"prefixes": […]}` body.
- `test/estado_supabase_manualidades_test.dart` (4) — manualidades network states with a fake repository: read failure + Reintentar (with `"los trabajos"`), historial read failure, write veil blocking FAB while saving, failed write not announcing an alta.
- `test/sesion_test.dart` (4) — group `sesión`, against the `usuarioDePrueba` seam: the current name with session and without (`usuarioDemo` is the last step), the fallback to the email, the role with missing or odd `app_metadata`, and the closed `RolUsuario` case.
- `test/login_test.dart` (7) — group `login`: `LoginScreen` inside a `Principal` with a fake `http.Client` and `autoRefreshToken: false` (no timer survives the test): no session shows the login with zero trips, bad credentials show the fixed message, good credentials reach the 4-item shell, the button is disabled under the veil, back-with-text asks `ConfirmarSalida` (empty fields don't), and logout confirms and lands back on the login.
- `test/imagenes_firmadas_test.dart` (4) — group `imágenes firmadas`, against the `configurarFirmasDePrueba` seam: the three route forms of 6.1, the cache not re-asking while vigente, re-asking once expired with the one-minute margin, and two widgets sharing one in-flight signature.

**Baseline: 380 tests — 373 pass, 7 fail.** The 7 are SPEC 17's, none of them yours:

| Group | Test |
|---|---|
| `lista de pedidos` | al bajar se ocultan los filtros y al subir vuelven sin llegar arriba |
| `lista de pedidos` | el buscador conserva lo escrito al ocultarse y volver |
| `fluidez` | el detalle: escribir en la nota no toca el resumen ni los abonos |
| `fluidez` | el detalle: escribir en el costo mantiene la validación cruzada |
| `fluidez` | el alta de manualidad: escribir en el cliente con 8 productos |
| `fluidez` | el alta de manualidad: el switch de Pagado sigue colapsando |
| `fluidez` | el buscador de la lista no reconstruye las tarjetas |

Get to that baseline before blaming a feature of your own.