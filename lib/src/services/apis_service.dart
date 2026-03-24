import 'dart:convert';
import 'package:http/http.dart' as http;

class ApiService {
  static const String llaveId = "7726bb2d-023e-4838-845e-045cac6bc2ec";
  static const String baseUrl =
      "https://apirecoleccion.gonzaloandreslucio.com/api";
  static const String mapboxAccessToken =
      "PEGA_AQUI_TU_TOKEN_DE_MAPBOX";

  static Future<List<dynamic>> getCalles() async {
    final response = await http.get(Uri.parse("$baseUrl/calles"));

    if (response.statusCode == 200) {
      final jsonData = json.decode(response.body);

      return jsonData["data"];
    } else {
      throw Exception("Error cargando calles");
    }
  }

  static Future<List<Map<String, dynamic>>> getRutas() async {
    final response = await http.get(
      Uri.parse("$baseUrl/rutas?perfil_id=$llaveId"),
    );

    if (response.statusCode == 200) {
      final jsonData = json.decode(response.body);
      final data = jsonData is List ? jsonData : (jsonData["data"] ?? []);

      return List<Map<String, dynamic>>.from(data);
    } else {
      throw Exception("Error cargando rutas");
    }
  }

  static Future<Map<String, dynamic>> getRutaDetalle(String id) async {
    final response = await http.get(
      Uri.parse("$baseUrl/rutas/$id?perfil_id=$llaveId"),
    );

    if (response.statusCode != 200) {
      throw Exception("Error cargando detalle de la ruta");
    }

    final jsonData = json.decode(response.body);
    final data = jsonData is Map && jsonData["data"] != null
        ? jsonData["data"]
        : jsonData;

    return Map<String, dynamic>.from(data);
  }

  static Future<List<Map<String, dynamic>>> getVehiculos() async {
    final response = await http.get(
      Uri.parse("$baseUrl/vehiculos?perfil_id=$llaveId"),
    );

    if (response.statusCode == 200) {
      final jsonData = json.decode(response.body);
      final data = jsonData is List ? jsonData : (jsonData["data"] ?? []);

      return List<Map<String, dynamic>>.from(data);
    } else {
      throw Exception("Error cargando vehículos");
    }
  }

  static Future<Map<String, dynamic>> getRutaMapbox({
    required double origenLng,
    required double origenLat,
    required double destinoLng,
    required double destinoLat,
  }) async {
    final uri = Uri.parse(
      "https://api.mapbox.com/directions/v5/mapbox/driving/"
      "$origenLng,$origenLat;$destinoLng,$destinoLat"
      "?alternatives=false"
      "&geometries=geojson"
      "&overview=full"
      "&steps=false"
      "&access_token=$mapboxAccessToken",
    );

    final response = await http.get(uri);

    if (response.statusCode != 200) {
      throw Exception("Error obteniendo ruta desde Mapbox");
    }

    final Map<String, dynamic> jsonData = json.decode(response.body);
    final List<dynamic> routes = jsonData["routes"] ?? [];

    if (routes.isEmpty) {
      throw Exception("Mapbox no devolvio una ruta");
    }

    return Map<String, dynamic>.from(routes.first["geometry"]);
  }

  static Future<http.Response> guardarRuta({
    required String nombre,
    required Map<String, dynamic> geometry,
  }) async {
    return await http.post(
      Uri.parse("$baseUrl/rutas"),
      headers: {"Content-Type": "application/json"},
      body: jsonEncode({
        "nombre_ruta": nombre,
        "perfil_id": llaveId,
        "shape": geometry,
      }),
    );
  }

  static Future<http.Response> crearCarro({
    required String placa,
    String? marca,
    String? modelo,
    bool activo = true,
  }) async {
    return await http.post(
      Uri.parse("$baseUrl/vehiculos"),
      headers: {"Content-Type": "application/json"},
      body: jsonEncode({
        "placa": placa,
        "marca": marca,
        "modelo": modelo,
        "activo": activo,
        "perfil_id": llaveId,
      }),
    );
  }

  static Future<Map<String, dynamic>> getVehiculoDetalle(String id) async {
    final response = await http.get(
      Uri.parse("$baseUrl/vehiculos/$id?perfil_id=$llaveId"),
    );

    if (response.statusCode != 200) {
      throw Exception("Error cargando detalle del vehiculo");
    }

    final jsonData = json.decode(response.body);
    final data = jsonData is Map && jsonData["data"] != null
        ? jsonData["data"]
        : jsonData;

    return Map<String, dynamic>.from(data);
  }

  static Future<http.Response> editarCarro({
    required String id,
    String? placa,
    String? marca,
    String? modelo,
    bool? activo,
  }) async {
    final body = <String, dynamic>{"perfil_id": llaveId};
    if (placa != null) body["placa"] = placa;
    if (marca != null) body["marca"] = marca;
    if (modelo != null) body["modelo"] = modelo;
    if (activo != null) body["activo"] = activo;

    return await http.put(
      Uri.parse("$baseUrl/vehiculos/$id"),
      headers: {"Content-Type": "application/json"},
      body: jsonEncode(body),
    );
  }

  static Future<http.Response> eliminarCarro(String id) async {
    return await http.delete(
      Uri.parse("$baseUrl/vehiculos/$id?perfil_id=$llaveId"),
      headers: {"Content-Type": "application/json"},
    );
  }

  static Future<List<Map<String, dynamic>>> getMisRecorridos() async {
    final response = await http.get(
      Uri.parse("$baseUrl/misrecorridos?perfil_id=$llaveId"),
    );

    if (response.statusCode != 200) {
      throw Exception("Error cargando recorridos");
    }

    final jsonData = json.decode(response.body);
    final data = jsonData is List ? jsonData : (jsonData["data"] ?? []);
    return List<Map<String, dynamic>>.from(data);
  }

  static Future<Map<String, dynamic>> iniciarRecorrido({
    required String rutaId,
    required String vehiculoId,
  }) async {
    final response = await http.post(
      Uri.parse("$baseUrl/recorridos/iniciar"),
      headers: {"Content-Type": "application/json"},
      body: jsonEncode({
        "ruta_id": rutaId,
        "vehiculo_id": vehiculoId,
        "perfil_id": llaveId,
      }),
    );

    if (response.statusCode != 201 && response.statusCode != 200) {
      throw Exception("No se pudo iniciar el recorrido");
    }

    return Map<String, dynamic>.from(json.decode(response.body));
  }

  static Future<Map<String, dynamic>> finalizarRecorrido(
    String recorridoId,
  ) async {
    final response = await http.post(
      Uri.parse("$baseUrl/recorridos/$recorridoId/finalizar"),
      headers: {"Content-Type": "application/json"},
      body: jsonEncode({"perfil_id": llaveId}),
    );

    if (response.statusCode != 200) {
      throw Exception("No se pudo finalizar el recorrido");
    }

    return Map<String, dynamic>.from(json.decode(response.body));
  }

  static Future<void> registrarPosicionRecorrido({
    required String recorridoId,
    required double lat,
    required double lon,
  }) async {
    final response = await http.post(
      Uri.parse("$baseUrl/recorridos/$recorridoId/posiciones"),
      headers: {"Content-Type": "application/json"},
      body: jsonEncode({"lat": lat, "lon": lon, "perfil_id": llaveId}),
    );

    if (response.statusCode != 201 && response.statusCode != 200) {
      throw Exception("No se pudo registrar la posicion");
    }
  }
}
