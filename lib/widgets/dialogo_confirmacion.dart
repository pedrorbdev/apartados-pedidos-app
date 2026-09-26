import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

Future<bool> confirmarAccion(
  BuildContext context, {
  required String titulo,
  required String mensaje,
  required String textoConfirmar,
  String? detalle,
  String textoCancelar = 'Cancelar',
  IconData icono = Icons.help_outline,
  Color color = AppColors.alert,
}) async {
  final confirmado = await showDialog<bool>(
    context: context,
    builder: (_) => DialogoConfirmacion(
      titulo: titulo,
      mensaje: mensaje,
      detalle: detalle,
      textoConfirmar: textoConfirmar,
      textoCancelar: textoCancelar,
      icono: icono,
      color: color,
    ),
  );
  return confirmado ?? false;
}

class DialogoConfirmacion extends StatelessWidget {
  const DialogoConfirmacion({
    super.key,
    required this.titulo,
    required this.mensaje,
    required this.textoConfirmar,
    this.detalle,
    this.textoCancelar = 'Cancelar',
    this.icono = Icons.help_outline,
    this.color = AppColors.alert,
  });

  final String titulo;
  final String mensaje;
  final String? detalle;
  final String textoConfirmar;
  final String textoCancelar;
  final IconData icono;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
      contentPadding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icono, color: color, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              titulo,
              style: const TextStyle(
                color: AppColors.text,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            mensaje,
            style: const TextStyle(
              color: AppColors.text,
              fontSize: 15,
              height: 1.4,
            ),
          ),
          if (detalle != null) ...[
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, size: 18, color: color),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      detalle!,
                      style: TextStyle(
                        color: color,
                        fontSize: 13.5,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          style: TextButton.styleFrom(foregroundColor: AppColors.text),
          child: Text(textoCancelar),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          style: FilledButton.styleFrom(
            backgroundColor: color,
            foregroundColor: Colors.white,
          ),
          child: Text(textoConfirmar),
        ),
      ],
    );
  }
}
