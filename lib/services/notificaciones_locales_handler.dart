import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../screens/pedidos_productos_screen.dart';
import 'notificaciones_locales_service.dart';

/// Maneja la navegación cuando se toca una notificación local.
class NotificacionesLocalesHandler {
  NotificacionesLocalesHandler({
    required this.service,
    this.navigatorKey,
  }) {
    _configurarNavegacion();
  }

  final NotificacionesLocalesService service;
  final GlobalKey<NavigatorState>? navigatorKey;

  Future<void> inicializar() async {
    await service.inicializar();
    await service.solicitarPermisos();
  }

  void _configurarNavegacion() {
    // Reconfiguramos el servicio para que use el handler de navegación
    (service as dynamic).onNotificationTapped = (String? payload) {
      _navegarDesdePayload(payload);
    };
  }

  /// Revisa si la app fue lanzada desde una notificación (cold start).
  Future<void> verificarLanzamiento() async {
    final detalles = await service.obtenerDetallesLanzamiento();
    if (detalles?.didNotificationLaunchApp ?? false) {
      final payload = detalles?.notificationResponse?.payload;
      _navegarDesdePayload(payload);
    }
  }

  void _navegarDesdePayload(String? payload) {
    if (payload == null) return;
    try {
      final mapa = json.decode(payload);
      final tipo = mapa['type'] as String?;
      if (tipo == kTipoNotificacionPedidosSemana) {
        final nav = navigatorKey?.currentState;
        if (nav == null) return;
        nav.push(
          MaterialPageRoute(
            builder: (context) => const PedidosProductosScreen(
              filtroSemana: true,
            ),
          ),
        );
      }
    } catch (_) {
      // Ignorar payloads inválidos
    }
  }

  /// Reprograma la notificación diaria usando el repositorio de pedidos.
  Future<void> reprogramar() async {
    await service.programarNotificacionDiaria();
  }
}
