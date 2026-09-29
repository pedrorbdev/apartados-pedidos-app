import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Dos líneas de `bodySmall` (12 x 1.33), el alto que necesitan los mensajes
/// de error más largos del formulario de pedido.
const double altoErrorReservado = 32;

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
  return InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon, color: AppColors.primary),
    filled: true,
    fillColor: Colors.white,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide.none,
    ),
    helper: reservaError ? const SizedBox(height: altoErrorReservado) : null,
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
