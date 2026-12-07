import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../theme/oqua_colors.dart';
import '../../theme/oqua_widgets.dart';
import 'auth_services.dart';
import '../dashboard/dashboard_page.dart';
import '../socios/socio_dashboard_page.dart'; // 👈 Import del Dashboard de Socios
import '../profesores/profesor_dashboard_page.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage>
    with SingleTickerProviderStateMixin {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  String _modoActual = 'login';
  bool _cargando = false;

  // 🌊 Fase continua de las ondas de fondo (ver OquaWavePainter) — un
  // AnimationController en loop en vez de un Timer manual, así Flutter se
  // encarga solo de pausar la animación cuando la pestaña no está visible.
  late final AnimationController _olasController;

  @override
  void initState() {
    super.initState();
    _olasController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..repeat();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _olasController.dispose();
    super.dispose();
  }

  void _mostrarMensaje(
    String mensaje,
    Color color, [
    BuildContext? currentContext,
  ]) {
    final ctx = currentContext ?? context;
    if (!mounted) return;
    ScaffoldMessenger.of(
      ctx,
    ).showSnackBar(SnackBar(content: Text(mensaje), backgroundColor: color));
  }

  // 🪟 DIÁLOGO MODAL PARA VINCULAR DNI DEL SOCIO
  Future<bool> _solicitarVinculacionDni(String uid) async {
    final TextEditingController dniController = TextEditingController();
    bool vinculando = false;
    bool resultadoExitoso = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final Color oquaPrimary = OquaColors.petrol;

            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: Row(
                children: [
                  Icon(Icons.badge_outlined, color: oquaPrimary),
                  const SizedBox(width: 10),
                  const Text('Vinculación de Socio'),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Ingresa tu DNI para vincular tu cuenta con tu ficha en el padrón del club:',
                    style: TextStyle(fontSize: 13, color: Colors.black54),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: dniController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Número de DNI',
                      hintText: 'Ej: 38123456',
                      prefixIcon: Icon(Icons.pin, color: oquaPrimary),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: vinculando
                      ? null
                      : () {
                          Navigator.pop(dialogContext);
                        },
                  child: const Text(
                    'Cancelar',
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: oquaPrimary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: vinculando
                      ? null
                      : () async {
                          final dni = dniController.text.trim();
                          if (dni.isEmpty) {
                            _mostrarMensaje(
                              'Ingresa un DNI válido.',
                              Colors.orange,
                              dialogContext,
                            );
                            return;
                          }

                          setDialogState(() => vinculando = true);
                          final resp = await AuthService().vincularSocioPorDni(
                            dni,
                          );

                          if (!dialogContext.mounted) return;

                          setDialogState(() => vinculando = false);

                          if (resp['exito'] == true) {
                            resultadoExitoso = true;
                            Navigator.pop(dialogContext);
                          } else {
                            _mostrarMensaje(
                              resp['mensaje'] ?? 'Error al vincular.',
                              Colors.redAccent,
                              dialogContext,
                            );
                          }
                        },
                  child: vinculando
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text('Vincular'),
                ),
              ],
            );
          },
        );
      },
    );

    return resultadoExitoso;
  }

  // 🪟 DIÁLOGO MODAL PARA VINCULAR DNI DEL PROFESOR (misma mecánica que la
  // de arriba, contra el padrón de 'profesores')
  Future<bool> _solicitarVinculacionDniProfesor(String uid) async {
    final TextEditingController dniController = TextEditingController();
    bool vinculando = false;
    bool resultadoExitoso = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final Color oquaPrimary = OquaColors.petrol;

            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: Row(
                children: [
                  Icon(Icons.badge_outlined, color: oquaPrimary),
                  const SizedBox(width: 10),
                  const Text('Vinculación de Profesor'),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Ingresa tu DNI para vincular tu cuenta con tu ficha de profesor en el club:',
                    style: TextStyle(fontSize: 13, color: Colors.black54),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: dniController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Número de DNI',
                      hintText: 'Ej: 38123456',
                      prefixIcon: Icon(Icons.pin, color: oquaPrimary),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: vinculando
                      ? null
                      : () {
                          Navigator.pop(dialogContext);
                        },
                  child: const Text(
                    'Cancelar',
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: oquaPrimary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: vinculando
                      ? null
                      : () async {
                          final dni = dniController.text.trim();
                          if (dni.isEmpty) {
                            _mostrarMensaje(
                              'Ingresa un DNI válido.',
                              Colors.orange,
                              dialogContext,
                            );
                            return;
                          }

                          setDialogState(() => vinculando = true);
                          final resp = await AuthService()
                              .vincularProfesorPorDni(dni);

                          if (!dialogContext.mounted) return;

                          setDialogState(() => vinculando = false);

                          if (resp['exito'] == true) {
                            resultadoExitoso = true;
                            Navigator.pop(dialogContext);
                          } else {
                            _mostrarMensaje(
                              resp['mensaje'] ?? 'Error al vincular.',
                              Colors.redAccent,
                              dialogContext,
                            );
                          }
                        },
                  child: vinculando
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text('Vincular'),
                ),
              ],
            );
          },
        );
      },
    );

    return resultadoExitoso;
  }

  // 🔄 FLUJO COMPLETO POST-AUTENTICACIÓN RECONOCIENDO EL ROL
  Future<void> _procesarPostLogin(User user, Color colorTema) async {
    String rol = await AuthService().obtenerRolUsuario(user.uid);

    if (rol == 'bloqueado') {
      setState(() => _cargando = false);
      await AuthService().cerrarSesion();
      _mostrarMensaje(
        'Tu cuenta ha sido deshabilitada por la administración.',
        Colors.redAccent,
      );
      return;
    }

    // 📱 SI ES SOCIO: VERIFICAR VINCULACIÓN Y REDIRIGIR A SU VISTA DEDICADA
    if (rol == 'socio') {
      bool yaVinculado = await AuthService().estaUsuarioVinculado(user.uid);

      if (!yaVinculado) {
        setState(() => _cargando = false);
        bool vinculadoOk = await _solicitarVinculacionDni(user.uid);

        if (!vinculadoOk) {
          await AuthService().cerrarSesion();
          _mostrarMensaje(
            'Debes estar registrado en el padrón de socios para ingresar.',
            Colors.orange,
          );
          return;
        }
      }

      // 🔍 Buscar el documento específico del socio en Firestore
      final snapSocio = await FirebaseFirestore.instance
          .collection('socios')
          .where('usuarioUid', isEqualTo: user.uid)
          .limit(1)
          .get();

      setState(() => _cargando = false);
      _mostrarMensaje('¡Bienvenido/a a tu portal de socio!', colorTema);

      if (mounted && snapSocio.docs.isNotEmpty) {
        final docSocio = snapSocio.docs.first;

        // 🎯 Redirección inteligente a la vista nativa de socio
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => SocioDashboardPage(
              socioId: docSocio.id,
              socioData: docSocio.data(),
            ),
          ),
        );
        return;
      }
    }

    // 👨‍🏫 SI ES PROFESOR: VERIFICAR VINCULACIÓN Y REDIRIGIR A SU VISTA
    // DEDICADA. Antes cualquier rol distinto de 'admin' caía en
    // DashboardPage, que asume socio y manda a un callejón sin salida
    // ("Ficha pendiente de vinculación") a cualquier profesor.
    if (rol == 'profe') {
      bool yaVinculado = await AuthService().estaProfesorVinculado(user.uid);

      if (!yaVinculado) {
        setState(() => _cargando = false);
        bool vinculadoOk = await _solicitarVinculacionDniProfesor(user.uid);

        if (!vinculadoOk) {
          await AuthService().cerrarSesion();
          _mostrarMensaje(
            'Debes estar registrado en el padrón de profesores para ingresar.',
            Colors.orange,
          );
          return;
        }
      }

      final snapProfesor = await FirebaseFirestore.instance
          .collection('profesores')
          .where('usuarioUid', isEqualTo: user.uid)
          .limit(1)
          .get();

      setState(() => _cargando = false);
      _mostrarMensaje('¡Bienvenido/a a tu portal de profesor!', colorTema);

      if (mounted && snapProfesor.docs.isNotEmpty) {
        final docProfesor = snapProfesor.docs.first;

        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => ProfesorDashboardPage(
              profesorId: docProfesor.id,
              profesorData: docProfesor.data(),
            ),
          ),
        );
        return;
      }
    }

    // 💻 SI ES ADMIN/STAFF: REDIRIGIR AL DASHBOARD COMPLETO WEB
    setState(() => _cargando = false);
    _mostrarMensaje('¡Bienvenido/a al sistema!', colorTema);

    if (mounted) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => DashboardPage(rolUsuario: rol)),
      );
    }
  }

  Future<void> _procesarFormulario() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();

    if (email.isEmpty) {
      _mostrarMensaje(
        'Por favor, ingresa tu correo electrónico.',
        Colors.orange,
      );
      return;
    }

    setState(() => _cargando = true);

    if (_modoActual == 'recuperar') {
      final exito = await AuthService().recuperarContrasena(email);
      setState(() => _cargando = false);
      if (exito) {
        _mostrarMensaje(
          'Mail de recuperación enviado. Revisa tu casilla.',
          const Color(0xFF0A3B43),
        );
        setState(() => _modoActual = 'login');
      } else {
        _mostrarMensaje(
          'Error al enviar el mail. Verifica el correo.',
          Colors.redAccent,
        );
      }
      return;
    }

    if (password.isEmpty || password.length < 6) {
      _mostrarMensaje(
        'La contraseña debe tener al menos 6 caracteres.',
        Colors.orange,
      );
      setState(() => _cargando = false);
      return;
    }

    UserCredential? resultado;

    if (_modoActual == 'login') {
      resultado = await AuthService().iniciarSesionConEmail(email, password);
    } else if (_modoActual == 'registro') {
      resultado = await AuthService().registrarConEmail(email, password);
    }

    if (resultado != null && resultado.user != null) {
      await _procesarPostLogin(resultado.user!, const Color(0xFF0A3B43));
    } else {
      setState(() => _cargando = false);
      _mostrarMensaje('Hubo un error. Verifica tus datos.', Colors.redAccent);
    }
  }

  @override
  Widget build(BuildContext context) {
    const Color oquaPrimary = OquaColors.petrol;

    return Scaffold(
      backgroundColor: oquaPrimary,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 🌊 Fondo oscuro de marca con ondas animadas evocando la ola del
          // isotipo OQUA.
          DecoratedBox(
            decoration: const BoxDecoration(gradient: OquaColors.primaryGradient),
            child: AnimatedBuilder(
              animation: _olasController,
              builder: (context, _) => CustomPaint(
                painter: OquaWavePainter(
                  phase: _olasController.value * 6.28318,
                ),
                size: Size.infinite,
              ),
            ),
          ),
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24.0),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                // 🚨 Antes esto usaba flutter_animate (.animate().fadeIn()...)
                // para la entrada sutil de la tarjeta: en el build de PRODUCCIÓN
                // web (dart2js) esa animación se quedaba trabada en opacidad
                // baja para siempre (funcionaba bien en debug/DDC, pero no en
                // release) — toda la pantalla de login quedaba prácticamente
                // invisible. TweenAnimationBuilder es la misma idea pero con
                // una Animation nativa de Flutter, sin esa dependencia.
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.0, end: 1.0),
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeOut,
                  builder: (context, t, child) => Opacity(
                    opacity: t,
                    child: Transform.translate(
                      offset: Offset(0, (1 - t) * 12),
                      child: child,
                    ),
                  ),
                  child: OquaCard(
                      padding: const EdgeInsets.all(40),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: Image.asset(
                              'assets/logo.jpg',
                              height: 110,
                              fit: BoxFit.contain,
                              errorBuilder: (context, error, stackTrace) =>
                                  Container(
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                      gradient: OquaColors.primaryGradient,
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: const Text(
                                      'OQUA',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 32,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 2,
                                      ),
                                    ),
                                  ),
                            ),
                          ),
                          const SizedBox(height: 24),
                          Text(
                            'OQUA CLUB',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(letterSpacing: 1.2, fontSize: 22),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _modoActual == 'login'
                                ? 'Gestión integral de socios y canchas'
                                : _modoActual == 'registro'
                                ? 'Crea una cuenta para operar en el club'
                                : 'Recupera el acceso a tu cuenta',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: OquaColors.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 30),

                          TextField(
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(
                              labelText: 'Correo electrónico',
                              prefixIcon: Icon(
                                Icons.email_outlined,
                                color: oquaPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),

                          if (_modoActual != 'recuperar') ...[
                            TextField(
                              controller: _passwordController,
                              obscureText: true,
                              decoration: const InputDecoration(
                                labelText: 'Contraseña',
                                prefixIcon: Icon(
                                  Icons.lock_outline,
                                  color: oquaPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],

                          if (_modoActual == 'login')
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: () =>
                                    setState(() => _modoActual = 'recuperar'),
                                child: const Text(
                                  '¿Olvidaste tu contraseña?',
                                  style: TextStyle(
                                    color: oquaPrimary,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ),

                          const SizedBox(height: 16),

                          OquaButton(
                            label: _modoActual == 'login'
                                ? 'Iniciar Sesión'
                                : _modoActual == 'registro'
                                ? 'Registrarse'
                                : 'Enviar Correo de Recuperación',
                            loading: _cargando,
                            onPressed: _procesarFormulario,
                          ),

                          if (_modoActual == 'login') ...[
                            const SizedBox(height: 20),
                            const Row(
                              children: [
                                Expanded(
                                  child: Divider(color: Color(0xFFE2E8F0)),
                                ),
                                Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                  child: Text(
                                    'O',
                                    style: TextStyle(
                                      color: Colors.grey,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Divider(color: Color(0xFFE2E8F0)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),

                            _BotonGoogleConHover(
                              onPressed: () async {
                                setState(() => _cargando = true);
                                final resultado = await AuthService()
                                    .iniciarSesionConGoogle();
                                if (resultado != null &&
                                    resultado.user != null) {
                                  await _procesarPostLogin(
                                    resultado.user!,
                                    oquaPrimary,
                                  );
                                } else {
                                  setState(() => _cargando = false);
                                }
                              },
                            ),
                          ],

                          const SizedBox(height: 24),

                          TextButton(
                            onPressed: () {
                              setState(() {
                                _modoActual = _modoActual == 'login'
                                    ? 'registro'
                                    : 'login';
                              });
                            },
                            child: Text(
                              _modoActual == 'login'
                                  ? '¿No tienes cuenta? Regístrate acá'
                                  : '¿Ya tienes una cuenta? Inicia sesión',
                              style: const TextStyle(
                                color: oquaPrimary,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Botón "Entrar con Google": blanco, con el mismo realce al pasar el mouse
/// que OquaButton pero manteniendo el logo de Google a la izquierda (no
/// encaja en la variante de gradiente/outline de OquaButton).
class _BotonGoogleConHover extends StatefulWidget {
  final VoidCallback onPressed;
  const _BotonGoogleConHover({required this.onPressed});

  @override
  State<_BotonGoogleConHover> createState() => _BotonGoogleConHoverState();
}

class _BotonGoogleConHoverState extends State<_BotonGoogleConHover> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        transform: Matrix4.translationValues(0, _hover ? -2 : 0, 0),
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: OquaColors.textPrimary,
            minimumSize: const Size(double.infinity, 52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: _hover
                    ? OquaColors.aqua
                    : const Color(0xFFCBD5E1),
              ),
            ),
            elevation: _hover ? 4 : 0,
          ),
          icon: Image.network(
            'https://upload.wikimedia.org/wikipedia/commons/5/53/Google_%22G%22_Logo.svg',
            height: 20,
            width: 20,
            errorBuilder: (_, __, ___) => const Icon(
              Icons.g_mobiledata_rounded,
              color: Colors.red,
              size: 24,
            ),
          ),
          label: const Text(
            'Entrar con Google',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          onPressed: widget.onPressed,
        ),
      ),
    );
  }
}
