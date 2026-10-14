import 'dart:async';
import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../data/pedidos_productos_repository.dart';
import '../data/reloj.dart';
import '../models/pedido_producto.dart';

/// ID fijo para la notificación diaria de pedidos que vencen esta semana.
const int kNotificacionPedidosSemanaId = 1001;

/// Payload para navegación desde notificación.
const String kTipoNotificacionPedidosSemana = 'pedidos_semana';

/// Canal de notificación para Android.
const String kCanalPedidosSemanaId = 'pedidos_vencen_semana';
const String kCanalPedidosSemanaNombre = 'Pedidos que vencen esta semana';
const String kCanalPedidosSemanaDescripcion =
    'Recordatorio diario de pedidos con vencimiento esta semana.';

/// Servicio para gestionar notificaciones locales (SPEC 24).
class NotificacionesLocalesService {
  NotificacionesLocalesService({
    required FlutterLocalNotificationsPlugin plugin,
    this.repositorio = const PedidosProductosMockRepository(),
    this.ahoraGetter = _ahoraPorDefecto,
    this.zoneIdGetter = _zoneIdPorDefecto,
    this.onNotificationTapped,
  });

  late final FlutterLocalNotificationsPlugin _plugin;
  final PedidosProductosRepository repositorio;
  final DateTime Function() ahoraGetter;
  final Future<String> Function() zoneIdGetter;
  void Function(String? payload)? onNotificationTapped;

  static final FlutterLocalNotificationsPlugin _pluginPorDefecto =
      FlutterLocalNotificationsPlugin();

  factory NotificacionesLocalesService.porDefecto({
    PedidosProductosRepository repositorio =
        const PedidosProductosMockRepository(),
  }) {
    return NotificacionesLocalesService(
      plugin: _pluginPorDefecto,
      repositorio: repositorio,
    );
  }

  static DateTime _ahoraPorDefecto() => DateTime.now();
  static Future<String> _zoneIdPorDefecto() async =>
      (await FlutterTimezone.getLocalTimezone()).identifier;

  bool _inicializado = false;

  /// Inicializa el plugin de notificaciones locales.
  Future<void> inicializar() async {
    if (_inicializado) return;

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const initSettings = InitializationSettings(
      android: androidInit,
      iOS: iosInit,
    );

    await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (response) {
        onNotificationTapped?.call(response.payload);
        _manejarRespuesta(response);
      },
    );

    await _crearCanalAndroid();
    _inicializado = true;
  }

  Future<void> _crearCanalAndroid() async {
    const androidChannel = AndroidNotificationChannel(
      kCanalPedidosSemanaId,
      kCanalPedidosSemanaNombre,
      description: kCanalPedidosSemanaDescripcion,
      importance: Importance.high,
    );
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(androidChannel);
  }

  /// Solicita permisos. Android 13+ necesita POST_NOTIFICATIONS.
  Future<bool> solicitarPermisos() async {
    if (Platform.isAndroid) {
      final androidImpl = _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      if (androidImpl != null) {
        final concedido = await androidImpl.requestNotificationsPermission();
        return concedido ?? false;
      }
      return true;
    } else if (Platform.isIOS) {
      final iosImpl = _plugin
          .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin>();
      if (iosImpl != null) {
        final concedido = await iosImpl.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        return concedido ?? false;
      }
      return true;
    }
    return true;
  }

  /// Calcula el número de pedidos que vencen esta semana (hoy inclusive,
  /// domingo inclusive por defecto).
  Future<int> calcularPedidosEstaSemana() async {
    final pedidos = await repositorio.listar();
    final hoy = diaCanonico(ahoraEnZonaBase(ahoraGetter()));
    final finSemana = _obtenerFinSemana(hoy);
    var conteo = 0;
    for (final pedido in pedidos) {
      final estado = pedido.estadoEfectivo;
      if (estado == EstadoPedido.entregado ||
          estado == EstadoPedido.cancelado) {
        continue;
      }
      final vencimiento = diaCanonico(pedido.fechaSolicitada);
      if (!vencimiento.isBefore(hoy) && !vencimiento.isAfter(finSemana)) {
        conteo++;
      }
    }
    return conteo;
  }

  /// Obtiene el último día de la semana (domingo por defecto).
  DateTime _obtenerFinSemana(DateTime hoy) {
    // domingo = 7, lunes=1... sábado=6 según DateTime.weekday
    final diaSemana = hoy.weekday; // 1 lunes, 7 domingo
    final diasHastaFin = 7 - diaSemana;
    return hoy.add(Duration(days: diasHastaFin));
  }

  /// Programa la notificación diaria para las 09:00 AM.
  /// Si ya pasó la hora hoy, programa para mañana.
  Future<void> programarNotificacionDiaria({DateTime? ahora}) async {
    await inicializar();
    await _configurarTimezone();

    final momento = ahora ?? ahoraGetter();
    final base = ahoraEnZonaBase(momento);
    final hoy = DateTime(base.year, base.month, base.day);

    var fechaProgramada = DateTime(hoy.year, hoy.month, hoy.day, 9, 0, 0);
    if (base.isAfter(fechaProgramada) ||
        base.isAtSameMomentAs(fechaProgramada)) {
      fechaProgramada = fechaProgramada.add(const Duration(days: 1));
    }

    final conteo = await calcularPedidosEstaSemana();
    if (conteo <= 0) {
      await cancelarNotificacionDiaria();
      return;
    }

    final tz.TZDateTime tzFecha = _convertirATz(fechaProgramada);

    // Cancelar notificación previa antes de programar
    await cancelarNotificacionDiaria();

    const androidDetails = AndroidNotificationDetails(
      kCanalPedidosSemanaId,
      kCanalPedidosSemanaNombre,
      channelDescription: kCanalPedidosSemanaDescripcion,
      importance: Importance.high,
      priority: Priority.high,
    );
    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );
    const details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _plugin.zonedSchedule(
      kNotificacionPedidosSemanaId,
      'Recordatorio de pedidos',
      'Tienes $conteo pedidos que se entregan esta semana',
      tzFecha,
      details,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      // SPEC 24, Decisión 5: se acepta el pequeño retraso de Doze y no se piden
      // alarmas exactas (`SCHEDULE_EXACT_ALARM`/`USE_EXACT_ALARM`). El default
      // del plugin era `exact`, que exige permiso especial y en Android 12+ sin
      // él la programación falla en silencio.
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
      payload: '{"type":"$kTipoNotificacionPedidosSemana"}',
    );

    // Guardar info de última programación (opcional por spec)
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'recordatorio_pedidos_semana.ultima_programacion_yyyyMMdd',
        '${fechaProgramada.year.toString().padLeft(4, '0')}${fechaProgramada.month.toString().padLeft(2, '0')}${fechaProgramada.day.toString().padLeft(2, '0')}',
      );
      await prefs.setString(
        'recordatorio_pedidos_semana.hora_programada_hhmm',
        '0900',
      );
    } catch (_) {
      // No bloquear flujo si no se puede guardar
    }
  }

  /// Cancela la notificación diaria programada.
  Future<void> cancelarNotificacionDiaria() async {
    await _plugin.cancel(kNotificacionPedidosSemanaId);
  }

  Future<void> _configurarTimezone() async {
    tz.initializeTimeZones();
    final zoneId = await zoneIdGetter();
    tz.setLocalLocation(tz.getLocation(zoneId));
  }

  tz.TZDateTime _convertirATz(DateTime fecha) {
    return tz.TZDateTime(
      tz.local,
      fecha.year,
      fecha.month,
      fecha.day,
      fecha.hour,
      fecha.minute,
      fecha.second,
      fecha.millisecond,
      fecha.microsecond,
    );
  }

  void _manejarRespuesta(NotificationResponse response) {
    // Navegación se maneja externamente
  }

  /// Verifica si hay una notificación pendiente (solo para info).
  Future<bool> tieneNotificacionProgramada() async {
    final detalles = await _plugin.pendingNotificationRequests();
    return detalles.any((d) => d.id == kNotificacionPedidosSemanaId);
  }

  /// Obtiene los detalles de la app lanzada desde notificación.
  Future<NotificationAppLaunchDetails?> obtenerDetallesLanzamiento() async {
    return await _plugin.getNotificationAppLaunchDetails();
  }

  /// Obtiene la fecha de última programación guardada (opcional).
  Future<String?> obtenerUltimaProgramacion() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(
        'recordatorio_pedidos_semana.ultima_programacion_yyyyMMdd',
      );
    } catch (_) {
      return null;
    }
  }

  /// Obtiene la hora programada guardada (opcional, por defecto '0900').
  Future<String> obtenerHoraProgramada() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(
            'recordatorio_pedidos_semana.hora_programada_hhmm',
          ) ??
          '0900';
    } catch (_) {
      return '0900';
    }
  }
}


