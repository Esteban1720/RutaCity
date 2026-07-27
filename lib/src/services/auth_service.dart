import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class AuthService {
  static const String _usuarioCacheKey = "usuario_cache";
  static const String backend =
      "https://apirutacity.com"; // Cambia esto por tu URL real

  static Map<String, dynamic> _normalizarUsuario(dynamic data) {
    if (data is! Map) return {};
    var usuario = Map<String, dynamic>.from(data);

    if (usuario["data"] is Map) {
      usuario = Map<String, dynamic>.from(usuario["data"] as Map);
    }

    if (usuario["usuario"] is Map) {
      usuario = Map<String, dynamic>.from(usuario["usuario"] as Map);
    }

    return usuario;
  }

  // Guardar tokens
  static Future<void> guardarTokens(
    String accessToken,
    String refreshToken,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString("accessToken", accessToken);
    await prefs.setString("refreshToken", refreshToken);
  }

  // Obtener access token
  static Future<String?> obtenerAccessToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString("accessToken");
  }

  // Obtener refresh token
  static Future<String?> obtenerRefreshToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString("refreshToken");
  }

  // Limpiar tokens
  static Future<void> limpiarTokens() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove("accessToken");
    await prefs.remove("refreshToken");
  }

  // Verificar si existe token
  static Future<bool> existeToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString("accessToken") != null;
  }

  static Future<Map<String, dynamic>?> obtenerUsuario() async {
    try {
      String? token = await obtenerAccessToken();

      if (token == null) return null;

      final response = await http.get(
        Uri.parse("$backend/api/usuarios/perfil"),
        headers: {"Authorization": "Bearer $token"},
      );

      if (response.statusCode == 200) {
        final usuario = _normalizarUsuario(jsonDecode(response.body));
        await guardarUsuarioCache(usuario);
        return usuario;
      }

      // 🔥 SI TOKEN EXPIRÓ → INTENTAR REFRESH
      if (response.statusCode == 401) {
        bool refreshed = await _refreshToken();

        if (refreshed) {
          // 🔁 Reintentar
          return await obtenerUsuario();
        } else {
          await limpiarTokens();
          return null;
        }
      }

      return null;
    } catch (e) {
      debugPrint("Error obtenerUsuario: $e");
      return null;
    }
  }

  static Future<Map<String, dynamic>> actualizarUsuario({
    String? nombre,
    String? foto,
  }) async {
    try {
      final token = await obtenerAccessToken();

      if (token == null) {
        throw Exception("No hay sesi\u00f3n activa.");
      }

      final body = <String, dynamic>{};
      if (nombre != null) body["nombre"] = nombre;
      if (foto != null) body["foto"] = foto;

      final response = await http.put(
        Uri.parse("$backend/api/usuarios/perfil"),
        headers: {
          "Content-Type": "application/json",
          "Authorization": "Bearer $token",
        },
        body: jsonEncode(body),
      );

      if (response.statusCode == 200) {
        final usuario = _normalizarUsuario(jsonDecode(response.body));
        await guardarUsuarioCache(usuario);
        return usuario;
      }

      if (response.statusCode == 401) {
        final refreshed = await _refreshToken();

        if (refreshed) {
          return await actualizarUsuario(nombre: nombre, foto: foto);
        }

        await limpiarTokens();
        throw Exception("La sesi\u00f3n expir\u00f3.");
      }

      throw Exception("No se pudo actualizar el perfil.");
    } catch (e) {
      throw Exception("Error actualizando usuario: $e");
    }
  }

  static Future<bool> _refreshToken() async {
    try {
      final refreshToken = await obtenerRefreshToken();

      if (refreshToken == null) return false;

      final response = await http.post(
        Uri.parse("$backend/api/usuarios/refresh"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"token": refreshToken}),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        await guardarTokens(data["accessToken"], data["refreshToken"]);

        return true;
      } else {
        await limpiarTokens();
        return false;
      }
    } catch (e) {
      debugPrint("Error refresh: $e");
      return false;
    }
  }

  static Future<bool> hayConexionBackend() async {
    try {
      final response = await http
          .get(Uri.parse("$backend/conexion"))
          .timeout(const Duration(seconds: 3));

      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<void> guardarUsuarioCache(Map<String, dynamic> usuario) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_usuarioCacheKey, jsonEncode(usuario));
  }

  static Future<Map<String, dynamic>?> obtenerUsuarioCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final usuarioGuardado = prefs.getString(_usuarioCacheKey);
      if (usuarioGuardado == null || usuarioGuardado.isEmpty) return null;
      return Map<String, dynamic>.from(jsonDecode(usuarioGuardado));
    } catch (_) {
      return null;
    }
  }

  /// Limpiar sesión completa (tokens + usuario cache)
  static Future<void> limpiarSesion() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_usuarioCacheKey);
    await limpiarTokens();
  }
}
