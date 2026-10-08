# SPEC 16 — Barra de Navegación Inferior

> **Status:** Aprobado
> **Depends on:** SPEC 01 (Pantalla Home), SPEC 02 (Pedidos de Productos), SPEC 03 (Pedidos de Manualidades), SPEC 04 (Apartados)
> **Date:** 2026-09-29
> **Objective:** Los tres módulos pasan a ser tabs de una barra inferior fija de cuatro ítems (Inicio, Productos, Apartados, Manualidades) sobre fondo ciruela, en lugar de la navegación por tarjetas del Home.

## Por qué esta spec

La navegación de la app hoy es un Home con tres tarjetas que empujan cada módulo con `Navigator.push` (`SPEC 01` a `SPEC 04`). Eso obliga a volver con la flecha del `AppBar` para cambiar de módulo y deja las cuatro pantallas de primer nivel al mismo nivel de profundidad, aunque solo tres sean módulos de trabajo.

Una barra inferior hace que el cambio de módulo sea un toque sin perder el estado de la lista en la que estabas: hoy cada `Navigator.push` al volver de un detalle reconstruye el listado y pierde el texto del buscador, el chip de estado y el rango de fechas. Con un `IndexedStack` los cuatro destinos viven a la vez y cada uno conserva lo suyo.

El Home no desaparece: pasa a ser el tab **Inicio**, y sus tarjetas dejan de empujar rutas para cambiar de tab. Si se dejaran empujando, un módulo se alcanzaría por dos caminos distintos —con barra y sin barra— y el `Navigator` tendría dos pilas paralelas sobre los mismos mocks.

## Scope

**In:**

- `lib/screens/app_shell.dart` (nuevo) — `AppShell`: `Scaffold` sin `AppBar` cuyo `body` es un `IndexedStack` con los cuatro destinos y cuyo `bottomNavigationBar` es un `BottomNavigationBar` de fondo `AppColors.primary` con los cuatro ítems en blanco, en el orden de la spec. Incluye el `PopScope` que hace que el botón de atrás de Android vuelva a Inicio.
- `lib/screens/home_screen.dart` — `enum Destino`, `HomeModule.destino` (sustituye a `HomeModule.builder`), `HomeScreen({required this.onIrAModulo})` y el `onTap` de la card que llama al callback en vez de hacer `Navigator.push`.
- `lib/main.dart` — `home: const AppShell()` en lugar de `HomeScreen`.
- `test/validaciones_test.dart` — el grupo nuevo `barra de navegación inferior`.
- `AGENTS.md` — el conteo de pruebas, el párrafo de arquitectura y la descripción de `HomeScreen`.

**Out of scope (for future specs):**

- Persistencia real, Supabase, `auth.uid()` y `created_at`.
- Un quinto destino, un menú lateral, o un `NavigationRail` para tablet y web. La barra de cuatro ítems es de teléfono.
- Rediseñar los cuatro destinos: ni sus `AppBar`, ni sus `FAB`, ni sus listas, ni sus filtros cambian.
- Un badge con contadores (pedidos vencidos, apartados por vencer) sobre los íconos.
- Animación entre tabs, `PageView`, o transiciones propias: el `IndexedStack` corta, como cualquier barra inferior.
- Cambiar la barra a `NavigationBar` de Material 3 o a un `BottomNavigationBarTheme` en `app_theme.dart`. Hay una sola barra y lleva sus colores explícitos.
- Cambios en los mocks, en los modelos o en cualquier pantalla de alta, detalle o historial.

## La barra

```dart
// lib/screens/app_shell.dart

/// Un destino de la barra inferior.
enum Destino { productos, apartados, inicio, manualidades }

class _Pestana {
  final Destino destino;
  final String label;
  final IconData icon;
  const _Pestana(this.destino, this.label, this.icon);
}

/// El orden de la barra es el de la spec, no el de `homeModules`: Inicio abre
/// la barra por la izquierda.
const _pestanas = <_Pestana>[
  _Pestana(Destino.inicio, 'Inicio', Icons.home),
  _Pestana(Destino.productos, 'Productos', Icons.shopping_bag),
  _Pestana(Destino.apartados, 'Apartados', Icons.shopping_cart_checkout),
  _Pestana(Destino.manualidades, 'Manualidades', Icons.checkroom),
];
```

- **Widget:** `BottomNavigationBar`, no `NavigationBar`. Verificado en el SDK de este proyecto (Flutter 3.47.5): `kBottomNavigationBarHeight` sigue siendo 56 y el widget no dibuja la píldora de indicador de Material 3, así que produce exactamente la barra plana que pide la spec. `NavigationBar` son 80px con indicador redondeado y habría que apagarlo.
- **Colores:** `backgroundColor: AppColors.primary`, `selectedItemColor` y `unselectedItemColor` en `Colors.white`, `elevation: 0`. Todos en blanco, como pide la spec. (`showSelectedShadow` ya no existe en el Flutter 3.47.5 de este proyecto; la barra plana se consigue con la elevación en cero.)
- **Distribución:** `type: BottomNavigationBarType.fixed` reparte los cuatro ítems en partes iguales del ancho. Con `shifting` el fondo teñiría el ítem activo.
- **Íconos:** `Icons.shopping_bag`, `Icons.shopping_cart_checkout`, `Icons.home` e `Icons.checkroom`. No existe un ícono de aguja e hilo en `material/icons.dart` ni en `cupertino/icons.dart` (verificado en el SDK): la percha es la señal de costura más cercana que sí existe, y cambiar a un `CustomPaint` por un glifo es trabajo de otra spec.
- **Estado activo:** como los cuatro ítems son blancos, el `BottomNavigationBar` clásico no da ninguna pista de cuál está seleccionado. La etiqueta del destino activo va en negrita, sigue siendo blanca y no agrega un color nuevo a la app.

## El shell

```dart
class AppShell extends StatefulWidget {
  const AppShell({super.key});
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static int get _indiceDe(Destino destino) =>
      _pestanas.indexWhere((p) => p.destino == destino);

  int _indice = _indiceDe(Destino.inicio);

  void _irA(Destino destino) {
    final indice = _indiceDe(destino);
    if (indice < 0 || indice == _indice) return;
    setState(() => _indice = indice);
  }

  Widget _cuerpo(Destino destino) => switch (destino) {
        Destino.productos => const PedidosProductosScreen(),
        Destino.apartados => const ApartadosScreen(),
        Destino.inicio => HomeScreen(onIrAModulo: _irA),
        Destino.manualidades => const ManualidadesScreen(),
      };
}
```

- **Una sola fuente de verdad:** `_pestanas` manda el orden, las etiquetas y los íconos de la barra; el `switch` de `_cuerpo` construye el body. Agregar un destino obliga a tocar los dos, y el `switch` no compila si se olvida uno. Es el mismo criterio que ya usan `EstadoManualidad.values` para los chips y `homeModules` para las cards del Home.
- **`IndexedStack`:** los cuatro cuerpos se construyen y quedan vivos. Es lo que conserva el buscador, el chip de estado, el rango de fechas y el scroll de cada módulo al cambiar de tab, que es la razón de ser de la barra.
- **`Scaffold` anidado:** cada módulo conserva su `Scaffold` interno con su `AppBar` y su `FAB`; el shell solo agrega la barra. El `FAB` de un módulo queda por encima de la barra, que es lo correcto. Ninguna pantalla de módulo se modifica.
- **Destino inicial:** `Destino.inicio`, el Home que hoy es la `home` del `MaterialApp`.
- **`_irA` es no-op si ya estás en el destino**, para que tocar el tab activo no dispare un `setState` inútil.
- **Barra y tarjetas comparten `_irA`:** el tab activo de la barra y la tarjeta del Home que lleva a ese mismo módulo son el mismo gesto.

## El Home como tab

- **`HomeModule` pierde `builder` y gana `destino`.** El mapeo módulo→pantalla pasa a ser el `switch` del shell; dejarlo en los dos lados sería duplicar la tabla de navegación. Las builders privadas se van del Home al shell.
- **`HomeScreen({required this.onIrAModulo})`.** Ningún otro punto del código construye el Home (`main.dart` es el único), así que el callback puede ser requerido: no hace falta una firma con dos comportamientos según quién la llame.
- **La card llama, no empuja.** `onTap: () => onIrAModulo(modulo.destino)`. El Home conserva su `AppBar`, sus tres tarjetas, sus íconos y su paddings: no cambia ni una línea de copy ni un color.

## Botón de atrás

`PopScope` en el shell con `canPop: _indice == _indiceDe(Destino.inicio)`: con Inicio en el medio de la barra, atrás desde un módulo vuelve a Inicio y atrás en Inicio sale de la app, que es lo que el usuario espera de una app con tabs. En Inicio el `canPop` es `true`, así que el comportamiento de siempre no se toca.

El `PopScope` del shell vive en la ruta raíz, así que no interfiere con los `PopScope` de `ConfirmarSalida`: cada uno se registra en la ruta que tiene encima, y atrás siempre consulta la de arriba.

## Implementation plan

1. Crear `lib/screens/app_shell.dart` con `Destino`, `_Pestana`, `_pestanas` y `AppShell` (barra + `IndexedStack` + `PopScope`). `dart analyze lib` limpio.
2. En `lib/screens/home_screen.dart`, agregar `enum Destino`, cambiar `HomeModule` (`builder` → `destino`), sacar las tres builders privadas, y hacer que `HomeScreen` reciba `onIrAModulo` y la card lo ejecute.
3. En `lib/main.dart`, `home: const AppShell()`.
4. En `test/validaciones_test.dart`, el grupo `barra de navegación inferior`: etiquetas y orden, íconos, colores de la barra, destino inicial, cambio de tab, tarjeta del Home que cambia de tab sin empujar ruta, y estado de un módulo que sobrevive al viaje por otro tab. `flutter test` en verde.
5. Actualizar en `AGENTS.md` el conteo de pruebas, el párrafo de arquitectura y la descripción de `HomeScreen`.
6. Verificar con `dart analyze lib test` y `flutter test`, y aplicar `dart format` solo sobre los archivos tocados.

## Acceptance criteria

- [ ] `dart analyze lib test` no reporta errores y toda la suite de `flutter test` está en verde.
- [ ] `main.dart` construye `AppShell` y el Home ya no es la `home` del `MaterialApp`.
- [ ] La barra inferior está pegada al borde inferior, con fondo `AppColors.primary`.
- [ ] Tiene cuatro ítems, en este orden: Inicio, Productos, Apartados, Manualidades.
- [ ] Las cuatro etiquetas y los cuatro íconos son blancos, con la del destino activo en negrita.
- [ ] Los íconos son `home`, `shopping_bag`, `shopping_cart_checkout` y `checkroom`.
- [ ] La app abre en Inicio, con las tres tarjetas del Home.
- [ ] Tocar un ítem de la barra cambia el cuerpo y el `AppBar` de la pantalla activa, y la barra sigue visible.
- [ ] Tocar una tarjeta del Home lleva al tab del módulo y no empuja una ruta: la barra sigue visible.
- [ ] Cada módulo conserva su `AppBar`, su `FAB` y su lista sin cambios.
- [ ] El texto del buscador, el chip de estado y el rango de fechas de un módulo sobreviven a un viaje por otro tab y de vuelta.
- [ ] El botón de atrás desde un módulo vuelve a Inicio, y en Inicio sale de la app.
- [ ] Los flujos que se empujan encima (alta, detalle, historial, abono) tapan la barra y no quedan tabs visibles.
- [ ] El conteo de pruebas, el párrafo de arquitectura y la descripción de `HomeScreen` en `AGENTS.md` quedan actualizados.

## Decisions

- **Sí:** `BottomNavigationBar` y no `NavigationBar`. La spec describe una barra plana y la spec del SDK dice que `NavigationBar` es la versión de Material 3, pero verificado en el código fuente del SDK de este proyecto el clásico no recibe la píldora de indicador y sigue midiendo 56px, que es exactamente lo pedido.
- **Sí:** los cuatro destinos en el orden de la spec. Es lo que pidió el producto; el orden de `homeModules` (que era el de las tarjetas del Home) no obliga a nada. Ver la nota del 4 de octubre al pie de `Decisions`.
- **Sí:** abrir en Inicio. Es la pantalla que hoy es la `home` del `MaterialApp`, así que el primer toque tras instalar la app ve lo mismo que antes.
- **Sí:** `IndexedStack` y no reconstruir el cuerpo en cada cambio de tab. Reconstruir perdería el buscador, el chip y el rango de fechas de cada módulo, que es la razón de la barra.
- **Sí:** etiqueta activa en negrita, sin cambiar de color. Con los cuatro ítems en blanco no hay otra forma de saber dónde estás, y una negrita no introduce un color fuera de la paleta.
- **Sí:** las tarjetas del Home cambian de tab. Un módulo alcanzable por dos caminos —con barra y sin barra— duplicaría el estado en dos pilas de `Navigator` sobre los mismos mocks.
- **Sí:** `HomeModule` cambia `builder` por `destino` y las builders se van al shell. La tabla de navegación vive en un solo archivo.
- **Sí:** `onIrAModulo` requerido. `main.dart` es el único que construye el Home, así que un parámetro opcional con dos comportamientos solo agregaría una rama que nadie ejercita.
- **Sí:** `PopScope` con `canPop` solo en Inicio. Es la conducta esperada de una app con tabs, y en Inicio el comportamiento de siempre queda intacto.
- **Sí:** `Icons.checkroom` para Manualidades. No hay aguja e hilo en ninguno de los dos juegos de íconos del SDK.
- **No:** `NavigationBar` de Material 3, ni un `BottomNavigationBarTheme` en `app_theme.dart`. Hay una sola barra; los colores explícitos se leen en el mismo widget que los usa.
- **No:** ícono activo con color distinto, o una píldora de indicador. La spec dice que los cuatro ítems son blancos.
- **No:** un `CustomPaint` para la aguja e hilo. Se puede hacer, pero es un widget y sus propias pruebas para un detalle de un glifo.
- **No:** badges con contadores sobre los íconos.
- **No:** un `PageView` con transición animada, ni `PageStorageKey` para recordar el scroll de cada tab. El `IndexedStack` ya conserva el estado de los cuatro.
- **No:** tocar los mocks, los modelos, o cualquier pantalla de alta, detalle o historial. Ninguna de ellas sabe que existe una barra.
- **No:** cambiar las etiquetas de los `AppBar` de los módulos ni los títulos de las tarjetas del Home.

> **Nota del 2026-10-04 (cambio de criterio, posterior a la aprobación).** El
> producto cambió el orden: **Inicio abre la barra por la izquierda** y los tres
> módulos quedan a su derecha, en el orden que ya tenían entre sí (Productos,
> Apartados, Manualidades). Antes de este cambio Inicio iba en el tercer lugar.
> Es el único punto de la spec que se movió: no cambia el widget, ni los colores,
> ni el `IndexedStack`, ni el `PopScope` — `_indiceDe(Destino.inicio)` sigue
> resolviendo el destino inicial y el pop, así que el código del shell no lleva
> ni un índice literal. Lo que sí se actualizó con el cambio son las
> aserciones de `currentIndex` del grupo `barra de navegación inferior` de
> `test/validaciones_test.dart`, que leían índices fijos.

## Risks

| Riesgo | Mitigación |
| --- | --- |
| Los cuatro cuerpos se construyen de una al abrir la app, así que cada módulo levanta sus controladores y listas aunque no se los haya visited | Los datos son mocks en memoria y ninguna pantalla registra efectos al construirse: la purga del historial vive en el `initState` de las pantallas de historial, que no son tabs. El costo es despreciable y es el precio de conservar el estado. |
| Un `IndexedStack` construye los cuatro cuerpos aunque el `Offstage` los saque de pantalla, y un body que lanzara en `initState` rompería el arranque de la app | Los cuerpos son `const` salvo el Home, que solo arma un `ListView` sobre una lista `const`. La prueba de "arranca en Inicio" cubre el arranque de los cuatro. |
| Los 304 tests existentes hacen pump de pantallas sueltas (`MaterialApp(home: XScreen())`) y no del shell | Es correcto y no hay que adaptarlos: el shell no cambia ninguna pantalla de módulo. El grupo nuevo hace pump de `AppShell`. |
| `PopScope` en la raíz podría interferir con los `PopScope` de `ConfirmarSalida` | Cada `PopScope` se registra en la ruta que lo envuelve, y atrás siempre consulta la ruta de arriba: la de un detalle, no la del shell. Ninguna prueba de `confirmar_salida_test.dart` pasa por el shell. |
| Con los cuatro ítems blancos, el usuario no sabe qué tab está activo | La etiqueta activa en negrita. Si en la app real no alcanza, un indicador es un cambio de una línea en el mismo widget, no una spec nueva. |
| Los mocks son globales y mutables: cuatro tabs vivos a la vez amplifica el caso de dos listas abiertas sobre la misma fuente | El caso ya existía entre el listado y el detalle, que también viven sobre los mismos mocks y ya se resuelven reemplazando por `id` al volver. Ninguna prueba abre dos módulos a la vez. |
| La barra puede tapar el `FAB` de un módulo o su último ítem en pantallas muy bajas | El `Scaffold` del shell descuenta la barra del `body`, así que el body nunca queda debajo: los FAB y las listas se reacomodan solos. |

## What is **not** in this spec

- Persistencia real, Supabase, `pg_cron` y la auditoría `auth.uid()` / `created_at`.
- Un quinto destino, un menú lateral, o un `NavigationRail` para tablet y web.
- Rediseñar los cuatro destinos: `AppBar`, `FAB`, listas, filtros y copies quedan como están.
- Badges con contadores sobre los íconos.
- Animación o transición entre tabs.
- Cambiar la barra a `NavigationBar` o mover sus colores a `app_theme.dart`.
- Un ícono dibujado a medida para la aguja e hilo.
- Cambios en los mocks, en los modelos o en las pantallas de alta, detalle e historial.

Cada uno de esos, si llega, va en su propia spec.
