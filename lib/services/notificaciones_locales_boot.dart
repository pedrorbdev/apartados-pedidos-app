import 'package:flutter/services.dart';

/// Manejador para reprogramar notificaciones tras reinicio del dispositivo (BOOT_COMPLETED).
/// En Flutter, el boot receiver se registra nativamente. Este archivo sirve como referencia
/// y para pruebas; la implementación real requiere registrar un BroadcastReceiver en Android.
class NotificacionesLocalesBoot {
  static const platform = MethodChannel('com.example.pedidos_apartados_app/boot');

  /// Reprograma las notificaciones tras boot.
  /// Retorna true si se reprogramó correctamente.
  static Future<bool> reprogramarTrasBoot() async {
    try {
      final resultado = await platform.invokeMethod('reprogramarNotificaciones');
      return resultado == true;
    } on PlatformException {
      return false;
    }
  }
}
