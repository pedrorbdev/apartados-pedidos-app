import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Velo de "guardando": lo que la pantalla pone mientras una
/// escritura va a la red. Junto con [LecturaFallida] son las dos caras de lo
/// mismo —el módulo 1 ya no tiene fuente en memoria, así que cada ida a la base
/// puede tardar o fallar y la pantalla tiene que decirlo en vez de quedarse en
/// blanco— y por eso viven en el mismo archivo.
///
/// Va como hijo **directo** de un `Stack` y cubre toda la pantalla: un
/// `ColoredBox` translúcido para tapar lo que hay abajo y un `AbsorbPointer`
/// alrededor para que nadie pueda tocar la pantalla mientras el alta o la
/// edición sigue en vuelo. Sin el `AbsorbPointer` se podrían abrir dos altas a
/// la vez por el mismo botón.
///
/// No muestra el texto de un error: el velo desaparece al terminar la espera y
/// el error se reporta aparte, con [LecturaFallida] para la lectura y un
/// `SnackBar` para la escritura.
class IndicadorGuardado extends StatelessWidget {
  const IndicadorGuardado({super.key, this.mensaje = 'Guardando…'});

  final String mensaje;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: AbsorbPointer(
        child: ColoredBox(
          color: Colors.white54,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 12),
                Text(mensaje, style: const TextStyle(color: AppColors.text)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Lo que se ve cuando la **lectura** falló: un mensaje y un botón para
/// reintentar. Sin esto la lista se queda girando el indicador para siempre,
/// porque `_pedidos == null` no distingue "todavía no respondió" de "no
/// respondió nunca".
///
/// El reintento no reescribe nada: vuelve a pedir la lista.
class LecturaFallida extends StatelessWidget {
  const LecturaFallida({
    super.key,
    required this.onReintentar,
    this.detalle,
    this.que = 'los pedidos',
  });

  final VoidCallback onReintentar;

  /// La excepción, para que quien depura sepa qué pasó. No se muestra cruda en
  /// el mensaje principal: es larga y no le dice nada a quien usa la app.
  final String? detalle;

  /// Qué se intentó leer, ya con artículo: `'los apartados'`. Va en el mensaje
  /// porque el mismo panel lo usan módulos distintos y "no se pudo leer" sin
  /// decir de qué no dice nada. El default es el módulo 1, para que su pantalla
  /// y sus pruebas digan exactamente lo mismo sin pasar el parámetro.
  final String que;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 48, color: AppColors.alert),
            const SizedBox(height: 12),
            Text(
              'No se pudieron leer $que',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.text,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Revisá la conexión a internet e intentá de nuevo.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.text),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: onReintentar,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: const BorderSide(color: AppColors.primary),
              ),
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }
}
