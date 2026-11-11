import 'package:sqflite/sqflite.dart';

import '../models/manualidad.dart';
import 'cola_cambios.dart';
import 'disparador_sincronizacion.dart';
import 'manualidad_mapeo.dart';
import 'manualidades_repository.dart';
import 'manualidades_sqlite_repository.dart';
import 'reloj.dart';

/// La fuente local-first del módulo Pedidos de Manualidades (SPEC 27).
///
/// **Lee** delegando en [ManualidadesSqliteRepository] —SQLite es la única
/// fuente de lectura— y **escribe** primero en local, estampando
/// `actualizado_en`, y dejando el cambio en la cola de pendientes de la misma
/// transacción. El push lo hace el sincronizador después.
///
/// Las imágenes se siguen guardando como archivo local + ruta de objeto en la
/// columna: la subida del archivo la hace el push con el repositorio Supabase
/// existente, y la reescritura canónica de la ruta queda fuera de SPEC 27.
class ManualidadesLocalFirstRepository implements ManualidadesRepository {
  ManualidadesLocalFirstRepository({
    required this.local,
    required this.cola,
    this.disparador,
  });

  final ManualidadesSqliteRepository local;
  final ColaCambios cola;

  /// Opcional a propósito, igual que en los otros dos módulos: la escritura no
  /// depende de que haya motor de sincronización.
  final DisparadorDeSincronizacion? disparador;

  static const TipoCambio _tipo = TipoCambio.manualidad;

  Database get _baseDatos => local.baseDatos;

  @override
  Future<List<Manualidad>> listar() async {
    final manualidades = await local.listar();
    final borrados = await cola.idsPendientesDeEliminar(_tipo);
    if (borrados.isEmpty) return manualidades;
    return [
      for (final manualidad in manualidades)
        if (!borrados.contains(manualidad.id)) manualidad,
    ];
  }

  @override
  Future<Manualidad> crear(Manualidad manualidad) async {
    final conSello = manualidad.copyWith(actualizadoEn: ahoraEnZonaBase());
    final creada = await _baseDatos.transaction((txn) async {
      final nueva = await local.crearEn(txn, conSello);
      await _encolar(txn, nueva, OperacionCambio.crear);
      return nueva;
    });
    _disparar();
    return creada;
  }

  @override
  Future<Manualidad> actualizar(Manualidad manualidad) async {
    final conSello = manualidad.copyWith(actualizadoEn: ahoraEnZonaBase());
    final guardada = await _baseDatos.transaction((txn) async {
      final actualizada = await local.actualizarEn(txn, conSello);
      await _encolar(txn, actualizada, OperacionCambio.actualizar);
      return actualizada;
    });
    _disparar();
    return guardada;
  }

  @override
  Future<void> eliminar(String id) async {
    await _baseDatos.transaction(
      (txn) => cola.encolar(
        txn,
        tipo: _tipo,
        registroId: id,
        operacion: OperacionCambio.eliminar,
        actualizadoEn: ahoraEnZonaBase(),
      ),
    );
    _disparar();
  }

  Future<void> _encolar(
    DatabaseExecutor ejecutor,
    Manualidad manualidad,
    OperacionCambio operacion,
  ) => cola.encolar(
    ejecutor,
    tipo: _tipo,
    registroId: manualidad.id,
    operacion: operacion,
    actualizadoEn: manualidad.actualizadoEn!,
    payload: payloadDesdeManualidad(manualidad),
  );

  void _disparar() => disparador?.solicitar();
}
