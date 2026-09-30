import 'package:flutter/material.dart';

import '../models/abono.dart';
import '../models/pedido_producto.dart';
import '../theme/app_colors.dart';
import '../widgets/validacion_pedido.dart';

/// Detalle de solo lectura de un pedido del historial. Replica la estructura
/// visual del detalle editable sin `Form`, sin `ConfirmarSalida` y sin ningún
/// control: el historial es inmutable y su única salida es la purga.
class PedidoProductoHistorialDetalleScreen extends StatelessWidget {
  const PedidoProductoHistorialDetalleScreen({super.key, required this.pedido});

  final PedidoProducto pedido;

  @override
  Widget build(BuildContext context) {
    final cierre = pedido.fechaCierre;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detalle del historial'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(child: _EstadoBadge(estado: pedido.estadoEfectivo)),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              elevation: 0,
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pedido.cliente,
                      style: const TextStyle(
                        color: AppColors.text,
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      pedido.producto,
                      style: const TextStyle(color: AppColors.text),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(
                          Icons.phone_outlined,
                          size: 16,
                          color: AppColors.text,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          pedido.telefono ?? 'Sin teléfono',
                          style: TextStyle(
                            color: pedido.telefono == null
                                ? AppColors.text.withValues(alpha: 0.6)
                                : AppColors.text,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(
                          Icons.person_outline,
                          size: 16,
                          color: AppColors.text,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Registrado por: ${pedido.usuarioCreador}',
                          style: const TextStyle(color: AppColors.text),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${pedido.id} · '
                      '${cierre == null ? 'Sin fecha de cierre' : 'Cerrado el ${formatearFecha(cierre)}'}',
                      style: TextStyle(
                        color: AppColors.text.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            _ResumenFinancieroCard(pedido: pedido),
            const SizedBox(height: 16),
            _AbonosCard(pedido: pedido),
          ],
        ),
      ),
    );
  }
}

class _ResumenFinancieroCard extends StatelessWidget {
  const _ResumenFinancieroCard({required this.pedido});

  final PedidoProducto pedido;

  @override
  Widget build(BuildContext context) {
    final saldo = pedido.saldo;
    final etiquetaSaldo = switch (saldo) {
      null => null,
      final valor when valor < 0 => 'Saldo a favor del cliente',
      final valor when valor == 0 => 'Estado de cuenta',
      _ => 'Saldo pendiente',
    };
    return Card(
      elevation: 0,
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Resumen financiero',
              style: TextStyle(
                color: AppColors.text,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 12),
            if (saldo == null) ...[
              const Text(
                'Sin costo definido',
                style: TextStyle(
                  color: AppColors.alert,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
            ] else
              _FilaResumen(
                etiqueta: 'Costo',
                valor: formatearMonto(pedido.costo!),
              ),
            _FilaResumen(
              etiqueta: 'Anticipo',
              valor: pedido.anticipo == null
                  ? 'Sin anticipo'
                  : formatearMonto(pedido.anticipo!),
            ),
            _FilaResumen(
              etiqueta: 'Total abonado',
              valor: formatearMonto(pedido.totalAbonado),
            ),
            if (saldo != null)
              _FilaResumen(
                etiqueta: etiquetaSaldo!,
                valor: saldo < 0
                    ? formatearMonto(saldo.abs())
                    : formatearMonto(saldo),
                destacado: true,
                color: saldo < 0 ? AppColors.alert : AppColors.primary,
              ),
            if (pedido.saldoNegativo) ...[
              const SizedBox(height: 8),
              const _AvisoResumen(
                texto:
                    'Hay más dinero pagado que el costo del pedido. Ajusta el '
                    'costo, el anticipo o elimina abonos para cuadrarlo.',
              ),
            ] else if (saldo == 0 && pedido.costo != null) ...[
              const SizedBox(height: 8),
              const _AvisoResumen(
                texto: 'El pedido está pagado por completo.',
                color: AppColors.primary,
                icono: Icons.check_circle_outline,
              ),
            ] else if (saldo == null && pedido.abonos.isNotEmpty) ...[
              const SizedBox(height: 8),
              const _AvisoResumen(
                texto:
                    'El pedido no tiene costo definido, los abonos solo se '
                    'acumulan.',
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AvisoResumen extends StatelessWidget {
  const _AvisoResumen({
    required this.texto,
    this.color = AppColors.alert,
    this.icono = Icons.warning_amber_rounded,
  });

  final String texto;
  final Color color;
  final IconData icono;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icono, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              texto,
              style: TextStyle(color: color, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilaResumen extends StatelessWidget {
  const _FilaResumen({
    required this.etiqueta,
    required this.valor,
    this.destacado = false,
    this.color,
  });

  final String etiqueta;
  final String valor;
  final bool destacado;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            etiqueta,
            style: TextStyle(
              color: AppColors.text,
              fontWeight: destacado ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          Text(
            valor,
            style: TextStyle(
              color: color ?? AppColors.text,
              fontWeight: destacado ? FontWeight.bold : FontWeight.normal,
              fontSize: destacado ? 16 : 14,
            ),
          ),
        ],
      ),
    );
  }
}

class _AbonosCard extends StatelessWidget {
  const _AbonosCard({required this.pedido});

  final PedidoProducto pedido;

  @override
  Widget build(BuildContext context) {
    final abonos = pedido.abonos.asMap().entries.toList()
      ..sort((a, b) => b.value.fecha.compareTo(a.value.fecha));

    return Card(
      elevation: 0,
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Abonos (${abonos.length})',
              style: const TextStyle(
                color: AppColors.text,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 12),
            if (abonos.isEmpty)
              const Text(
                'Sin abonos registrados',
                style: TextStyle(color: AppColors.text),
              )
            else
              for (final entrada in abonos) _FilaAbono(abono: entrada.value),
          ],
        ),
      ),
    );
  }
}

class _FilaAbono extends StatelessWidget {
  const _FilaAbono({required this.abono});

  final Abono abono;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              const Icon(
                Icons.payments_outlined,
                size: 16,
                color: AppColors.text,
              ),
              const SizedBox(width: 4),
              Text(
                formatearFecha(abono.fecha),
                style: const TextStyle(color: AppColors.text),
              ),
            ],
          ),
          Text(
            formatearMonto(abono.monto),
            style: const TextStyle(
              color: AppColors.text,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _EstadoBadge extends StatelessWidget {
  const _EstadoBadge({required this.estado});

  final EstadoPedido estado;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: estado.color,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        estado.label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
