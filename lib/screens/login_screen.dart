import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/app_colors.dart';
import '../widgets/confirmar_salida.dart';
import '../widgets/decoracion_campo.dart';
import '../widgets/estado_supabase.dart';
import '../widgets/validacion_pedido.dart';


class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.cliente});

  
  final SupabaseClient cliente;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

/// Ancho máximo de la columna de contenido. En un teléfono no se nota —todo es
/// más angosto—, pero en escritorio evita que los dos campos y el botón se
/// estiren a los 700+ px que tiene la ventana: un campo de correo a esa anchura
/// es incómodo de leer y se ve descuidado.
const double _anchoMaximo = 440;

/// El degradado de fondo: ciruela de [AppColors.primary] arriba y teal profundo
/// abajo. Son los dos extremos de la paleta de la app —el ciruela de las barras
/// y el teal de los bordes— puestos en vertical, así el login se reconoce como
/// parte de la app sin ser una pantalla blanca más.
const LinearGradient _degradado = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [AppColors.primary, Color(0xFF004D40)],
);

class _LoginScreenState extends State<LoginScreen> with ConfirmarSalida {
  /// El texto que se ve, dicho al revés del `message` de GoTrue: un
  /// `AuthException` trae el del servidor y a veces la URL del proyecto, y eso no
  /// se muestra en pantalla. La diferencia con un "correo o contraseña
  /// incorrectos" es a propósito —se le dice a la persona que revise **su**
  /// entrada, no qué parte de su entrada falló— y por eso es el mismo para
  /// "no existe esa cuenta" y para "esa contraseña no es".
  static const String _mensajeError =
      'no se pudo iniciar sesión. Revisa el correo y la contraseña.';

  final _formKey = GlobalKey<FormState>();
  final _correoController = TextEditingController();
  final _claveController = TextEditingController();
  bool _conTexto = false;
  bool _entrando = false;
  String? _error;

  /// El ojo de la contraseña. Arranca apagado —la contraseña se oculta, que es
  /// lo que hace una pantalla de acceso— y solo cambia cuando alguien lo pide.
  bool _mostrarClave = false;

  /// Las dos decoraciones del campo de contraseña, resueltas una sola vez.
  ///
  /// Son `late final` y no se arman en `build` porque el `InputDecoration` no
  /// cambia salvo por el ojo: crear uno por reconstrucción es el mismo trabajo
  /// inútil que las cachés de `decoracionCampo` evitan en los formularios (SPEC
  /// 17). La variante visible no es otra función de `decoracionCampo` sino un
  /// `copyWith` sobre la misma, porque todo lo demás —label, ícono, reserva de
  /// error— es idéntico.
  late final InputDecoration _claveOculta = decoracionCampo(
    'Contraseña',
    Icons.lock_outline,
  ).copyWith(
    suffixIcon: IconButton(
      icon: const Icon(Icons.visibility_outlined),
      tooltip: 'Mostrar contraseña',
      onPressed: _alternarClave,
    ),
  );

  late final InputDecoration _claveVisible = decoracionCampo(
    'Contraseña',
    Icons.lock_outline,
  ).copyWith(
    suffixIcon: IconButton(
      icon: const Icon(Icons.visibility_off_outlined),
      tooltip: 'Ocultar contraseña',
      onPressed: _alternarClave,
    ),
  );

  /// "Algún campo tiene texto". Es la regla de `ConfirmarSalida` aplicada a una
  /// pantalla donde perder lo escrito es una molestia y no un dato perdido; la
  /// regla del repo es general y no vale la pena abrirle una excepción.
  ///
  /// **El `pop` de confirmar no saca de acá**, porque esta pantalla es la ruta
  /// raíz y no hay nada debajo que la vuelva a mostrar. Con los campos vacíos el
  /// `canPop` queda en `true` y atrás sale de la app, que sí es lo que se
  /// espera; con texto, atrás pregunta y el login sigue ahí con lo escrito. Es
  /// un diálogo que a veces no hace nada visible, y es el precio de no abrirle
  /// una excepción a la regla.
  @override
  bool get hayCambios => _conTexto;

  List<TextEditingController> get _campos => [
    _correoController,
    _claveController,
  ];

  @override
  void initState() {
    super.initState();
    for (final controller in _campos) {
      controller.addListener(_alEscribir);
    }
  }

  void _alEscribir() {
    final conTexto = _campos.any((c) => c.text.trim().isNotEmpty);
    if (conTexto != _conTexto) {
      setState(() => _conTexto = conTexto);
    }
  }

  void _alternarClave() => setState(() => _mostrarClave = !_mostrarClave);

  @override
  void dispose() {
    for (final controller in _campos) {
      controller
        ..removeListener(_alEscribir)
        ..dispose();
    }
    super.dispose();
  }

  Future<void> _entrar() async {
    // El `AbsorbPointer` del velo ya frena el segundo toque, pero el botón
    // además queda deshabilitado, y son dos barreras distintas para el mismo
    // problema: si una de las dos falla, la otra sigue.
    if (_entrando) {
      return;
    }
    setState(() {
      _entrando = true;
      _error = null;
    });
    try {
      final respuesta = await widget.cliente.auth.signInWithPassword(
        email: _correoController.text.trim(),
        password: _claveController.text,
      );
      // GoTrue no tira cuando el 200 viene sin sesión: devuelve un
      // `AuthResponse` con la sesión en `null` y no pasó nada. Sin este
      // chequeo el velo baja, el botón se rehabilita solo y el login vuelve a
      // pedir la contraseña sin decir por qué.
      if (respuesta.session == null) {
        _reportarError();
      }
    } on AuthException catch (error, pila) {
      debugPrint('Fallo el inicio de sesión: $error');
      debugPrintStack(stackTrace: pila);
      _reportarError();
    } on Exception catch (error, pila) {
      // Una sesión que se cayó a mitad del vuelo, o un almacenamiento local que
      // no responde, no son un `AuthException`: se bancan el mismo mensaje sin
      // decir más.
      debugPrint('Fallo el inicio de sesión: $error');
      debugPrintStack(stackTrace: pila);
      _reportarError();
    } finally {
      if (mounted) {
        setState(() => _entrando = false);
      }
    }
  }

  void _reportarError() {
    if (mounted) {
      setState(() => _error = _mensajeError);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Sin `AppBar`, nadie tiñe la barra de estado y la del tema (clara) dejaría
    // íconos oscuros sobre el ciruela. `SystemUiOverlayStyle.light` es el que
    // los pone blancos mientras esta pantalla es la visible.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.primary,
        body: Stack(
          children: [
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(gradient: _degradado),
              ),
            ),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: _anchoMaximo),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      // El mismo estiramiento que tenía el formulario contra la
                      // ventana: acá el tope es el ancho máximo, así la tarjeta
                      // llena esa medida y no una de más.
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _encabezado(),
                        const SizedBox(height: 20),
                        _tarjeta(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (_entrando) const IndicadorGuardado(mensaje: 'Entrando…'),
          ],
        ),
      ),
    );
  }

  /// El encabezado de marca: el ícono de la app en su círculo y el nombre, en
  /// blanco sobre el degradado.
  ///
  /// Es compacto a propósito. El botón tiene que quedar a la vista en un
  /// viewport de 800 × 600 sin scrollear —así lo miden las pruebas, y así lo
  /// quiere cualquiera en un teléfono—, y todo lo que crezca acá se le resta a
  /// ese presupuesto de altura.
  Widget _encabezado() {
    return Column(
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.2),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: const Icon(
            Icons.shopping_bag,
            size: 36,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'Mercería Trinito',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white,
            fontSize: 24,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        /*Text(
          // El resto de la app habla en voseo —"Revisá la conexión a internet"—,
          // y esta es la primera frase que se lee.
            
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.85),
            fontSize: 14,
          ),
        ),*/
      ],
    );
  }

  /// La tarjeta blanca con el formulario. El borde teal es el mismo de las
  /// tarjetas del shell, para que la puerta se parezca a la casa.
  Widget _tarjeta() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.secondary.withValues(alpha: 0.3)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Form(
        key: _formKey,
        canPop: popScopeCanPop,
        onPopInvokedWithResult: onPopInvoked,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Entrar',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _correoController,
              validator: validarObligatorio,
              keyboardType: TextInputType.emailAddress,
              textCapitalization: TextCapitalization.none,
              autofillHints: const [AutofillHints.email],
              decoration: decoracionCampo('Correo', Icons.mail_outline),
              errorBuilder: errorReservado,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _claveController,
              validator: validarObligatorio,
              obscureText: !_mostrarClave,
              autofillHints: const [AutofillHints.password],
              decoration: _mostrarClave ? _claveVisible : _claveOculta,
              errorBuilder: errorReservado,
              onFieldSubmitted: (_) => _entrar(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              _errorVisible(),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _entrando ? null : _entrar,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                disabledBackgroundColor: AppColors.primary.withValues(
                  alpha: 0.4,
                ),
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              icon: const Icon(Icons.login),
              label: const Text('Entrar'),
            ),
          ],
        ),
      ),
    );
  }

  /// El error con el ícono al lado. El texto arranca en minúscula y eso es
  /// deliberado — es una sola cadena fija, no un mensaje por caso— así que el
  /// ícono es lo que abre la frase.
  Widget _errorVisible() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
      decoration: BoxDecoration(
        color: AppColors.alert.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.alert.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.alert, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _error!,
              style: const TextStyle(color: AppColors.alert, fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }
}
