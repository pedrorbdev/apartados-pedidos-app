import 'package:flutter/foundation.dart';

/// Lo que el shell necesita mostrar del motor de sincronización (SPEC 27 §3.9):
/// si está sin conexión y cuántos cambios esperan subir.
///
/// Es una interfaz y no el [Sincronizador] concreto por la misma razón que
/// `DisparadorDeSincronizacion`: el shell no tiene por qué conocer el motor, y
/// las pruebas de UI pueden pasar un `ChangeNotifier` de dos getters sin abrir
/// una base SQLite ni hablar con Supabase.
abstract class EstadoDeSincronizacion implements Listenable {
  /// No hay red, o el último ciclo no pudo hablar con el servidor.
  bool get sinConexion;

  /// Cuántos cambios locales esperan subir.
  int get pendientes;
}
