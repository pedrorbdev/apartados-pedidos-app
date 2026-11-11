/// El chequeo de red que usa el sincronizador (SPEC 27).
///
/// Es una interfaz para que la capa de datos no dependa de `connectivity_plus`
/// y para que las pruebas puedan decir "no hay red" —y simular la recuperación—
/// sin tocar el dispositivo. La implementación real es
/// `DetectorDeRedConnectivity`; la de por defecto asume que hay red, que es lo
/// que quieren las pruebas que no se ocupan de la conectividad.
abstract class DetectorDeRed {
  /// `true` si hay una interfaz de red con salida a internet.
  Future<bool> hayRed();

  /// Emite cada vez que cambia la conectividad: `true` cuando aparece una
  /// interfaz y `false` cuando se cae. Es lo que dispara la sincronización al
  /// recuperar la red (SPEC 27).
  Stream<bool> get cambios;
}

/// La implementación de por defecto: siempre en línea y sin cambios.
///
/// El motor la usa cuando nadie le pasa otra cosa. Es deliberadamente optimista:
/// si no hay red, el primer viaje falla y el estado de "sin conexión" se pinta
/// igual, sin depender de un plugin en las pruebas.
class DetectorDeRedSiempreEnLinea implements DetectorDeRed {
  const DetectorDeRedSiempreEnLinea();

  @override
  Future<bool> hayRed() async => true;

  @override
  Stream<bool> get cambios => const Stream<bool>.empty();
}
