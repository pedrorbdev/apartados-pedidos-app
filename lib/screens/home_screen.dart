import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'manualidades_screen.dart';

class HomeModule {
  final String title;
  final String subtitle;
  final IconData icon;
  const HomeModule({
    required this.title,
    required this.subtitle,
    required this.icon,
  });
}

const homeModules = <HomeModule>[
  HomeModule(
    title: 'Pedidos de Productos',
    subtitle: 'Ventas con fecha de entrega',
    icon: Icons.shopping_cart,
  ),
  HomeModule(
    title: 'Pedidos de Manualidades',
    subtitle: 'Trabajos personalizados',
    icon: Icons.brush,
  ),
  HomeModule(
    title: 'Apartados',
    subtitle: 'Pagos parciales con vencimiento',
    icon: Icons.layers,
  ),
];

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
          return _ModuleCard(
            module: module,
            onTap: () {
              if (module.title == 'Pedidos de Manualidades') {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const ManualidadesScreen(),
                  ),
                );
              }
            },
          );
        },
      ),
    );
  }
}

class _ModuleCard extends StatelessWidget {
  const _ModuleCard({required this.module, required this.onTap});

  final HomeModule module;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: Colors.white,
      child: ListTile(
        onTap: onTap,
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
