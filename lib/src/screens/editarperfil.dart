import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:rutacity/src/components/image_picker_widget.dart';
import 'package:rutacity/src/services/auth_service.dart';

class EditarPerfil extends StatefulWidget {
  final Map<String, dynamic>? usuario;

  const EditarPerfil({super.key, this.usuario});

  @override
  State<EditarPerfil> createState() => _EditarPerfilState();
}

class _EditarPerfilState extends State<EditarPerfil> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _nombreController = TextEditingController();

  bool _cargando = true;
  bool _guardando = false;
  String? _email;
  String _fotoActual = "";
  File? _imagenSeleccionada;

  @override
  void initState() {
    super.initState();
    if (widget.usuario != null) {
      _llenarPerfilDesdeUsuario(widget.usuario!);
    } else {
      _cargarPerfil();
    }
  }

  @override
  void dispose() {
    _nombreController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Editar perfil")),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color.fromARGB(255, 249, 249, 249),
                    Color.fromARGB(255, 255, 225, 182),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
              child: SafeArea(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 12),
                        Center(
                          child: GestureDetector(
                            onTap: _verFotoCompleta,
                            child: CircleAvatar(
                              radius: 55,
                              backgroundColor: Colors.white,
                              backgroundImage: _imagenSeleccionada != null
                                  ? FileImage(_imagenSeleccionada!)
                                  : (_fotoActual.isNotEmpty
                                            ? NetworkImage(_fotoActual)
                                            : null)
                                        as ImageProvider<Object>?,
                              child:
                                  _imagenSeleccionada == null &&
                                      _fotoActual.isEmpty
                                  ? const Icon(Icons.person, size: 50)
                                  : null,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Center(
                          child: ImagePickerWidget(
                            imageFile: _imagenSeleccionada,
                            onImageSelected: (imagen) {
                              setState(() {
                                _imagenSeleccionada = imagen;
                              });
                            },
                            trigger: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              child: Text(
                                "Cambiar",
                                style: TextStyle(
                                  color: Colors.blue,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        Card(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              children: [
                                TextFormField(
                                  controller: _nombreController,
                                  decoration: const InputDecoration(
                                    labelText: "Nombre",
                                    prefixIcon: Icon(Icons.person),
                                  ),
                                  validator: (value) {
                                    if (value == null || value.trim().isEmpty) {
                                      return "Ingresa tu nombre.";
                                    }
                                    return null;
                                  },
                                ),
                                const SizedBox(height: 18),
                                TextFormField(
                                  initialValue: _email ?? "",
                                  enabled: false,
                                  decoration: const InputDecoration(
                                    labelText: "Correo",
                                    prefixIcon: Icon(Icons.email),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        ElevatedButton(
                          onPressed: _guardando ? null : _guardarPerfil,
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 15),
                          ),
                          child: _guardando
                              ? const SizedBox(
                                  height: 22,
                                  width: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text("Guardar cambios"),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
      backgroundColor: Color.fromARGB(255, 255, 225, 182),
    );
  }

  Future<void> _cargarPerfil() async {
    setState(() {
      _cargando = true;
    });

    final usuario = await AuthService.obtenerUsuario();

    if (!mounted) return;

    if (usuario == null) {
      Navigator.pushNamedAndRemoveUntil(context, '/auth', (route) => false);
      return;
    }

    _llenarPerfilDesdeUsuario(usuario);
  }

  void _llenarPerfilDesdeUsuario(Map<String, dynamic> usuario) {
    final nombre = usuario["nombre"];
    final foto = usuario["foto"];
    final email = usuario["email"];

    setState(() {
      _nombreController.text = nombre is String ? nombre : "";
      _fotoActual = foto is String ? foto : "";
      _email = email is String ? email : "";
      _cargando = false;
    });
  }

  Future<String?> _subirImagenACloudinary(File imageFile) async {
    final url = Uri.parse(
      "https://api.cloudinary.com/v1_1/df963uwem/image/upload",
    );

    final request = http.MultipartRequest("POST", url);
    request.fields["upload_preset"] = "rutacity";
    request.files.add(
      await http.MultipartFile.fromPath("file", imageFile.path),
    );

    final response = await request.send();

    if (response.statusCode == 200) {
      final res = await http.Response.fromStream(response);
      final data = json.decode(res.body);
      return data["secure_url"];
    }

    return null;
  }

  Future<void> _guardarPerfil() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _guardando = true;
    });

    try {
      String fotoParaGuardar = _fotoActual;

      if (_imagenSeleccionada != null) {
        final nuevaFoto = await _subirImagenACloudinary(_imagenSeleccionada!);

        if (nuevaFoto == null) {
          throw Exception("No se pudo subir la nueva foto.");
        }

        fotoParaGuardar = nuevaFoto;
      }

      final usuarioActualizado = await AuthService.actualizarUsuario(
        nombre: _nombreController.text.trim(),
        foto: fotoParaGuardar,
      );

      if (!mounted) return;

      final nombreActualizado = usuarioActualizado["nombre"];
      final fotoActualizada = usuarioActualizado["foto"];

      setState(() {
        _nombreController.text = nombreActualizado is String
            ? nombreActualizado
            : "";
        _fotoActual = fotoActualizada is String ? fotoActualizada : "";
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Perfil actualizado correctamente.")),
      );

      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Error al actualizar perfil: $e")));
    } finally {
      if (mounted) {
        setState(() {
          _guardando = false;
        });
      }
    }
  }

  void _verFotoCompleta() {
    final hayImagenNueva = _imagenSeleccionada != null;
    final hayFotoActual = _fotoActual.isNotEmpty;

    if (!hayImagenNueva && !hayFotoActual) return;

    showDialog(
      context: context,
      builder: (_) {
        return Dialog(
          backgroundColor: Colors.black,
          insetPadding: const EdgeInsets.all(16),
          child: InteractiveViewer(
            child: hayImagenNueva
                ? Image.file(_imagenSeleccionada!, fit: BoxFit.contain)
                : Image.network(_fotoActual, fit: BoxFit.contain),
          ),
        );
      },
    );
  }
}
