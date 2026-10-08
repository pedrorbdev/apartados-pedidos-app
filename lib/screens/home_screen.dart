import 'package:flutter/material.dart';

import '../data/sesion.dart';
import '../theme/app_colors.dart';
import '../widgets/dialogo_confirmacion.dart';

/// Las cuatro pantallas de primer nivel de la app. El orden de la barra lo
/// define `barraPestanas` en `widgets/barra_inferior.dart`, no el de
/// `homeModules`.
enum Destino { productos, apartados, inicio, manualidades, usuarios }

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

List<HomeModule> _obtenerModulos() {
  final esAdmin = rolUsuarioActual().isAdmin;
  final lista = List<HomeModule>.from(homeModules);
  if (esAdmin) {
    lista.add(
      const HomeModule(
        title: 'Usuarios',
        subtitle: 'Crear y administrar cuentas',
        icon: Icons.manage_accounts,
        destino: Destino.usuarios,
      ),
    );
  }
  return lista;
}

/// El tab de Inicio de la barra. Sus tarjetas cambian de tab, excepto la de
/// Usuarios: SPEC 23 §4 la hace empujar su pantalla, que no está en la barra.
/// En ningún caso un módulo se alcanza por dos caminos distintos.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onIrAModulo, this.onCerrarSesion});

  final ValueChanged<Destino> onIrAModulo;

  /// SPEC 22 §5.4. Qué hacer cuando alguien confirma que quiere cerrar sesión:
  /// `signOut()` + `limpiarFirmas()`, la cláusura que `main()` arma porque es
  /// el único lugar donde hay un `SupabaseClient`.
  ///
  /// Es nulo en el camino de arranque de `MainApp` —que no tiene sesión que
  /// cerrar—, y ahí no se pinta el botón: un `IconButton` de logout que no
  /// cierra nada es peor que no tenerlo.
  final VoidCallback? onCerrarSesion;

  /// La única ruta de diálogo de la pantalla, vía `confirmarAccion`. El
  /// diálogo ya devolvió (y se cerró) cuando se invoca [onCerrarSesion], que
  /// por eso no necesita `BuildContext` ni `Navigator`: el `Principal` cambia
  /// solo al recibir `signedOut`.
  Future<void> _confirmarCierre(BuildContext context) async {
    final cerrar = onCerrarSesion;
    if (cerrar == null) {
      return;
    }
    final confirmado = await confirmarAccion(
      context,
      titulo: '¿Cerrar sesión?',
      mensaje:
          'Vas a salir de la app. Tendrás que entrar otra vez con tu correo '
          'y tu contraseña.',
      textoConfirmar: 'Cerrar sesión',
      textoCancelar: 'Seguir editando',
      icono: Icons.logout,
      color: AppColors.alert,
    );
    if (confirmado) {
      cerrar();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pedidos y Apartados'),
        actions: [
          if (onCerrarSesion != null)
            IconButton(
              icon: const Icon(Icons.logout),
              tooltip: 'Cerrar sesión',
              onPressed: () => _confirmarCierre(context),
            ),
        ],
      ),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _obtenerModulos().length,
        separatorBuilder: (context, index) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final module = _obtenerModulos()[index];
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
