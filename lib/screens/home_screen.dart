import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Las cuatro pantallas de primer nivel de la app. El orden de la barra lo
/// define `_pestanas` en el shell, no el de `homeModules`.
enum Destino { productos, apartados, inicio, manualidades }

class HomeModule {
  final String title;
  final String subtitle;
  final IconData icon;

  /// A qué tab de la barra lleva la tarjeta. El módulo→pantalla se resuelve en
  /// el shell, para que la tabla de navegación viva en un solo archivo.
  final Destino destino;

  const HomeModule({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.destino,
  });
}

const homeModules = <HomeModule>[
  HomeModule(
    title: 'Pedidos de Productos',
    subtitle: 'Ventas con fecha de entrega',
    icon: Icons.shopping_cart,
    destino: Destino.productos,
  ),
  HomeModule(
    title: 'Pedidos de Manualidades',
    subtitle: 'Trabajos personalizados',
    icon: Icons.brush,
    destino: Destino.manualidades,
  ),
  HomeModule(
    title: 'Apartados',
    subtitle: 'Pagos parciales con vencimiento',
    icon: Icons.layers,
    destino: Destino.apartados,
  ),
];

/// El tab de Inicio de la barra. Sus tarjetas ya no empujan rutas: cambian de
/// tab, así que un módulo no se alcanza por dos caminos distintos.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onIrAModulo});

  final ValueChanged<Destino> onIrAModulo;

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
            onTap: () => onIrAModulo(module.destino),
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
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 12,
        ),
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
