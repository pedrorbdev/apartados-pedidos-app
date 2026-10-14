## Sistema de Gestión de Pedidos y Apartados

Aplicación móvil para la gestión integral de pedidos y apartados comerciales. La arquitectura está diseñada para automatizar el control de saldos, las fechas de vencimiento y los estados de entrega, minimizando el error humano.

## Stack Tecnológico

- Frontend / Interfaz de Usuario: Flutter.
- Backend / Base de Datos: Supabase (PostgreSQL, Autenticación, Storage para imágenes de referencia).

Estado de implementación a hoy:

| Módulo | Dónde viven los datos |
|---|---|
| Pedidos de Productos | Supabase: lee y escribe de verdad |
| Pedidos de Manualidades | Supabase: lee y escribe de verdad |
| Apartados | Supabase: lee y escribe de verdad |

De las directrices de backend de más abajo falta: `pg_cron`. El historial y los estados derivados ya funcionan en los tres módulos. La auditoría de quién registra cada alta ya se captura del usuario con sesión (`usuario_creador`), y las imágenes de manualidades se suben a un bucket privado y se sirven con URLs firmadas.

## Paleta de Colores

Los valores hexadecimales para el ThemeData, con el rol que cumple cada uno:

| Color | Hex | Para qué se usa |
|---|---|---|
| Primario (Ciruela Oscuro) | `#4A154B` | AppBar, botones principales, FloatingActionButton y elementos de alta jerarquía |
| Secundario (Teal) | `#00695C` | Bordes, iconos de campo, el nombre del cliente en las tarjetas y el chip de filtro activo |
| Superficies y fondos (Blanco) | `#FFFFFF` | Fondo de pantallas y de las tarjetas |
| Relleno Suave (Teal Claro) | `#E0F2F1` | Rellenos dentro de una superficie blanca: campos de formulario, filas de totales y marcadores de imagen |
| Alertas y estados críticos (Carmín) | `#C2185B` | Todas las etiquetas de estado, validaciones de error y acciones destructivas |
| Texto y contraste (Gris Azulado) | `#37474F` | Tipografía principal e iconos inactivos, para asegurar legibilidad |

Tres reglas de uso que no se deducen de la tabla:

- Al ser el fondo blanco, **toda tarjeta lleva borde de 1px en el color secundario** para separarse del fondo.
- No confundir el blanco de fondo con el relleno suave: un `#FFFFFF` dentro de una tarjeta blanca es invisible, y por eso existe `#E0F2F1`.
- El buscador de cada lista es la única píldora de la pantalla (radio 100) y lleva este mismo borde de 1px; el resto de los campos usan el radio 12 del tema.

## Módulos y Reglas de Negocio

El sistema se divide en tres módulos principales, cada uno con flujos específicos de actualización de saldos y transición de estados.

### 1. Pedidos de Productos

Gestión estándar de ventas donde los clientes solicitan artículos con una fecha de entrega fija.

- Campos requeridos: Cliente, teléfono, producto, fecha solicitada.
- Opcionales: costo, anticipo, nota (texto libre multilínea, hasta 3 líneas, para aclaraciones del pedido; se captura al crear el registro y no se muestra en el listado).

Lógica de saldos:

- El saldo restante se calcula automáticamente: Costo − Anticipo − Abonos.
- El saldo nunca puede ser negativo: al registrar o editar un pedido, el costo no puede ser menor a lo ya pagado (anticipo + abonos) y el anticipo no puede superar el costo.
- Si no hay costo definido no hay saldo ni tope, por lo que los abonos se acumulan libremente.
- Ningún abono puede registrarse con una fecha anterior a la fecha actual: el selector solo ofrece el día de hoy en adelante y el formulario rechaza un abono fechado en el pasado. La regla es igual en los tres módulos, porque los tres comparten la misma pantalla de abono.

Flujo de estados:

- Pendiente (estado inicial automático).
- Retrasado (automático si la fecha actual supera la fecha solicitada).
- Pagado (automático en el instante en que el saldo llega a $0, con prioridad sobre Retrasado. El pedido sigue en el listado y solo se retira al entregarlo o cancelarlo; el estado nunca se guarda, se recalcula del saldo, así que borrar un abono o subir el costo lo devuelve a Pendiente o Retrasado).
- Entregado / Cancelado (transición manual. Al activarse, el pedido desaparece del listado principal y pasa al historial).

### 2. Pedidos de Manualidades

Gestión de trabajos personalizados que requieren mayor nivel de detalle, referencias visuales y control de producción.

- Campos requeridos: Cliente, teléfono, fecha de entrega y al menos un producto del trabajo.
- Opcionales: imágenes de referencia (varias, desde la galería o la cámara) y un anticipo.
- Campos por producto: nombre (requerido), costo (opcional) y nota (texto libre multilínea, opcional).
- El pedido no pide un producto ni un costo propios: el nombre que se muestra en el listado y el total se derivan de sus productos.

Lógica financiera:

- Permite registrar el pedido como "pagado" desde su creación.
- El costo del pedido es la suma de los costos de sus productos y puede ajustarse en cualquier momento, siempre y cuando el trabajo no esté marcado como totalmente pagado.
- El anticipo es un monto opcional que nunca puede superar ese costo; si no hay costo definido no hay tope.
- Cuando el trabajo se registra como pagado, el anticipo no aplica y se omite.
- Varios productos pueden ir en un mismo ticket solo si comparten la misma fecha de entrega.
- Si ningún producto define costo, el total del pedido queda indefinido.

Flujo de estados:

- Pendiente → Completado (producción terminada) → Entregado (entregado al cliente).
- Retrasado (automático si se supera la fecha de entrega y no está "Entregado").
- El saldo cubierto no agrega un estado propio: el badge sigue el flujo Pendiente/Completado/Retrasado y el vencimiento manda sobre el saldo (al revés que en el listado de pedidos, donde Pagado le gana a Retrasado). El switch manual "Pagado" del formulario se conserva como dato financiero —cubre el saldo— pero tampoco cambia el badge. Con el saldo cubierto el trabajo ya no admite abonos, y borrar un abono o subir el costo de un producto devuelve el saldo.
- Cancelado.

### 3. Módulo de Apartados

Gestión de productos separados mediante pagos parciales, con un límite estricto de tiempo para liquidar la deuda.

Lógica temporal:

- La fecha de vencimiento no se ingresa manualmente: el sistema la calcula automáticamente sumando exactamente 2 meses a la fecha de creación del apartado.

Lógica financiera:

- Se pueden registrar múltiples productos por apartado (el total es la suma de los costos).
- Cada abono resta al saldo pendiente.

Flujo de estados (estrictamente automático):

- Activo (estado inicial).
- Retrasado (automático al cumplirse los 2 meses si el saldo es mayor a $0).

El saldo cubierto no es un estado visible, pero cierra el apartado y lo envía
al historial. La búsqueda, los avisos y la configuración de vencimiento usan la
misma lógica para evaluar si un apartado está abierto o retrasado.

El estado de los apartados no puede modificarse manualmente.

### Automatizaciones y tareas de fondo (directrices backend)

Para construir el backend en Supabase y el control de estado en Flutter, se deben implementar las siguientes reglas automáticas:

- Auditoría de registros: toda inserción en la base de datos debe capturar automáticamente el ID del usuario autenticado (`auth.uid()`) y el `created_at`.
- Transiciones automáticas de tiempo: se requerirán Cron Jobs (`pg_cron` en PostgreSQL/Supabase) o evaluaciones en tiempo de consulta que cambien automáticamente los estados a "Retrasado" cuando `fecha_actual > fecha_entrega_o_vencimiento`.
- Gestión del historial: los registros pasan a la vista de "Historial" cuando su saldo queda cubierto (o por las reglas del módulo correspondiente). Allí son de solo lectura (inmutables) y un proceso automático hace el borrado definitivo (hard delete) de los que lleven más de 3 semanas (21 días).
- Búsqueda y filtros: las consultas a Supabase deben incluir índices en los nombres de los clientes para búsquedas de texto eficientes, así como filtros rápidos por columna de estado.

## Confirmación de Cambios Sin Guardar

- Toda pantalla que capture o permita modificar información susceptible de perderse (alta de pedido, alta de abono, edición del detalle de un pedido, alta de pedido de manualidad y alta o edición de un producto de manualidad) debe confirmar la salida cuando existan cambios sin guardar.
- El bloqueo aplica tanto al botón de retroceso del AppBar como al gesto o botón de retroceso del sistema. Si no hay cambios pendientes, la pantalla se cierra sin intervención del usuario.
- Al intentar salir con cambios pendientes se muestra un diálogo con el título "Descartar cambios" y el mensaje "Hay cambios sin guardar. Si sales ahora se perderán."
- El diálogo ofrece dos acciones: "Seguir editando", que lo cierra y mantiene al usuario en la pantalla, y "Salir sin guardar", que descarta los cambios y cierra la pantalla. Esta última es una acción destructiva y debe pintarse con el Carmín (#C2185B) del theme.
- Las pantallas deben ofrecer un guardado en un solo paso ("Guardar" o "Guardar cambios") que cierre la pantalla sin pedir confirmación, dejando el descarte únicamente para el abandono manual del formulario.
- La lógica es compartida: un único componente (el diálogo de confirmación más un mixin) controla el bloqueo de salida en todas las pantallas, de modo que agregar un formulario nuevo no duplique la implementación.

## Compilación y Distribución

La app se distribuye como APK instalado a mano, no por Google Play. El archivo se genera con el script `tool/build_apk.ps1`, que encapsula el comando de compilación y verifica el tamaño del resultado.

Requisitos previos:

1. **Las credenciales de Supabase.** El módulo de Pedidos de Productos lee y escribe contra la base, y la URL con la clave se compilan dentro de la app: son constantes de compilación, no hay forma de ponerlas o cambiarlas después de instalar el APK. Viven en un archivo `.env` en la raíz del repo (ignorado por git) con dos líneas: `SUPABASE_URL` y `SUPABASE_PUBLISHABLE_KEY`. Tanto `tool\run.ps1` (levanta la app) como `tool\build_apk.ps1` las leen de ahí y se detienen con un mensaje claro si falta alguna, porque las dos hacen falta siempre. La app tampoco arranca sin ellas: es preferible a que abra y parezca que guardó lo que en realidad se quedó en memoria.
2. **La carpeta del proyecto no puede tener acentos ni tildes.** El paso que compila el código a nativo (`gen_snapshot`) no es capaz de leer rutas con caracteres no ASCII y el build falla con `Unable to read file: ...app.dill`, aunque el archivo exista. Es un problema de Windows, no del proyecto: ocurre con la codificación ANSI 1252 del sistema. Por eso el proyecto debe vivir en una ruta como `C:\src\apartados-pedidos-app` y no en una carpeta de usuario con tilde. Si el script detecta una ruta con acentos, se detiene y avisa en vez de producir un error incomprensible a mitad de la compilación.

La sesión se guarda en el teléfono (`persistSession`): al cerrar la app y reabrirla se vuelve a entrar sin volver a pedir la contraseña. En una tablet compartida eso significa que quien la tenga en la mano entra como el último usuario que inició sesión; la salida es "Cerrar sesión" desde Inicio, que pide confirmación antes de volver al login.

Por qué el script es obligatorio: `flutter build apk --release` incluye las tres arquitecturas de CPU (arm64-v8a, armeabi-v7a y x86_64) en un solo archivo. Como el 98% del APK son esas bibliotecas nativas, un teléfono real solo usa una de ellas y las otras dos son peso muerto. Compilar solo para `android-arm64` baja el APK de unos 50 MB a unos 17 MB sin tocar una línea de código de la app.

Checklist antes de enviar un APK:

- El APK de arm64 no instala en teléfonos de 32 bits (gama baja de 2017-2018 y Android Go Edition) ni en teléfonos con Intel Atom. Cubre todo celular comprado desde mediados de 2017, que es la práctica totalidad del parque actual. Si un cliente no puede instalar, el de 32 bits se genera en el momento con `tool\build_apk.ps1 -TargetPlatform android-arm` (unos 15 MB): no hace falta mantener una segunda versión.
- Para probar en el emulador de Android Studio se usa `tool\run.ps1`, que es `flutter run` con las credenciales ya inyectadas y compila solo para la arquitectura del dispositivo conectado.
- Hay que **incrementar el número de build** en `pubspec.yaml` (`version: 0.1.0+N`). Android rechaza instalar una actualización cuyo número de build no sea mayor al ya instalado, y obliga al cliente a desinstalar la app, perdiendo todos sus datos.
- El nombre que aparece bajo el ícono en el launcher del teléfono es el `android:label` del manifiesto, hoy "Mercería Trinito". No es el `name:` de `pubspec.yaml` (el nombre del paquete Dart) ni el `applicationId` (el identificador interno, `com.example.pedidos_apartados_app`), que no cambian con el nombre comercial porque alteran la identidad de la app en el teléfono.
- El APK se firma con las claves de depuración, que están atadas a la máquina que compiló. Si se regeneran, ninguna actualización podrá instalarse sobre una app ya instalada. Conviene generar una clave de firma propia antes de que el primer cliente instale la app.

## Notificación Diaria (Recordatorio de Pedidos)

SPEC 24. Al abrir la app se calcula cuántos pedidos vencen entre hoy y el domingo y, si hay al menos uno, se programa un recordatorio local diario a las 9:00 AM con el texto "Tienes X pedidos que se entregan esta semana". Tocar la notificación abre la lista de pedidos filtrada por "esta semana".

El reprogramado es un efecto de arranque que **no bloquea la interfaz**: se lanza después del primer frame. Antes corría antes de `runApp` y, como programar implica leer los pedidos de Supabase, sin red la app se veía colgada en el splash hasta que el socket vencía. Ahora, si esa lectura falla o tarda (tiene un tope de 20 s), la app abre igual y el recordatorio se queda como estaba.

Detalles que conviene no romper al tocar el manifiesto o el servicio:

- El recordatorio se programa en modo **inexacto** (`AndroidScheduleMode.inexactAllowWhileIdle`), conforme a la Decisión 5 de la SPEC 24. Por eso el manifiesto **no** pide `SCHEDULE_EXACT_ALARM` ni `USE_EXACT_ALARM`: no le corresponden a esta categoría de app y el sistema puede retrasar la entrega unos minutos si el teléfono está en Doze (limitación aceptada por el spec). Volver al modo `exact` del plugin obligaría a declarar esos permisos y, en Android 12+, a que el usuario los conceda aparte de `POST_NOTIFICATIONS`.
- El único permiso en tiempo de ejecución es `POST_NOTIFICATIONS` (Android 13+), que se pide al inicializar el servicio sin bloquear el uso de la app.
- Android reprograma la notificación tras reiniciar el teléfono con el `ScheduledNotificationBootReceiver` de `flutter_local_notifications`, ya declarado en el manifiesto; no hay `MethodChannel` propio para boot.
- El `id` de la notificación es fijo (`1001`) y se cancela antes de reprogramar, para no dejar duplicados.

## Diálogos de Confirmación

- Toda acción que el usuario no pueda deshacer (eliminar un abono, cambiar el estado de un pedido, descartar cambios) debe confirmar mediante un diálogo con el diseño aquí definido. Es la única pieza autorizada: no se construyen `AlertDialog` sueltos en las pantallas.
- Estructura del diálogo, de arriba hacia abajo:
  1. Encabezado con un icono dentro de un cuadro de fondo tintado, que identifica la naturaleza de la acción (basura para eliminar, check para confirmar una entrega, ícono de edición para descartar cambios) y el título.
  2. Título redactado como pregunta, para que el usuario sepa exactamente qué va a decidir ("¿Eliminar este abono?", "¿Marcar como entregado?", "Descartar cambios").
  3. Un único mensaje de texto plano que enuncia la acción y su consecuencia, incluyendo los datos concretos involucrados (monto, fecha, cliente). No se admite un panel, bloque ni destacado adicional de información: el mensaje es el único lugar donde se explica el efecto de la acción.
  4. Acciones al pie: la opción segura a la izquierda (texto simple) y la acción confirmatoria a la derecha, en botón sólido con el color semántico correspondiente (Carmín #C2185B para lo destructivo, Ciruela Oscuro #4A154B para lo positivo).
- El mensaje se escribe en segunda persona del plural y en presente, sin fórmulas vagas: se nombra el objeto de la acción ("Se eliminará el abono de $150.00 del 10/03/2026") en lugar de preguntar si se desea hacerlo.
- El diálogo de descarte de cambios reutiliza el mismo componente, de modo que su diseño no se duplica.