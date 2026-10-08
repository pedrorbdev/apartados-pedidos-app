# SPEC 21 — Corrección: las siete pruebas de manualidades que SPEC 20 dejó en rojo

> **Status:** Aprobado
> **Depends on:** 20-backend-supabase-manualidades
> **Date:** 2026-10-05
> **Objective:** Dejar en verde las siete pruebas de manualidades que SPEC 20 entregó rotas —dobles de `http.Client` que no devuelven la `http.Request` que PostgREST lee, y un `SupabaseClient` que nunca se libera— para que la línea base vuelva a ser la que declara `AGENTS.md`.

## 1. Alcance

### Incluye

- Los **tres tests de `test/repositorio_manualidades_supabase_test.dart`**, que fallan al arrancar la primera petición, antes de llegar a cualquier `expect`.
- Los **cuatro tests de `test/estado_supabase_manualidades_test.dart`**, que fallan por lo mismo y además por un temporizador vivo.
- La actualización de la tabla de línea base de `AGENTS.md`, que no menciona los dos archivos de prueba que SPEC 20 añadió.

### Fuera de alcance

- **Tocar código de producción.** Ni una línea de `lib/`. Si al final hay que tocar `lib/`, es que este spec entendió mal el problema.
- **Las siete fallas de `validaciones_test.dart`** (`fluidez` ×5, `lista de pedidos` ×2). Son trabajo de SPEC 17 —la cabecera filtrable y el conteo de reconstrucciones— que nunca se terminó, y `AGENTS.md` ya las declaraba.
- Agregar pruebas nuevas, subir la cobertura, o reescribir `estado_supabase_manualidades_test.dart` más allá de lo que hace falta para ponerlo en verde.

## 2. La línea base medida

`flutter test` en la rama `spec-20-backend-supabase-manualidades` (`53bb95d backends`) da **362 pruebas: 348 pasan, 14 fallan**. `AGENTS.md` declara 348 / 7. La diferencia son exactamente siete pruebas, todas de manualidades:

| Archivo | Prueba | Qué falla |
|---|---|---|
| `repositorio_manualidades_supabase_test.dart` | alta envía productos y abonos del formulario | `Null check operator used on a null value` en `postgrest_builder.dart:462` |
| `repositorio_manualidades_supabase_test.dart` | edición reemplaza hijos (delete + insert) | ídem |
| `repositorio_manualidades_supabase_test.dart` | sin productos ni abonos no inserta hijos pero sí borra anteriores | ídem |
| `estado_supabase_manualidades_test.dart` | lectura fallida muestra `LecturaFallida` con que "los trabajos" | ídem en `postgrest_builder.dart:552`, más `A Timer is still pending even after the widget tree was disposed` |
| `estado_supabase_manualidades_test.dart` | historial: lectura fallida muestra `LecturaFallida` | ídem |
| `estado_supabase_manualidades_test.dart` | velo de escritura bloquea el FAB mientras guarda | ídem |
| `estado_supabase_manualidades_test.dart` | escritura fallida no anuncia un alta | ídem |

Las siete de `validaciones_test.dart` de la tabla de `AGENTS.md` siguen fallando y no se tocan aquí.

## 3. Causa raíz

No es código de producción mal escrito. Es que los dos archivos de prueba de SPEC 20 construyen el `http.StreamedResponse` a mano y se saltan un campo que el cliente real de PostgREST da por sentado.

### 3.1 `response.request` es obligatorio en la práctica

`postgrest_builder.dart` **desreferencia** la petición recibida en los dos caminos de su parseo:

- `postgrest_builder.dart:462`, camino de éxito: `if (response.request!.method != HttpMethod.head.value) {`
- `postgrest_builder.dart:552`, camino de error: `if (response.request!.method != HttpMethod.head.value) {`

`http.StreamedResponse` deja `request` en `null` cuando no se le pasa, así que el primer viaje de cada prueba revienta con `Null check operator used on a null value`. En el camino de éxito eso significa que la respuesta nunca llega a parsearse; en el de error, que un 500 no se convierte en `PostgrestException` sino en un error de tipo. Los dos son el mismo bug.

Los otros dos archivos de prueba del repo, que sí pasan, lo hacen bien:

```dart
return http.StreamedResponse(
  Stream.value(utf8.encode(...)),
  200,
  request: request,          // ← esto es lo que falta en los dos de SPEC 20
  headers: {'content-type': 'application/json; charset=utf-8'},
);
```

| Ubicación | Estado |
|---|---|
| `test/repositorio_supabase_test.dart:59` | ✅ |
| `test/repositorio_apartados_supabase_test.dart:60` | ✅ |
| `test/repositorio_manualidades_supabase_test.dart:39` y `:46` | ❌ (dos construcciones en la misma clase) |
| `test/estado_supabase_manualidades_test.dart:52` y `:189` | ❌ (dos clases distintas) |

### 3.2 El `SupabaseClient` de manualidades nunca se libera

`SupabaseClient` arranca un temporizador de *heartbeat* de Realtime al construirse. `testWidgets` verifica al final que no quede ningún temporizador vivo, así que un cliente sin liberar falla aunque la pantalla esté perfecta:

```
A Timer is still pending even after the widget tree was disposed.
'package:flutter_test/src/binding.dart': Failed assertion: line 2543 pos 12: '!timersPending'
```

Los dos archivos que pasan lo resuelven con una línea, y es la que falta en los dos que fallan:

```dart
addTearDown(() async => cliente.dispose());
```

(`test/repositorio_supabase_test.dart:110`, `test/repositorio_apartados_supabase_test.dart:109`.)

Este síntoma solo aparece en `testWidgets`, que es por eso que afecta a `estado_supabase_manualidades_test.dart` y no al archivo del repositorio: los `test()` normales no corren esa verificación.

### 3.3 Lo que ya está bien, y no hay que tocar

La **cola de respuestas** de `repositorio_manualidades_supabase_test.dart` sí acierta el número y el orden de viajes, y el código del repositorio no va a cambiar:

| Prueba | Viajes | Aserción actual |
|---|---|---|
| alta | 6 — `POST manualidades` (con `select` + `.single()`, vuelve un **objeto**), `DELETE productos_manualidades`, `DELETE abonos_manualidades`, `POST productos_manualidades`, `POST abonos_manualidades`, `PATCH manualidades` (columna `imagenes`) | `peticiones.isNotEmpty` — débil, se deja |
| edición | los mismos 6 más un `GET` de `imagenes` previas al principio | `peticiones.length == 7` |
| sin hijos | `GET`, `PATCH`, `DELETE productos`, `DELETE abonos`, `PATCH imagenes` — los dos `INSERT` se saltan | `peticiones.length == 5` |

Dos detalles que se confirman leyendo `postgrest_builder.dart`, y que hacen que la cola sirva tal cual:

- El `POST` de alta usa `.single()`, así que manda `Accept: application/vnd.pgrst.object+json` y espera un objeto. La primera respuesta de la cola ya es `jsonEncode(_filaBase())`, un objeto. Correcto.
- El `GET` de `imagenes` previas también usa `.single()` y su respuesta en la cola es una **lista** (`[{'imagenes': null}]`). Funciona igual: `postgrest_builder.dart:494` desenvuelve una lista de longitud 1 cuando `_maybeSingle` está activo.

Ninguna prueba necesita falso de Storage: con `imagenes: []`, `_subirImagenes` devuelve `null` sin salir a la red, y `_borrarImagenesHuerfanas` no tiene nada que borrar porque `imagenesPrevias` viene vacío.

## 4. El arreglo

### 4.1 `test/repositorio_manualidades_supabase_test.dart`

Arreglo mínimo, tres construcciones y una línea:

1. Las dos respuestas de `_HttpFalso.send` pasan `request: request`.
2. `addTearDown(() async => cliente.dispose())` en el helper `_repoCon`, que es donde se construye el `SupabaseClient`.
3. El `content-type` pasa a `'application/json; charset=utf-8'`, que es lo que usan los dos archivos que funcionan y lo que espera el PostgREST real.

La prueba de alta se queda con `peticiones.isNotEmpty`. Endurecerla a `peticiones.length == 6` es tentador y está fuera de alcance: si alguna vez el repositorio cambia de número de viajes, esta spec no es la que debería enterarse.

### 4.2 `test/estado_supabase_manualidades_test.dart`

Acá hay una decisión, porque el arreglo mínimo funciona pero deja el archivo dependiendo de internos de PostgREST para probar algo que no es de PostgREST.

**Decisión: se borran los dos falsos de `http.Client` y se sustituyen por un doble de repositorio**, como ya hace `test/estado_supabase_test.dart` con su `_FuenteControlada` (módulo 1, ocho tests, en verde) y `test/repositorio_apartados_supabase_test.dart` lo confirma para el módulo 3.

El razonamiento:

- Lo que estos cuatro tests están afirmando es **qué hace la pantalla** cuando la fuente falla: que aparezca `LecturaFallida` con el texto del módulo, que el velo bloquee el FAB, que un alta fallida no se anuncie. Ninguna de esas tres cosas depende de cómo PostgREST parsee un `500`.
- Con un doble de repositorio, el `500` se inyecta como `Exception` y el archivo deja de depender de que `response.request` exista ni de que el cuerpo que devuelve el falso sea JSON. Es el mismo aislamiento por el que el módulo 1 no toca `http` para nada.
- El costo es real y hay que decirlo: se pierde la cobertura de "el `PostgrestException` real se convierte en `LecturaFallida`". Esa cobertura la dan los tests de repositorio del mismo spec, que sí hablan HTTP, y el camino manual de `SPEC 20 §13`.

El doble que hace falta es una clase que implemente `ManualidadesRepository` con los cuatro métodos, con dos `Completer` opcionales para poder observar el velo:

- `esperaAlListar` / `esperaAlGuardar`: si están puestas, el método no termina hasta que la prueba las completa. Es lo único que deja ver el velo, porque con el mock en memoria la lectura se resuelve en el acto y el indicador del primer frame no llega a existir.
- `fallaAlListar` / `fallaAlGuardar`: la `Exception` que se tira.

La estructura del archivo queda como la de `estado_supabase_test.dart`: cuatro tests, un doble, y el `group('estados de red manualidades')` igual.

### 4.3 Lo que se borra del archivo

`_FakeClient`, `_HttpFalso` y el import de `dart:convert`. Si al final queda algún `_Peticion` sin usar, se borra también — `dart analyze lib test` avisa de lo que no se usa y la verificación del spec lo corre.

## 5. Verificación

- `dart analyze lib test` sin observaciones.
- `flutter test` da **362 pruebas: 355 pasan, 7 fallan**, y las 7 que fallan son exactamente las de la tabla de `AGENTS.md`.
- Los dos archivos tocados pasan completos cuando se corren solos: `flutter test test/repositorio_manualidades_supabase_test.dart test/estado_supabase_manualidades_test.dart` termina en `+7`.

## 6. Criterios de aceptación

1. `flutter test` da 362 pruebas, 355 pasan, 7 fallan, y ninguna de las 7 es de manualidades.
2. `dart analyze lib test` no reporta nada.
3. `repositorio_manualidades_supabase_test.dart` pasa sus tres tests sin cambiar ninguna aserción de viajes: 6, 7 y 5.
4. `estado_supabase_manualidades_test.dart` pasa sus cuatro tests y ya no construye ningún `http.Client` ni ningún `SupabaseClient`.
5. Los otros dos archivos de prueba de red (`repositorio_supabase_test.dart`, `estado_supabase_test.dart`) siguen verdes: no se tocaron.
6. La tabla de línea base de `AGENTS.md` nombra los dos archivos de SPEC 20 y dice 355 / 7.

## 7. Decisiones

- **Un spec aparte, no un paso dentro del de Autenticación.** Son cosas distintas: esto es código de prueba roto que no depende de Auth, y mezclarlo haría que una regresión de Auth y una de SPEC 20 no se pudieran separar en el historial.
- **Nada de `lib/`.** Si un test necesita arreglar producción, es que el test estaba probando algo que producción no promises, y ese argumento tiene que ir en un spec propio.
- **Doble de repositorio en `estado_supabase_manualidades_test.dart`, no arreglo mínimo del falso HTTP.** Lo que esos tests miden es la pantalla. El arreglo mínimo los deja en pie sobre un detalle de la librería que ya rompió una vez.
- **`repositorio_manualidades_supabase_test.dart` sí se queda con el falso HTTP.** Ahí lo que se asserta es exactamente qué se le pide a la base —el `select` embebido, el `Prefer`, el orden de los viajes—, y eso sí requiere que pase el PostgREST real por debajo con el socket falso.
- **La aserción débil del alta se queda débil.** `peticiones.isNotEmpty` es mejorable y mejorarla es otro trabajo.
- **Las siete de SPEC 17 se documentan, no se arreglan.** Ya están en la tabla de `AGENTS.md` y arreglarlas es SPEC 17.

## 8. Riesgos y mitigaciones

| Riesgo | Mitigación |
|---|---|
| El arreglo de `response.request` tapa un bug real del repositorio en vez de uno del test | El orden importa: primero se arregla solo el test y se corre. Si el repositorio tuviera un defecto, el test pasaría igual porque el crash era antes de cualquier `expect` — y eso es justamente lo que se verifica en el criterio 3, con las aserciones de viajes intactas. |
| Sustituir los falsos HTTP por un doble deja de cubrir el parseo de error de PostgREST | Se acepta explícitamente (4.2). Lo cubre el camino manual de `SPEC 20 §13` y los tests de repositorio, que sí hablan HTTP. |
| Alguien lee "7 fallas" en `AGENTS.md` y lo confunde con "las de SPEC 20" | El criterio 6 exige nombrar los dos archivos de SPEC 20 junto al conteo, para que se sepa de dónde salen las 7. |
| La línea base vuelve a moverse y este spec se cierra sin efecto | La prueba de que no lo está es el criterio 1: 7 fallas, todas conocidas por nombre. |

## 9. Notas de implementación

- **Rama:** `spec-21-corregir-spec-20`, siguiendo el patrón de SPEC 18, 19 y 20. `.spec-config.yml` tiene `AutoCreateBranch: true`, así que `/spec-impl` la crea.
- **Orden:** `repositorio_manualidades_supabase_test.dart` primero (tres líneas), correr ese archivo, y recién después `estado_supabase_manualidades_test.dart` (reescritura). El primero es el que confirma 3.1; el segundo depende de entender qué hace el primero.
- **`dart format` no se corre.** El repo predata el formateador actual y pasarlo por `test/` mete ruido de reflujo en archivos que no se tocaron. Se formatea solo lo editado, a mano.
- **La lección de 3.2 aplica a todo test futuro que arme un `SupabaseClient`:** `addTearDown(() async => cliente.dispose())` no es opcional, aunque el test no mentione Realtime.
- **La lección de 3.1 también:** si un test nuevo devuelve un `http.StreamedResponse` a mano, `request: request` va en la misma línea, no en el recordatorio del PR.

## 10. Documentación a actualizar

- **`AGENTS.md`** — la sección de **Tests**: el conteo pasa a 362 / 355 / 7, se agregan las dos entradas de SPEC 20 a la lista de archivos (`repositorio_manualidades_supabase_test.dart`, 3 tests; `estado_supabase_manualidades_test.dart`, 4 tests), y la tabla de línea base deja de ser una referencia a SPEC 17 y pasa a decir que las 7 son de SPEC 17 y que su causa está en SPEC 21.
- **`specs/20-backend-supabase-manualidades.md`** — su sección de pruebas (9.1 y 9.2) describe los archivos como si hubieran quedado en verde. Se les agrega una línea al pie: *corregido por SPEC 21*, con la fecha y la causa (falta `request:` en el `StreamedResponse` y el `SupabaseClient` sin liberar), para que nadie los lea como referencia de un patrón que funciona.
- **`README.md`** — nada. Es un arreglo de pruebas, no cambia ni una regla del producto.
