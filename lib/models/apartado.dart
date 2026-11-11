import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/reloj.dart';
import '../theme/app_colors.dart';
import 'abono.dart';
import 'producto_apartado.dart';

enum ApartadoEstado {
  activo('Activo'),
  retrasado('Retrasado');

  const ApartadoEstado(this.label);

  final String label;

  Color get color => AppColors.alert;
}

const Object _sinCambio = Object();

class Apartado {
  final String id;
  final String cliente;
  final String creadoPor;
  final DateTime fechaCreacion;
  final DateTime vencimiento;
  final String telefono;
  final List<ProductoApartado> productos;
  final List<Abono> abonos;

  /// Sello de auditoría: cuándo pasó al historial. Nulo mientras el apartado
  /// tiene saldo pendiente. No es editable ni se muestra fuera del historial.
  final DateTime? fechaCierre;

  /// Versión de la fila para el last-write-wins de la sincronización (SPEC 27).
  /// La estampa el repositorio local-first en cada alta y edición —nunca el
  /// formulario— y es la misma que viaja a Supabase en `actualizado_en`. Nula
  /// solo en un modelo que todavía no pasó por un repositorio.
  final DateTime? actualizadoEn;

  const Apartado({
    required this.id,
    required this.cliente,
    required this.creadoPor,
    required this.fechaCreacion,
    required this.vencimiento,
    this.telefono = '',
    this.productos = const [],
    this.abonos = const [],
    this.fechaCierre,
    this.actualizadoEn,
  });

  // id, creadoPor y fechaCreacion quedan fuera: son de auditoría y el id es la
  // clave con la que el listado reemplaza el registro cuando el detalle
  // devuelve uno nuevo.
  Apartado copyWith({
    String? cliente,
    String? telefono,
    DateTime? vencimiento,
    List<ProductoApartado>? productos,
    List<Abono>? abonos,
    Object? fechaCierre = _sinCambio,
    Object? actualizadoEn = _sinCambio,
  }) {
    return Apartado(
      id: id,
      cliente: cliente ?? this.cliente,
      creadoPor: creadoPor,
      fechaCreacion: fechaCreacion,
      vencimiento: vencimiento ?? this.vencimiento,
      telefono: telefono ?? this.telefono,
      productos: productos ?? this.productos,
      abonos: abonos ?? this.abonos,
      fechaCierre: fechaCierre == _sinCambio
          ? this.fechaCierre
          : fechaCierre as DateTime?,
      actualizadoEn: actualizadoEn == _sinCambio
          ? this.actualizadoEn
          : actualizadoEn as DateTime?,
    );
  }

  static double redondearMonto(double monto) =>
      (monto * 100).roundToDouble() / 100;

  // Regla del README: la fecha de vencimiento no se ingresa, se calcula
  // sumando exactamente 2 meses a la fecha de creación. Vive acá para que el
  // alta la precargue. Recorta contra el último día del mes destino:
  // 31/12/2026 -> 28/02/2027.
  static DateTime vencimientoPorDefecto(DateTime fechaCreacion) {
    final mesDestino = fechaCreacion.month + 2;
    final anioDestino = fechaCreacion.year + (mesDestino - 1) ~/ 12;
    final mes = (mesDestino - 1) % 12 + 1;
    final ultimoDia = DateTime(anioDestino, mes + 1, 0).day;
    final dia = fechaCreacion.day > ultimoDia ? ultimoDia : fechaCreacion.day;
    return DateTime(anioDestino, mes, dia);
  }

  // El total ya no se guarda: se deriva de los productos.
  double get total {
    final suma = productos.fold<double>(0, (acc, p) => acc + p.costo);
    return redondearMonto(suma);
  }

  double get totalAbonado =>
      abonos.fold<double>(0, (suma, abono) => suma + abono.monto);

  // Nunca negativo: un abono nunca puede superar el total, y el recorte es la
  // red que lo garantiza.
  double get saldo => math.max(0, redondearMonto(total - totalAbonado));

  // '' si la lista está vacía, el nombre si tiene uno,
  // '<nombre> y N más' si tiene varios. Mismo criterio que
  // Manualidad.resumenProductos.
  String get resumenProductos {
    if (productos.isEmpty) {
      return '';
    }
    if (productos.length == 1) {
      return productos.first.nombre;
    }
    return '${productos.first.nombre} y ${productos.length - 1} más';
  }

  // Estado estrictamente automático (README): no se modifica a mano.
  // El día de vencimiento entero sigue Activo; Retrasado empieza al día
  // siguiente. La comparación es por día de calendario y por el reloj de la
  // zona compartida, no por el del dispositivo (ver `reloj.dart`).
  // El saldo cubierto no es un estado visible: solo decide si el apartado
  // cierra (ver `esCerrado`).
  ApartadoEstado get estado {
    if (esDiaAnterior(vencimiento, ahoraEnZonaBase())) {
      return ApartadoEstado.retrasado;
    }
    return ApartadoEstado.activo;
  }

  // En un apartado el estado nunca se guarda: el cierre se deriva del saldo.
  // Un saldo cubierto no cambia el badge (que lee `estado`), pero sí manda el
  // apartado al historial, así que el listado y el historial tienen que leer
  // este mismo criterio.
  bool get esCerrado => saldo <= 0;

  /// Rótulo del historial y de su detalle. Un apartado llega ahí porque su
  /// saldo tocó cero, así que ahí nunca se lee "Activo" ni "Retrasado": se lee
  /// "Liquidado", aunque el vencimiento todavía no haya llegado.
  String get etiquetaHistorial => esCerrado ? 'Liquidado' : estado.label;

  /// El ciruela de las acciones (el mismo del aviso "El apartado quedó
  /// saldado"), no el carmesí de alerta con el que se pintan Activo y
  /// Retrasado: en el historial el estado es un cierre, no un aviso.
  Color get colorHistorial => esCerrado ? AppColors.primary : estado.color;
}
