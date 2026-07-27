import 'package:flutter/material.dart';

class DialogoVehiculoData {
  const DialogoVehiculoData({required this.placa, this.marca, this.modelo});

  final String placa;
  final String? marca;
  final String? modelo;
}

class DialogosAdministrador {
  static Future<String?> mostrarGuardarRuta(BuildContext context) async {
    String nombre = "";

    final resultado = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color.fromARGB(110, 255, 153, 0),
          title: const Text("Guardar ruta"),
          content: TextFormField(
            initialValue: nombre,
            onChanged: (value) => nombre = value,
            decoration: InputDecoration(
              hintText: "Nombre de la ruta",
              hintStyle: const TextStyle(color: Colors.white),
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
                style: TextStyle(color: Colors.white),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, nombre.trim()),
              child: const Text(
                "Guardar",
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        );
      },
    );

    return resultado;
  }

  static Future<DialogoVehiculoData?> mostrarCrearVehiculo(
    BuildContext context,
  ) async {
    String placa = "";
    String marca = "";
    String modelo = "";

    final resultado = await showDialog<DialogoVehiculoData>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color.fromARGB(110, 255, 153, 0),
          title: const Text("Crear vehículo"),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: placa,
                  textCapitalization: TextCapitalization.characters,
                  onChanged: (value) => placa = value,
                  decoration: const InputDecoration(
                    labelText: "Placa",
                    hintText: "ABC-123",
                    hintStyle: TextStyle(color: Colors.grey),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(8)),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: marca,
                  onChanged: (value) => marca = value,
                  decoration: const InputDecoration(
                    labelText: "Marca",
                    hintStyle: TextStyle(color: Colors.grey),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(8)),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: modelo,
                  onChanged: (value) => modelo = value,
                  decoration: const InputDecoration(
                    labelText: "Modelo",
                    hintStyle: TextStyle(color: Colors.grey),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(8)),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text(
                "Cancelar",
                style: TextStyle(color: Colors.white),
              ),
            ),
            TextButton(
              onPressed: () {
                final placaValue = placa.trim().toUpperCase();
                final marcaValue = marca.trim();
                final modeloValue = modelo.trim();

                Navigator.pop(
                  dialogContext,
                  DialogoVehiculoData(
                    placa: placaValue,
                    marca: marcaValue.isEmpty ? null : marcaValue,
                    modelo: modeloValue.isEmpty ? null : modeloValue,
                  ),
                );
              },
              child: const Text(
                "Guardar",
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        );
      },
    );

    return resultado;
  }

  static Future<DialogoVehiculoData?> mostrarEditarVehiculo(
    BuildContext context,
    Map<String, dynamic> vehiculo,
  ) async {
    String placa = (vehiculo["placa"] ?? "").toString();
    String marca = (vehiculo["marca"] ?? "").toString();
    String modelo = (vehiculo["modelo"] ?? "").toString();

    final resultado = await showDialog<DialogoVehiculoData>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color.fromARGB(110, 255, 153, 0),
          title: const Text("Editar vehículo"),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: placa,
                  textCapitalization: TextCapitalization.characters,
                  onChanged: (value) => placa = value,
                  decoration: const InputDecoration(
                    labelText: "Placa",
                    hintText: "ABC-123",
                    hintStyle: TextStyle(color: Colors.grey),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(8)),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: marca,
                  onChanged: (value) => marca = value,
                  decoration: const InputDecoration(
                    labelText: "Marca",
                    hintStyle: TextStyle(color: Colors.grey),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(8)),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: modelo,
                  onChanged: (value) => modelo = value,
                  decoration: const InputDecoration(
                    labelText: "Modelo",
                    hintStyle: TextStyle(color: Colors.grey),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(8)),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text(
                "Cancelar",
                style: TextStyle(color: Colors.white),
              ),
            ),
            TextButton(
              onPressed: () {
                final placaValue = placa.trim().toUpperCase();
                final marcaValue = marca.trim();
                final modeloValue = modelo.trim();

                Navigator.pop(
                  dialogContext,
                  DialogoVehiculoData(
                    placa: placaValue,
                    marca: marcaValue.isEmpty ? null : marcaValue,
                    modelo: modeloValue.isEmpty ? null : modeloValue,
                  ),
                );
              },
              child: const Text(
                "Guardar",
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        );
      },
    );

    return resultado;
  }

  static Future<String?> mostrarDetalleVehiculo(
    BuildContext context,
    Map<String, dynamic> vehiculo,
  ) async {
    return showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 40,
            vertical: 24,
          ),
          child: Container(
            decoration: BoxDecoration(
              color: const Color.fromARGB(110, 255, 153, 0),
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(bottom: 8.0),
                  child: Text(
                    "Detalle del vehículo",
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),

                Text(
                  "Placa: ${vehiculo["placa"] ?? "Sin placa"}",
                  style: const TextStyle(color: Colors.white),
                ),
                const SizedBox(height: 8),
                Text(
                  "Marca: ${vehiculo["marca"] ?? "Sin marca"}",
                  style: const TextStyle(color: Colors.white),
                ),
                const SizedBox(height: 8),
                Text(
                  "Modelo: ${vehiculo["modelo"] ?? "Sin modelo"}",
                  style: const TextStyle(color: Colors.white),
                ),
                const SizedBox(height: 8),
                Text(
                  "ID: ${vehiculo["id"] ?? "Sin ID"}",
                  style: const TextStyle(color: Colors.white),
                ),

                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext, "editar"),
                      child: const Text(
                        "Editar",
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext, "eliminar"),
                      child: const Text(
                        "Eliminar",
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: const Text(
                        "Cerrar",
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static Future<bool> confirmarEliminacionVehiculo(BuildContext context) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color.fromARGB(110, 255, 153, 0),
          title: const Text("Eliminar vehículo"),
          content: const Text("¿Seguro que quieres eliminar este vehículo?"),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text(
                "Cancelar",
                style: TextStyle(color: Colors.white),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text(
                "Eliminar",
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        );
      },
    );

    return confirmar ?? false;
  }
}
