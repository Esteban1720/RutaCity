import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:rutacity/src/services/auth_service.dart';

class EndrawerMenu extends StatefulWidget {
  const EndrawerMenu({super.key});

  @override
  State<EndrawerMenu> createState() => _EndrawerMenuState();
}

class _EndrawerMenuState extends State<EndrawerMenu> {
  Map<String, dynamic>? usuario;
  String? error;

  @override
  void initState() {
    super.initState();
    cargarUsuario();
  }

  Future<void> cargarUsuario() async {
    try {
      // Obtener el token guardado
      String? token = await AuthService.obtenerAccessToken();

      if (token == null) {
        debugPrint("Access token no encontrado");
        // Limpiar tokens y enviar al login
        await AuthService.limpiarTokens();
        if (mounted) {
          Navigator.pushReplacementNamed(context, "/auth");
        }
        return;
      }

      var response = await http.get(
        Uri.parse("http://10.0.2.2:3000/api/usuarios/perfil"),
        headers: {"Authorization": "Bearer $token"},
      );

      if (response.statusCode == 200) {
        setState(() {
          usuario = jsonDecode(response.body);
          error = null;
        });
      } else if (response.statusCode == 401) {
        // Token no válido o expirado
        debugPrint("Token no valido (401)");
        await AuthService.limpiarTokens();
        if (mounted) {
          Navigator.pushReplacementNamed(context, "/auth");
        }
      } else {
        debugPrint("Error: ${response.statusCode} - ${response.body}");
        setState(() {
          error = "Error ${response.statusCode}";
        });
      }
    } catch (e) {
      debugPrint("Error al cargar usuario: $e");
      setState(() {
        error = "Error: $e";
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (error != null) {
      return Drawer(child: Center(child: Text("Error: $error")));
    }

    if (usuario == null) {
      return const Drawer(child: Center(child: CircularProgressIndicator()));
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {},
      child: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            DrawerHeader(
              decoration: const BoxDecoration(
                color: Color.fromARGB(255, 255, 225, 182),
              ),

              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    onTap: () {
                      showDialog(
                        context: context,
                        builder: (_) =>
                            Dialog(child: Image.network(usuario!["foto"])),
                      );
                    },

                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 45,
                          backgroundImage: NetworkImage(usuario!["foto"]),
                        ),
                        Padding(padding: const EdgeInsets.only(left: 15)),
                        Text(
                          usuario!["nombre"],
                          style: const TextStyle(
                            color: Colors.black,
                            fontSize: 35,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            ListTile(
              leading: const Icon(Icons.home),
              title: const Text('Inicio'),
              onTap: () {
                Navigator.pop(context);
              },
            ),

            ListTile(
              leading: const Icon(Icons.person),
              title: const Text('Perfil'),
              onTap: () async {
                Navigator.pop(context);
                final actualizado = await Navigator.pushNamed(
                  context,
                  '/editarperfil',
                );

                if (actualizado == true && mounted) {
                  await cargarUsuario();
                }
              },
            ),

            ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('Cerrar Sesión'),
              onTap: () async {
                if (!context.mounted) return;
                if (!mounted) return;
                Navigator.of(
                  context,
                ).pushNamedAndRemoveUntil('/auth', (route) => false);
              },
            ),
          ],
        ),
      ),
    );
  }
}
