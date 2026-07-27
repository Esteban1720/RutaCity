import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

class CaducidadService {
  static const int TIEMPO_MAXIMO_MINUTOS = 24 * 60; // 24 horas en minutos
  static const int TIEMPO_ALERTA_MINUTOS = 23 * 60; // Alerta a 23h

  /// Calcular si el recorrido debe ser suspendido
  static bool deberiaSerSuspendido({required DateTime fechaInicio}) {
    final ahora = DateTime.now();
    final diferencia = ahora.difference(fechaInicio);
    final minutosTranscurridos = diferencia.inMinutes;

    return minutosTranscurridos >= TIEMPO_MAXIMO_MINUTOS;
  }

  /// Calcular minutos restantes antes de la suspensión automática
  static int minutosRestantes({required DateTime fechaInicio}) {
    final ahora = DateTime.now();
    final diferencia = ahora.difference(fechaInicio);
    final minutosTranscurridos = diferencia.inMinutes;
    final minutosResidual = TIEMPO_MAXIMO_MINUTOS - minutosTranscurridos;

    return minutosResidual > 0 ? minutosResidual : 0;
  }

  /// Verificar si debiera mostrar alerta de caducidad próxima
  static bool debierasMostrarAlerta({required DateTime fechaInicio}) {
    final minutosRest = minutosRestantes(fechaInicio: fechaInicio);
    return minutosRest <= (TIEMPO_MAXIMO_MINUTOS - TIEMPO_ALERTA_MINUTOS) &&
        minutosRest > 0;
  }

  /// Convertir minutos restantes a formato legible (HH:MM)
  static String formatearTiempoRestante(int minutos) {
    final horas = minutos ~/ 60;
    final mins = minutos % 60;
    return "${horas.toString().padLeft(2, '0')}:${mins.toString().padLeft(2, '0')}";
  }

  /// Convertir minutos restantes a formato legible (12h 30m)
  static String formatearTiempoRestanteLargo(int minutos) {
    final horas = minutos ~/ 60;
    final mins = minutos % 60;

    if (horas == 0) {
      return "${mins}m restantes";
    } else if (mins == 0) {
      return "${horas}h restantes";
    } else {
      return "${horas}h ${mins}m restantes";
    }
  }

  /// Obtener color según estado de caducidad
  static Color obtenerColorAlerta({required DateTime fechaInicio}) {
    final restantes = minutosRestantes(fechaInicio: fechaInicio);
    final minutosAlerta = TIEMPO_MAXIMO_MINUTOS - TIEMPO_ALERTA_MINUTOS;

    // Verde: Más de 23 horas
    if (restantes > minutosAlerta) {
      return const Color.fromARGB(255, 76, 175, 80); // Verde
    }
    // Naranja: De 23h a 1h
    else if (restantes > 60) {
      return const Color.fromARGB(255, 255, 152, 0); // Naranja
    }
    // Rojo: Menos de 1 hora
    else if (restantes > 0) {
      return const Color.fromARGB(255, 244, 67, 54); // Rojo
    }
    // Gris: Expirado
    else {
      return const Color.fromARGB(255, 158, 158, 158); // Gris
    }
  }

  /// Obtener mensaje de estado
  static String obtenerMensajeEstado({
    required DateTime fechaInicio,
    required bool suspendido,
  }) {
    if (suspendido) {
      return "Recorrido suspendido por exceso de tiempo";
    }

    final restantes = minutosRestantes(fechaInicio: fechaInicio);

    if (restantes <= 0) {
      return "Tiempo expirado - El recorrido será suspendido";
    } else if (restantes < 60) {
      return "CRÍTICO: ${restantes}m restantes";
    } else if (restantes < (TIEMPO_MAXIMO_MINUTOS - TIEMPO_ALERTA_MINUTOS)) {
      return "Alerta: Menos de 1h restante";
    } else {
      return "Recorrido activo";
    }
  }

  /// Finalizar un recorrido
  static Future<bool> finalizarRecorrido({
    required String recorridoId,
    required String perfilId,
  }) async {
    final url = Uri.parse(
      'https://tuapi.com/api/recorridos/$recorridoId/finalizar',
    );

    try {
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'perfil_id': perfilId}),
      );

      if (response.statusCode == 200) {
        return true;
      } else {
        print('Error al finalizar recorrido: ${response.body}');
        return false;
      }
    } catch (e) {
      print('Excepción al finalizar recorrido: $e');
      return false;
    }
  }
}
