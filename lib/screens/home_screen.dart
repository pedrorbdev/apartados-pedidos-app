import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'apartados_screen.dart';
import 'manualidades_screen.dart';
import 'pedidos_productos_screen.dart';

class HomeModule {
  final String title;
  final String subtitle;
  final IconData icon;
  final WidgetBuilder? builder;
  const HomeModule({
    required this.title,
    required this.subtitle,
    required this.icon,
    this.builder,
  });
}

const homeModules = <HomeModule>[
  HomeModule(
    title: 'Pedidos de Productos',
    subtitle: 'Ventas con fecha de entrega',
    icon: Icons.shopping_cart,
    builder: _pedidosProductosBuilder,
  ),
  HomeModule(
    title: 'Pedidos de Manualidades',
    subtitle: 'Trabajos personalizados',
    icon: Icons.brush,
    builder: _manualidadesBuilder,
  ),
  HomeModule(
    title: 'Apartados',
    subtitle: 'Pagos parciales con vencimiento',
    icon: Icons.layers,
    builder: _apartadosBuilder,
  ),
];

Widget _pedidosProductosBuilder(BuildContext context) =>
    const PedidosProductosScreen();

Widget _manualidadesBuilder(BuildContext context) =>
    const ManualidadesScreen();

Widget _apartadosBuilder(BuildContext context) => const ApartadosScreen();

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pedidos y Apartados')),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: homeModules.length,
        separatorBuilder: (context, index) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final module = homeModules[index];
          return _ModuleCard(module: module);
        },
      ),
    );
  }
}

class _ModuleCard extends StatelessWidget {
  const _ModuleCard({required this.module});

  final HomeModule module;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: Colors.white,
      child: ListTile(
        onTap: module.builder == null
            ? null
            : () => Navigator.of(context).push(
                  MaterialPageRoute(builder: module.builder!),
                ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        leading: Icon(module.icon, color: AppColors.primary, size: 32),
        title: Text(
          module.title,
          style: const TextStyle(
            color: AppColors.text,
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Text(
          module.subtitle,
          style: const TextStyle(color: AppColors.text),
        ),
      ),
    );
  }
}
