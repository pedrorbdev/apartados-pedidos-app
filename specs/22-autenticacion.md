# SPEC 22 — Autenticación e identidad de usuario

> **Status:** Aprobado
> **Depends on:** 18-backend-supabase-pedidos, 19-backend-supabase-apartados, 20-backend-supabase-manualidades, 21-corregir-spec-20
> **Date:** 2026-10-05
> **Objective:** Poner un login de correo y contraseña delante de la app para que cada alta registre quién la hizo, y cerrar el riesgo que SPEC 20 dejó abierto dejando las fotos de las manualidades en un bucket privado.

## 1. Alcance

### Incluye

- **Pantalla de inicio de sesión** (`lib/screens/login_screen.dart`): correo y contraseña, sin registro público y sin "olvidé mi contraseña".
- **Un selector de sesión** (`lib/screens/principal.dart`) que decide entre el login y el `AppShell` según la sesión de Supabase, y que reemplaza el `home:` fijo de `MainApp`.
- **Cerrar sesión** en la barra superior de Inicio, confirmado con `confirmarAccion`.
- **`usuario_creador` desde la sesión**: los tres formularios de alta dejan de usar la constante `usuarioDemo` y pasan a un getter global.
- **RLS endurecido** en las ocho tablas de los tres módulos: de `USING (true)` a `to authenticated`.
- **Bucket `manualidades` privado** (`public = false`) con `createSignedUrl`, y la columna `imagenes` migrada de URLs públicas a **rutas de objeto**.
- **Firma bajo demanda con caché de una hora** en los cuatro archivos del export condicional de imágenes.
- **Seed SQL documentado** de una cuenta admin, que es lo que permite probar el login sin panel.
- `shared_preferences` como dependencia nueva, para `persistSession`.

### Fuera de alcance

- **Registro público, recuperación de contraseña, verificación de correo, OAuth, magic link.** La app solo inicia sesión. Quien puede crear cuentas es el admin, y esa pantalla es un spec aparte.
- **Una tabla `perfiles` o cualquier pantalla de gestión de usuarios.** El rol existe como una clave en `app_metadata` y en este spec nadie lo cambia desde la app (ver 3.2).
- **Autorización por rol.** Todas las políticas siguen diciendo `true` para quien esté autenticado. Saber quién es no es todavía saber qué puede hacer.
- **`usuario_creador` como clave foránea a `auth.users`.** Sigue siendo `text` (ver 11).
- **`pg_cron`, Storage para otros módulos, cualquier subida que no sea de manualidades.**
- **Tocar los siete tests que siguen rojos** (`fluidez` ×5, `lista de pedidos` ×2). Son de SPEC 17.

## 2. Por qué ahora

Dos huecos que el README declara y que ningún spec anterior cerró:

- *"De las directrices de backend de más abajo falta: autenticación con `auth.uid()` en la auditoría"*. Los tres módulos escriben de verdad, pero `usuario_creador` sale de una constante compilada: todo alta queda atribuida a "Susy Torres" porque es lo que dice `lib/data/usuario_demo.dart`.
- *"RLS permisivo para el piloto"*. Con la llave publicable y políticas en `true`, la base acepta escritura de anybody que tenga la URL del proyecto. En una app de una tienda eso no es un detalle.

Y uno que SPEC 20 se señaló a sí mismo en su sección 12, primera fila:

> **El bucket es público y las fotos quedan expuestos** — *Se cierra con Auth: bucket privado + `createSignedUrl`. Es el riesgo más grande de este spec y el primero que hay que atacar.*

Las tres cosas se cierran juntas porque las dos últimas **no tienen a quién pedirle permiso sin la primera**: un bucket privado exige una sesión para firmar.

## 3. Esquema en Supabase

### 3.1 La cuenta admin de arranque

Solo el admin crea cuentas, así que hace falta una para el piloto. Es un **seed SQL documentado**, no un mock en el código: un fallback silencioso al modo piloto es exactamente lo que `main()` prohíbe para las credenciales, y una sesión falsa en el cliente significaría que un alta "funciona" sin estar en la base.

Dos caminos, y el segundo está porque el primero depende de la versión del esquema:

**A. SQL completo (preferido, es lo que pide el spec).** Inserta en `auth.users` con la contraseña cifrada por `crypt()` —el mismo `pgcrypto` que usa GoTrue—, y una fila en `auth.identities`, que sin la cual GoTrue rechaza el inicio de sesión aunque el usuario exista. Va en 7.1.

**B. Panel + una línea de SQL (el plan B, y el que probablemente funcione a la primera).** Crear la cuenta en *Authentication → Users → Add user* pone el usuario, el hash y la identidad correctos; después:

```sql
update auth.users
set raw_app_meta_data = raw_app_meta_data || '{"rol":"admin"}'
where email = 'admin@pedidos.local';
```

El criterio para saber cuál usar: si el `INSERT` de 7.1 se queja de una columna que no existe (`instance_id` disappeared en proyectos nuevos, `is_sso_user` apareció en otros), se usa B y el resto del spec no cambia.

**El rol vive en `app_metadata`, no en `user_metadata`.** La diferencia no es de estilo: `user_metadata` lo puede escribir el propio usuario desde el cliente, así que un `rol` ahí no es un rol, es una sugerencia. `app_metadata` solo la escribe el rol de servicio. Ver 3.2.

### 3.2 El rol: `app_metadata`, no una tabla `perfiles`

Este spec deja el rol **listo y sin interfaz**: una clave `rol` con dos valores, `'admin'` y `'vendedor'`, por defecto `'vendedor'`. No hay columna, porque este spec no pone pantallas de gestión.

**Decisión: se guarda en `auth.users.raw_app_meta_data.rol`, no en una tabla `perfiles`.** Las dos opciones eran válidas; esta gana por tres razones:

- `app_metadata` es de solo escritura del rol de servicio. Es la única de las dos que un usuario no puede escribirse a sí mismo.
- Leerla no cuesta un viaje: viene en el mismo `user` que el email y la sesión. Una tabla `perfiles` obliga a un `select` más en el arranque de la app para leer una columna que casi ningún código va a mirar.
- Una tabla con FK a `auth.users` necesita su propio RLS, su trigger de alta, su política de `insert` para el propio usuario y sus pruebas. Todo eso para un valor que este spec no usa para autorizar nada (fuera de alcance).

El costo que se acepta: no se puede listar "quién es admin" con un `select`. Cuando aparezca la pantalla de gestión, se resuelve leyendo `auth.users` —que a ese punto existe la sesión de alguien capaz de leerlo— o se agrega la tabla. Anotado en 13.

`nombre` sí va en `user_metadata`: es un dato de perfil, no una autoridad, y el usuario tiene derecho a corregirlo. Es también de donde sale el texto de `usuario_creador`.

### 3.3 Row Level Security: de `to anon, authenticated` a `to authenticated`

Ocho tablas, cuatro políticas cada una, `USING (true)` → `USING (true) to authenticated`. El cambio es una sola palabra por política y por tabla:

| Tabla | Módulo |
|---|---|
| `pedidos_productos`, `abonos_pedidos` | 1 — SPEC 18 |
| `apartados`, `productos_apartados`, `abonos_apartados` | 3 — SPEC 19 |
| `manualidades`, `productos_manualidades`, `abonos_manualidades` | 2 — SPEC 20 |

`to authenticated` es preferible a `USING (auth.role() = 'authenticated')` aunque las dos cosas den el mismo resultado: Postgres resuelve el rol una vez al elegir la política en vez de evaluarlo por fila. El segundo sigue siendo el que sirve para **probar** que el rechazo viene de las políticas y no de un permiso de servicio (ver 8).

`using (true)` **se queda**: este spec cierra quién puede entrar, no qué puede hacer un usuario autenticado. Autorización por rol es el spec siguiente y es el que decide si `vendedor` puede borrar un trabajo.

### 3.4 Storage: el bucket `manualidades` pasa a privado

```sql
update storage.buckets set public = false where id = 'manualidades';
```

Sus cuatro políticas sobre `storage.objects` también pasan a `to authenticated`. `file_size_limit` y `allowed_mime_types` no se tocan: son de lo que entra, no de quién entra.

**Lo que cambia en la app como consecuencia directa:** una URL de objeto ya no es una URL. `getPublicUrl` deja de usarse y `createSignedUrl` entra (6.2). Y `_rutaDeObjetoDeUrl` —el helper que convertía una URL pública de vuelta a ruta para poder borrar el objeto— **deja de tener trabajo**: la columna ya guarda la ruta (3.5), así que la comparación es una resta de conjuntos.

### 3.5 La columna `imagenes`: de URL pública a ruta de objeto

`manualidades.imagenes` es `text[]` y hoy guarda URLs completas:

```
https://qnwvlxiexmmahpfsxqtw.supabase.co/storage/v1/object/public/manualidades/1730123456789-a1b2c3d4.jpg
```

Pasa a guardar la ruta del objeto:

```
manualidades/1730123456789-a1b2c3d4.jpg
```

**Por qué la columna y no la firma.** Una URL firmada tiene fecha de vencimiento; guardada en la fila, es una bomba de reloj. Una fila guardada hoy deja de pintarse mañana, y el síntoma —una miniatura que no aparece, sin explicación— es de los que cuesta horas. Con la ruta en la columna, la firma es un detalle del momento de pintar, y la fila nunca caduca.

**Por qué importa más allá de las fotos.** Con la ruta en la columna, `esRutaRemota(ruta) => ruta.startsWith('http')` deja de distinguir nada: una ruta de objeto tampoco empieza con `http`. El predicado se reemplaza por uno de tres estados (6.1), y `ControlImagenes` tiene que distinguirlos igual. El predicado viejo no "casi funciona": pasa a ser incorrecto.

**La migración de datos** es una función de conversión sobre las filas que ya tengan URLs, idempotente, en 7.2. Las filas con `imagenes IS NULL` no se tocan, y una fila con rutas ya convertidas no vuelve a entrar en el `UPDATE` (el guard es un `exists` sobre `like 'http%'`).

**Verificación obligatoria:** el `count` de URLs que quedan tiene que dar `0` (7.3). Si no da `0`, la app no se lanza: una fila con una URL vieja se clasifica como ruta local, `File(https://…)` falla y el trabajo sale sin foto.

### 3.6 Lo que el esquema NO tiene, y por qué

- **Sin tabla `perfiles`.** Ver 3.2.
- **Sin `usuario_creador_id uuid` ni FK a `auth.users`.** Agregarla obliga a migrar las tres tablas de los tres módulos, sus tres mapas de escritura y sus pruebas, para ganar una integridad referencial sobre un valor de auditoría que además se muestra como texto suelto ("Registrado por Susy Torres") en cinco pantallas. `text` sigue siendo la decisión correcta mientras el nombre en pantalla sea texto.
- **Sin trigger de `auth.uid()` en la auditoría.** El README lo pide como aspiración. Hoy `usuario_creador` lo manda el cliente, y un cliente con la llave publicable podría mandar cualquier texto; con el RLS de 3.3 solo lo manda alguien autenticado, pero sigue sin ser la base la que lo impone. Cerrarlo de verdad es un `DEFAULT auth.uid()` con una columna `uuid` y un join a `auth.users` para el nombre, y es un spec propio. Anotado en 15.
- **Sin políticas de escritura por rol.** Ver 3.3.

## 4. Sesión en Dart

### 4.1 `lib/models/usuario.dart` (nuevo)

Un solo tipo, inmutable, sin capas:

```dart
enum RolUsuario { vendedor, admin }

class Usuario {
  final String id;
  final String correo;
  final String nombre;
  final RolUsuario rol;
}
```

El `rol` se parsea de `app_metadata['rol']` con un `switch` y **cae a `vendedor` ante cualquier valor desconocido**, incluido `null`: un `app_metadata` escrito a mano con `"rol":"admin "` no puede dejar la app en un estado que ningún `switch` contempla.

### 4.2 `lib/data/sesion.dart` (nuevo)

Un archivo, tres cosas, todas top-level como `usuarioDemo` y `esRutaRemota`:

```dart
Usuario? usuarioActual();          // null si no hay sesión
String nombreUsuarioActual();      // el nombre de la sesión, o usuarioDemo
RolUsuario rolUsuarioActual();     // vendedor si no hay sesión
```

La cadena de `nombreUsuarioActual()` es `user_metadata['nombre']` → `app_metadata['nombre']` → `correo` → `usuarioDemo`. Los tres primeros solo existen si hay sesión; el cuarto es el que hace que las 362 pruebas actuales sigan verdes sin tocar un solo fixture.

**Por qué un getter global y no un parámetro.** Los tres formularios de alta lo consumen en un solo punto cada uno (`nuevo_pedido_producto_screen.dart:164`, `nuevo_pedido_manualidad_screen.dart:219`, `nuevo_apartado_screen.dart:208`) y solo al construir el modelo en `_guardar`. Pasarlo por constructor tocaría tres constructores, sus tres `const`, y los helpers de prueba que los bombean, para mover una cadena de texto que hoy también es una constante. El getter es el mismo patrón que ya usa el repo para `usuarioDemo` y para los derivados; lo que cambia es de dónde sale el valor, no cómo llega.

**La trampa de `clienteSupabase`.** `usuarioActual()` tiene que pasar por el getter `clienteSupabase` de `supabase_client.dart`, que ya devuelve `null` cuando la build no trae credenciales. Nunca por `Supabase.instance.client` directo: ese getter lleva un `assert(isInitialized)` y en debug revienta si se consulta antes de `Supabase.initialize`. En las pruebas no hay `--dart-define`, así que `supabaseConfigurado` es `false`, `clienteSupabase` es `null` y el getter cae a `usuarioDemo`. Ese camino es el que ejercitan las 362 pruebas, y es correcto: **sin credenciales no hay sesión que exigir**.

### 4.3 `usuario_demo.dart` no se borra, cambia de significado

El archivo sigue con su constante y sus dos líneas. Lo que cambia es lo que significa: ya no es "el usuario que hizo esto" sino "el nombre con el que se reportan las altas cuando no hay sesión", que en la práctica son las pruebas. El comentario del archivo tiene que decirlo, porque el nombre `usuarioDemo` invita exactamente al error contrario.

No se borra porque `test/validaciones_test.dart` lo importa para assertar que el alta registra a esta persona, y ese assert **sigue siendo el correcto**: con sesión real registrará al usuario real, y sin ella, al de pruebas.

### 4.4 `supabase_client.dart`: la sesión se persiste y se observa el enlace

```dart
await Supabase.initialize(
  url: _url,
  publishableKey: _llave,
  authOptions: const FlutterAuthClientOptions(
    persistSession: true,
    detectSessionInUri: true,
  ),
);
```

- **`persistSession: true`** es lo que hace que la sesión sobreviva al cierre de la app. Sin esto se escribe la contraseña en cada arranque, que es una molestia diaria en una app que se usa en un mostrador.
- **`detectSessionInUri: true`** es lo que hace que un enlace de correo (un `supabase://` o un enlace de la app) pueda abrir la sesión. **Este spec no manda ningún correo** —no hay recuperación— así que el deep link hoy no llega a usarse. Se enciende igual porque es lo que deja el camino abierto sin costo, y apagado es un segundo viaje de configuración la próxima vez.
- **`shared_preferences` entra en `pubspec.yaml`** como dependencia directa: es el almacenamiento que usa `persistSession`. Es la única dependencia nueva del spec.
- **El `intent-filter` del callback NO se agrega al manifiesto.** Sin recuperación ni verificación no hay ningún enlace que deba volver a la app, y agregar un intent-filter sin un esquema registrado abre la app desde el navegador con parámetros que nadie maneja. Se documenta en 13 para el spec que sí lo necesite.

El comentario del archivo que hoy dice *"Auth no entra en este spec, así que la sesión no se persiste y no se observa el deep link"* queda replaced: es la línea que este spec vino a cambiar.

## 5. Pantallas

### 5.1 `lib/screens/login_screen.dart` (nuevo)

Un `StatefulWidget` con un `Form` de dos campos y **un** botón.

- **Correo** y **Contraseña**, ambos con `decoracionCampo(..., reservaError: true)` + `errorBuilder: errorReservado`, como todo campo que valida (ver `lib/widgets/decoracion_campo.dart`).
- Correo: `keyboardType: TextInputType.emailAddress`, `autofillHints: const [AutofillHints.email]`, `TextCapitalization.none`.
- Contraseña: `obscureText: true`, `autofillHints: const [AutofillHints.password]`.
- **Botón "Entrar"**, ancho completo, en `AppColors.primary`.
- **No hay** enlace de registro, ni de "olvidé mi contraseña", ni de "Crear cuenta". No es un conspicuo faltante: la política es que solo el admin crea cuentas, y una pantalla que ofrece algo que la app no puede hacer es peor que una que no lo ofrece.

**El velo.** Reusa `IndicadorGuardado` con `mensaje: 'Entrando…'`. Es el mismo widget de `estado_supabase.dart` con otro texto: `AbsorbPointer` + `CircularProgressIndicator`, y ya resuelve el problema de que el Scaffold pinta el FAB por encima del `body`.

**El error.** Un mensaje fijo y corto, en `AppColors.alert`, que **no nombra al proveedor ni la URL del proyecto** — un `AuthException` de GoTrue trae el `message` del servidor y a veces la URL entera, y eso se filtra al `debugPrint`:

```dart
'no se pudo iniciar sesión. Revisa el correo y la contraseña.'
```

La diferencia con un mensaje "incorrecto o inexistente" es intencional: se le dice a la persona que revise **su** entrada, no qué parte de su entrada falló.

**Sin cambios sin guardar.** El login es una pantalla editable con `Form`, así que va con `ConfirmarSalida` como las demás: `hayCambios` es "algún campo tiene texto", y salir con el correo escrito a medias y sin contraseña pide confirmación. Es la única pantalla donde perder lo escrito es una molestia y no un dato perdido, pero la regla del repo es general y no vale la pena abrirle una excepción.

**Al entrar bien** no se hace `Navigator.pop`: el login no es una ruta sobre el shell. La pantalla no navega; lo hace el selector de 5.2 al recibir el evento de sesión (ver 5.2).

### 5.2 `lib/screens/principal.dart` (nuevo): el que decide

Un `StatelessWidget` con un `SupabaseClient` **requerido** y el shell como hijo:

```dart
Principal({required this.cliente, required this.hijo})
```

- Se suscribe a `cliente.auth.onAuthStateChange`.
- Hasta que llega el **primer** evento, muestra `LoginScreen`. GoTrue emite `initialSession` al suscribirse, así que el primer evento llega de inmediato; sin ese primer corte, se construiría el shell antes de saber si hay sesión, y el shell dispara tres lecturas que con RLS endurecido fallan con 401 y pintan tres `LecturaFallida` a la vez.
- Con `initialSession` y un usuario no nulo: muestra `hijo`.
- Con `initialSession` y `null`: muestra `LoginScreen`.
- Con `signedIn`: `hijo`. Con `signedOut`: `LoginScreen`.

**Solo `main()` construye `Principal`.** Igual que `ManualidadesSupabaseRepository`: un widget que exige un `SupabaseClient` real no se puede bombear en una prueba sin cliente, y la regla del repo es que eso no se negocio — el doble de pruebas va en el repositorio, no en el árbol de widgets.

**Por qué esto y no un `Stream` inyectable en `MainApp`.** Porque `MainApp` se puede construir sin tocar nada: sus tres repositorios ya son opcionales con default en memoria, y las pruebas que lo bombean siguen bombeando el shell. Agregarle un parámetro de sesión obligaría a decidir qué es "sin sesión" en cada prueba, y `null` significa dos cosas distintas ("sin probar" y "probando que no hay sesión"). `Principal`、集中 el corte en un solo lugar que solo construye la app real.

### 5.3 `main.dart`

Tres cambios chicos:

1. `runApp` pasa `home: Principal(cliente: clienteSupabase!, hijo: AppShell(...))` en vez de `AppShell(...)`.
2. Los tres repositorios siguen construyéndose **antes** del `Principal`, como hoy: son singletons y el shell los recibe.
3. **`MainApp` no cambia.** Sigue con sus tres repositorios opcionales y su `AppShell` como `home`. Es lo que permite que las pruebas que la bombeen no reciban un login que nadie pidió.

Esa asimetría —`MainApp` sin login, `main()` con login— es deliberada y hay que documentarla en el archivo, porque es la primera vez que los dos caminos de arranque divergen.

### 5.4 Cerrar sesión, en el AppBar de Inicio

- **`AppShell` gana un `VoidCallback onCerrarSesion` requerido** y se lo pasa a `HomeScreen`.
- **`HomeScreen` gana la misma Parámetro requerido** y pinta un `IconButton` en el `actions` de su `AppBar` (`home_screen.dart:57`, hoy sin ninguno): `Icons.logout`, `tooltip: 'Cerrar sesión'`.
- **Sin texto de "Sesión de: …".** La identidad no aparece en ninguna pantalla de trabajo; donde se ve es en las pantallas de sesión. Una línea con el nombre encima de las tarjetas de Inicio es información que nadie pidió y que se vuelve ruido a la tercera semana.
- **Confirmación con `confirmarAccion`**, el único lugar donde se construyen diálogos. Título "¿Cerrar sesión?", mensaje "Vas a salir de la app. Tendrás que entrar otra vez con tu correo y tu contraseña.", acción "Cerrar sesión" en `AppColors.alert`, icono `Icons.logout`.
- **Cerrar sesión es `cliente.auth.signOut()`.** No hay `local` que limpiar: el único caché propio es el de firmas de 6.2, y ese se vacía (13). La lista de pedidos vive en memoria, en el `IndexedStack`, y se cae sola con el shell.
- **No hace falta `Navigator`:** el `Principal` de arriba cambia `hijo` por `LoginScreen` solo, cuando GoTrue emite `signedOut`. El diálogo de confirmación ya se cerró antes de llamar a `signOut`.

**No hay guarda de escritura en vuelo.** El botón solo es visible en Inicio, y una escritura en vuelo vive en una ruta empujada encima del shell, donde ese AppBar no está. Un `IndicadorGuardado` pendiente con el botón de salida a la vista no es alcanzable.

## 6. Imágenes firmadas

### 6.1 El predicado pasa de dos estados a tres

`esRutaRemota(ruta) => ruta.startsWith('http')` (en `lib/widgets/ruta_imagen.dart:11`) responde "es una foto guardada o una recién tomada". Con la ruta de objeto, `imagenes` tiene **tres** formas que hay que distinguir, y cada una se pinta distinto:

| Forma | Ejemplo | Se pinta | Se sube |
|---|---|---|---|
| **Ruta de objeto** | `manualidades/1730123456789-a1b2.jpg` | `Image.network` con URL firmada (6.2) | no |
| **Ruta local** | `/data/user/0/com.pedidos/cache/IMG_0042.jpg` | `Image.file` | sí |
| **URL pública heredada** | `https://…/object/public/manualidades/…` | `ImageNoDisponible` | — |

La tercera existe solo durante la ventana entre que se despliega la app nueva y termina la migración de 3.5, y **se clasifica como ruta local a propósito**: `File(https://…)` falla, el `errorBuilder` la convierte en `ImagenNoDisponible`, y el trabajo se ve sin foto en vez de romperse. Por eso 7.3 exige que el `count` de URLs sea `0` antes de lanzar: la tercera fila es una red de seguridad, no una functionality.

La API en `ruta_imagen.dart`:

```dart
bool esRutaDeObjeto(String ruta);   // empieza con 'manualidades/'
bool esRutaLocal(String ruta);      // !esRutaDeObjeto
```

**`esRutaRemota` se borra.** No tiene un consumidor honesto después de esto: el repositorio lo usaba para no resubir lo ya subido, y ese papel lo pasa a cumplir `esRutaDeObjeto`.

### 6.2 La caché de firmas

Un archivo nuevo, `lib/data/imagen_firmada.dart`, con:

```dart
Future<String?> urlFirmada(String ruta);   // null si no se pudo firmar
void limpiarFirmas();                      // al cerrar sesión y en pruebas
```

- **Vive en `lib/data/`, no en `lib/widgets/`.** Firma necesita el cliente de Supabase, y `lib/data/` ya depende de `lib/widgets/ruta_imagen.dart`; al revés se crea un ciclo entre directorios que Dart tolera pero que después nadie sabe explicar.
- **Caché en memoria, `Map<String, _Firma>`, TTL 3600 s.** Se considera vencida **un minuto antes**, para que una miniatura que se pinte en el último segundo no reciba una URL que expira mientras se descarga.
- **Una firma en vuelo se comparte.** Un `Map<String, Future<String?>>` paralelo evita que tres miniaturas de la misma foto —en la lista, en el detalle y en el visor— pidan tres firmas. Sin esto, abrir el detalle de un trabajo con tres fotos son tres viajes que se caen entre sí en una conexión mala.
- **`limpiarFirmas()` al cerrar sesión.** Las firmas no son secretas para el mismo usuario (las puede pedir cualquier vez), pero una app que cambió de usuario no debe estar pintando bytes que otro pidió.
- **`client.dispose()` no aplica**: la caché es del cliente de la app, no del widget.

### 6.3 Los cuatro archivos del export condicional

`ImagenMiniatura` e `ImagenCompleta` pasan a ser **`StatefulWidget` con `FutureBuilder`** sobre `urlFirmada(ruta)`, en las cuatro variantes (`_io` y `_web` de cada una):

- **Ruta local** → `Image.file`, como hoy, sin `FutureBuilder`. Es síncrono y no tiene por qué pasar por él.
- **Ruta de objeto** → `FutureBuilder` con tres estados, y son tres widgets distintos:
  - **esperando**: un `ImagenCargando` nuevo (caja de 72×72 en `AppColors.superficieSuave`). **No** `ImagenNoDisponible`: ese significa "no se pudo ver", y durante los 200 ms de la firma no se sabe todavía si se va a poder.
  - **firmada**: `Image.network` con el mismo `cacheWidth` de hoy en la miniatura (SPEC 17 §6 lo puso ahí para no decodificar a tamaño completo) y el mismo `errorBuilder`.
  - **fallida**: `ImagenNoDisponible`, con el `color: AppColors.text` que usa hoy la miniatura.
- **El visor (`dialogo_imagen.dart`) no cambia.** Pasa la ruta a `ImagenCompleta` y todo lo nuevo vive adentro del widget. `mostrarImagen` sigue siendo el único lugar donde se construye el visor.

**La variante web también firma.** `createSignedUrl` es HTTP y no necesita `dart:io`, así que `_web.dart` deja de ser un stub para rutas de objeto: firma igual y usa `Image.network`. Lo que web **no** puede es pintar una ruta local (no hay `File`), y ahí sigue mostrando `ImagenNoDisponible` —que es exactamente lo que hace hoy.

**El `errorBuilder` se mantiene en los dos `Image.network`.** Con el bucket privado hay una tercera forma de fallo que no existía: la sesión caducó mientras la app estaba abierta y `createSignedUrl` devuelve 401. Se ve como una foto que no carga, que es la única forma honesta de decirlo sin expose detalles de sesión en pantalla.

### 6.4 El repositorio: rutas, no URLs

En `manualidades_supabase_repository.dart`:

- **`getPublicUrl(path)` desaparece.** `_subirImagenes` hace `resultado.add(path)`: lo que sube es lo que se guarda. Deja de haber un paso donde la ruta se convierte en otra cosa.
- **`_rutaDeObjetoDeUrl` se borra** junto con `_borrarImagenesHuerfanas`'s conversión: la columna ya guarda rutas, así que la huérfana es `anteriores.difference(nuevas)` y nada más.
- **`esRutaRemota` → `esRutaDeObjeto`** en el `if` que decide si algo se resubiría. El comentario que dice *"Una entrada que ya es URL se queda como está"* se reescribe: ahora es *"una entrada ya subida se queda con su ruta"*.
- **`dart:io` sigue entrando por aquí** (línea 1, por `File(ruta).readAsBytes()`), y por eso el widget no puede firmar: el widget web no compila este archivo.

**Un viaje menos.** Hoy `_actualizarImagenes` existe porque el `PATCH` tenía que escribir URLs que solo se conocían después de subir. Con rutas, la ruta del objeto se conoce **antes** de subir (es un nombre generado, no un resultado), así que la fila se puede escribir una sola vez con la lista definitiva y `_actualizarImagenes` se borra. Son siete viajes en un alta y quedan seis. Es la clase de viaje que SPEC 20 pagaba y que este deja de pagar.

## 7. Migración SQL (DDL)

Va por MCP Supabase (`apply_migration`), en el orden de 13.

### 7.1 `crear_usuario_admin`

```sql
do $$
declare
  v_id uuid := gen_random_uuid();
begin
  insert into auth.users (
    instance_id, id, aud, role, email, encrypted_password,
    email_confirmed_at, email_app_meta_data, confirmation_token,
    email_change, email_change_token_new, recovery_token,
    created_at, updated_at, last_sign_in_at
  ) values (
    '00000000-0000-0000-0000-000000000000', v_id, 'authenticated', 'authenticated',
    'admin@pedidos.local', crypt('Pedidos2026!', gen_salt('bf')),
    now(), '{}', '', '', '', '', now(), now(), now()
  );

  insert into auth.identities (
    id, user_id, provider_id, identity_data, provider, last_sign_in_at,
    created_at, updated_at
  ) values (
    v_id, v_id, v_id::text,
    '{"sub":"' || v_id || '","email":"admin@pedidos.local","email_verified":true}',
    'email', now(), now(), now()
  );
end $$;
```

`raw_app_meta_data` lleva `{"provider":"email","providers":["email"],"rol":"admin"}` —sin `provider`, GoTrue no reconoce la identidad y el login responde que la cuenta no existe aunque la fila exista— y `raw_user_meta_data` lleva `{"nombre":"Susy Torres"}`, que es de donde sale `usuario_creador`.

**Sobre la contraseña en el repo:** está, y es una contraseña de piloto de una base de desarrollo. Se cambia desde el panel en cuanto la primera persona ajena al equipo la use, y esa nota va en el archivo del spec para que no se pierda.

**Si el `INSERT` se queja de una columna que no existe**, es que el esquema de `auth` de ese proyecto no la tiene (`instance_id` disappeared en proyectos nuevos; `is_sso_user` apareció en otros). Se quita de la lista y se reintenta. Si son dos o más columnas, se usa el camino B de 3.1: el panel pone el usuario bien y solo falta el `UPDATE` del rol.

### 7.2 `endurecer_rls`

```sql
do $$
declare
  t text;
begin
  foreach t in array array[
    'pedidos_productos',  'abonos_pedidos',
    'apartados',          'productos_apartados', 'abonos_apartados',
    'manualidades',       'productos_manualidades', 'abonos_manualidades'
  ]
  loop
    execute format('drop policy if exists select_all on public.%I', t);
    execute format('drop policy if exists insert_all on public.%I', t);
    execute format('drop policy if exists update_all on public.%I', t);
    execute format('drop policy if exists delete_all on public.%I', t);

    execute format($f$
      create policy select_all on public.%I
        for select to authenticated using (true)
    $f$, t);
    execute format($f$
      create policy insert_all on public.%I
        for insert to authenticated with check (true)
    $f$, t);
    execute format($f$
      create policy update_all on public.%I
        for update to authenticated using (true) with check (true)
    $f$, t);
    execute format($f$
      create policy delete_all on public.%I
        for delete to authenticated using (true)
    $f$, t);
  end loop;
end $$;
```

Las políticas de Storage. Los nombres de SPEC 20 no se adivinan: se borran por consulta a `pg.policies` y se crean cuatro nuevas con nombre propio.

```sql
do $$
declare
  p record;
begin
  for p in
    select policyname from pg.policies
    where schemaname = 'storage' and tablename = 'objects'
      and (qual like '%manualidades%' or with_check like '%manualidades%')
  loop
    execute format('drop policy if exists %I on storage.objects', p.policyname);
  end loop;

  create policy 'manualidades select' on storage.objects
    for select to authenticated using (bucket_id = 'manualidades');
  create policy 'manualidades insert' on storage.objects
    for insert to authenticated with check (bucket_id = 'manualidades');
  create policy 'manualidades update' on storage.objects
    for update to authenticated
    using (bucket_id = 'manualidades') with check (bucket_id = 'manualidades');
  create policy 'manualidades delete' on storage.objects
    for delete to authenticated using (bucket_id = 'manualidades');
end $$;

update storage.buckets set public = false where id = 'manualidades';
```

El `drop` por consulta a `pg.policies` es a propósito: los nombres que puso SPEC 20 dependen de cómo se escribieron y un `drop policy if exists 'nombre-supuesto'` que no existe es un `notice` silencioso que deja la política vieja permissive.

### 7.3 `migrar_imagenes_a_rutas`

```sql
with conversion as (
  select
    m.id,
    array_agg(
      case
        when x.u like 'http%/%/object/public/manualidades/%'
          then regexp_replace(x.u, '^.*/object/public/manualidades/', 'manualidades/')
        else x.u
      end
      order by x.ord
    ) as rutas
  from public.manualidades m
  cross join lateral unnest(coalesce(m.imagenes, '{}'::text[]))
    with ordinality as x(u, ord)
  group by m.id
)
update public.manualidades m
set imagenes = c.rutas
from conversion c
where m.id = c.id
  and m.imagenes is not null
  and exists (
    select 1 from unnest(m.imagenes) as y(u) where y.u like 'http%'
  );
```

Es idempotente por construcción: el `exists` sobre `like 'http%'` no vuelve a casar con ninguna fila ya convertida. El `case` además deja pasar intacta una ruta que ya es ruta, así que una migración a medias no se rompe con la segunda pasada.

**Verificación, y la app no se lanza sin esto:**

```sql
select count(*) as urls_restantes
from public.manualidades m,
     lateral unnest(coalesce(m.imagenes, '{}'::text[])) as x(u)
where x.u like 'http%';
```

tiene que dar `0`. Y el complemento, que es lo que de verdad importa:

```sql
select m.id, unnest(m.imagenes) as ruta
from public.manualidades m
where exists (
  select 1 from unnest(coalesce(m.imagenes, '{}'::text[])) u
  where u not like 'manualidades/%'
);
```

tiene que dar **cero filas**. Cualquier ruta que no empiece con `manualidades/` es una foto que la app va a clasificar como local y no va a poder pintar.

## 8. Uso de MCP Supabase

- **`apply_migration`** para las cuatro de 7, en orden: `crear_usuario_admin` → `migrar_imagenes_a_rutas` → `endurecer_rls` → `privar_bucket`.
- **`list_tables` / `list_extensions`** antes de empezar, para confirmar que las ocho tablas existen y que `pgcrypto` está (sin `crypt()` el seed no corre).
- **`set role anon` en la misma llamada** es lo que prueba el endurecimiento:

```sql
set role anon;
select * from public.pedidos_productos;   -- debe fallar: permission denied
```

y lo mismo con `insert`. Con `service_role` (el default del MCP) todo pasa siempre, así que un `select` que "funciona" por MCP no dice nada sobre las políticas.

- **Storage bajo `anon`:** un `insert` en `storage.objects` con `bucket_id = 'manualidades'` tiene que dar `permission denied`, y lo mismo un `delete`.
- **El bucket privado se comprueba desde fuera:** una `GET` a `{url}/storage/v1/object/public/manualidades/<ruta>` tiene que dar `400` o `404` en vez de la imagen. Si devuelve el binario, `public` sigue en `true` y la migración no corrió.
- **`list_edge_functions` / `get_project_url` / `get_publishable_keys`** para confirmar el proyecto y la llave que van en `.env`, sin escribirlas en el spec.

## 9. Pruebas

**Línea base después de SPEC 21: 362 pruebas, 355 pasan, 7 fallan** (las de SPEC 17, que este spec no toca). Este spec suma **18**, todas nuevas, y no arregla ninguna de las 7: el resultado esperado es **380 pruebas, 373 pasan, 7 fallan** — las mismas siete.

### 9.1 `test/sesion_test.dart` (nuevo, 4 tests)

Grupo `sesión`:

- `nombreUsuarioActual()` sin sesión devuelve `usuarioDemo`.
- `nombreUsuarioActual()` con sesión devuelve `user_metadata['nombre']`, y cae al correo cuando no hay nombre.
- `rolUsuarioActual()` con `app_metadata` ausente devuelve `vendedor`, y con `"rol":"cualquier cosa"` también.
- El `case` de `RolUsuario` cubre `admin` y `vendedor` y nadie más.

### 9.2 `test/login_test.dart` (nuevo, 7 tests, `testWidgets`)

Bomba `LoginScreen` con un `SupabaseClient` armado sobre el `http.Client` falso de SPEC 21 —el que ya devuelve `request: request`— y `SharedPreferences.setMockInitialValues({})` en `setUp`, que es el aislamiento que evita que una sesión de otra prueba aparezca en esta.

- Sin sesión, `Principal` muestra el login y **no** construye el shell (se asserta que no hay `BottomNavigationBar`).
- Credenciales malas: aparece el mensaje fijo, **el mensaje no contiene la URL del proyecto ni la palabra del proveedor**, y el velo baja.
- Credenciales buenas: `Principal` cambia al shell, con su `BottomNavigationBar` de cuatro ítems.
- El botón "Entrar" queda deshabilitado mientras entra el velo.
- `ConfirmarSalida` aparece al volver atrás con texto escrito, y no aparece con los campos vacíos.
- Cerrar sesión pide confirmación; con "Seguir editando" el shell sigue; con la acción destructiva, `Principal` vuelve al login.

### 9.3 `test/imagenes_firmadas_test.dart` (nuevo, 4 tests)

- `esRutaDeObjeto` y `esRutaLocal` distinguen las tres formas de la tabla de 6.1, incluida la URL heredada (que sale como local, a propósito).
- La caché **no** pide una segunda firma mientras la anterior está vigente.
- La caché **sí** pide otra cuando la anterior venció, y la caducidad se adelanta un minuto.
- Dos widgets que piden la misma ruta al mismo tiempo comparten un solo viaje.

### 9.4 `test/repositorio_manualidades_supabase_test.dart` (+2 tests)

Sobre los tres que SPEC 21 deja en verde:

- El alta guarda **rutas de objeto** en `imagenes`, no URLs: se asserta que ninguna petición a `manualidades` lleva una cadena que empiece con `http`.
- Quitar una foto y guardar borra el objeto: `DELETE` al bucket con la ruta, no con una URL.

Los trips del alta pasan de siete a seis por 6.4, así que el `expect(peticiones.length, 7)` de la prueba de edición se actualiza a `6`.

### 9.5 `test/validaciones_test.dart` (+1 test)

En el grupo `alta de apartado` (o el que corresponda al módulo con el helper de sesión): el alta registra el nombre que devuelve la sesión, no la constante. Con la sesión simulada vacía —que es lo que hay en las pruebas— eso es `usuarioDemo`, que es el assert que ya existe; el test nuevo cubre el camino **con** sesión.

### 9.6 Fuera de la suite

Igual que en SPEC 20 §13, y por la misma razón: `flutter test` con los dos `--dart-define` y `HttpOverrides.global = null`, más un alta manual con dos fotos y un logout. Lo que confirma que la sesión, la firma y la subida funcionan **juntas** no lo puede simular un `http.Client` falso: eso no sabe qué sesión hay.

## 10. Criterios de aceptación

1. `flutter test` da **380 pruebas, 373 pasan, 7 fallan**, y las 7 que fallan son exactamente las de la tabla de `AGENTS.md` (`fluidez` ×5, `lista de pedidos` ×2). Ninguna prueba de este spec está en la lista.
2. `dart analyze lib test` no reporta nada.
3. Sin sesión, la app muestra el login y **no** hay un solo viaje a `/rest/v1/` ni a Storage: se comprueba en la red del teléfono, o en la primera prueba de 9.2, que no construye el shell.
4. Con la cuenta de 7.1, `Entrar` deja pasar al shell con los cuatro módulos cargando de verdad.
5. Un alta de los tres módulos con sesión real guarda en `usuario_creador` el nombre de `user_metadata`, y no "Susy Torres" si no es ese el usuario.
6. `set role anon` + `select`/`insert` sobre las ocho tablas **falla por permisos**, y `set role anon` + `insert` en `storage.objects` también.
7. `GET {url}/storage/v1/object/public/manualidades/<ruta>` de un objeto real devuelve `400` o `404`, no el binario.
8. El listado de 7.3 devuelve `0` URLs y `0` filas en la segunda consulta **antes** de que se lance la app.
9. Las miniaturas de un trabajo con fotos se ven en la lista, en el detalle y en el visor, con el bucket privado; y un trabajo sin fotos sigue mostrando el marcador.
10. Cerrar sesión pide confirmación: con la acción destructiva `Principal` vuelve al login, y con la de seguir, el shell sigue donde estaba.
11. La sesión **sí** sobrevive: cerrar y abrir la app entra directo al shell, sin volver a pedir la contraseña.
12. Ningún texto de la app nombra al proveedor, ni el mensaje de error del login, ni un `debugPrint` que se haya convertido en un `SnackBar`.
13. El comentario de `usuario_demo.dart` dice que es el nombre que se usa cuando no hay sesión, y `esRutaRemota` no existe en ningún archivo.

## 11. Decisiones

- **Solo correo y contraseña. Sin registro, sin recuperación.** La app no tiene una sola acción para crear una cuenta, porque quien la crea es el admin desde el panel. Una pantalla que ofrece lo que la app no puede hacer es peor que una que no lo ofrece.
- **El rol en `app_metadata`, no en una tabla.** Es el único de los dos sitios donde el usuario no puede escribirse a sí mismo, y leerlo no cuesta un viaje (3.2). Se acepta que "listar los admins" no sea un `select`.
- **Un solo rol en este spec, sin pantallas.** La columna existe y nadie la cambia desde la app. Autorización por rol es un spec aparte (fuera de alcance).
- **`usuario_creador` sigue siendo `text`.** Agregar la FK a `auth.users` obliga a migrar tres esquemas, tres mapas de escritura y sus pruebas, y el nombre se muestra como texto suelto en cinco pantallas. Ver 3.6.
- **`nombreUsuarioActual()` es un getter global.** Los tres formularios lo consumen en un solo punto cada uno; pasarlo por constructor tocaría tres constructores y todos los helpers de prueba para mover una cadena. Es el patrón que el repo ya usa para `usuarioDemo` (4.2).
- **`MainApp` no cambia; el login vive en `Principal`, que solo construye `main()`.** Los dos caminos de arranque divergen a propósito (5.3), y es lo que deja las 362 pruebas sin tocar.
- **El login es la única pantalla con `ConfirmarSalida` que no protege datos.** Se mantiene por uniformidad de la regla, y perder medio correo escrito molesta.
- **La columna `imagenes` guarda la ruta, no la firma.** Una firma guardada caduca y su síntoma —una foto que desaparece sin explicación— es de los que se depuran horas (3.5).
- **Se firma en el widget, no en el repositorio.** Firmar al leer firmaría ocho fotos para pintar una; la caché de 6.2 hace que el scroll repetido no repregunte.
- **Caché de firmas de una hora, adelantada un minuto.** El minuto es para que la imagen no se pinte a los 3599 segundos y muera mientras baja.
- **El deep link se enciende aunque este spec no lo use.** Apagado es un segundo viaje de configuración la próxima vez, y no cuesta nada (4.4). El `intent-filter` **no** se agrega: sin recuperación ni verificación no hay ningún enlace que vuelva a la app.
- **Mensaje de login fijo, no "correo o contraseña incorrectos".** Se le dice a la persona que revise su entrada, sin decirle cuál.
- **`Principal` no construye el shell antes del primer evento de sesión.** Sin ese corte, el arranque con RLS endurecido pinta tres `LecturaFallida` simultáneos.
- **El logout no limpia caché local.** No hay: el único caché propio es el de firmas, que se vacía, y los datos del shell se caen con el árbol.
- **Ningún texto de la app nombra al proveedor.** Un `AuthException` trae la URL del proyecto; el mensaje al usuario es fijo y el detalle va a `debugPrint`.
- **`shared_preferences` es la única dependencia nueva.**

## 12. Riesgos y mitigaciones

| Riesgo | Mitigación |
|---|---|
| **El bucket queda privado y las fotos existentes dejan de pintarse** | El orden de 13 pone la migración de `imagenes` (7.3) **antes** de `privar_bucket`, y el criterio 8 exige el `count` en `0` antes de lanzar. Al revés se rompe: una URL pública deja de servir en cuanto el bucket es privado, así que las filas sin migrar se quedan sin foto antes de que exista la app que las sepa firmar. |
| Una URL pública vieja sigue devolviendo `200` por caché del CDN | Es el TTL propio del CDN de Supabase, ajeno al bucket privado: una URL ya vista responde `200` hasta que expira, y `?cb=1` en esa misma ruta da `400`, porque el objeto ya no es público. El criterio 7 se comprueba con una ruta nunca pedida o con un query que desactive la caché; un `200` viejo **no** significa que el bucket siga abierto. La app nueva jamás pide esas URLs —las trata como local-heredadas y el `errorBuilder` muestra la foto como inexistente—, así que no hay síntoma en pantalla. |
| `createSignedUrl` devuelve 401 porque la sesión caducó con la app abierta | Se ve como una foto que no carga, por el `errorBuilder`. Es el único síntoma honesto. La sesión dura una hora por defecto en GoTrue y el cliente la refresca solo; si aparece en la prueba manual, es un tema de expiración del refresh token, no de este spec. |
| **El endurecimiento de RLS rompe una escritura que hoy funciona** | Las ocho tablas se verifican con `set role anon` (8), y el alta manual de 9.6 hace un alta de verdad con sesión. Un `permission denied` en producción sería el RLS, y el mensaje de la app nunca lo nombra. |
| La migración de `imagenes` deja alguna ruta mal convertida | La segunda consulta de 7.3 tiene que dar cero filas, y el criterio 8 lo exige antes de lanzar. Una fila mal convertida se ve como un trabajo sin foto, no como una caída. |
| El `insert` en `auth.users` falla por la versión del esquema | Está escrito el camino B de 3.1 para el caso, y es una línea. La contraseña de piloto se cambia desde el panel antes de que la use alguien del negocio. |
| El login tapa todo y no se puede volver a la app sin contraseña | La contraseña del seed está documentada en el spec. Y en el peor caso, borrar el usuario deja la app en el login otra vez, que es justo el comportamiento que se quiere. |
| `persistSession: true` hace que una prueba vea la sesión de otra | `SharedPreferences.setMockInitialValues({})` en el `setUp` de 9.2. Sin él, el estado de Auth se comparte entre pruebas del mismo archivo. |
| Un temporizador vivo de `SupabaseClient` tira las pruebas de `Principal` | `addTearDown(() => cliente.dispose())`, la lección de SPEC 21. Un `SupabaseClient` armado en una prueba se libera siempre. |
| `esRutaDeObjeto` con prefijo `manualidades/` choca si algún día hay un segundo bucket | Es el prefijo que genera `_rutaDeObjeto`, no una constante inventada. Si aparece un segundo bucket, la función pasa a recibir el nombre del bucket; el predicado no cambia de forma. |
| La caché de firmas crece sin límite en una sesión larga | Tres imágenes por trabajo y un trabajo por pantalla: el mapa vive lo que el proceso. Aun así, `limpiarFirmas()` existe y se llama al cerrar sesión. |
| Se empieza a autorizar por rol a medias porque la columna ya está | `rol` no lo lee ningún `if` de este spec. Las ocho políticas dicen `true` para cualquier autenticado, y eso está escrito en 3.3 y en el alcance. |
| Los siete tests rojos de SPEC 17 se confunden con una regresión | El criterio 1 dice exactamente cuáles son, y este spec no toca ninguno. |

## 13. Notas de implementación

- **Orden sugerido:** `sesion.dart` + `usuario.dart` (que no dependen de nadie) → `supabase_client.dart` (persistSession) → SQL por MCP en el orden de 7 → `imagen_firmada.dart` + el predicado nuevo en `ruta_imagen.dart` → `manualidades_supabase_repository.dart` (rutas) → los cuatro widgets de imagen → `login_screen.dart` + `principal.dart` → `main.dart` → `app_shell.dart` + `home_screen.dart` → los tres formularios → pruebas → `README.md` y `AGENTS.md`.
- **Rama:** `spec-22-autenticacion`, siguiendo el patrón de SPEC 18, 19 y 20. `.spec-config.yml` tiene `AutoCreateBranch: true`, así que `/spec-impl` la crea.
- **La migración de `imagenes` va antes que el bucket privado.** Con el orden al revés, el `getPublicUrl` viejo ya no sirve para pintar nada y las fotos existentes desaparecen. En el orden correcto hay una ventana en la que la app nueva y el bucket viejo conviven sin problema, porque una URL vieja se sigue pudiendo pintar mientras la columna no se migre.
- **`Principal` y solo `Principal` exige un `SupabaseClient` real.** Es la misma regla que impide a los stubs de imagen importar `dart:io`, y por la misma razón: una dependencia de plataforma tiene que estar en el archivo que solo construye la app real.
- **`usuarioActual()` tiene que pasar por `clienteSupabase`.** Consultar `Supabase.instance.client` en una build sin credenciales tira un `assert` en debug, y `usuarioDemo` es justo lo que las pruebas necesitan ver.
- **`esRutaDeObjeto` va en `ruta_imagen.dart`, no en `imagen_firmada.dart`.** Es un predicado puro sin red, y los stubs web lo usan igual que los de `dart:io`. `imagen_firmada.dart` es lo que necesita el cliente.
- **La caché de firmas es un `Map` estático, y eso es una decisión, no un descuido.** Vive lo que el proceso, que es lo que se quiere: un `Future` en vuelo no puede sobrevivir un rebuild, así que el mapa tiene que estar fuera del widget. Su costo es que un test que llame a `urlFirmada` tiene que llamar a `limpiarFirmas()` en `tearDown`, o hereda la firma de la prueba anterior.
- **El `FutureBuilder` de las imágenes necesita un `key` por ruta.** Cambiar de imagen en el visor ya resuelve esto con `_PaginaImagen(ValueKey(ruta))`; `ImagenCompleta` gana lo mismo, porque un `FutureBuilder` que cambia de `future` sin cambiar de elemento puede pintar el resultado viejo.
- **`ImagenCargando` es un archivo nuevo y pequeño,** junto a `imagen_no_disponible.dart`. No se reutiliza `ImagenNoDisponible` para el estado de espera: significaría "no se pudo ver" donde lo cierto es "todavía no sabemos", y el marker de falla dejaría de ser confiable.
- **Probar el RLS de verdad es por MCP, no por `flutter test`.** `set role anon;` en la misma llamada a `execute_sql`. Con el `service_role` que usa el MCP por default, un `select` pasa siempre y no prueba nada (8).
- **Probar el bucket privado es una `GET` desde afuera**, no desde la app: `{url}/storage/v1/object/public/manualidades/<ruta>`. Si devuelve el binario, `public` sigue en `true`.
- **El `intent-filter` de Android se deja pendiente a propósito.** Cuando entre la recuperación de contraseña hay que agregarlo a `AndroidManifest.xml` con el esquema que se registre en Supabase, y ahí `detectSessionInUri: true` ya está pagado.
- **`shared_preferences` va como dependencia directa, sin versión pineada a mano.** Lo resuelve `flutter pub get` junto con las demás, y no tiene ninguna restricción que el resto de `pubspec.yaml` no tenga ya.
- **`cliente.dispose()` en cada `testWidgets` que arme un `SupabaseClient`.** No es opcional: sin él la prueba falla con "A Timer is still pending" aunque todo lo demás esté bien (SPEC 21 §3.2).

## 14. Documentación a actualizar

- **`README.md`** — la sección de directrices de backend pierde "falta autenticación con `auth.uid()` en la auditoría" de la lista de pendientes, y la de Compilación y Distribución gana que la sesión se guarda en el teléfono (`persistSession`) y qué implica para una tablet compartida. El login en sí no necesita sección nueva: la pantalla se describe sola. La lista de riesgos de privacy pierde la fila del bucket público.
- **`AGENTS.md`** — cuatro lugares:
  - La tabla de **Status** de módulos: los tres siguen siendo Supabase, pero ahora con sesión. La de **Network is always visible or reported** suma que el velo del login es el mismo `IndicadorGuardado` con otro texto.
  - La sección de **Shared code**: `dialogo_confirmacion.dart` pasa de tres sitios a **cuatro** (el logout), y `confirmarAccion` gana su cuarto caso de uso.
  - La lista de **Tests**: los conteos, el archivo nuevo `test/sesion_test.dart`, `test/login_test.dart`, `test/imagenes_firmadas_test.dart`, y la tabla de línea base con las 7 de SPEC 17.
  - El párrafo de **"Not implemented"**: se le sacan **Auth** y la fila de `auth.uid()`, y queda `pg_cron` solo. El bucket privado deja de ser concesión del piloto y pasa a ser cómo está.
  - Una línea nueva en **Layout** para `sesion.dart`, `usuario.dart`, `login_screen.dart` y `principal.dart`, y para `imagen_firmada.dart`.
- **`specs/20-backend-supabase-manualidades.md`** — su §12 dice que el bucket público "se cierra con Auth". Se le agrega una línea al pie: *cerrado por SPEC 22*, con la fecha, para que el riesgo no se lea dos veces como abierto.
- **`specs/21-corregir-spec-20.md`** — nada. Los dos specs son independientes: este empieza con la línea base que SPEC 21 deja, y ninguno depende del otro más allá del orden de las ramas.
- **`.env`** — sin cambios: las mismas dos llaves. Lo que cambia es que ahora la llave pública **sí** está atada a una sesión, y por eso RLS dejó de ser decorativo.
