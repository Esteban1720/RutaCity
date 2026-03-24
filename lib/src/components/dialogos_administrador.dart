import 'package:flutter/material.dart';

class DialogoVehiculoData {
  const DialogoVehiculoData({required this.placa, this.marca, this.modelo});

  final String placa;
  final String? marca;
  final String? modelo;
}

class DialogosAdministrador {
  static Future<String?> mostrarGuardarRuta(BuildContext context) async {
    final nombreController = TextEditingController();

    final resultado = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Colors.transparent,
          title: const Text("Guardar ruta"),
          content: TextField(
            controller: nombreController,
            decoration: InputDecoration(
              hintText: "Nombre de la ruta",
              hintStyle: const TextStyle(color: Colors.grey),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text(
                "Cancelar",
                style: TextStyle(color: Colors.grey),
              ),
            ),
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, nombreController.text.trim()),
              child: const Text("Guardar"),
            ),
          ],
        );
      },
    );

    nombreController.dispose();
    return resultado;
  }

  static Future<DialogoVehiculoData?> mostrarCrearVehiculo(
    BuildContext context,
  ) async {
    final placaController = TextEditingController();
    final marcaController = TextEditingController();
    final modeloController = TextEditingController();

    final resultado = await showDialog<DialogoVehiculoData>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text("Crear vehículo"),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: placaController,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: "Placa",
                    hintText: "ABC-123",
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: marcaController,
                  decoration: const InputDecoration(labelText: "Marca"),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: modeloController,
                  decoration: const InputDecoration(labelText: "Modelo"),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text("Cancelar"),
            ),
            TextButton(
              onPressed: () {
                final placa = placaController.text.trim().toUpperCase();
                final marca = marcaController.text.trim();
                final modelo = modeloController.text.trim();

                Navigator.pop(
                  dialogContext,
                  DialogoVehiculoData(
                    placa: placa,
                    marca: marca.isEmpty ? null : marca,
                    modelo: modelo.isEmpty ? null : modelo,
                  ),
                );
              },
              child: const Text("Guardar"),
            ),
          ],
        );
      },
    );

    placaController.dispose();
    marcaController.dispose();
    modeloController.dispose();
    return resultado;
  }

  static Future<DialogoVehiculoData?> mostrarEditarVehiculo(
    BuildContext context,
    Map<String, dynamic> vehiculo,
  ) async {
    final placaController = TextEditingController(
      text: (vehiculo["placa"] ?? "").toString(),
    );
    final marcaController = TextEditingController(
      text: (vehiculo["marca"] ?? "").toString(),
    );
    final modeloController = TextEditingController(
      text: (vehiculo["modelo"] ?? "").toString(),
    );

    final resultado = await showDialog<DialogoVehiculoData>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text("Editar vehículo"),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: placaController,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: "Placa",
                    hintText: "ABC-123",
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: marcaController,
                  decoration: const InputDecoration(labelText: "Marca"),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: modeloController,
                  decoration: const InputDecoration(labelText: "Modelo"),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text("Cancelar"),
            ),
            TextButton(
              onPressed: () {
                final placa = placaController.text.trim().toUpperCase();
                final marca = marcaController.text.trim();
                final modelo = modeloController.text.trim();

                Navigator.pop(
                  dialogContext,
                  DialogoVehiculoData(
                    placa: placa,
                    marca: marca.isEmpty ? null : marca,
                    modelo: modelo.isEmpty ? null : modelo,
                  ),
                );
              },
              child: const Text("Guardar"),
            ),
          ],
        );
      },
    );

    placaController.dispose();
    marcaController.dispose();
    modeloController.dispose();
    return resultado;
  }

  static Future<String?> mostrarDetalleVehiculo(
    BuildContext context,
    Map<String, dynamic> vehiculo,
  ) async {
    return showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text("Detalle del vehículo"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("Placa: ${vehiculo["placa"] ?? "Sin placa"}"),
              const SizedBox(height: 8),
              Text("Marca: ${vehiculo["marca"] ?? "Sin marca"}"),
              const SizedBox(height: 8),
              Text("Modelo: ${vehiculo["modelo"] ?? "Sin modelo"}"),
              const SizedBox(height: 8),
              Text("ID: ${vehiculo["id"] ?? "Sin ID"}"),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, "editar"),
              child: const Text("Editar"),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, "eliminar"),
              child: const Text("Eliminar"),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text("Cerrar"),
            ),
          ],
        );
      },
    );
  }

  static Future<bool> confirmarEliminacionVehiculo(BuildContext context) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text("Eliminar vehículo"),
          content: const Text("¿Seguro que quieres eliminar este vehículo?"),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text("Cancelar"),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text("Eliminar"),
            ),
          ],
        );
      },
    );

    return confirmar ?? false;
  }
}
