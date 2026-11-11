/// Lo que las facades local-first necesitan del motor de sincronización
/// (SPEC 27): pedirle que corra, sin esperar el resultado.
///
/// Es una interfaz y no el `Sincronizador` concreto para que la capa de datos
/// no dependa del motor, y para que las pruebas puedan pasar un contador en vez
/// de una sincronización de verdad. La implementación real toma el candado y
/// arranca en segundo plano: la escritura local no espera a la red.
abstract class DisparadorDeSincronizacion {
  /// Encola un ciclo de sincronización. Debe ser barato y no lanzar.
  void solicitar();
}
