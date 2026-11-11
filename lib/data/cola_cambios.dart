import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'base_datos_sqlite.dart';

/// Los tres registros padre que viajan por la cola (SPEC 27).
///
/// Los nombres son los que acepta el `CHECK` de [tablaCambiosPendientes]: la
/// cola es la que decide a qué repositorio Supabase va cada fila.
enum TipoCambio { pedido, apartado, manualidad }

/// Lo que le pasó al registro desde la última subida.
enum OperacionCambio { crear, actualizar, eliminar }

/// Una fila de [tablaCambiosPendientes] ya leída.
///
/// El `payload` llega decodificado a propósito: el sincronizador necesita el
/// modelo, no el JSON, y así la decodificación vive en un solo lugar.
class CambioPendiente {
  const CambioPendiente({
    required this.id,
    required this.tipo,
    required this.registroId,
    required this.operacion,
    required this.actualizadoEn,
    this.payload,
  });

  /// Orden de subida: es el `AUTOINCREMENT` de la fila.
  final int id;
  final TipoCambio tipo;
  final String registroId;
  final OperacionCambio operacion;

  /// JSON del modelo completo. Nulo en [OperacionCambio.eliminar]: no hay nada
  /// que mandar, solo el id que hay que borrar.
  final Map<String, dynamic>? payload;

  /// La versión con la que compite este cambio en el last-write-wins.
  final DateTime actualizadoEn;

  factory CambioPendiente.desdeFila(Map<String, Object?> fila) {
    final payload = fila['payload'] as String?;
    return CambioPendiente(
      id: fila['id'] as int,
      tipo: TipoCambio.values.byName(fila['tipo'] as String),
      registroId: fila['registro_id'] as String,
      operacion: OperacionCambio.values.byName(fila['operacion'] as String),
      actualizadoEn: DateTime.parse(
        fila['actualizado_en'] as String,
      ).toLocal(),
      payload: payload == null
          ? null
          : jsonDecode(payload) as Map<String, dynamic>,
    );
  }
}

/// La cola de cambios pendientes (outbox) de SPEC 27.
///
/// Una sola fila por registro, garantizada por el índice único
/// `(tipo, registro_id)` del esquema v2: dos escrituras seguidas del mismo
/// pedido dejan una sola fila con el último payload, no dos que subirían la
/// versión vieja después de la nueva.
///
/// Los métodos aceptan un [DatabaseExecutor] para que la facade los llame
/// dentro de la misma transacción que escribe el registro: o quedan los dos
/// —registro y cambio— o no queda ninguno.
class ColaCambios {
  ColaCambios({required this.baseDatos});

  final Database baseDatos;

  /// Deja —o reemplaza— el cambio pendiente de un registro.
  ///
  /// **Un alta que se edita antes de subir sigue siendo un alta.** Si la cola
  /// degradara la fila a `actualizar`, el push no tendría nada que actualizar
  /// allá y el registro se quedaría solo en el teléfono. Por eso se conserva
  /// `crear` y solo se refresca el payload.
  ///
  /// La fila no se borra y se reinserta: se actualiza en su lugar para que el
  /// `id` no cambie y el orden de subida siga siendo el de la primera escritura.
  Future<void> encolar(
    DatabaseExecutor ejecutor, {
    required TipoCambio tipo,
    required String registroId,
    required OperacionCambio operacion,
    required DateTime actualizadoEn,
    Map<String, dynamic>? payload,
  }) async {
    final existente = await ejecutor.query(
      tablaCambiosPendientes,
      columns: ['id', 'operacion'],
      where: 'tipo = ? AND registro_id = ?',
      whereArgs: [tipo.name, registroId],
      limit: 1,
    );

    final operacionFinal =
        existente.isNotEmpty &&
            existente.first['operacion'] == OperacionCambio.crear.name &&
            operacion == OperacionCambio.actualizar
        ? OperacionCambio.crear
        : operacion;

    final valores = <String, Object?>{
      'tipo': tipo.name,
      'registro_id': registroId,
      'operacion': operacionFinal.name,
      'payload': payload == null ? null : jsonEncode(payload),
      'actualizado_en': actualizadoEn.toUtc().toIso8601String(),
    };

    if (existente.isEmpty) {
      await ejecutor.insert(tablaCambiosPendientes, valores);
      return;
    }
    await ejecutor.update(
      tablaCambiosPendientes,
      valores,
      where: 'id = ?',
      whereArgs: [existente.first['id']],
    );
  }

  /// Los ids de [tipo] que están borrados localmente y esperan confirmación.
  ///
  /// La facade los usa para que un tombstone no se siga viendo en la lista:
  /// el borrado físico no ocurre hasta que el push confirma (SPEC 27).
  Future<Set<String>> idsPendientesDeEliminar(TipoCambio tipo) async {
    final filas = await baseDatos.query(
      tablaCambiosPendientes,
      columns: ['registro_id'],
      where: 'tipo = ? AND operacion = ?',
      whereArgs: [tipo.name, OperacionCambio.eliminar.name],
    );
    return {for (final fila in filas) fila['registro_id'] as String};
  }

  /// Todo lo pendiente, en orden de subida (`id` ascendente).
  Future<List<CambioPendiente>> pendientes() async {
    final filas = await baseDatos.query(
      tablaCambiosPendientes,
      orderBy: 'id ASC',
    );
    return [
      for (final fila in filas) CambioPendiente.desdeFila(fila),
    ];
  }

  /// Cuántos cambios esperan subir. Es el número que muestra el shell.
  Future<int> contarPendientes() async {
    final filas = await baseDatos.rawQuery(
      'SELECT COUNT(*) AS total FROM $tablaCambiosPendientes',
    );
    return Sqflite.firstIntValue(filas) ?? 0;
  }

  /// Saca de la cola un cambio ya confirmado por el servidor.
  Future<void> quitar(DatabaseExecutor ejecutor, int id) async {
    await ejecutor.delete(
      tablaCambiosPendientes,
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
