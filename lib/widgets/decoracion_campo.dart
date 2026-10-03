import 'package:flutter/material.dart';

/// Dos líneas de `bodySmall` (12 x 1.33), el alto que necesitan los mensajes
/// de error más largos del formulario de pedido.
const double altoErrorReservado = 32;

/// Cachés de decoraciones (SPEC 17).
///
/// Los parámetros de cada función son los únicos que cambian el resultado, así
/// que la misma combinación devuelve siempre la misma instancia. Sin esto cada
/// pulsación de teclado construía un `InputDecoration` y un `Icon` nuevos por
/// campo —siete por formulario—, que es trabajo de asignación que se repite en
/// cada reconstrucción para producir algo idéntico.
///
/// El mapa es global y vive para toda la app a propósito: las combinaciones son
/// las de los formularios del proyecto, una decena o así, así que no crece con
/// las pantallas que se vayan abriendo.
final Map<(String, IconData, bool), InputDecoration> _cacheConReserva = {};
final Map<(String, IconData, String?), InputDecoration> _cacheConAyuda = {};

/// Decoración compartida de los campos del formulario.
///
/// Cuando [reservaError] es `true` deja bajo el campo un hueco del alto de
/// [altoErrorReservado] para que el mensaje de error aparezca ahí, en su lugar,
/// y no desplace los campos de abajo. Solo hay que reservarlo en los campos
/// con validador: los que no pueden fallar nunca cambian de alto.
InputDecoration decoracionCampo(
  String label,
  IconData icon, {
  bool reservaError = true,
}) {
  return _cacheConReserva.putIfAbsent(
    (label, icon, reservaError),
    () => InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon),
      helper: reservaError ? const SizedBox(height: altoErrorReservado) : null,
    ),
  );
}

/// Decoración de los campos que reservan **una** línea de ayuda en vez del hueco
/// de [altoErrorReservado].
///
/// Es la forma de las cinco formas anteriores a `decoracionCampo`
/// (AGENTS.md, "las otras cinco formas reservan una sola línea"), y por eso no
/// es un caso de `decoracionCampo` con `reservaError: false`: ahí no hay
/// `helperText`, y acá sí, con su `helperMaxLines: 1`.
InputDecoration decoracionConAyuda(
  String label,
  IconData icon, {
  String? helper,
}) {
  return _cacheConAyuda.putIfAbsent(
    (label, icon, helper),
    () => InputDecoration(
      labelText: label,
      helperText: helper,
      helperMaxLines: 1,
      prefixIcon: Icon(icon),
    ),
  );
}

/// `errorBuilder` de los campos que usan [decoracionCampo]: fija el alto del
/// mensaje para que coincida con el hueco reservado. El texto hereda el
/// `errorStyle` que le aplica el `InputDecorator`.
Widget errorReservado(BuildContext context, String? mensaje) {
  return ConstrainedBox(
    constraints: const BoxConstraints(minHeight: altoErrorReservado),
    child: Text(
      mensaje ?? '',
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    ),
  );
}
