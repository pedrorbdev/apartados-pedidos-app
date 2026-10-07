import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/app_colors.dart';
import '../widgets/confirmar_salida.dart';
import '../widgets/decoracion_campo.dart';
import '../widgets/estado_supabase.dart';
import '../widgets/validacion_pedido.dart';

/// SPEC 22 §5.1. La pantalla que sustituye al shell mientras no hay sesión.
///
/// **No hay enlace de registro, ni de "olvidé mi contraseña", ni de "Crear
/// cuenta".** No es un conspicuo faltante: la política es que solo el admin crea
/// cuentas, y una pantalla que ofrece algo que la app no puede hacer es peor que
/// una que no lo ofrece.
///
/// **No navega al entrar bien.** El login no es una ruta empujada encima del
/// shell: es el `home` que `Principal` cambia por el shell o por esta pantalla
/// según lo que emita GoTrue. Por eso el único `Navigator` que aparece acá es el
/// del diálogo de `ConfirmarSalida`.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.cliente});

  /// El cliente entra por parámetro y no se busca en `Supabase.instance`: el
  /// getter global lleva un `assert(isInitialized)` que revienta en debug, y la
  /// app lo recibe de `Principal`, que es el único que lo exige (5.2).
  final SupabaseClient cliente;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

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
    return Scaffold(
      appBar: AppBar(title: const Text('Entrar')),
      body: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _formKey,
              canPop: popScopeCanPop,
              onPopInvokedWithResult: onPopInvoked,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _correoController,
                    validator: validarObligatorio,
                    keyboardType: TextInputType.emailAddress,
                    textCapitalization: TextCapitalization.none,
                    autofillHints: const [AutofillHints.email],
                    decoration: decoracionCampo('Correo', Icons.mail_outline),
                    errorBuilder: errorReservado,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _claveController,
                    validator: validarObligatorio,
                    obscureText: true,
                    autofillHints: const [AutofillHints.password],
                    decoration: decoracionCampo(
                      'Contraseña',
                      Icons.lock_outline,
                    ),
                    errorBuilder: errorReservado,
                    onFieldSubmitted: (_) => _entrar(),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    _errorVisible(),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _entrando ? null : _entrar,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: AppColors.primary.withValues(
                        alpha: 0.4,
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    child: const Text('Entrar'),
                  ),
                ],
              ),
            ),
          ),
          if (_entrando) const IndicadorGuardado(mensaje: 'Entrando…'),
        ],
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
