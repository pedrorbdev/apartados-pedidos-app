import 'package:flutter/material.dart';

import '../models/abono.dart';
import '../models/manualidad.dart';
import '../models/producto_manualidad.dart';
import '../theme/app_colors.dart';
import '../widgets/validacion_pedido.dart';

/// Detalle de solo lectura de un trabajo del historial. Replica la estructura
/// visual del detalle editable sin `Form`, sin `ConfirmarSalida` y sin ningún
/// control: el historial es inmutable y su única salida es la purga.
///
/// Las cards son copias privadas de las del detalle editable, como decidieron
/// SPEC 09, SPEC 11, SPEC 12 y SPEC 13. Si el copy se desincroniza se corrige
/// aquí sin tocar la pantalla editable.
class ManualidadHistorialDetalleScreen extends StatelessWidget {
  const ManualidadHistorialDetalleScreen({super.key, required this.manualidad});

  final Manualidad manualidad;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detalle del historial'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: _EstadoBadge(estado: manualidad.estadoEfectivo),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _CabeceraCard(manualidad: manualidad),
            const SizedBox(height: 16),
            _ResumenFinancieroCard(manualidad: manualidad),
            const SizedBox(height: 16),
            _AbonosCard(manualidad: manualidad),
            const SizedBox(height: 16),
            _ProductosCard(manualidad: manualidad),
          ],
        ),
      ),
    );
  }
}

class _CabeceraCard extends StatelessWidget {
  const _CabeceraCard({required this.manualidad});

  final Manualidad manualidad;

  @override
  Widget build(BuildContext context) {
    final telefono = manualidad.telefono ?? '';
    final sinTelefono = telefono.trim().isEmpty;
    final cierre = manualidad.fechaCierre;
    return Card(
      elevation: 0,
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              manualidad.cliente,
              style: const TextStyle(
                color: AppColors.text,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              Manualidad.resumenProductos(manualidad.productos ?? []),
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
                  sinTelefono ? 'Sin teléfono' : telefono,
                  style: TextStyle(
                    color: sinTelefono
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
                  'Registrado por: ${manualidad.creadoPor}',
                  style: const TextStyle(color: AppColors.text),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${manualidad.id} · '
              '${cierre == null ? 'Sin fecha de cierre' : 'Cerrado el ${formatearFecha(cierre)}'}',
              style: TextStyle(color: AppColors.text.withValues(alpha: 0.7)),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResumenFinancieroCard extends StatelessWidget {
  const _ResumenFinancieroCard({required this.manualidad});

  final Manualidad manualidad;

  @override
  Widget build(BuildContext context) {
    final costo = manualidad.costoCalculado;
    final saldo = manualidad.saldo;
    final etiquetaSaldo = switch (saldo) {
      null => null,
      final valor when valor < 0 => 'Saldo a favor del cliente',
      final valor when valor == 0 => 'Estado de cuenta',
      _ => 'Saldo pendiente',
    };
    final avisos = <_Aviso>[];
    if (saldo != null && saldo < 0) {
      avisos.add(
        const _Aviso(
          texto:
              'Hay más dinero pagado que el costo del pedido. Ajusta el costo, '
              'el anticipo o elimina abonos para cuadrarlo.',
        ),
      );
    }
    if (saldo == 0 && costo != null && !(manualidad.pagado ?? false)) {
      avisos.add(
        const _Aviso(
          texto: 'El trabajo está pagado por completo.',
          color: AppColors.primary,
          icono: Icons.check_circle_outline,
        ),
      );
    }
    if (saldo == null && manualidad.abonos.isNotEmpty) {
      avisos.add(
        const _Aviso(
          texto: 'El trabajo no tiene costo definido, los abonos solo se acumulan.',
        ),
      );
    }
    if (manualidad.pagado ?? false) {
      avisos.add(
        const _Aviso(
          texto: 'Marcaste este trabajo como pagado.',
          color: AppColors.primary,
          icono: Icons.check_circle_outline,
        ),
      );
    }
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
            if (costo == null) ...[
              const Text(
                'Sin costo definido',
                style: TextStyle(
                  color: AppColors.alert,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
            ] else
              _FilaResumen(etiqueta: 'Costo', valor: formatearMonto(costo)),
            _FilaResumen(
              etiqueta: 'Anticipo',
              valor: manualidad.anticipo == null
                  ? 'Sin anticipo'
                  : formatearMonto(manualidad.anticipo!),
            ),
            _FilaResumen(
              etiqueta: 'Total abonado',
              valor: formatearMonto(manualidad.totalAbonado),
            ),
            if (saldo != null)
              _FilaResumen(
                etiqueta: etiquetaSaldo!,
                valor: formatearMonto(saldo.abs()),
                destacado: true,
                color: saldo < 0 ? AppColors.alert : AppColors.primary,
              ),
            for (final aviso in avisos) ...[
              const SizedBox(height: 8),
              _AvisoResumen(
                texto: aviso.texto,
                color: aviso.color,
                icono: aviso.icono,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Aviso {
  const _Aviso({
    required this.texto,
    this.color = AppColors.alert,
    this.icono = Icons.warning_amber_rounded,
  });

  final String texto;
  final Color color;
  final IconData icono;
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
  const _AbonosCard({required this.manualidad});

  final Manualidad manualidad;

  @override
  Widget build(BuildContext context) {
    final abonos = manualidad.abonos.asMap().entries.toList()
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

/// Los productos son la diferencia de fondo con el historial de pedidos: en
/// una manualidad el costo no es un número guardado sino la suma de estas filas,
/// así que sin ellas el resumen financiero no se puede auditar.
class _ProductosCard extends StatelessWidget {
  const _ProductosCard({required this.manualidad});

  final Manualidad manualidad;

  @override
  Widget build(BuildContext context) {
    final productos = manualidad.productos ?? [];
    return Card(
      elevation: 0,
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Productos (${productos.length})',
              style: const TextStyle(
                color: AppColors.text,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 12),
            if (productos.isEmpty)
              const Text(
                'Sin productos registrados',
                style: TextStyle(color: AppColors.text),
              )
            else
              for (final producto in productos)
                _FilaProducto(producto: producto),
          ],
        ),
      ),
    );
  }
}

class _FilaProducto extends StatelessWidget {
  const _FilaProducto({required this.producto});

  final ProductoManualidad producto;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  producto.nombre,
                  style: const TextStyle(
                    color: AppColors.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (producto.nota.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    producto.nota,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.text.withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              producto.costo == null
                  ? 'Sin costo'
                  : formatearMonto(producto.costo!),
              style: const TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EstadoBadge extends StatelessWidget {
  const _EstadoBadge({required this.estado});

  final EstadoManualidad estado;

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
