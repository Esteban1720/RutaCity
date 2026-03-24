import 'package:flutter/material.dart';
import 'package:rutacity/src/config/app_routes.dart';
import 'package:rutacity/src/services/auth_service.dart';

class Autenticacion extends StatefulWidget {
  const Autenticacion({super.key});

  @override
  State<Autenticacion> createState() => _AutenticacionState();
}

class _AutenticacionState extends State<Autenticacion> {
  @override
  void initState() {
    super.initState();
    verificarSesion();
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }

  void verificarSesion() async {
    final bool hayConexion = await AuthService.hayConexionBackend();

    if (!mounted) return;

    if (!hayConexion) {
      Navigator.pushReplacementNamed(context, AppRoutes.error);
      return;
    }

    final usuario = await AuthService.obtenerUsuario();

    if (!mounted) return;

    if (usuario != null) {
      if (usuario['tipo_de_usuario'] == 'administrador') {
        Navigator.pushReplacementNamed(context, AppRoutes.homeAdministrador);
      } else {
        Navigator.pushReplacementNamed(context, AppRoutes.homeConductor);
      }
    } else {
      Navigator.pushReplacementNamed(context, AppRoutes.login);
    }
  }
}
