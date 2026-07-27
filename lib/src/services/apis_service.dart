import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:rutacity/src/services/auth_service.dart';

class ApiService {
  static const String llaveId =
      "26947583-e41c-4a54-9a5e-b0fb25c6c4c7"; // Fallback si no hay usuario en cache

  static const String baseUrl =
      "https://apirecoleccion.gonzaloandreslucio.com/api";
  static const String baseUrlInterno = AuthService.backend;
  static List<dynamic>? _callesCache;

  static Future<String> _perfilId() async {
    debugPrint('[ApiService] usando llave fija de acceso: $llaveId');
    return llaveId;
  }

  static Future<List<dynamic>> getCalles() async {
    if (_callesCache != null) return _callesCache!;

    final response = await http.get(
      Uri.parse("$baseUrl/calles"),
      headers: {"Accept": "application/json"},
    );

    if (response.statusCode == 200) {
      try {
        final jsonData = await compute(_decodeJsonBody, response.body);
        _callesCache = jsonData["data"];
        return _callesCache!;
      } catch (e) {
        throw Exception(
          "Error parseando respuesta de calles: ${response.body}",
        );
      }
    } else {
      throw Exception(
        "Error cargando calles: ${response.statusCode} - ${response.body}",
      );
    }
  }

  static Future<List<Map<String, dynamic>>> getRutas() async {
    final perfilId = await _perfilId();
    final response = await http.get(
      Uri.parse("$baseUrl/rutas?perfil_id=$perfilId"),
      headers: {"Accept": "application/json"},
    );

    if (response.statusCode == 200) {
      try {
        final jsonData = json.decode(response.body);
        final data = jsonData is List ? jsonData : (jsonData["data"] ?? []);

        return List<Map<String, dynamic>>.from(data);
      } catch (e) {
        throw Exception("Error parseando respuesta de rutas: ${response.body}");
      }
    } else {
      throw Exception(
        "Error cargando rutas: ${response.statusCode} - ${response.body}",
      );
    }
  }

  static Future<Map<String, dynamic>> getRutaDetalle(String id) async {
    final perfilId = await _perfilId();
    final response = await http.get(
      Uri.parse("$baseUrl/rutas/$id?perfil_id=$perfilId"),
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
    final perfilId = await _perfilId();
    final url = "$baseUrl/vehiculos?perfil_id=$perfilId";
    debugPrint("[ApiService] GET $url");
    final response = await http.get(
      Uri.parse(url),
      headers: {"Accept": "application/json"},
    );

    debugPrint(
      "[ApiService] getVehiculos status=${response.statusCode} length=${response.body.length}",
    );

    if (response.statusCode == 200) {
      try {
        final jsonData = json.decode(response.body);
        final data = jsonData is List ? jsonData : (jsonData["data"] ?? []);

        return List<Map<String, dynamic>>.from(data);
      } catch (e) {
        debugPrint("[ApiService] getVehiculos parse error: $e");
        debugPrint(
          "[ApiService] body snippet: ${response.body.substring(0, min(200, response.body.length))}",
        );
        throw Exception(
          "Error parseando respuesta de vehículos: ${response.body}",
        );
      }
    } else {
      throw Exception(
        "Error cargando vehículos: ${response.statusCode} - ${response.body}",
      );
    }
  }

  static Future<Map<String, dynamic>> getRutaDesdeCalles({
    required double origenLng,
    required double origenLat,
    required double destinoLng,
    required double destinoLat,
  }) async {
    final calles = await getCalles();
    final result = await compute(_buscarRutaDesdeCallesIsolate, {
      "calles": calles,
      "origenLng": origenLng,
      "origenLat": origenLat,
      "destinoLng": destinoLng,
      "destinoLat": destinoLat,
    });

    if (result == null) {
      throw Exception("No se pudo calcular la ruta desde calles.");
    }

    return result;
  }

  static Future<Map<String, String>> construirHeadersAutorizados({
    bool incluirContentTypeJson = false,
  }) async {
    final headers = <String, String>{};
    if (incluirContentTypeJson) {
      headers["Content-Type"] = "application/json";
    }

    final token = await AuthService.obtenerAccessToken();
    if (token != null && token.isNotEmpty) {
      headers["Authorization"] = "Bearer $token";
    }

    return headers;
  }

  static Future<http.Response> guardarRuta({
    required String nombre,
    required Map<String, dynamic> shape,
  }) async {
    final perfilId = await _perfilId();
    return await http.post(
      Uri.parse("$baseUrl/rutas"),
      headers: {"Content-Type": "application/json"},
      body: jsonEncode({
        "nombre_ruta": nombre,
        "perfil_id": perfilId,
        "shape": jsonEncode(shape),
      }),
    );
  }

  static Future<http.Response> crearCarro({
    required String placa,
    String? marca,
    String? modelo,
    bool activo = true,
  }) async {
    final perfilId = await _perfilId();
    final uri = Uri.parse("$baseUrl/vehiculos");
    final headers = {
      "Content-Type": "application/json",
      "Accept": "application/json",
      "User-Agent": "RutaCity/1.0",
    };

    final body = jsonEncode({
      "placa": placa,
      "marca": marca,
      "modelo": modelo,
      "activo": activo,
      "perfil_id": perfilId,
    });

    debugPrint('[ApiService] crearCarro request body: $body');
    final response = await http.post(uri, headers: headers, body: body);

    // Si el servidor responde OK, devolverlo directamente
    if (response.statusCode == 201 || response.statusCode == 200) {
      return response;
    }

    // Si hay una cabecera Location, intentar seguirla
    final location = response.headers['location'];
    if (location != null && location.trim().isNotEmpty) {
      try {
        final followUri = Uri.parse(location);
        final followResp = await http.post(
          followUri,
          headers: headers,
          body: body,
        );
        return followResp;
      } catch (_) {
        // ignorar y continuar
      }
    }

    // Si la respuesta parece HTML (redirección por meta o recurso web), reintentar con slash final
    final bodyLower = response.body.toLowerCase();
    if (bodyLower.contains('<!doctype') || bodyLower.contains('<html')) {
      try {
        final uriSlash = Uri.parse("$baseUrl/vehiculos/");
        final retry = await http.post(uriSlash, headers: headers, body: body);
        return retry;
      } catch (_) {
        // ignorar
      }
    }

    // Devolver la respuesta original si no se pudo resolver
    return response;
  }

  static Future<Map<String, dynamic>> getVehiculoDetalle(String id) async {
    final perfilId = await _perfilId();
    final response = await http.get(
      Uri.parse("$baseUrl/vehiculos/$id?perfil_id=$perfilId"),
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
    final perfilId = await _perfilId();
    final body = <String, dynamic>{"perfil_id": perfilId};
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
    final perfilId = await _perfilId();
    return await http.delete(
      Uri.parse("$baseUrl/vehiculos/$id?perfil_id=$perfilId"),
      headers: {"Content-Type": "application/json"},
    );
  }

  static Future<List<Map<String, dynamic>>> getMisRecorridos() async {
    final perfilId = await _perfilId();
    final response = await http.get(
      Uri.parse("$baseUrl/misrecorridos?perfil_id=$perfilId"),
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
    final perfilId = await _perfilId();
    final response = await http.post(
      Uri.parse("$baseUrl/recorridos/iniciar"),
      headers: {"Content-Type": "application/json"},
      body: jsonEncode({
        "ruta_id": rutaId,
        "vehiculo_id": vehiculoId,
        "perfil_id": perfilId,
      }),
    );

    if (response.statusCode != 201 && response.statusCode != 200) {
      throw Exception("No se pudo iniciar el recorrido");
    }

    return Map<String, dynamic>.from(json.decode(response.body));
  }

  static Future<bool> finalizarRecorrido(String recorridoId) async {
    try {
      final perfilId = await _perfilId();
      final response = await http.post(
        Uri.parse("$baseUrl/recorridos/$recorridoId/finalizar"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"perfil_id": perfilId}),
      );

      if (response.statusCode == 200) {
        return true;
      } else {
        print("Error al finalizar recorrido: ${response.body}");
        return false;
      }
    } catch (e) {
      print("Excepción al finalizar recorrido: $e");
      return false;
    }
  }

  static Future<bool> registrarPosicionRecorridoInterno({
    required String recorridoId,
    required double lat,
    required double lon,
  }) async {
    final headers = await construirHeadersAutorizados(
      incluirContentTypeJson: true,
    );

    final perfilId = await _perfilId();
    final response = await http.post(
      Uri.parse("$baseUrlInterno/api/recorridos/$recorridoId/posiciones"),
      headers: headers,
      body: jsonEncode({"perfil_id": perfilId, "lat": lat, "lon": lon}),
    );

    if (response.statusCode != 201 && response.statusCode != 200) {
      throw Exception(
        "No se pudo registrar la posición en el servidor interno",
      );
    }

    return true;
  }

  static Future<String?> registrarPosicionRecorridoExterno({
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
      throw Exception(
        "No se pudo registrar la posición en el servidor externo",
      );
    }

    try {
      final data = json.decode(response.body);
      if (data is Map) {
        if (data["data"] is Map && data["data"]["id"] is String) {
          return data["data"]["id"] as String;
        }
        if (data["id"] is String) {
          return data["id"] as String;
        }
      }
    } catch (_) {
      // Ignorar error si la respuesta no es JSON o no contiene ID.
    }

    return null;
  }

  static Future<Map<String, dynamic>> registrarPosicionRecorrido({
    required String recorridoId,
    required double lat,
    required double lon,
  }) async {
    bool internoOk = false;
    bool externoOk = false;
    String? posicionIdExterna;

    try {
      internoOk = await registrarPosicionRecorridoInterno(
        recorridoId: recorridoId,
        lat: lat,
        lon: lon,
      );
    } catch (e) {
      print("Error interno al registrar posición: $e");
    }

    try {
      posicionIdExterna = await registrarPosicionRecorridoExterno(
        recorridoId: recorridoId,
        lat: lat,
        lon: lon,
      );
      externoOk = true;
    } catch (e) {
      print("Error externo al registrar posición: $e");
    }

    return {
      "internoOk": internoOk,
      "externoOk": externoOk,
      "externalId": posicionIdExterna,
    };
  }

  static Future<void> subirImagenPosicion({
    required String posicionId,
    required String imagenBase64,
  }) async {
    final response = await http.post(
      Uri.parse("$baseUrl/recorridos/posiciones/$posicionId/imagen"),
      headers: {"Content-Type": "application/json"},
      body: jsonEncode({"imagen_base64": imagenBase64}),
    );

    if (response.statusCode != 200) {
      throw Exception(
        "No se pudo subir la imagen de la posición: ${response.body}",
      );
    }
  }

  // ========== HITOS ==========
  /// Registrar un hito en ambos servidores (interno + API recolección)
  static Future<void> registrarHito({
    required String recorridoId,
    required int numeroHito,
    required double distanciaAcumuladaKm,
    required double lat,
    required double lon,
    String? fotoBase64,
  }) async {
    var internoOk = false;
    var externoOk = false;

    try {
      internoOk = await registrarHitoInterno(
        recorridoId: recorridoId,
        numeroHito: numeroHito,
        distanciaAcumuladaKm: distanciaAcumuladaKm,
        lat: lat,
        lon: lon,
        fotoBase64: fotoBase64,
      );
    } catch (e) {
      print("Advertencia: Error al enviar hito a servidor interno: $e");
    }

    try {
      externoOk = await registrarHitoExterno(
        recorridoId: recorridoId,
        numeroHito: numeroHito,
        distanciaAcumuladaKm: distanciaAcumuladaKm,
        lat: lat,
        lon: lon,
        fotoBase64: fotoBase64,
      );
    } catch (e) {
      print("Advertencia: Error al enviar hito a API externa: $e");
    }

    if (!internoOk || !externoOk) {
      throw Exception("No se pudo registrar el hito en ambos servidores");
    }
  }

  static Future<bool> registrarHitoInterno({
    required String recorridoId,
    required int numeroHito,
    required double distanciaAcumuladaKm,
    required double lat,
    required double lon,
    String? fotoBase64,
  }) async {
    await _registrarHitoServidorInterno(
      recorridoId: recorridoId,
      numeroHito: numeroHito,
      distanciaAcumuladaKm: distanciaAcumuladaKm,
      lat: lat,
      lon: lon,
      fotoBase64: fotoBase64,
    );
    return true;
  }

  static Future<bool> registrarHitoExterno({
    required String recorridoId,
    required int numeroHito,
    required double distanciaAcumuladaKm,
    required double lat,
    required double lon,
    String? fotoBase64,
  }) async {
    // La API externa aún no tiene endpoint de hitos.
    // Por ahora, solo registramos localmente o en un futuro servicio de auditoría.
    print(
      "Hito a registrar externamente: recorrido=$recorridoId, hito=$numeroHito, km=$distanciaAcumuladaKm",
    );
    return true;
  }

  /// Registrar hito en servidor interno
  static Future<void> _registrarHitoServidorInterno({
    required String recorridoId,
    required int numeroHito,
    required double distanciaAcumuladaKm,
    required double lat,
    required double lon,
    String? fotoBase64,
  }) async {
    final String servidorInterno = baseUrlInterno;
    final headers = await construirHeadersAutorizados(
      incluirContentTypeJson: true,
    );
    final perfilId = await _perfilId();

    final body = {
      "perfil_id": perfilId,
      "numero_hito": numeroHito,
      "distancia_acumulada_km": distanciaAcumuladaKm,
      "lat": lat,
      "lon": lon,
    };

    if (fotoBase64 != null && fotoBase64.isNotEmpty) {
      body["foto_base64"] = fotoBase64;
    }

    final response = await http.post(
      Uri.parse("$servidorInterno/api/recorridos/$recorridoId/hitos"),
      headers: headers,
      body: jsonEncode(body),
    );

    if (response.statusCode != 201 && response.statusCode != 200) {
      throw Exception(
        "Error en servidor interno: ${response.statusCode} - ${response.body}",
      );
    }
  }

  /// Obtener hitos de un recorrido
  static Future<List<Map<String, dynamic>>> obtenerHitos(
    String recorridoId,
  ) async {
    const String servidorInterno =
        "https://apirutacity.com"; // IP especial para emulador

    final response = await http.get(
      Uri.parse(
        "$servidorInterno/api/recorridos/$recorridoId/hitos?perfil_id=$llaveId",
      ),
    );

    if (response.statusCode != 200) {
      throw Exception("Error cargando hitos");
    }

    final jsonData = json.decode(response.body);
    final data = jsonData is List ? jsonData : (jsonData["data"] ?? []);
    return List<Map<String, dynamic>>.from(data);
  }

  // La obtención de posiciones por recorrido (`getPosicionesRecorrido`) fue
  // removida porque la visualización/seguimiento en tiempo real desde el
  // administrador ya no se utiliza. Si se necesita en el futuro, reimplementar
  // aquí de forma explícita.

  static _GrafoCalles _construirGrafoDesdeCalles(List<dynamic> calles) {
    final nodos = <String, _NodoCalle>{};
    final adyacencias = <String, List<_AristaCalle>>{};

    for (final calle in calles) {
      final geometry = _extraerGeometryDeShape(calle);
      final coordinates = geometry?["coordinates"];
      if (geometry?["type"] != "LineString" || coordinates is! List) continue;

      final puntos = <_NodoCalle>[];
      for (final coord in coordinates) {
        if (coord is! List || coord.length < 2) continue;

        final lng = (coord[0] as num).toDouble();
        final lat = (coord[1] as num).toDouble();
        final key = _crearNodoKey(lng, lat);
        final nodo = nodos.putIfAbsent(key, () => _NodoCalle(key, lng, lat));
        puntos.add(nodo);
      }

      for (var i = 0; i < puntos.length - 1; i++) {
        final actual = puntos[i];
        final siguiente = puntos[i + 1];
        final distancia = _distancia(
          actual.lng,
          actual.lat,
          siguiente.lng,
          siguiente.lat,
        );

        adyacencias
            .putIfAbsent(actual.key, () => [])
            .add(_AristaCalle(destinoKey: siguiente.key, distancia: distancia));
        adyacencias
            .putIfAbsent(siguiente.key, () => [])
            .add(_AristaCalle(destinoKey: actual.key, distancia: distancia));
      }
    }

    return _GrafoCalles(nodos: nodos, adyacencias: adyacencias);
  }

  static Map<String, dynamic>? _extraerGeometryDeShape(dynamic shape) {
    dynamic parsedShape = shape;

    for (int i = 0; i < 3; i++) {
      if (parsedShape is String && parsedShape.trim().isNotEmpty) {
        final candidate = parsedShape.trim();
        if (!(candidate.startsWith("{") || candidate.startsWith("["))) break;

        try {
          parsedShape = jsonDecode(candidate);
          continue;
        } catch (_) {
          break;
        }
      }
      break;
    }

    if (parsedShape is List && parsedShape.isNotEmpty) {
      for (final item in parsedShape) {
        final geometry = _extraerGeometryDeShape(item);
        if (geometry != null) return geometry;
      }
      return null;
    }

    if (parsedShape is! Map) return null;

    final shapeMap = Map<String, dynamic>.from(parsedShape);

    for (final key in const ["shape", "geometry", "geom", "data", "ruta"]) {
      if (!shapeMap.containsKey(key)) continue;
      final geometry = _extraerGeometryDeShape(shapeMap[key]);
      if (geometry != null) return geometry;
    }

    final type = shapeMap["type"]?.toString();
    if (type == "LineString" && shapeMap["coordinates"] is List) {
      return shapeMap;
    }

    if (type == "MultiLineString" && shapeMap["coordinates"] is List) {
      final multiCoordinates = shapeMap["coordinates"] as List;
      if (multiCoordinates.isNotEmpty && multiCoordinates.first is List) {
        return {"type": "LineString", "coordinates": multiCoordinates.first};
      }
    }

    if (type == "Feature" && shapeMap["geometry"] != null) {
      return _extraerGeometryDeShape(shapeMap["geometry"]);
    }

    if (type == "FeatureCollection" && shapeMap["features"] is List) {
      for (final feature in shapeMap["features"] as List) {
        final geometry = _extraerGeometryDeShape(feature);
        if (geometry != null) return geometry;
      }
    }

    return null;
  }

  static String _crearNodoKey(double lng, double lat) {
    final lngNormalizado = (lng * 100000).round() / 100000;
    final latNormalizado = (lat * 100000).round() / 100000;
    return "$lngNormalizado,$latNormalizado";
  }

  static String? _buscarNodoMasCercano(
    Map<String, _NodoCalle> nodos,
    double lng,
    double lat,
  ) {
    String? mejorKey;
    var mejorDistancia = double.infinity;

    for (final entry in nodos.entries) {
      final distancia = _distancia(lng, lat, entry.value.lng, entry.value.lat);
      if (distancia < mejorDistancia) {
        mejorDistancia = distancia;
        mejorKey = entry.key;
      }
    }

    return mejorKey;
  }

  static List<String> _buscarRutaMasCorta(
    Map<String, List<_AristaCalle>> adyacencias,
    String origenKey,
    String destinoKey,
  ) {
    final distancias = <String, double>{origenKey: 0};
    final anteriores = <String, String>{};
    final visitados = <String>{};
    final pendientes = <String>{origenKey, destinoKey, ...adyacencias.keys};

    while (pendientes.isNotEmpty) {
      String? actual;
      var mejorDistancia = double.infinity;

      for (final key in pendientes) {
        final distancia = distancias[key] ?? double.infinity;
        if (distancia < mejorDistancia) {
          mejorDistancia = distancia;
          actual = key;
        }
      }

      if (actual == null || mejorDistancia == double.infinity) break;
      if (actual == destinoKey) break;

      pendientes.remove(actual);
      visitados.add(actual);

      for (final arista in adyacencias[actual] ?? const <_AristaCalle>[]) {
        if (visitados.contains(arista.destinoKey)) continue;

        final nuevaDistancia = mejorDistancia + arista.distancia;
        if (nuevaDistancia <
            (distancias[arista.destinoKey] ?? double.infinity)) {
          distancias[arista.destinoKey] = nuevaDistancia;
          anteriores[arista.destinoKey] = actual;
          pendientes.add(arista.destinoKey);
        }
      }
    }

    if (!distancias.containsKey(destinoKey)) return [];

    final ruta = <String>[destinoKey];
    var actual = destinoKey;

    while (actual != origenKey) {
      final anterior = anteriores[actual];
      if (anterior == null) return [];
      ruta.add(anterior);
      actual = anterior;
    }

    return ruta.reversed.toList();
  }

  static double _distancia(double lng1, double lat1, double lng2, double lat2) {
    final deltaLng = lng2 - lng1;
    final deltaLat = lat2 - lat1;
    return sqrt((deltaLng * deltaLng) + (deltaLat * deltaLat));
  }
}

Map<String, dynamic>? _buscarRutaDesdeCallesIsolate(Map<String, dynamic> args) {
  final calles = args["calles"] as List<dynamic>;
  final origenLng = (args["origenLng"] as num).toDouble();
  final origenLat = (args["origenLat"] as num).toDouble();
  final destinoLng = (args["destinoLng"] as num).toDouble();
  final destinoLat = (args["destinoLat"] as num).toDouble();

  final grafo = ApiService._construirGrafoDesdeCalles(calles);

  if (grafo.nodos.isEmpty) {
    throw Exception("La API no devolvio calles utilizables");
  }

  final origenKey = ApiService._buscarNodoMasCercano(
    grafo.nodos,
    origenLng,
    origenLat,
  );
  final destinoKey = ApiService._buscarNodoMasCercano(
    grafo.nodos,
    destinoLng,
    destinoLat,
  );

  if (origenKey == null || destinoKey == null) {
    throw Exception("No se pudo ubicar la ruta dentro de las calles");
  }

  final ruta = ApiService._buscarRutaMasCorta(
    grafo.adyacencias,
    origenKey,
    destinoKey,
  );

  if (ruta.isEmpty) {
    throw Exception("No existe una conexion entre esos puntos");
  }

  final coordinates = ruta
      .map((key) => [grafo.nodos[key]!.lng, grafo.nodos[key]!.lat])
      .toList();

  return {"type": "LineString", "coordinates": coordinates};
}

dynamic _decodeJsonBody(String body) {
  return jsonDecode(body);
}

class _GrafoCalles {
  const _GrafoCalles({required this.nodos, required this.adyacencias});

  final Map<String, _NodoCalle> nodos;
  final Map<String, List<_AristaCalle>> adyacencias;
}

class _NodoCalle {
  const _NodoCalle(this.key, this.lng, this.lat);

  final String key;
  final double lng;
  final double lat;
}

class _AristaCalle {
  const _AristaCalle({required this.destinoKey, required this.distancia});

  final String destinoKey;
  final double distancia;
}
