# SPEC 08 — Nuevo Pedido de Manualidad

> **Status:** Aprobado
> **Depends on:** SPEC 03 (Pedidos de Manualidades), SPEC 05 (Nuevo Pedido de Producto)
> **Date:** 2026-09-26
> **Objective:** El FAB del listado de manualidades abre un formulario de alta con datos del cliente, el trabajo, el costo, el estado de pago e imágenes de referencia, y el registro se agrega al listado en memoria.

## Scope

**In:**

- `lib/screens/nuevo_pedido_manualidad_screen.dart` (nuevo) — `NuevoPedidoManualidadScreen`: formulario con cliente, teléfono, producto, fecha de entrega, especificaciones, costo, switch "Pagado" e imágenes de referencia. Retorna el `Manualidad` vía `popRoute`.
- `lib/models/manualidad.dart` — campos nuevos `telefono`, `especificaciones`, `pagado` y `List<String> imagenes` (default `const []`). Los 6 registros de `mock_manualidades.dart` siguen compilando sin cambios.
- `lib/data/usuario_demo.dart` (nuevo) — `const String usuarioDemo = 'Susy Torres'`, movido desde `nuevo_pedido_producto_screen.dart` para que los dos formularios usen el mismo valor.
- `lib/widgets/imagen_miniatura.dart`, `lib/widgets/imagen_miniatura_io.dart` y `lib/widgets/imagen_miniatura_web.dart` (nuevos) — miniatura con import condicional, para no arrastrar `dart:io` a la compilación web.
- `pubspec.yaml` — dependencia `image_picker: ^1.2.3` (galería y cámara).
- `ios/Runner/Info.plist` — claves `NSPhotoLibraryUsageDescription` y `NSCameraUsageDescription`, hoy ausentes.
- `lib/screens/manualidades_screen.dart` — solo el FAB: `Navigator.push<Manualidad>`, `setState` sobre `mockManualidades` y SnackBar de confirmación.

**Out of scope (for future specs):**

- Copiar la imagen a un directorio permanente o subirla a Supabase Storage.
- Mostrar miniaturas de las imágenes en la card del listado o en un detalle de manualidad.
- Editar, renombrar o reordenar las imágenes ya adjuntas.
- Detalle, edición, cambio de estado y abonos de un pedido de manualidad (el módulo solo tiene alta y listado).
- Varios productos en un mismo pedido de manualidad: es un registro por trabajo.
- Persistencia real, Supabase, `pg_cron` e historial.

## Data model

```dart
// lib/models/manualidad.dart
class Manualidad {
  // ... campos existentes
  final String telefono;
  final String especificaciones;
  final bool pagado;
  final List<String> imagenes; // rutas locales de imágenes de referencia; default: const []

  const Manualidad({
    // ... parámetros existentes
    this.telefono = '',
    this.especificaciones = '',
    this.pagado = false,
    this.imagenes = const [],
  });
}
```

```dart
// lib/data/usuario_demo.dart
const String usuarioDemo = 'Susy Torres';
```

Convenciones:

- `telefono` es texto libre y requerido en el formulario. El modelo usa `''` por defecto para no romper los mocks.
- `especificaciones` es texto libre multilínea y opcional. Vacío se guarda como `''`, no como `null`.
- `pagado` es un `bool`: el interruptor de la UI decide si el pedido ya está liquidado. No se toca `EstadoManualidad`, que sigue siendo el estado del trabajo.
- `costo` sigue siendo opcional (`null` = sin costo definido). Si `pagado` es `true`, el costo es obligatorio.
- `imagenes` guarda **rutas de archivos locales**, no bytes ni URLs. Las rutas provienen de la caché temporal de la app, así que sobreviven mientras la app no se cierre.
- `id` se genera como `'m${(mockManualidades.length + 1).toString().padLeft(3, '0')}'`, igual que SPEC 05 hace con `'p###'`.
- `creadoPor` se llena con `usuarioDemo` y `createdAt` con `DateTime.now()`. La auditoría real (`auth.uid()`) es del backend.

## Formulario de alta

- **AppBar:** "Nuevo Pedido" con `ConfirmarSalida` (SPEC 05): implementa `hayCambios`, envuelve el `Form` con `canPop: popScopeCanPop` / `onPopInvokedWithResult: onPopInvoked` y cierra con `popRoute(manualidad)`.
- **Campos de texto:** cliente (requerido), teléfono (requerido), producto (requerido), especificaciones (`maxLines: 4`, opcional), costo (`TextInputType.numberWithOptions(decimal: true)`, `parseMonto` para aceptar `,` o `.`).
- **Fecha de entrega:** campo readOnly que abre `showDatePicker`, con hoy por defecto y el mismo rango 2020–2030 que el resto de la app.
- **Switch "Pagado":** al activarlo, el costo pasa a ser obligatorio y el campo se muestra con error si está vacío ("Ingresa el costo del trabajo"). Si el costo es 0 y el switch está activo, `parseMonto` no devuelve número y el mismo error aplica.
- **Imágenes de referencia:** control opcional, ver la sección siguiente.
- **Botón "Guardar"** (`FilledButton`, `AppColors.primary`): valida el `Form`, arma el `Manualidad` con `estado: EstadoManualidad.pendiente` y llama a `popRoute`.

## Imágenes de referencia

- **Control:** una zona a todo el ancho con borde punteado (radio 12, fondo blanco) que abre `showModalBottomSheet` con dos opciones: "Elegir de la galería" (`ImagePicker.pickMultiImage`) y "Tomar foto" (`ImagePicker.pickImage` con `ImageSource.camera`). Tiene dos estados: vacía, con `Icons.add_photo_alternate_outlined` dentro de un círculo de `AppColors.surface`, el texto "Agregar imágenes" y el subtítulo "Desde la galería o la cámara"; con imágenes, se compacta a una fila con el ícono, el conteo ("N imágenes · Agregar más") y un `chevron_right`. La tira de miniaturas queda siempre debajo de la zona, sin cambios.
- **Límites:** ambas llamadas usan `maxWidth: 1600` e `imageQuality: 85` para no llenar la caché con fotos de 12 MP.
- **Lista local:** los archivos devueltos se anexan a `_imagenes` deduplicando por ruta, de modo que combinar galería y cámara nunca repite la misma imagen.
- **Miniaturas:** tira horizontal con un `ImagenMiniatura` por imagen y una `X` para quitarla. Quitar una imagen solo la saca de la lista; no borra el archivo de la caché.
- **Web:** el mismo control funciona, pero la miniatura muestra un ícono y el nombre del archivo en lugar de la imagen.
- **Recuperación:** en `initState` se llama a `ImagePicker().retrieveLostData()`; si Android mató la `Activity` durante la captura, los archivos recuperados se anexan a `_imagenes`.
- **Cambios sin guardar:** `_imagenes.isNotEmpty` cuenta como cambio, así que volver atrás con imágenes elegidas pide confirmación de descarte.

## Miniatura con import condicional

```dart
// lib/widgets/imagen_miniatura.dart
export 'imagen_miniatura_web.dart'
    if (dart.library.io) 'imagen_miniatura_io.dart';
```

- `imagen_miniatura_io.dart` renderiza `Image.file(File(ruta))`.
- `imagen_miniatura_web.dart` es el stub por defecto, sin `dart:io`, y renderiza un placeholder con `Icons.image` y el nombre del archivo.
- Ambos exponen la misma firma: `ImagenMiniatura({required String ruta, required VoidCallback alQuitar})`, con el mismo `alQuitar` en la `X`.

## Implementation plan

1. Añadir `image_picker: ^1.2.3` a `pubspec.yaml` y correr `flutter pub get`. La app sigue compilando sin usar el plugin.
2. Agregar `NSPhotoLibraryUsageDescription` y `NSCameraUsageDescription` a `ios/Runner/Info.plist`. Sin esto iOS cierra la app al pedir cámara o galería.
3. Crear `lib/data/usuario_demo.dart` y borrar la constante local de `nuevo_pedido_producto_screen.dart`, dejando un import al archivo nuevo. `flutter analyze` sigue limpio.
4. Añadir `telefono`, `especificaciones`, `pagado` e `imagenes` a `Manualidad` con valores por defecto. `mock_manualidades.dart` compila sin cambios.
5. Crear `imagen_miniatura.dart`, `imagen_miniatura_io.dart` y `imagen_miniatura_web.dart`. `flutter build web` compila sin error de `dart:io`.
6. Crear `nuevo_pedido_manualidad_screen.dart` con los campos de texto, el selector de fecha, el switch "Pagado" y `ConfirmarSalida`. Manual: guardar y ver el `SnackBar` de confirmación en el listado.
7. En el mismo formulario, agregar el control de imágenes con el bottom sheet, la tira de miniaturas, `retrieveLostData` y el aporte a `hayCambios`.
8. En `manualidades_screen.dart`, reemplazar el SnackBar del FAB por `Navigator.push<Manualidad>` + `setState` + SnackBar. Manual: guardar dos pedidos seguidos y verlos en el listado.
9. Verificar con `flutter analyze`, `flutter test` y `flutter build web`. La captura por cámara se prueba en un dispositivo real, no en el emulador.

## Acceptance criteria

- [ ] `flutter analyze` no reporta errores y los 33 tests existentes siguen en verde.
- [ ] El FAB del listado de manualidades abre el formulario en vez de mostrar "próximamente".
- [ ] Cliente, teléfono o producto vacíos muestran su error y no guardan.
- [ ] El campo de especificaciones acepta varias líneas y se guarda tal cual.
- [ ] El costo acepta decimales con `,` y con `.`.
- [ ] Activar "Pagado" con el costo vacío muestra error y no guarda.
- [ ] Guardar con el switch apagado y sin costo crea la manualidad con `costo == null` y `pagado == false`.
- [ ] El registro nuevo aparece en el listado con estado "Pendiente" y el `id` generado `m###`.
- [ ] "Elegir de la galería" agrega una o varias imágenes a la tira de miniaturas.
- [ ] La zona de imágenes se ve punteada y a todo el ancho cuando está vacía, y se compacta a una fila con el conteo cuando ya hay imágenes.
- [ ] "Tomar foto" agrega la foto capturada a la misma tira.
- [ ] Elegir dos veces la misma imagen no la duplica.
- [ ] La `X` de una miniatura la quita de la tira.
- [ ] Guardar conserva la lista de rutas en `Manualidad.imagenes`.
- [ ] Volver atrás con imágenes elegidas pide confirmación de descarte.
- [ ] `flutter build web` compila y en web las miniaturas muestran el nombre del archivo en vez de la imagen.
- [ ] En iOS, abrir la galería o la cámara no cierra la app (Info.plist con las dos claves).
- [ ] El listado de manualidades se ve igual que antes, sin miniaturas ni campos nuevos en la card.

## Decisions

- **Sí:** un solo registro por trabajo de manualidad, sin lista de productos. El README trata la manualidad como un encargo con su propio plazo.
- **Sí:** `List<String> imagenes` con rutas locales en vez de bytes. Es lo que se referenciará al subir a Storage, y no carga el modelo en memoria.
- **Sí:** varias imágenes por manualidad, aunque el README hable en singular. Galería y cámara son fuentes independientes que se combinan en la misma lista.
- **Sí:** `image_picker ^1.2.3` y las dos claves de iOS. Es el paquete oficial de `flutter.dev` y cubre galería y cámara con una sola dependencia. `AndroidManifest.xml` queda intacto porque el plugin no requiere configuración en Android.
- **Sí:** miniaturas con import condicional en vez de `Image.file` directo, para no romper la compilación web que el repo todavía soporta.
- **Sí:** `maxWidth: 1600` e `imageQuality: 85` al capturar. Reduce el tamaño en caché sin perder detalle útil para una referencia.
- **Sí:** `retrieveLostData()` al abrir el formulario. Sin esto, Android puede perder en silencio la foto si mata la `Activity` bajo presión de memoria.
- **Sí:** teléfono requerido y "Pagado" como switch independiente de `EstadoManualidad`. Son datos de contacto y de cobro, no estado del trabajo.
- **Sí:** `usuarioDemo` compartido en `lib/data/`, no replicado en cada pantalla.
- **Sí:** zona de imágenes con borde punteado dibujado con un `CustomPainter` privado en la pantalla. `BoxDecoration` no soporta bordes discontinuos y una dependencia de paquetes para un solo uso no lo justifica; el painter es trivial de extraer a `lib/widgets/` si aparece un segundo call site.
- **No:** copiar la imagen a un directorio permanente con `path_provider`. La ruta en caché es suficiente para esta spec y evita otra dependencia.
- **No:** subir a Supabase Storage ni mostrar las imágenes en la card del listado. Requiere el módulo de Storage, que no existe.
- **No:** cámara en escritorio (`cameraDelegate`). Los targets del proyecto son Android e iOS.
- **No:** tests nuevos para el formulario. `flutter test` sigue cubriendo `confirmar_salida` y las validaciones compartidas.
- **No:** editar ni reordenar imágenes una vez guardadas.

## Risks

| Riesgo                                                  | Mitigación                                                                                  |
| ------------------------------------------------------- | ------------------------------------------------------------------------------------------- |
| La ruta guardada apunta a la caché y muere al reiniciar | Documentado en el modelo; la spec de Storage copiará o subirá el archivo antes de perderlo. |
| `dart:io` rompe la compilación web                      | Import condicional con stub web; `flutter build web` está en los criterios de aceptación.   |
| El emulador no tiene cámara                             | La captura se verifica en un dispositivo real; el resto del flujo se prueba en emulador.    |
| HEIC en el simulador de iOS 14+                         | Bug conocido de `image_picker` con PHPicker; no afecta al dispositivo real.                 |
| Android mata la `Activity` durante la captura           | `retrieveLostData()` al abrir el formulario recupera los archivos.                          |
| Duplicar rutas al combinar galería y cámara             | Se deduplica por ruta al anexar.                                                            |
| La card del listado empieza a quedar incompleta         | Se acepta: las imágenes no se muestran hasta que exista el detalle de manualidad.           |

## What is **not** in this spec

- Subir las imágenes a Supabase Storage o copiarlas a un almacenamiento permanente.
- Ver las imágenes en la card del listado o en una pantalla de detalle de manualidad.
- Editar, renombrar o reordenar las imágenes adjuntas.
- Detalle, edición, cambio de estado o abonos de una manualidad.
- Varios productos dentro de un mismo pedido de manualidad.
- Persistencia real, Supabase, `pg_cron` e historial.

Cada uno de esos, si llega, va en su propia spec.
