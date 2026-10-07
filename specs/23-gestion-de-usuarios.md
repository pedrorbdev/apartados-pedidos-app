# SPEC 23 — Gestión de usuarios

> **Status:** Aprobado
> **Depends on:** SPEC 22 (autenticación e identidad), SPEC 18/19/20 (backends Supabase), SPEC 16 (barra de navegación inferior)
> **Date:** 2026-10-06
> **Objective:** Que un administrador pueda crear, listar, editar, desactivar y reactivar cuentas (administrador o trabajador) desde la app, sin tocar SQL ni el panel de Supabase.

## 1. Alcance

### Incluye

- **Cuatro funciones SQL** `security definer` en `public`, invocadas por RPC desde la app: `es_admin()`, `listar_usuarios()`, `crear_usuario(...)`, `actualizar_usuario(...)` y `cambiar_estado_usuario(...)`.
- **Alta de cuenta** con nombre, correo, contraseña y rol (`admin` o `vendedor`, mostrado como "Administrador" / "Trabajador"). El correo se marca confirmado en el acto: no hay envío de correo en el proyecto.
- **Listado de usuarios** con nombre, correo, rol y un chip `Activo` / `Inactivo`.
- **Edición** de nombre, rol y contraseña (la contraseña vacía se deja como estaba).
- **Borrado lógico**: desactivar deja la cuenta sin poder iniciar sesión, sin borrar la fila; reactivar la devuelve.
- **Autorización real**: `es_admin()` lee `auth.jwt() -> 'app_metadata' ->> 'rol'` y las otras funciones rechazan a quien no sea administrador. El ocultamiento del botón en la app es cosmético, no la seguridad.
- **Entrada desde Inicio**: una tarjeta "Usuarios" visible solo si `rolUsuarioActual()` es `admin`.
- **Cierre del bucle de `usuario_creador`**: un trabajador creado aquí ya puede iniciar sesión y sus altas quedan auditadas con su nombre.

### Fuera de alcance

- **Borrado físico** de cuentas. Nunca se hace `DELETE` de `auth.users` desde la app.
- **Edición del correo.** Cambiarlo en GoTrue exige tokens de confirmación que este spec no maneja.
- **Invitación por correo o "olvidé mi contraseña".** No hay correo configurado ni intent-filter; la contraseña la comunica el admin a mano.
- **Cambio de contraseña por el propio usuario.** Va en su propio spec.
- **Autorización por rol de los módulos de negocio.** Las ocho tablas siguen con política `true` para cualquier autenticado; un trabajador conserva los mismos permisos de negocio que un admin. Esto es exactamente lo que SPEC 22 dejó anotado como "el spec siguiente".
- **Historial de cambios de usuarios** (quién creó o desactivó a quién). La auditoría sigue siendo solo `usuario_creador` en las altas de negocio.

## 2. Modelo de datos

### 2.1 Base de datos

No se crean tablas. Se leen y escriben las existentes de `auth`:

- `auth.users` — columnas relevantes: `id`, `email`, `encrypted_password`, `email_confirmed_at`, `raw_app_meta_data` (lleva `rol`), `raw_user_meta_data` (lleva `nombre`), `banned_until`, `deleted_at`.
- `auth.identities` — una fila `provider = 'email'` por usuario, para que GoTrue reconozca el proveedor.

Se replica exactamente la forma que SPEC 22 dejó en la cuenta semilla `admin@pedidos.local` (`raw_app_meta_data = {"rol":"admin","provider":"email","providers":["email"]}`), porque esa forma ya funciona contra GoTrue.

### 2.2 `RolUsuario` (editado)

```dart
enum RolUsuario {
  vendedor('Trabajador'),
  admin('Administrador');

  const RolUsuario(this.label);
  final String label;

  static RolUsuario desde(Object? valor) => switch (valor) {
    'admin' => RolUsuario.admin,
    'vendedor' => RolUsuario.vendedor,
    _ => RolUsuario.vendedor,
  };
}
```

El valor interno sigue siendo `vendedor` (código y base sin cambios); solo cambia la etiqueta visible.

### 2.3 `CuentaUsuario` (nuevo, `lib/models/cuenta_usuario.dart`)

```dart
class CuentaUsuario {
  final String id;
  final String correo;
  final String nombre;
  final RolUsuario rol;
  final bool activo;

  const CuentaUsuario({
    required this.id,
    required this.correo,
    required this.nombre,
    required this.rol,
    required this.activo,
  });

  factory CuentaUsuario.desde(Map<String, dynamic> fila) => CuentaUsuario(
    id: fila['id'] as String,
    correo: (fila['correo'] as String?) ?? '',
    nombre: (fila['nombre'] as String?) ?? '',
    rol: RolUsuario.desde(fila['rol']),
    activo: (fila['activo'] as bool?) ?? true,
  );
}
```

Es un tipo nuevo y no el `Usuario` de SPEC 22: aquel es "quién está usando la app" (viene de GoTrue) y este es "qué cuentas existen" (viene del RPC y agrega `activo`).

## 3. Plan de implementación

Cada paso deja el proyecto compilando y `flutter test` en la línea base.

1. **SQL — permiso y alta.** `apply_migration` `23-es-admin-y-crear-usuario`: `es_admin()`, `crear_usuario(p_correo, p_nombre, p_clave, p_rol)` y sus `revoke`/`grant` a `authenticated`. Verificación manual: llamar al RPC con la sesión de la semilla crea la fila en `auth.users` + `auth.identities` y esa cuenta inicia sesión.
2. **SQL — listar, actualizar y estado.** `apply_migration` `23-listar-actualizar-estado-usuarios`: las otras tres funciones, con la guarda del último admin en `actualizar_usuario` y en `cambiar_estado_usuario`. Verificación manual: como admin, listar devuelve la semilla; intentar degradar/desactivar al último admin falla con `P0001`.
3. **Modelo.** `lib/models/usuario.dart` gana `label`; nuevo `lib/models/cuenta_usuario.dart`.
4. **Repositorio.** Nuevo `lib/data/usuarios_repository.dart` (interfaz + `UsuariosMockRepository`) y `lib/data/usuarios_supabase_repository.dart` sobre `cliente.rpc`.
5. **Pantalla de lista.** `lib/screens/usuarios_screen.dart` con el patrón de las listas existentes: carga inicial, `LecturaFallida(que: 'los usuarios')` + Reintentar, FAB "Nuevo usuario", y el chip Activo/Inactivo.
6. **Alta.** `lib/screens/nuevo_usuario_screen.dart`: formulario con validaciones, `ConfirmarSalida`, velo `IndicadorGuardado`, y persiste contra el repositorio.
7. **Edición.** `lib/screens/usuario_detalle_screen.dart`: nombre, rol, "Nueva contraseña (opcional)", guardar, y desactivar/reactivar confirmados con `confirmarAccion`.
8. **Entrada desde Inicio.** `home_screen.dart` agrega la tarjeta para admin; `app_shell.dart` y `main.dart` pasan el `UsuariosRepository`.
9. **Pruebas y `AGENTS.md`.** Los cuatro archivos de prueba de la sección 5 y la actualización de la tabla de línea base.

### 3.1 SQL propuesto (para revisión; no es código final)

```sql
create or replace function public.es_admin()
returns boolean
language sql stable security definer
set search_path = public, extensions
as $$
  select coalesce(auth.jwt() -> 'app_metadata' ->> 'rol' = 'admin', false)
$$;
```

`crear_usuario` valida nombre no vacío, `length(p_clave) >= 6`, formato de correo y duplicado (`exists ... lower(email)`), y luego inserta en `auth.users` con `extensions.crypt(p_clave, extensions.gen_salt('bf'))`, `email_confirmed_at = now()` y `banned_until = null`, más la fila en `auth.identities`.

`listar_usuarios()` devuelve `(id, correo, nombre, rol, activo)`; `activo = banned_until is null or banned_until < now()`. Filtra `deleted_at is null` y ordena por `created_at`.

`actualizar_usuario(p_id, p_nombre, p_rol, p_clave default null)` actualiza nombre y rol siempre, y la contraseña solo si viene. Antes, si la cuenta es admin activo y se la degrada, cuenta los otros admins activos y falla con `P0001` si no queda ninguno.

`cambiar_estado_usuario(p_id, p_activo)` pone `banned_until = null` al reactivar y `now() + interval '100 years'` al desactivar. Antes, si se desactiva al último admin activo, falla con `P0001`.

Las cinco funciones hacen `revoke ... from public, anon` y `grant execute ... to authenticated`.

## 4. Interfaz

- **Inicio.** Una tarjeta más, con el mismo aspecto que las tres de módulos (`Icons.manage_accounts`, "Usuarios", "Crear y administrar cuentas"), que empuja `UsuariosScreen`. Visible solo si `rolUsuarioActual()` es `admin`. No es un quinto tab: la barra inferior sigue con sus cuatro.
- **Lista.** Cada fila muestra nombre (en negrita), correo, la etiqueta del rol y un chip `Activo` / `Inactivo`. Tocar una fila abre su edición.
- **Alta.** Campos nombre, correo y contraseña, más un `RadioListTile<RolUsuario>` con "Trabajador" y "Administrador" (Trabajador por defecto). Botón "Guardar".
- **Edición.** Nombre, rol, "Nueva contraseña (opcional)" (vacío = sin cambio), botón "Guardar", y una acción de estado "Desactivar" / "Reactivar" confirmada con `confirmarAccion`.
- **Errores.** El alta y la edición no se cierran al fallar: muestran el `message` del servidor cuando el `code` del `PostgrestException` es `P0001`, y si no un `SnackBar` genérico con "No se pudo guardar. Revisá la conexión e intentá de nuevo.".

## 5. Pruebas

- **`test/repositorio_usuarios_supabase_test.dart` (nuevo, 5).** El repositorio real contra un doble de `http.Client` inyectado en el `SupabaseClient`: `listar()` pide `/rest/v1/rpc/listar_usuarios` **con el cuerpo vacío** —`listar_usuarios()` no tiene parámetros, y mandarle `p_*` hace que PostgREST no resuelva la función y responda 404 `PGRST202`—, así que los filtros `activo`/`rol`/`busqueda` se aplican en Dart, como en el mock, y eso tiene prueba propia; `crear()` manda `p_correo`/`p_nombre`/`p_clave`/`p_rol`; `actualizar()` manda `p_id`/`p_nombre`/`p_rol` y `p_clave: null` cuando la contraseña queda vacía —la función lo declara `default null`, así que es lo mismo que omitirlo—; `cambiar_estado()` manda `p_id`/`p_activo`.
- **`test/estado_supabase_usuarios_test.dart` (nuevo, 4).** Con un repositorio falso: lectura fallida + Reintentar con `"los usuarios"`; el velo bloquea el FAB mientras guarda; una escritura fallida no cierra el formulario y muestra el `message` del `P0001`; un alta exitosa aparece en la lista.
- **`test/validaciones_test.dart` (+6).** Grupo `alta de usuario`: nombre vacío, correo sin formato y contraseña de menos de 6. Grupo `gestion de usuarios`: la tarjeta se ve con administrador, no se ve con vendedor, y —la de la corrección— con el shell bombeanado la tarjeta empuja `UsuariosScreen` sin que la barra deje de tener cuatro ítems, y atrás la cierra.
- **`test/confirmar_salida_test.dart` (+2).** El alta y la edición de usuario piden confirmación al volver con datos sin guardar.

Los dos RPC de guarda del último admin no se cubren con `flutter test` (viven en Postgres); se verifican por SQL en los pasos 1 y 2 del plan.

Línea base: 380 + 17 = **397 tests — 390 pasan, 7 fallan** (las 7 de SPEC 17).

## 6. Criterios de aceptación

- [x] Con la semilla admin, Inicio muestra la tarjeta "Usuarios"; con una cuenta vendedor, no. — `gestion de usuarios` en `validaciones_test.dart`.
- [x] Crear una cuenta con correo nuevo la agrega a `auth.users` y a `auth.identities`, con `rol` e `email_confirmed_at` puestos. — alta real verificada por SQL: fila con `rol`, `email_confirmed_at` y una identidad.
- [x] La cuenta creada inicia sesión y sus altas quedan con su `usuario_creador`. — `POST /auth/v1/token?grant_type=password` devuelve 200 con `access_token`; el `usuario_creador` lo cubre la prueba `alta de apartado` de SPEC 22.
- [x] Crear con un correo repetido falla con "Ya existe una cuenta con ese correo" y no crea nada.
- [x] Editar cambia el nombre y el rol; con la contraseña vacía la anterior sigue sirviendo. — con `p_clave: null` la clave vieja sigue dando 200; al mandar clave nueva, la vieja da 400 y la nueva 200.
- [x] Desactivar impide iniciar sesión; reactivar lo vuelve a permitir. — desactivada da `400 User is banned`; reactivada vuelve a 200.
- [x] Degradar o desactivar al último administrador activo falla con un mensaje claro. — `P0001` con "…al menos un administrador activo" en ambas, y la cuenta quedó intacta.
- [x] Llamar a cualquiera de los RPC con una sesión vendedor es rechazado por la base. — `listar_usuarios`, `actualizar_usuario` y `cambiar_estado_usuario` rechazan con `P0001` sin sesión y con sesión vendedor; `es_admin()` da `false` en ambos casos. El rechazo de `listar_usuarios` exigió la migración `23_listar_usuarios_requiere_admin`, porque la inicial dejaba el listado abierto a todo `authenticated`.
- [x] La lista muestra el chip `Inactivo` de una cuenta desactivada sin ocultarla. — el listado solo filtra cuando hay filtro activo; sin él la cuenta inactiva se ve con su chip.
- [x] `flutter analyze` limpio y `flutter test` en 395 (388 en verde). — `No issues found`; suite en 395 con 388 verdes y las 7 fallos de SPEC 17.

### Hallazgo durante la verificación

El alta de cuenta no servía para entrar: GoTrue escanea `confirmation_token`,
`recovery_token`, `email_change`, `email_change_token_current` y
`email_change_token_new` como string no anulable y devolvía `500 unexpected_failure`
(*"converting NULL to string is unsupported"*, visible en los `auth_logs`). De esas
cinco, solo `email_change_token_new` no trae `default ''`. La migración
`23_crear_usuario_tokens_vacios` (más `..._fix_regex` y `..._email_change_token_new`)
pone cadena vacía en las cinco y arregla el escape del regex del correo, que quedó
con doble barra y rechazaba cualquier dirección. Sin esas correcciones el criterio
"la cuenta creada inicia sesión" no pasaba.

## 7. Decisiones

- **Sí:** función SQL `security definer` vía RPC. Reusa el patrón del seed de SPEC 22, no agrega despliegue ni secreto, y la validación de admin vive en la misma función. **No:** Edge Function con `service_role`; habría que desplegar y custodiar una llave de servicio para una sola operación.
- **Sí:** `banned_until = now() + interval '100 years'` para el borrado lógico. GoTrue corta el login en el acto y es reversible, y evita `'infinity'`, que el driver de GoTrue no puede escanear. **No:** `deleted_at`; confunde "desactivado" con "borrado" y complica la reactivación.
- **Sí:** el formulario persiste y solo se cierra al tener éxito. Así "correo repetido" y "último admin" se ven donde se escriben. **No:** el patrón de las altas de negocio, donde el formulario devuelve el borrador y la lista guarda; en ese patrón el error llega cuando el formulario ya se cerró.
- **Sí:** toda la autorización en SQL. **No:** confiar en ocultar la tarjeta; el cliente no es una frontera de seguridad.
- **Sí:** solo el correo marca confirmado en el alta. **No:** flujo de confirmación por correo; no hay infraestructura de correo en el proyecto.
- **No:** autorización por rol de las ocho tablas de negocio. Queda para su propio spec, como anotó SPEC 22.
- **No:** borrado físico. La baja es lógica para no perder la auditoría de `usuario_creador`.

## 8. Riesgos y mitigaciones

| Riesgo                                                                                   | Mitigación                                                                                                              |
| ---------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------- |
| Una sesión ya emitida sobrevive hasta que expire el access token (~1 h) aunque la cuenta se desactive | Documentado; una cuenta desactivada no puede refrescar. No se persiguen tokens ya emitidos en este spec.                |
| `raise exception` sin `errcode` deja `code = 'P0001'`, y la pantalla muestra ese `message` | El texto lo controla este spec y está en español; cualquier otro error cae al mensaje genérico.                          |
| Escribir directo en `auth.users` se aparta de la Admin API oficial de GoTrue             | Se replica exactamente la forma del seed de SPEC 22, que ya inicia sesión contra GoTrue.                                 |
| Un admin puede desactivarse a sí mismo si existe otro admin                              | Es la decisión tomada ("proteger al último admin", no a uno mismo); la guarda impide quedarse sin ninguno.               |

## 9. Lo que **no** entra en este spec

- Cambiar el correo de una cuenta.
- Invitaciones por correo o recuperación de contraseña.
- Que el propio usuario cambie su contraseña.
- Autorización por rol de los módulos de negocio (las ocho tablas siguen abiertas a cualquier autenticado).
- Historial de quién gestionó a quién.
- Borrado físico de cuentas.

Cada uno de esos, si aterriza, va en su propio spec.