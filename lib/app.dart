import 'package:flutter/material.dart';
import 'package:rutacity/src/config/app_theme.dart';
import 'package:rutacity/src/screens/autenticacion.dart';
import 'package:rutacity/src/screens/editarperfil.dart';
import 'package:rutacity/src/screens/home_administrador.dart';
import 'package:rutacity/src/screens/home_conductor.dart';
import 'package:rutacity/src/screens/login_screens.dart';
import 'package:rutacity/src/screens/pantalla_de_error.dart';
import 'package:rutacity/src/screens/recorrido_activo.dart';
import 'package:rutacity/src/screens/register_screens.dart';

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RutaCity',
      debugShowCheckedModeBanner: false,
      initialRoute: '/auth',
      theme: AppTheme.temaPrincipal(),
      onGenerateRoute: (RouteSettings settings) {
        return MaterialPageRoute(
          builder: (BuildContext context) {
            switch (settings.name) {
              case '/auth':
                return const Autenticacion();
              case '/login':
                return const LoginScreens();
              case '/register':
                return const RegisterScreens();
              case '/home_administrador':
                return const HomeAdministrador();
              case '/home_conductor':
                return const HomeConductor();
              case '/editarperfil':
                return const EditarPerfil();
              case '/recorrido_activo':
                return _crearPantallaRecorrido(settings.arguments);
              case '/error':
                return const PantallaDeError();
              default:
                return const LoginScreens();
            }
          },
        );
      },
    );
  }

  static Widget _crearPantallaRecorrido(Object? argumentos) {
    if (argumentos is! Map<String, dynamic>) {
      return const PantallaDeError();
    }

    final vehiculo = argumentos['vehiculoSeleccionado'];
    final ruta = argumentos['rutaSeleccionada'];
    final recorrido = argumentos['recorridoActivo'];

    final argumentosValidos =
        vehiculo is Map<String, dynamic> &&
        ruta is Map<String, dynamic> &&
        recorrido is Map<String, dynamic>;

    if (!argumentosValidos) {
      return const PantallaDeError();
    }

    return RecorridoActivo(
      vehiculoSeleccionado: vehiculo,
      rutaSeleccionada: ruta,
      recorridoActivo: recorrido,
    );
  }
}
