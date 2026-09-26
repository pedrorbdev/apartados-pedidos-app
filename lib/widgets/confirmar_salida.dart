import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme/app_colors.dart';

Future<bool> confirmarSalidaSinGuardar(
  BuildContext context, {
  String titulo = 'Descartar cambios',
  String mensaje = 'Hay cambios sin guardar. Si sales ahora se perderán.',
  String textoCancelar = 'Seguir editando',
  String textoConfirmar = 'Salir sin guardar',
}) async {
  final confirmado = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(titulo),
      content: Text(mensaje),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(textoCancelar),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.alert,
            foregroundColor: Colors.white,
          ),
          child: Text(textoConfirmar),
        ),
      ],
    ),
  );
  return confirmado ?? false;
}

mixin ConfirmarSalida<T extends StatefulWidget> on State<T> {
  bool _salirPermitido = false;
  bool _dialogoAbierto = false;

  bool get hayCambios;

  bool get popScopeCanPop => _salirPermitido || !hayCambios;

  void permitirSalida() => setState(() => _salirPermitido = true);

  void onPopInvoked(bool didPop, Object? result) {
    if (didPop) {
      return;
    }
    confirmarSalida();
  }

  Future<void> confirmarSalida() async {
    if (_dialogoAbierto) {
      return;
    }
    _dialogoAbierto = true;
    final descartar = await confirmarSalidaSinGuardar(context);
    _dialogoAbierto = false;
    if (descartar && mounted) {
      await popRoute();
    }
  }

  Future<R?> popRoute<R>([R? resultado]) async {
    permitirSalida();
    await SchedulerBinding.instance.endOfFrame;
    if (mounted) {
      Navigator.pop(context, resultado);
    }
    return resultado;
  }
}
