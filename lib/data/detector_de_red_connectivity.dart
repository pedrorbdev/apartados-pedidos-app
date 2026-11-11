import 'package:connectivity_plus/connectivity_plus.dart';

import 'detector_de_red.dart';

/// El [DetectorDeRed] real de la app: `connectivity_plus` (SPEC 27).
///
/// Solo mira interfaces (`wifi`, `mobile`, `ethernet`, `vpn`, …), no hace una
/// petición: puede decir "hay red" en un portal cautivo o con el servidor
/// caído. Eso no rompe nada, porque el viaje de sincronización también falla
/// limpio y deja el estado de "sin conexión"; lo que no puede es garantizar que
/// el servidor responda.
class DetectorDeRedConnectivity implements DetectorDeRed {
  DetectorDeRedConnectivity({Connectivity? connectivity})
    : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  @override
  Future<bool> hayRed() async =>
      _hayRed(await _connectivity.checkConnectivity());

  @override
  Stream<bool> get cambios => _connectivity.onConnectivityChanged.map(_hayRed);

  /// La lista nunca viene vacía: sin red trae un único
  /// [ConnectivityResult.none]. Cualquier otra interfaz cuenta como red.
  static bool _hayRed(List<ConnectivityResult> resultados) =>
      resultados.any((resultado) => resultado != ConnectivityResult.none);
}
