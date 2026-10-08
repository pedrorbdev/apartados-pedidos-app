# SPEC 24 — Notificación local diaria de pedidos que vencen esta semana

**State:** Aprobado  
**Depends on:** None  
**Date:** 2026-10-07  

**Objective:** Mostrar una notificación local diaria a las 9:00 AM con el mensaje "Tienes X pedidos que se entregan esta semana", calculando X con los pedidos cuyo vencimiento cae entre hoy y el fin de semana, sin usar notificaciones push ni requerir una cuenta de Apple Developer.

## Scope

**In:**
- Notificaciones **locales** únicamente (sin FCM, OneSignal, APNs ni cron en servidor).
- Frecuencia **diaria** a las **9:00 AM** (hora local del dispositivo).
- Calcular el conteo X al momento de programar la notificación (no almacenar un valor fijo).
- Reprogramar la notificación **cada vez que la app se inicie**.
- Reprogramar la notificación **tras reiniciar el dispositivo** (boot receiver).
- Al tocar la notificación, navegar a la **lista de pedidos** filtrada para mostrar los que vencen esta semana.
- Compatible con Android e iOS usando un Apple ID gratuito (sin Apple Developer Program).
- Usar `flutter_local_notifications` para la programación y presentación.

**Not in:**
- Notificaciones push remotas (FCM/APNs/OneSignal/Pusher).
- Tareas programadas en backend (pg_cron, Edge Functions con cron, GitHub Actions, etc.).
- Notificación a otros dispositivos o a varios usuarios.
- Garantizar hora exacta en segundo plano en todos los casos (Android Doze Mode / iOS BGAppRefreshTask). Esto se acepta como limitación conocida.
- Recordatorios por módulo distinto a Pedidos (Manualidades/Apartados). Si se desea ampliar, irá en otro SPEC.

## Data model

No se introducen nuevas estructuras persistentes obligatorias.

**Opcional (para robustez):**
- `SharedPreferences` (`recordatorio_pedidos_semana`):
  - `ultima_programacion_yyyyMMdd` (String) — fecha del último reprogramado exitoso (para evitar reprogrameos redundantes innecesarios).
  - `hora_programada_hhmm` (String) — por defecto `"0900"` (permite ajustar en futuro sin cambiar código).

Si no existen, se usan valores por defecto y no se crea migración compleja. No se versiona esquema.

## Implementation plan

1. **Añadir dependencias** en `pubspec.yaml`
   - `flutter_local_notifications: ^17.x` (versión estable compatible con el proyecto)
   - `timezone: ^0.9.x`
   - `flutter_native_timezone` (o equivalente) para obtener zona horaria del dispositivo

2. **Inicializar plugin** en capa de infraestructura/servicios (servicio de notificaciones locales). Crear `NotificacionesLocalesService`.

3. **Solicitar permisos**
   - Android 13+ (`POST_NOTIFICATIONS`). Pedirlo en primer uso (o antes de programar) sin bloquear el flujo.
   - iOS: solicitar `alert`, `badge`, `sound` al inicializar el servicio.

4. **Definir canal de notificación (Android)**
   - Canal `pedidos_vencen_semana` con importancia `high`, sonido/alerta apropiados y descripción clara.

5. **Calcular conteo "esta semana"**
   - Definir ventana: **desde hoy (inclusive)** hasta **fin de semana (inclusive)**. Usar la zona horaria local (`timezone`).
   - Considerar "fin de semana" según criterio del proyecto (domingo o sábado). Documentar la elección si difiere del calendario (dejar explícito en código/comentarios). Por defecto usar **domingo** como fin de semana, a menos que el dominio del proyecto use otro criterio.
   - Obtener lista de pedidos (usar fuente existente: repositorio de pedidos/Supabase o caché ya cargada). El cálculo debe hacerse **sobre los datos disponibles** en el momento del reprogramado (al abrir app o al boot).
   - Filtrar: pedidos con `estado` que corresponda a activos/no entregados (no incluir entregados/cancelados), y `fecha_vencimiento` (o campo equivalente usado en el modelo) dentro del rango [hoy, fin_semana].
   - Obtener `X = número de pedidos` que cumplen el filtro. Si `X <= 0`, **no programar** la notificación diaria para ese día (evitar notificaciones vacías).

6. **Programar notificación diaria a las 9:00 AM**
   - Usar `zonedSchedule` con `matchDateTimeComponents: DateTimeComponents.time` para repetición **diaria**.
   - Construir `TZDateTime` para hoy a las 09:00:00 en zona local. Si ya pasó esa hora **el día actual**, programar para **mañana a las 09:00:00** (no mostrarla retroactivamente).
   - Título: `"Recordatorio de pedidos"`.
   - Cuerpo: `"Tienes $X pedidos que se entregan esta semana"`.
   - `payload` (o datos de navegación): incluir `route`/`filtro` para llevar a lista de pedidos con filtro "esta semana". Ej.: `{"type":"pedidos_semana"}`.
   - Evitar duplicados: cancelar notificación programada previa (`cancel` por ID fijo, p.ej. `notificationId = 1001`) antes de volver a programar.

7. **Manejo de reinicio de dispositivo (Android)**
   - Registrar `BroadcastReceiver` para `BOOT_COMPLETED` (y `REBOOT` según necesidad). Tras reinicio, reprogramar la notificación diaria usando el último conteo conocido o recalcularlo.
   - Para asegurar reprogramado tras boot: al recibir boot, lanzar un trabajo ligero (o directamente reprogramar si hay datos accesibles). Dado que los datos viven en Supabase/BD, si no están cargados, **reprogramar únicamente cuando la app se abra** (no forzar sync pesada en boot). Documentar este comportamiento.

8. **Reprogramado al iniciar la app**
   - En `main()`/punto de inicio (después de inicializar dependencias y cargar pedidos), recalcular X con datos actuales y volver a programar para las 09:00 del día correspondiente (o mañana si ya pasó). Esto sobrescribe cualquier programación previa y mantiene el conteo **más actualizado** conocido por la app.

9. **Navegación al tocar notificación**
   - Escuchar `onNotificationTapped` (payload). Al recibir `type: pedidos_semana`, navegar a `ListaPedidosScreen` aplicando filtro "vencen esta semana" (rango [hoy, fin_semana]). Asegurar navegación correcta incluso si la app estaba cerrada (`getNotificationAppLaunchDetails`).

10. **Pruebas y validación manual**
    - Simulador Android: programar a +1 min, verificar aparece, navegar al tap.
    - Dispositivo Android físico: verificar tras reinicio (boot) y con Doze activo (aceptar posible pequeño retraso).
    - iOS (simulador/físico con Apple ID gratuito): verificar permiso, programación local y navegación. Confirmar que no se usa APNs.
    - Caso X==0: no programar.
    - Caso >09:00 AM hoy: programar para mañana 09:00.
    - Caso datos cambian tras guardar pedido: al reabrir app se reprograma con nuevo conteo.

## Acceptance criteria

- [ ] Al abrir la app con >=1 pedido que vence esta semana, se programa una notificación local diaria para las 09:00 AM (hoy o mañana según hora actual).
- [ ] El cuerpo de la notificación muestra exactamente `"Tienes X pedidos que se entregan esta semana"`, con X igual al conteo calculado en ese momento.
- [ ] Si X <= 0, **no** se programa ninguna notificación diaria.
- [ ] Al tocar la notificación, la app abre y navega a la lista de pedidos filtrada por "vencen esta semana".
- [ ] Cada inicio de app vuelve a calcular y reprograma la notificación (sobrescribe la anterior), usando el conteo más actualizado.
- [ ] Tras reiniciar el dispositivo Android, la notificación queda programada nuevamente (boot receiver) sin depender de tener la app abierta.
- [ ] En iOS funciona con notificaciones locales, **sin** configuración de APNs ni cuenta de Apple Developer.
- [ ] Android 13+ solicita permiso `POST_NOTIFICATIONS` antes de programar (o en primer uso).
- [ ] No existen notificaciones duplicadas para el recordatorio diario (se cancela ID fijo antes de reprogramar).
- [ ] Si la hora actual ya pasó las 09:00 AM, la programación se realiza para **mañana a las 09:00 AM** (no retroactiva).

## Decisions taken and discarded

- **Decisión 1:** Usar `flutter_local_notifications` + `timezone` en lugar de `awesome_notifications`.  
  **Justificación:** `flutter_local_notifications` soporta `zonedSchedule` con `DateTimeComponents.time`, gestión de canales, boot receiver y es muy usado para este caso concreto. `awesome_notifications` también era válido, pero `flutter_local_notifications` ofrece mayor control para reprogramar tras boot y evitar duplicados.
- **Decisión 2:** No programar cuando `X <= 0` (descartar opción de notificación neutra).  
  **Justificación:** Evita notificaciones innecesarias y cumple principio de no molestar al usuario.
- **Decisión 3:** Reprogramar en cada `init` de la app (no solo una vez).  
  **Justificación:** Garantiza que el conteo refleje cambios (altas/bajas/ediciones de pedidos) y soluciona reinicios del dispositivo (reprogramado al abrir app si boot no tuvo datos aún).
- **Decisión 4:** Calcular "esta semana" como [hoy, fin de semana]. Definir fin de semana = **domingo** por defecto.  
  **Justificación:** Es un rango claro y verificable. Se deja explícito para evitar ambigüedad (podría ajustarse si el dominio usa sábado, pero se documenta).
- **Decisión 5:** Aceptar falta de garantía de hora exacta (Doze/Background). No intentar usar AlarmManager exacto agresivo ni WorkManager con restricciones forzadas.  
  **Justificación:** Prioriza batería/estabilidad y cumple objetivo sin añadir complejidad frágil. Es la solución práctica sin Apple Developer.
- **Decisión 6:** No calcular en segundo plano forzoso tras boot sin datos. Solo reprogramar tras boot cuando sea posible, confiando en reprogramado al inicio de app.  
  **Justificación:** Evita dependencias de sincronización pesada en boot y reduce riesgo de fallos.

## Identified risks

- **Android Doze Mode / App Standby:** La notificación puede retrasarse ligeramente respecto a las 09:00 AM en dispositivos con optimizaciones agresivas de batería. **Mitigación:** Aceptado (limitación de notificaciones locales). No crítico para recordatorio diario.
- **Reinicio de dispositivo sin datos cargados:** Tras `BOOT_COMPLETED`, la app puede no tener pedidos cargados aún para recalcular X. **Mitigación:** Reprogramar al abrir la app; documentar comportamiento. Si no hay datos, no programar ese ciclo.
- **Zona horaria cambia (viaje/cambio DST):** `zonedSchedule` con `timezone` debe recalcular correctamente. **Mitigación:** Reprogramar en cada inicio de app (regenera TZDateTime con zona actual).
- **Permisos denegados (Android 13+):** Usuario puede rechazar `POST_NOTIFICATIONS`. **Mitigación:** Solicitar permiso con explicación razonable, no bloquear funcionalidad core; si denegado, simplemente no programar (o reintentar solo cuando usuario abra app).
- **iOS Background:** `BGAppRefreshTask` no garantiza hora fija. **Mitigación:** Caso aceptado. La solución propuesta (reprogramado al abrir app + local schedule) cubre el caso de uso esperado.