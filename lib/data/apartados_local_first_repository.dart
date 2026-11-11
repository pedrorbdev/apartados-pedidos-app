import 'package:sqflite/sqflite.dart';

import '../models/apartado.dart';
import 'apartado_mapeo.dart';
import 'apartados_repository.dart';
import 'apartados_sqlite_repository.dart';
import 'cola_cambios.dart';
import 'disparador_sincronizacion.dart';
import 'reloj.dart';

/// La fuente local-first del módulo Apartados (SPEC 27).
///
/// **Lee** delegando en [ApartadosSqliteRepository] —SQLite es la única fuente
/// de lectura— y **escribe** primero en local, estampando `actualizado_en`, y
/// dejando el cambio en la cola de pendientes de la misma transacción. El push
/// lo hace el sincronizador después.
///
/// Un borrado solo deja un tombstone: [listar] filtra esos ids y el borrado
/// físico ocurre cuando el push confirma.
class ApartadosLocalFirstRepository implements ApartadosRepository {
  ApartadosLocalFirstRepository({
    required this.local,
    required this.cola,
    this.disparador,
  });

  final ApartadosSqliteRepository local;
  final ColaCambios cola;

  /// Opcional a propósito, igual que en los otros dos módulos: la escritura no
  /// depende de que haya motor de sincronización.
  final DisparadorDeSincronizacion? disparador;

  static const TipoCambio _tipo = TipoCambio.apartado;

  Database get _baseDatos => local.baseDatos;

  @override
  Future<List<Apartado>> listar() async {
    final apartados = await local.listar();
    final borrados = await cola.idsPendientesDeEliminar(_tipo);
    if (borrados.isEmpty) return apartados;
    return [
      for (final apartado in apartados)
        if (!borrados.contains(apartado.id)) apartado,
    ];
  }

  @override
  Future<Apartado> crear(Apartado apartado) async {
    final conSello = apartado.copyWith(actualizadoEn: ahoraEnZonaBase());
    final creado = await _baseDatos.transaction((txn) async {
      final nuevo = await local.crearEn(txn, conSello);
      await _encolar(txn, nuevo, OperacionCambio.crear);
      return nuevo;
    });
    _disparar();
    return creado;
  }

  @override
  Future<Apartado> actualizar(Apartado apartado) async {
    final conSello = apartado.copyWith(actualizadoEn: ahoraEnZonaBase());
    final guardado = await _baseDatos.transaction((txn) async {
      final actualizado = await local.actualizarEn(txn, conSello);
      await _encolar(txn, actualizado, OperacionCambio.actualizar);
      return actualizado;
    });
    _disparar();
    return guardado;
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
    Apartado apartado,
    OperacionCambio operacion,
  ) => cola.encolar(
    ejecutor,
    tipo: _tipo,
    registroId: apartado.id,
    operacion: operacion,
    actualizadoEn: apartado.actualizadoEn!,
    payload: payloadDesdeApartado(apartado),
  );

  void _disparar() => disparador?.solicitar();
}
