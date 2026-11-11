import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../models/apartado.dart';
import '../models/manualidad.dart';
import '../models/pedido_producto.dart';
import 'apartado_mapeo.dart';
import 'apartados_sqlite_repository.dart';
import 'apartados_supabase_repository.dart';
import 'cola_cambios.dart';
import 'detector_de_red.dart';
import 'disparador_sincronizacion.dart';
import 'estado_de_sincronizacion.dart';
import 'manualidad_mapeo.dart';
import 'manualidades_sqlite_repository.dart';
import 'manualidades_supabase_repository.dart';
import 'pedido_producto_mapeo.dart';
import 'pedidos_productos_sqlite_repository.dart';
import 'pedidos_productos_supabase_repository.dart';
import 'reloj.dart';

/// El motor de sincronización de SPEC 27.
///
/// **Push:** recorre `cambios_pendientes` en orden (`id` ascendente) y sube cada
/// uno; recién cuando el servidor confirma, saca la fila de la cola. Un fallo
/// deja el cambio pendiente y corta el ciclo: lo que no subió no se pierde.
///
/// **Pull:** reconsulta los tres módulos completos y aplica last-write-wins por
/// `actualizado_en` contra lo local. No pisa —ni inserta, ni borra— un registro
/// que tenga un cambio pendiente: ese todavía no llegó al servidor y la copia
/// local es la buena.
///
/// **Last-write-wins en las dos direcciones.** No alcanza con comparar en el
/// pull: antes de pisar un registro remoto, el push lee su versión y, si el
/// remoto es más nuevo, descarta el cambio local y aplica el remoto. Si solo se
/// comparara al bajar, la edición vieja de un dispositivo apagado ganaría al
/// encenderse y pisar la nueva.
///
/// El estado es público para el shell (`sinConexion`, `pendientes`,
/// `sincronizando`, `ultimaSincronizacion`) y [revision] sube **solo** cuando el
/// pull cambió algo, que es la señal con la que las listas se repintan.
class Sincronizador extends ChangeNotifier
    implements DisparadorDeSincronizacion, EstadoDeSincronizacion {
  Sincronizador({
    required this.baseDatos,
    required this.cola,
    required this.pedidosLocales,
    required this.apartadosLocales,
    required this.manualidadesLocales,
    required this.pedidosRemotos,
    required this.apartadosRemotos,
    required this.manualidadesRemotos,
    DetectorDeRed? red,
  }) : red = red ?? const DetectorDeRedSiempreEnLinea();

  final Database baseDatos;
  final ColaCambios cola;

  final PedidosProductosSqliteRepository pedidosLocales;
  final ApartadosSqliteRepository apartadosLocales;
  final ManualidadesSqliteRepository manualidadesLocales;

  final PedidosProductosSupabaseRepository pedidosRemotos;
  final ApartadosSupabaseRepository apartadosRemotos;
  final ManualidadesSupabaseRepository manualidadesRemotos;

  final DetectorDeRed red;

  bool _sinConexion = false;
  bool _sincronizando = false;
  int _pendientes = 0;
  int _revision = 0;
  DateTime? _ultimaSincronizacion;

  /// No hay red (o el último intento no pudo hablar con el servidor).
  @override
  bool get sinConexion => _sinConexion;

  /// Cuántos cambios esperan subir. Se recalcula al final de cada ciclo.
  @override
  int get pendientes => _pendientes;

  bool get sincronizando => _sincronizando;

  /// Sello del último ciclo que llegó al final. La hora en que la app y la nube
  /// quedaron alineadas.
  DateTime? get ultimaSincronizacion => _ultimaSincronizacion;

  /// Sube solo cuando el pull insertó, actualizó o borró algo en local.
  int get revision => _revision;

  /// La escritura local pide un ciclo sin esperarlo: la pantalla no se bloquea
  /// con la red.
  @override
  void solicitar() {
    unawaited(sincronizar());
  }

  /// Corre un ciclo completo. Si ya hay uno en curso, no arranca otro.
  ///
  /// El candado es lo que permite que los cuatro disparadores (arranque,
  /// escritura, red recuperada y temporizador) se pisen sin duplicar viajes ni
  /// escribir dos veces el mismo cambio.
  Future<void> sincronizar() async {
    if (_sincronizando) return;
    _sincronizando = true;
    _notificar();

    try {
      if (!await red.hayRed()) {
        _sinConexion = true;
        return;
      }
      _sinConexion = false;

      if (!await _push()) {
        // Un cambio no subió: no se baja nada, para no mezclar una foto vieja
        // del servidor con un pendiente local. Queda para el próximo ciclo.
        _sinConexion = true;
        return;
      }

      await _pull();
      _ultimaSincronizacion = ahoraEnZonaBase();
    } catch (_) {
      // El sincronizador nunca tumba la pantalla: si el servidor no responde,
      // la app sigue con SQLite y se reintenta en el próximo disparo. Los
      // pendientes siguen en la cola porque solo se quitan al confirmar.
      _sinConexion = true;
    } finally {
      _sincronizando = false;
      _pendientes = await cola.contarPendientes();
      _notificar();
    }
  }

  // ---------------------------------------------------------------- push

  /// Sube la cola en orden. Devuelve `false` si algún cambio no subió, en cuyo
  /// caso los siguientes tampoco: el orden es parte del contrato (el alta de un
  /// padre va antes que su edición y que su borrado).
  Future<bool> _push() async {
    final cambios = await cola.pendientes();
    for (final cambio in cambios) {
      final subido = switch (cambio.tipo) {
        TipoCambio.pedido => await _subirPedido(cambio),
        TipoCambio.apartado => await _subirApartado(cambio),
        TipoCambio.manualidad => await _subirManualidad(cambio),
      };
      if (!subido) return false;
      await cola.quitar(baseDatos, cambio.id);
    }
    return true;
  }

  Future<bool> _subirPedido(CambioPendiente cambio) async {
    try {
      final remoto = await pedidosRemotos.obtener(cambio.registroId);

      if (cambio.operacion == OperacionCambio.eliminar) {
        if (remoto == null) {
          // Ya no está allá (o nunca subió): se borra en local y listo.
          await _borrarPedidoLocal(cambio.registroId);
          return true;
        }
        if (_remotoGana(cambio.actualizadoEn, remoto.actualizadoEn)) {
          // El borrado local pierde: el remoto se editó después. Se descarta el
          // borrado y se aplica la versión remota.
          await _aplicarPedidoRemoto(remoto);
          return true;
        }
        await pedidosRemotos.eliminar(cambio.registroId);
        await _borrarPedidoLocal(cambio.registroId);
        return true;
      }

      if (remoto != null && _remotoGana(cambio.actualizadoEn, remoto.actualizadoEn)) {
        await _aplicarPedidoRemoto(remoto);
        return true;
      }

      final modelo = pedidoDesdePayload(cambio.payload!);
      if (remoto == null) {
        await pedidosRemotos.crear(modelo);
      } else {
        await pedidosRemotos.actualizar(modelo);
      }
      return true;
    } on Exception {
      return false;
    }
  }

  Future<bool> _subirApartado(CambioPendiente cambio) async {
    try {
      final remoto = await apartadosRemotos.obtener(cambio.registroId);

      if (cambio.operacion == OperacionCambio.eliminar) {
        if (remoto == null) {
          await _borrarApartadoLocal(cambio.registroId);
          return true;
        }
        if (_remotoGana(cambio.actualizadoEn, remoto.actualizadoEn)) {
          await _aplicarApartadoRemoto(remoto);
          return true;
        }
        await apartadosRemotos.eliminar(cambio.registroId);
        await _borrarApartadoLocal(cambio.registroId);
        return true;
      }

      if (remoto != null && _remotoGana(cambio.actualizadoEn, remoto.actualizadoEn)) {
        await _aplicarApartadoRemoto(remoto);
        return true;
      }

      final modelo = apartadoDesdePayload(cambio.payload!);
      if (remoto == null) {
        await apartadosRemotos.crear(modelo);
      } else {
        await apartadosRemotos.actualizar(modelo);
      }
      return true;
    } on Exception {
      return false;
    }
  }

  Future<bool> _subirManualidad(CambioPendiente cambio) async {
    try {
      final remoto = await manualidadesRemotos.obtener(cambio.registroId);

      if (cambio.operacion == OperacionCambio.eliminar) {
        if (remoto == null) {
          await _borrarManualidadLocal(cambio.registroId);
          return true;
        }
        if (_remotoGana(cambio.actualizadoEn, remoto.actualizadoEn)) {
          await _aplicarManualidadRemota(remoto);
          return true;
        }
        await manualidadesRemotos.eliminar(cambio.registroId);
        await _borrarManualidadLocal(cambio.registroId);
        return true;
      }

      if (remoto != null && _remotoGana(cambio.actualizadoEn, remoto.actualizadoEn)) {
        await _aplicarManualidadRemota(remoto);
        return true;
      }

      final modelo = manualidadDesdePayload(cambio.payload!);
      if (remoto == null) {
        await manualidadesRemotos.crear(modelo);
      } else {
        await manualidadesRemotos.actualizar(modelo);
      }
      return true;
    } on Exception {
      return false;
    }
  }

  // ---------------------------------------------------------------- pull

  /// Trae los tres módulos y aplica lo que sea más nuevo que lo local.
  ///
  /// La cola se relee **después** de cada consulta a Supabase y no una sola vez
  /// al empezar: así una escritura del usuario que ocurrió mientras la lista
  /// viajaba también queda protegida. El resto de la ventana —entre la relectura
  /// y la escritura local— es el mismo hilo de la app y no puede intercalarse.
  Future<void> _pull() async {
    var huboCambios = false;

    huboCambios = await _pullPedidos() || huboCambios;
    huboCambios = await _pullApartados() || huboCambios;
    huboCambios = await _pullManualidades() || huboCambios;

    if (huboCambios) _revision++;
  }

  Future<bool> _pullPedidos() async {
    final remotos = await pedidosRemotos.listar(incluirCerrados: true);
    final pendientes = _clavesPendientes(await cola.pendientes());
    final locales = {
      for (final pedido in await pedidosLocales.listar(incluirCerrados: true))
        pedido.id: pedido,
    };
    final idsRemotos = {for (final pedido in remotos) pedido.id};
    var huboCambios = false;

    await baseDatos.transaction((txn) async {
      for (final remoto in remotos) {
        if (tieneCambioPendiente(pendientes, TipoCambio.pedido, remoto.id)) {
          continue;
        }
        final local = locales[remoto.id];
        if (local == null ||
            esMasNuevo(remoto.actualizadoEn, local.actualizadoEn)) {
          await pedidosLocales.guardarRemoto(txn, remoto);
          huboCambios = true;
        }
      }

      for (final local in locales.values) {
        if (idsRemotos.contains(local.id)) continue;
        if (tieneCambioPendiente(pendientes, TipoCambio.pedido, local.id)) {
          continue;
        }
        // Estaba en local, ya no está en el servidor y no hay nada pendiente:
        // lo borraron en otro dispositivo.
        await pedidosLocales.eliminarEn(txn, local.id);
        huboCambios = true;
      }
    });

    return huboCambios;
  }

  Future<bool> _pullApartados() async {
    final remotos = await apartadosRemotos.listar();
    final pendientes = _clavesPendientes(await cola.pendientes());
    final locales = {
      for (final apartado in await apartadosLocales.listar())
        apartado.id: apartado,
    };
    final idsRemotos = {for (final apartado in remotos) apartado.id};
    var huboCambios = false;

    await baseDatos.transaction((txn) async {
      for (final remoto in remotos) {
        if (tieneCambioPendiente(pendientes, TipoCambio.apartado, remoto.id)) {
          continue;
        }
        final local = locales[remoto.id];
        if (local == null ||
            esMasNuevo(remoto.actualizadoEn, local.actualizadoEn)) {
          await apartadosLocales.guardarRemoto(txn, remoto);
          huboCambios = true;
        }
      }

      for (final local in locales.values) {
        if (idsRemotos.contains(local.id)) continue;
        if (tieneCambioPendiente(pendientes, TipoCambio.apartado, local.id)) {
          continue;
        }
        await apartadosLocales.eliminarEn(txn, local.id);
        huboCambios = true;
      }
    });

    return huboCambios;
  }

  Future<bool> _pullManualidades() async {
    final remotos = await manualidadesRemotos.listar();
    final pendientes = _clavesPendientes(await cola.pendientes());
    final locales = {
      for (final manualidad in await manualidadesLocales.listar())
        manualidad.id: manualidad,
    };
    final idsRemotos = {for (final manualidad in remotos) manualidad.id};
    var huboCambios = false;

    await baseDatos.transaction((txn) async {
      for (final remoto in remotos) {
        if (tieneCambioPendiente(pendientes, TipoCambio.manualidad, remoto.id)) {
          continue;
        }
        final local = locales[remoto.id];
        if (local == null ||
            esMasNuevo(remoto.actualizadoEn, local.actualizadoEn)) {
          await manualidadesLocales.guardarRemoto(txn, remoto);
          huboCambios = true;
        }
      }

      for (final local in locales.values) {
        if (idsRemotos.contains(local.id)) continue;
        if (tieneCambioPendiente(pendientes, TipoCambio.manualidad, local.id)) {
          continue;
        }
        await manualidadesLocales.eliminarEn(txn, local.id);
        huboCambios = true;
      }
    });

    return huboCambios;
  }

  // ------------------------------------------------------------- helpers

  static Set<String> _clavesPendientes(List<CambioPendiente> cambios) => {
    for (final cambio in cambios) _clave(cambio.tipo, cambio.registroId),
  };

  static String _clave(TipoCambio tipo, String registroId) =>
      '${tipo.name}:$registroId';

  /// `true` si ese registro tiene un cambio que todavía no subió. En ese caso el
  /// pull no lo toca: la copia local es la que el usuario acaba de escribir.
  static bool tieneCambioPendiente(
    Set<String> pendientes,
    TipoCambio tipo,
    String registroId,
  ) => pendientes.contains(_clave(tipo, registroId));

  /// `true` si el sello remoto es estrictamente posterior al local. Iguales no
  /// cuentan: no hay nada que cambiar y no se sube [revision] por gusto.
  ///
  /// Un sello remoto nulo (fila vieja, anterior a la migración) nunca gana: se
  /// prefiere conservar la copia local antes que pisarla con una versión sin
  /// fecha.
  static bool esMasNuevo(DateTime? remoto, DateTime? local) {
    if (remoto == null) return false;
    if (local == null) return true;
    return remoto.isAfter(local);
  }

  static bool _remotoGana(DateTime selloLocal, DateTime? selloRemoto) =>
      selloRemoto != null && selloRemoto.isAfter(selloLocal);

  Future<void> _aplicarPedidoRemoto(PedidoProducto pedido) async {
    await baseDatos.transaction((txn) => pedidosLocales.guardarRemoto(txn, pedido));
    _revision++;
  }

  Future<void> _aplicarApartadoRemoto(Apartado apartado) async {
    await baseDatos.transaction(
      (txn) => apartadosLocales.guardarRemoto(txn, apartado),
    );
    _revision++;
  }

  Future<void> _aplicarManualidadRemota(Manualidad manualidad) async {
    await baseDatos.transaction(
      (txn) => manualidadesLocales.guardarRemoto(txn, manualidad),
    );
    _revision++;
  }

  Future<void> _borrarPedidoLocal(String id) async {
    await baseDatos.transaction((txn) => pedidosLocales.eliminarEn(txn, id));
  }

  Future<void> _borrarApartadoLocal(String id) async {
    await baseDatos.transaction((txn) => apartadosLocales.eliminarEn(txn, id));
  }

  Future<void> _borrarManualidadLocal(String id) async {
    await baseDatos.transaction(
      (txn) => manualidadesLocales.eliminarEn(txn, id),
    );
  }

  void _notificar() {
    if (!hasListeners) return;
    notifyListeners();
  }
}
