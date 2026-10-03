## Sistema de Gestión de Pedidos y Apartados

- Este proyecto es una aplicación móvil orientada a la gestión integral de pedidos y apartados comerciales. La arquitectura está diseñada para automatizar el control de saldos, fechas de vencimiento y estados de entrega, minimizando el error humano.

## Stack Tecnológico

- Frontend / Interfaz de Usuario: Flutter.
- Backend / Base de Datos: Supabase (PostgreSQL, Autenticación, Storage para imágenes de referencia).

## Paleta de Colores

Los valores hexadecimales para el ThemeData, con el rol que cumple cada uno:

- Color Primario (Ciruela Oscuro): #4A154B

- Para AppBar, botones principales, FloatingActionButton y elementos de alta jerarquía.

- Color Secundario (Teal): #00695C

- Para bordes, iconos de campo, el nombre del cliente en las tarjetas y el chip de filtro activo. El buscador de cada lista es la única píldora de la pantalla (radio 100) y lleva este mismo borde de 1px; el resto de los campos usan el radio 12 del tema.

- Superficies y Fondos (Blanco): #FFFFFF

- Fondo de pantallas y de las tarjetas. Al ser blanco, toda tarjeta lleva borde de 1px en el color secundario para separarse del fondo.

- Relleno Suave (Teal Claro): #E0F2F1

- Rellenos dentro de una superficie blanca: campos de formulario, filas de totales y marcadores de imagen. No confundirlo con el blanco de fondo o el elemento queda invisible.

- Alertas y Estados Críticos (Carmín): #C2185B

- Para todas las etiquetas de estado, validaciones de error y acciones destructivas.

- Texto y Contraste (Gris Azulado): #37474F

- Tipografía principal e iconos inactivos para asegurar legibilidad.

## Módulos y Reglas de Negocio

- El sistema se divide en tres módulos principales, cada uno con flujos específicos de actualización de saldos y transición de estados.

1. Pedidos de Productos

- Gestión estándar de ventas donde los clientes solicitan artículos con una fecha de entrega fija.Campos requeridos: Cliente, teléfono, producto, fecha solicitada. Opcionales: costo, anticipo, nota (texto libre multilínea, hasta 3 líneas, para aclaraciones del pedido; se captura al crear el registro y no se muestra en el listado).Lógica de saldos: El sistema calcula automáticamente el saldo restante (Costo - Anticipo - Abonos). Si no hay costo definido, los abonos solo se acumulan.El saldo nunca puede ser negativo: al registrar o editar un pedido, el costo no puede ser menor a lo ya pagado (anticipo + abonos) y el anticipo no puede superar el costo. Si el costo no está definido, no hay saldo ni tope, por lo que los abonos se acumulan libremente.Ningún abono puede registrarse con una fecha anterior a la fecha actual: el selector solo ofrece el día de hoy en adelante y el formulario rechaza un abono fechado en el pasado. La regla es igual en los tres módulos, porque los tres comparten la misma pantalla de abono.Flujo de estados:Pendiente (Estado inicial automático).Retrasado (Automático si la fecha actual supera la fecha solicitada).Pagado (Automático en el instante en que el saldo llega a $0, con prioridad sobre Retrasado. El pedido sigue en el listado y solo se retira al entregarlo o cancelarlo; el estado nunca se guarda, se recalcula del saldo, así que borrar un abono o subir el costo lo devuelve a Pendiente o Retrasado).Entregado / Cancelado (Transición manual. Al activarse, el pedido desaparece del listado principal y pasa al historial).

2. Pedidos de Manualidades

- Gestión de trabajos personalizados que requieren mayor nivel de detalle, referencias visuales y control de producción.Campos requeridos: Cliente, teléfono, fecha de entrega y al menos un producto del trabajo. Opcionales: imágenes de referencia (varias, desde la galería o la cámara) y un anticipo.Campos por producto: nombre (requerido), costo (opcional) y nota (texto libre multilínea, opcional). El pedido no pide un producto ni un costo propios: el nombre que se muestra en el listado y el total se derivan de sus productos.Lógica financiera: Permite registrar el pedido como "pagado" desde su creación. El costo del pedido es la suma de los costos de sus productos y puede ajustarse en cualquier momento siempre y cuando el trabajo no esté marcado como totalmente pagado. El anticipo es un monto opcional que nunca puede superar ese costo; si no hay costo definido no hay tope. Cuando el trabajo se registra como pagado el anticipo no aplica y se omite. Varios productos pueden ir en un mismo ticket solo si comparten la misma fecha de entrega; si ningún producto define costo, el total del pedido queda indefinido.Flujo de estados:Pendiente -> Completado (Producción terminada) -> Entregado (Entregado al cliente).Retrasado (Automático si se supera la fecha de entrega y no está "Entregado").Pagado (Automático en el instante en que el saldo llega a $0, con prioridad sobre Retrasado pero por debajo de Completado: si la producción ya terminó, el trabajo se sigue leyendo como Completado. El estado nunca se guarda, se recalcula del saldo, así que borrar un abono, subir el costo de un producto o destapar la fecha de entrega lo devuelve a Pendiente, Completado o Retrasado. Con el saldo cubierto el trabajo ya no admite abonos).Cancelado.

3. Módulo de Apartados

- Gestión de productos separados mediante pagos parciales, con un límite estricto de tiempo para liquidar la deuda.Lógica temporal: La fecha de vencimiento no se ingresa manualmente; el sistema la calcula automáticamente sumando exactamente 2 meses a la fecha de creación del apartado.Lógica financiera: Se pueden registrar múltiples productos por apartado (el total es la suma de los costos). Cada abono resta al saldo pendiente.Flujo de estados (Estrictamente Automático):Activo (Estado inicial).Retrasado (Automático al cumplirse los 2 meses si el saldo es mayor a $0).Liquidado/Historial (Automático en el instante en que el saldo pendiente llega a $0). El estado de los apartados no puede modificarse manualmente.

- Automatizaciones y Tareas de Fondo (Directrices Backend)Para construir el backend en Supabase y el control de estado en Flutter, se deben implementar las siguientes reglas automáticas:Auditoría de Registros: Toda inserción en la base de datos debe capturar automáticamente el ID del usuario autenticado (auth.uid()) y el created_at.Transiciones Automáticas de Tiempo: Se requerirán Cron Jobs (pg_cron en PostgreSQL/Supabase) o evaluaciones en tiempo de consulta que cambien automáticamente los estados a "Retrasado" cuando fecha_actual > fecha_entrega_o_vencimiento.Gestión del Historial:Los registros pasan a la vista de "Historial" al ser Entregados, Cancelados o Liquidados.

- Los registros en el historial son de solo lectura (inmutables).
- Debe existir un proceso automático que haga un borrado definitivo (hard delete) de los registros que lleven más de 3 semanas (21 días) en el historial.
- Búsqueda y Filtros: Las consultas a Supabase deben incluir índices en los nombres de los clientes para búsquedas de texto eficientes, así como filtros rápidos por columna de estado.

## Confirmación de Cambios Sin Guardar

- Toda pantalla que capture o permita modificar información susceptible de perderse (alta de pedido, alta de abono, edición del detalle de un pedido, alta de pedido de manualidad y alta o edición de un producto de manualidad) debe confirmar la salida cuando existan cambios sin guardar.

- El bloqueo aplica tanto al botón de retroceso del AppBar como al gesto o botón de retroceso del sistema. Si no hay cambios pendientes, la pantalla se cierra sin intervención del usuario.

- Al intentar salir con cambios pendientes se muestra un diálogo con el título "Descartar cambios" y el mensaje "Hay cambios sin guardar. Si sales ahora se perderán."

- El diálogo ofrece dos acciones: "Seguir editando", que lo cierra y mantiene al usuario en la pantalla, y "Salir sin guardar", que descarta los cambios y cierra la pantalla. Esta última es una acción destructiva y debe pintarse con el Carmín (#C2185B) del theme.

- Las pantallas deben ofrecer un guardado en un solo paso ("Guardar" o "Guardar cambios") que cierre la pantalla sin pedir confirmación, dejando el descarte únicamente para el abandono manual del formulario.

- La lógica es compartida: un único componente (el diálogo de confirmación más un mixin) controla el bloqueo de salida en todas las pantallas, de modo que agregar un formulario nuevo no duplique la implementación.

## Compilación y Distribución

- La app se distribuye como APK instalado a mano, no por Google Play. El archivo se genera con el script `tool/build_apk.ps1`, que encapsula el comando de compilación y verifica el tamaño del resultado.

- **Requisito previo: la carpeta del proyecto no puede tener acentos ni tildes.** El paso que compila el código a nativo (`gen_snapshot`) no es capaz de leer rutas con caracteres no ASCII y el build falla con `Unable to read file: ...app.dill`, aunque el archivo exista. Es un problema de Windows, no del proyecto: ocurre con la codificación ANSI 1252 del sistema. Por eso el proyecto debe vivir en una ruta como `C:\src\apartados-pedidos-app` y no en una carpeta de usuario con tilde. Si el script detecta una ruta con acentos, se detiene y avisa en vez de producir un error incomprensible a mitad de la compilación.

- **Por qué el script es obligatorio:** Flutter compila el motor gráfico y el código Dart a código nativo, y `flutter build apk --release` incluye las tres arquitecturas de CPU (arm64-v8a, armeabi-v7a y x86_64) en un solo archivo. Como el 98% del APK son esas bibliotecas nativas, un teléfono real solo usa una de ellas y las otras dos son peso muerto. Compilar solo para `android-arm64` baja el APK de unos 50 MB a unos 17 MB sin tocar una línea de código de la app.

- Consecuencia: el APK resultante **no instala en teléfonos de 32 bits** ( gama baja de 2017-2018 y Android Go Edition) ni en teléfonos con Intel Atom. Cubre todo celular comprado desde mediados de 2017, que es la práctica totalidad del parque actual. Para probar en el emulador de Android Studio se usa `flutter run`, que compila solo para la arquitectura del dispositivo conectado.

- Si un cliente no puede instalar, el APK de 32 bits se genera en el momento con `tool\build_apk.ps1 -TargetPlatform android-arm` (unos 15 MB). No hace falta mantener una segunda versión.

- El nombre que aparece bajo el ícono en el launcher del teléfono es el `android:label` del manifiesto, hoy "Mercería Trinito". No es el `name:` de `pubspec.yaml` (el nombre del paquete Dart) ni el `applicationId` (el identificador interno, `com.example.pedidos_apartados_app`), que no cambian con el nombre comercial porque alteran la identidad de la app en el teléfono.

- Antes de enviar un APK a un cliente hay que **incrementar el número de build** en `pubspec.yaml` (`version: 0.1.0+N`). Android rechaza instalar una actualización cuyo número de build no sea mayor al ya instalado, y obliga al cliente a desinstalar la app, perdiendo todos sus datos.

- El APK se firma con las claves de depuración, que están atadas a la máquina que compiló. Si se regeneran, ninguna actualización podrá instalarse sobre una app ya instalada. Conviene generar una clave de firma propia antes de que el primer cliente instale la app.

## Diálogos de Confirmación

- Toda acción que el usuario no pueda deshacer (eliminar un abono, cambiar el estado de un pedido, descartar cambios) debe confirmar mediante un diálogo con el diseño aquí definido. Es la única pieza autorizada: no se construyen `AlertDialog` sueltos en las pantallas.

- Estructura del diálogo, de arriba hacia abajo:
  1. Encabezado con un icono dentro de un cuadro de fondo tintado, que identifica la naturaleza de la acción (basura para eliminar, check para confirmar una entrega, ícono de edición para descartar cambios) y el título.
  2. Título redactado como pregunta, para que el usuario sepa exactamente qué va a decidir ("¿Eliminar este abono?", "¿Marcar como entregado?", "Descartar cambios").
  3. Un único mensaje de texto plano que enuncia la acción y su consecuencia, incluyendo los datos concretos involucrados (monto, fecha, cliente). No se admite un panel, bloque ni destacado adicional de información: el mensaje es el único lugar donde se explica el efecto de la acción.
  4. Acciones al pie: la opción segura a la izquierda (texto simple) y la acción confirmatoria a la derecha, en botón sólido con el color semántico correspondiente (Carmín #C2185B para lo destructivo, Ciruela Oscuro #4A154B para lo positivo).

- El mensaje se escribe en segunda persona del plural y en presente, sin fórmulas vagas: se nombra el objeto de la acción ("Se eliminará el abono de $150.00 del 10/03/2026") en lugar de preguntar si se desea hacerlo.

- El diálogo de descarte de cambios reutiliza el mismo componente, de modo que su diseño no se duplica.
