import 'package:flutter/material.dart';
import 'package:rutacity/src/services/auth_service.dart';

class EndrawerMenu extends StatefulWidget {
  final Map<String, dynamic>? usuario;

  const EndrawerMenu({super.key, required this.usuario});

  @override
  State<EndrawerMenu> createState() => _EndrawerMenuState();
}

class _EndrawerMenuState extends State<EndrawerMenu> {
  Future<void> recargarUsuario() async {
    // Este método se puede usar si necesitas recargar el usuario desde el Perfil
  }

  @override
  Widget build(BuildContext context) {
    if (widget.usuario == null) {
      return const Drawer(child: Center(child: CircularProgressIndicator()));
    }

    final usuario = widget.usuario!;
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
                            Dialog(child: Image.network(usuario["foto"])),
                      );
                    },

                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 45,
                          backgroundImage: NetworkImage(usuario["foto"]),
                        ),
                        Padding(padding: const EdgeInsets.only(left: 15)),
                        Text(
                          usuario["nombre"],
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
              leading: const Icon(Icons.person),
              title: const Text('Editar Perfil'),
              onTap: () async {
                Navigator.pop(context);
                await Navigator.pushNamed(
                  context,
                  '/editarperfil',
                  arguments: {'usuario': usuario},
                );
              },
            ),

            ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('Cerrar Sesión'),
              onTap: () async {
                if (!context.mounted) return;
                await AuthService.limpiarSesion();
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
