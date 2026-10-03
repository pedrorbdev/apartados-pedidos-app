# SPEC 17 — Transición Fluida

> **Status:** Aprobado
> **Depends on:** SPEC 02 (Pedidos de Productos), SPEC 03 (Pedidos de Manualidades), SPEC 04 (Apartados), SPEC 05–06, SPEC 08–09, SPEC 10–11, SPEC 13–15, SPEC 16 (Barra de Navegación Inferior)
> **Date:** 2026-09-30
> **Objective:** Que abrir un formulario o un detalle, tocar un control y escribir en cualquier campo se sientan instantáneos en Android, y que el scroll de las listas no se entrecorte.

## Por qué esta spec

En Android la app se siente "perturbada": hay retraso al tocar, lentitud al abrir un formulario y scroll entrecortado. El síntoma aparece en los tres módulos y empeora en las pantallas de alta y edición, sobre todo en Manualidades.

La causa no es el motor ni el hardware: **es trabajo que se repite en cada pulsación de teclado.** Al escribir en cualquier campo de un formulario se reconstruye la pantalla completa —incluidos el resumen financiero, la lista de abonos y todos los demás campos— y cada reconstrucción vuelve a correr los validadores de todos los campos y a reconstruir las decoraciones de todos los `TextField`. Con siete campos eso son siete relayouts por tecla, más las revalidaciones cruzadas de costo/anticipo. Lo mismo pasa en el buscador de las listas: cada tecla reevalúa el filtro sobre todos los mocks y reconstruye la fila de chips y todas las tarjetas visibles.

El objetivo de esta spec es **reducir el trabajo por pulsación**, sin tocar reglas de negocio, copy, paleta ni la estructura visible de ninguna pantalla. La app se ve y se comporta igual; solo deja de rehacerse entera cuando no hace falta.

### El proyecto real ya es correcto en estructura

Antes de cambiar nada conviene reconocer lo que **no** está mal, porque son las trampas más fáciles de pisar al optimizar:

- Cada pantalla ya separa sus secciones en widgets privados (`_ResumenFinancieroCard`, `_AbonosCard`, `_PedidoCard`, `_EstadoBadge`). No hay que inventar una arquitectura de widgets, solo hay que evitar que se reconstruyan cuando su entrada no cambió.
- Las listas de los módulos ya usan `ListView.separated`, es decir **son perezosas**. La lentitud del scroll no viene de construir miles de ítems.
- Los derivados (`PedidoProducto.saldo`, `Manualidad.totalProductos`, `estadoEfectivo`) ya viven en getters, nunca en campos. No hay estado duplicado que sincronizar.
- `ConfirmarSalida`, `popRoute`, `decoracionCampo`/`errorReservado` y los snackbars con aviso ya están resueltos y **cubiertos por tests**. Esta spec no los toca.

## Scope

**In:**

- `lib/screens/pedido_producto_detalle_screen.dart` — alcance de reconstrucción, validadores cruzados, `_AbonosCard`.
- `lib/screens/nuevo_pedido_manualidad_screen.dart` — alcance de reconstrucción, `AnimatedSize` del anticipo, lista de productos.
- `lib/screens/manualidad_detalle_screen.dart`, `apartado_detalle_screen.dart`, `nuevo_apartado_screen.dart`, `nuevo_pedido_producto_screen.dart` — los mismos alcances, por simetría.
- `lib/screens/pedidos_productos_screen.dart`, `apartados_screen.dart`, `manualidades_screen.dart` y los tres `historial_*_screen.dart` — reconstructions por tecla en el buscador y en los filtros.
- `lib/widgets/decoracion_campo.dart` — que la decoración compartida sea reutilizable y estable entre builds.
- `lib/widgets/imagen_miniatura_io.dart` — decodificar a tamaño de pantalla en vez de a tamaño completo.
- `lib/widgets/control_imagenes.dart` — sacar el platform channel del primer frame.
- `lib/theme/app_theme.dart` — duración de la transición de ruta en Android.
- `test/validaciones_test.dart` — grupo nuevo `fluidez` con la medición de base y las aserciones.
- `AGENTS.md` — el párrafo de arquitectura y el conteo de pruebas.

**Out of scope (for future specs):**

- **No hay barra de filtros colapsable que optimizar.** `AGENTS.md` describe un `SliverPersistentHeader` con `ConstraintsTransformBox` que **no existe en el código**: `pedidos_productos_screen.dart` es un `Column` con buscador, fila de chips y `ListView.separated` (líneas 111–200), y `grep` no encuentra `SliverPersistentHeader`, `ConstraintsTransformBox`, `AnimationController` ni `RepaintBoundary` en `lib/`. Dos tests de `lista de pedidos` fallan en HEAD porque dependían de esa barra. Esta spec no la implementa ni repara esos dos tests.
- Persistencia, Supabase, `auth.uid()`, `created_at`, Storage.
- Cambios de modelo de datos, de reglas de saldo, de estados derivados o de la máquina de estados.
- Cambios visuales: colores, espaciados, tipografías, copy, orden de los campos, textos de error.
- Cambios en el comportamiento observable de `autovalidateMode`: sigue validando al interactuar. Se optimiza **cuánto** cuesta, no **cuándo** valida.
- Quitar el `AnimatedSize` del anticipo, la reserva de `altoErrorReservado`, los snackbars de aviso o los diálogos de confirmación.
- Anything para iOS, web o escritorio.

## Hallazgos concretos

Cada punto está verificado en el código a la fecha de esta spec.

### 1. Cada tecla reconstruye el formulario entero

`pedido_producto_detalle_screen.dart`:

- Líneas 119–121: los seis `TextEditingController` tienen un listener que llama a `_alEditarCampos` (líneas 77–82), que hace `setState` sobre la pantalla completa.
- El `build` (líneas 311–518) reconstruye `Scaffold` → `SingleChildScrollView` → `Form` → el `Column` completo: la card de cabecera, `_ResumenFinancieroCard`, `_AbonosCard`, los **siete** `TextFormField` y los tres botones.
- El cuerpo es un `SingleChildScrollView` con un único hijo `Column`, así que **no hay construcción perezosa**: todo se construye y se mide siempre, y el costo crece con el contenido (cada abono, cada producto, cada miniatura).
- `_AbonosCard.build` (líneas 705–706) hace `asMap().entries.toList()` y un `sort` **en cada reconstrucción**, aunque los abonos no hayan cambiado.
- Línea 327: `autovalidateMode: AutovalidateMode.onUserInteraction`. Al reconstruirse el `Form`, todos los campos vuelven a validar.

`nuevo_pedido_manualidad_screen.dart` tiene la misma forma (líneas 229–298) y además construye **todos** los productos con un `for` en `_bloqueProductos` (líneas 319–320), sin paginación ni perezosidad.

### 2. `decoracionCampo` crea una `InputDecoration` nueva en cada build

`decoracion_campo.dart` líneas 13–23: el `helper` y el `SizedBox` son `const`, pero la `InputDecoration` y el `Icon` se construyen nuevos en cada llamada. Como el `build` la llama una vez por campo (`pedido_producto_detalle_screen.dart` líneas 405, 413, 421, 431, 446, 462, 470), `InputDecorator` ve una decoración distinta en cada `didUpdateWidget` y reconstruye helper y error. Con siete campos son siete relayouts por tecla.

Las formas "antiguas" no usan `decoracionCampo`: definen un `_decoration(...)` local (por ejemplo `nuevo_pedido_manualidad_screen.dart` líneas 521–528) que además fija `helperMaxLines: 1`, o sea que reserva **una** línea y no dos.

### 3. Validadores cruzados disparan un `validate()` por tecla

`pedido_producto_detalle_screen.dart` líneas 122–123:

```dart
_costoController.addListener(_revalidarAnticipo);
_anticipoController.addListener(_revalidarCosto);
```

Cada `validate()` marca el `FormField` como `_needsValidation`, lo que produce un `setState` **adicional** por tecla sobre el `setState` del padre. Y el validador reparsea: `validarAnticipoSinSaldoNegativo` recibe `valorCosto` como `String?` y lo vuelve a interpretar. En la forma de manualidad (líneas 148–154) se le pasa `_costoTotal?.toString()`, de modo que **cada revalidación** recalcula `_costoTotal`, que suma todos los productos otra vez.

Este wart ya está documentado en `AGENTS.md` ("noributes ese patrón"). Esta spec no rediseña los validadores —eso merece su propia spec— pero sí puede evitar la revalidación **innecesaria** sin cambiar cuándo se ve el error.

### 4. `AnimatedSize` relayouta el formulario entero durante 200 ms

`nuevo_pedido_manualidad_screen.dart` líneas 480–503: la fila de anticipo está dentro de un `AnimatedSize` de 200 ms, y el `Column` del formulario tiene el switch de Pagado, `ControlImagenes` y el botón Guardar **debajo**. Cada frame de esa animación vuelve a medir todo lo que sigue.

La animación es intencional y está verificada: `validaciones_test.dart` (grupo `alta de manualidad`) compara el `dy` del switch antes y después de guardar y afirma que **sí** se mueve. Lo que hay que optimizar es el costo del relayout, no eliminar el colapso.

### 5. El buscador de las listas reconstruye la pantalla en cada tecla

`pedidos_productos_screen.dart`:

- Línea 116: `onChanged: (value) => setState(() => _query = value)`.
- `_filtrados` es un **getter** (líneas 35–52) que se reevalúa en cada `build`: recorre todos los mocks y hace `toLowerCase()` por cliente y por producto, `DateUtils.dateOnly` por registro, y un `toList()` final.
- El mismo `build` reconstruye la fila de chips (líneas 126–157) y todas las `_PedidoCard` visibles.

`apartados_screen.dart`, `manualidades_screen.dart` y los tres `historial_*_screen.dart` tienen la misma forma; hay que confirmar uno por uno al implementar.

El texto crudo se filtra en cada tecla, sin debounce. La lista de hoy es corta, así que el filtro no es el problema: **lo costoso es el `setState` por tecla**, que reconstruye toda la pantalla para cambiar un texto.

### 6. `Image.file` decodifica a tamaño completo para pintar 72 px

`imagen_miniatura_io.dart` líneas 24–29: `Image.file` con `width: 72, height: 72` y **sin** `cacheWidth`, así que decodifica el archivo entero —el picker guarda a `maxWidth: 1600`, línea 69–72 de `control_imagenes.dart`— para pintar 72 píxeles, y lo guarda en la caché de imágenes a resolución completa. Con varias miniaturas, la memoria y el trabajo de decodificación se pagan sin ningún beneficio visible.

### 7. `retrieveLostData()` se dispara en el primer frame

`control_imagenes.dart` líneas 26–30: `_recuperarImagenesPerdidas()` se llama desde el `initState` de `ControlImagenes`, es decir al abrir el formulario de manualidad, **dentro de la transición de ruta**. Es un platform channel a Android; si tarda, el primer frame de la pantalla lo espera.

El método ya es `async` y ya consulta `mounted`, así que moverlo a un post-frame callback no cambia el comportamiento.

### 8. No hay ni un solo `RepaintBoundary` en `lib/`

`grep RepaintBoundary lib` → cero resultados. En Android, sin fronteras de repintado, cada `setState` del formulario repinta el árbol entero bajo el `Scaffold`. No poner uno en todas partes: el punto es aislar las sub-piezas que cambian con frecuencia y **no** envolver el formulario completo, que se reconstruye entero.

## Qué se propone hacer

Cuatro cambios, en este orden, todos verificables con `flutter test`.

### A. Que las secciones del formulario solo se reconstruyan si su entrada cambió

- Extraer la construcción del `Form` a un widget hijo con una clave, de modo que un `setState` del padre no lo invalide si sus entradas son iguales, y extraer las secciones que **no** dependen de lo que se está escribiendo (`_ResumenFinancieroCard`, `_AbonosCard`, la card de cabecera, los botones de estado) a widgets que reciben el modelo y los callbacks, con `const` donde se pueda.
- Ordenar los abonos una vez por cambio de lista, no en cada `build`.
- Añadir claves estables a esas secciones (`const Key('resumen-financiero')`, `const Key('abonos')`) para que los tests puedan afirmar sobre ellas. No cambia el árbol visible.

### B. Decoraciones y validadores estables

- Que `decoracionCampo` devuelva una decoración cacheada por `(label, icon, reservaError)` en lugar de construirla en cada llamada, y aplicarla en las cinco formas que hoy usan un `_decoration` local. Esto no cambia ni el alto reservado ni los textos: `altoErrorReservado` y `errorReservado` quedan como están.
- No revalidar en cada tecla lo que no cambió: hoy `validate()` se dispara por listener en costo y anticipo. Se conserva la validación cruzada (el error tiene que seguir apareciendo cuando el otro campo cambia), pero se evita el `setState` duplicado y la relectura de la lista de productos cuando el campo que se está escribiendo no participa en el cálculo.

### C. Que el buscador no reconstruya la pantalla

- En las seis pantallas de lista (tres módulos + tres historiales): dejar de filtrar dentro del `build`. El texto va a un controller, el filtro se calcula cuando cambia y el resultado se guarda en un campo; el `build` solo pinta lo que ya está resuelto.
- La fila de chips y la lista se extraen a widgets con `const` para que un cambio en el texto no los reconstruya.
- El comportamiento del filtro no cambia: los mismos resultados, en el mismo orden, con los mismos textos.

### D. Aislar el trabajo costoso de la imagen y del primer frame

- `ImagenMiniatura` decodifica al tamaño que realmente se pinta (`cacheWidth` derivado de 72 px y del `devicePixelRatio`) en vez de a resolución completa.
- `ControlImagenes` pide las imágenes perdidas después del primer frame en lugar de en el `initState`.

### E. Transiciones de ruta más cortas en Android

El usuario pidió transiciones más instantáneas, así que va incluido, pero **al final** y con reversión de una línea. `app_theme.dart` recibe un `PageTransitionsTheme` que, solo para `TargetPlatform.android`, usa un builder con duración de ~150 ms en lugar del `ZoomPageTransitionsBuilder` por defecto de Material 3.

Dos advertencias honestas:

- Cambia el carácter visual del `push`: un fundido corto se siente más ágil pero menos "zoom". Si al medir no se nota diferencia, **no se aplica**.
- Solo Android. Las demás plataformas conservan su transición intacta.

## Cómo se mide

`AGENTS.md` es explícito: en esta máquina **la única verificación que funciona es `flutter test`**, porque `flutter analyze` revienta con un `FormatException` (la `á` de la ruta). Por eso la métrica principal de esta spec es **contada dentro de un test**, no observada en DevTools.

### Métrica principal: reconstrucciones por pulsación

`flutter_test` permite capturar la salida de `debugPrint` y contar lo que emite `debugPrintRebuildDirtyWidgets`, que marca cada widget que se marca sucio y se reconstruye:

```dart
Future<int> _reconstruccionesDurante(Future<void> Function() accion) async {
  final lineas = <String>[];
  final original = debugPrint;
  debugPrint = (String? mensaje, {int? wrapWidth}) {
    if (mensaje != null) lineas.add(mensaje);
  };
  try {
    await accion();
  } finally {
    debugPrint = original;
  }
  return lineas.length;
}
```

El filtro exacto de líneas depende de la versión de Flutter; lo que importa es que el conteo sea reproducible dentro del mismo entorno, y por eso la base se anota como comentario en el propio test.

### Casos a medir

| Caso | Acción | Qué se cuenta |
|---|---|---|
| Detalle de pedido | Teclear 10 caracteres en "Nota" | Reconstrucciones totales, y que `_ResumenFinancieroCard` y `_AbonosCard` **no** se reconstruyan |
| Detalle de pedido | Teclear en "Costo" | Reconstrucciones totales, y que el resumen sí reaccione al nuevo saldo |
| Alta de manualidad | Teclear en "Cliente" con 8 productos cargados | Reconstrucciones totales |
| Alta de manualidad | Alternar el switch "Pagado" | Que el `AnimatedSize` siga colapsando (ya verificado) y que el relayout no crezca |
| Lista de productos | Teclear 10 caracteres en el buscador | Reconstrucciones totales, y que las `_PedidoCard` no cambien de identidad |

### Umbrales

- El conteo de reconstrucciones por pulsación debe bajar a **la mitad o menos** del valor de base, con la base medida y anotada en el test antes de empezar.
- Las secciones que no dependen del campo que se escribe **no** deben reconstruirse. Eso se afirma de forma directa por clave, no solo por conteo.
- Ningún filtro cambia de resultado: la misma búsqueda produce la misma lista.
- `flutter test` completo verde, y `dart analyze lib test` sin hallazgos nuevos.
- **Informativo, no bloqueante:** `flutter run --profile` en un dispositivo Android real y Timeline en DevTools, para confirmar el efecto en el mundo real. Si no hay dispositivo a mano, el spec se cierra igual con la métrica de test.

## Implementation plan

- [ ] **0. Línea de base.** Escribir los cinco casos del grupo `fluidez` con el conteo actual anotado como comentario. Si el grupo falla antes de optimizar, el fallo es el dato.
- [ ] **1. Alcance de reconstrucción en los detalles.** `pedido_producto_detalle_screen.dart` primero: secciones extraídas con clave, abonos ordenados fuera del `build`, claves estables. Ejecutar los grupos `detalle del pedido` y `confirmar_salida_test.dart` grupo `detalle del pedido`.
- [ ] **2. Decoraciones estables.** `decoracionCampo` cacheado y aplicado a las cinco formas con `_decoration` local. Ejecutar los grupos de alta de los tres módulos: es donde los tests comparan `dy` y `_separacion`, y son la red de seguridad de este paso.
- [ ] **3. Validadores cruzados.** Quitar el `setState` duplicado sin cambiar cuándo aparece el error. Ejecutar el grupo `abono sin costo definido` y los de alta.
- [ ] **4. Buscadores.** Las seis pantallas de lista: filtro fuera del `build`, lista y chips extraídos con `const`. Ejecutar los grupos `lista de pedidos`, `lista de manualidades`, `lista de apartados`, `lista de historial`, `historial de manualidades`, `historial de apartados`, `detalle del historial*` y `barra de navegación inferior`.
- [ ] **5. Imágenes y primer frame.** `cacheWidth` en `ImagenMiniatura`, `retrieveLostData` fuera del `initState`. Ejecutar los grupos `alta de manualidad`, `producto de manualidad` y `detalle de manualidad`.
- [ ] **6. El mismo alcance en los otros módulos.** Repetir 1–5 en `manualidad_detalle_screen.dart`, `apartado_detalle_screen.dart`, `nuevo_apartado_screen.dart`, `nuevo_pedido_producto_screen.dart` y `producto_apartado_screen.dart`.
- [ ] **7. Transición de ruta en Android.** Solo si el Timeline del dispositivo real muestra que la transición es parte del problema. Revisión de un archivo.
- [ ] **8. Cierre.** Bajar los umbrales del grupo `fluidez` al valor final, `flutter test`, `dart analyze lib test`, y actualizar `AGENTS.md` con el patrón nuevo para que no se deshaga.

## Acceptance criteria

- [ ] El grupo `fluidez` de `test/validaciones_test.dart` pasa y tiene el conteo de base anotado junto al final.
- [ ] Teclear un campo que no participa en ningún cálculo no reconstruye `_ResumenFinancieroCard`, `_AbonosCard` ni la card de cabecera.
- [ ] El conteo de reconstrucciones por pulsación en los cinco casos está en la mitad o menos de la base.
- [ ] `flutter test` completo verde (los 311 tests de hoy), sin tests nuevos ignorados ni eliminados.
- [ ] `dart analyze lib test` sin hallazgos nuevos.
- [ ] Los filtros de las seis pantallas devuelven exactamente los mismos resultados que antes, con el mismo copy y el mismo orden.
- [ ] Los errores de validación aparecen en el mismo momento y en el mismo lugar, y la reserva de `altoErrorReservado` sigue impidiendo que el layout se mueva.
- [ ] El `AnimatedSize` del anticipo sigue colapsando la fila y el switch de Pagado sigue moviéndose.
- [ ] `ConfirmarSalida`, `popRoute`, los snackbars y los diálogos de confirmación se comportan igual.
- [ ] `ImagenMiniatura` no decodifica archivos a resolución completa.
- [ ] Si se aplica el paso 7, la transición de Android dura ~150 ms y **solo** en Android.

## Decisions

- **Android primero, y solo eso.** El usuario reporta el problema en Android. No se toca el comportamiento de otras plataformas salvo que compartan código con Android; cuando lo compartan, el cambio se hace condicional a plataforma.
- **La estructura visible no se toca.** Esta spec optimiza *cuánto trabajo* se hace por pulsación, no *qué se ve*. Cambiar un espaciado, un texto o el orden de un campo es un rediseño y pertenece a otra spec.
- **La validación se conserva.** `autovalidateMode` sigue igual y el error sigue apareciendo en el mismo momento. Lo que se elimina es la revalidación que no aporta nada.
- **La decoración se cachea, no se "optimiza a ojo".** El problema es que se construyen siete objetos nuevos por tecla; la solución es devolver la misma decoración cuando los parámetros no cambian.
- **Se optimiza el relayout del `AnimatedSize`, no se quita.** El colapso es una decisión de producto verificada por un test.
- **La métrica se mide en `flutter test`.** Es la única verificación que funciona en esta máquina. DevTools y el Timeline quedan como confirmación informativa.
- **La transición de ruta va al final y es opcional.** Es el único cambio de este spec que se percibe como diferencia de diseño, y se revierte en un archivo.
- **Pasos pequeños, un grupo de tests por paso.** La app ya está bien estructurada; el riesgo no es la refactorización sino romper un test de posición. Por eso cada paso se cierra con sus tests.

## Risks

| Riesgo | Mitigación |
|---|---|
| Romper los tests que comparan `dy` y `_separacion` | Los pasos 2 y 3 se cierran con los grupos de alta de los tres módulos antes de seguir. La reserva de `altoErrorReservado` no se toca: si un paso necesita cambiarla, ese paso se rehace. |
| Un campo deja de revalidarse y el error no aparece | Es el riesgo real del paso 3. Se cubre con un test explícito: escribir en "Costo" tiene que seguir mostrando el error del anticipo y al revés, en ambas direcciones. |
| La caché de `decoracionCampo` no invalida bien | La clave de caché son los tres parámetros (`label`, `icon`, `reservaError`), que son los únicos que afectan al resultado. Si algún día se le pasa un parámetro más, hay que añadirlo a la clave. |
| Meter `RepaintBoundary` en todas partes y empeorar | La spec pone fronteras solo en las sub-piezas que cambian seguido, nunca en el formulario completo, que se reconstruye entero. Y no hay frontera que no venga con un motivo. |
| La lista de productos del formulario sigue siendo eagerly construida | Con muchos productos el `Column` crece. Se acepta en esta spec porque los Volumes reales son bajos; si aparece el problema, pasa a ser `ListView` con altura acotada en una spec aparte. |
| Los dos tests que fallan en HEAD se confunden con una regresión de esta spec | Fallan porque dependían de una barra colapsable que no existe (ver *Out of scope*). No cuentan como regresión; se documenta en el grupo `fluidez` para que el fallo sea atribuible. |
| Optimizar y no notar diferencia | Por eso la base se mide primero. Si ningún caso baja a la mitad, el paso se revierte: una optimización que no se nota no se queda. |

## What is **not** in this spec

- La barra de filtros colapsable. No existe en el código y no se implementa aquí.
- Arreglar los dos tests de `lista de pedidos` que fallan en HEAD por lo mismo.
- Cambios de arquitectura: `AppShell`, `IndexedStack`, el `Navigator`, los mocks.
- Persistencia, Supabase, Storage, Auth, `created_at`.
- Un rediseño visual o de copy.
- Un presupuesto de rendimiento en el `pubspec` (por ejemplo `performance_overlay`), o una config de release con `tree-shake-icons` y `--obfuscate`. Es otra conversación.
- Optimización para iOS, web o escritorio.
- Un modelo de datos para las imágenes. Nada se sube todavía.
