import 'dart:convert';
import 'dart:io';

import 'apis_service.dart';
import 'offline_service.dart';

class HitosService {
  static const double DISTANCIA_HITO_KM = 1.0; // Cada 1 km
  static const double TOLERANCIA_KM = 0.05; // 50 metros de tolerancia

  /// Verificar si se debe crear un hito basado en distancia acumulada
  static bool debeCrearHito({
    required double distanciaActualKm,
    required double ultimaDistanciaHitoKm,
  }) {
    final diferencia = distanciaActualKm - ultimaDistanciaHitoKm;
    return diferencia >= (DISTANCIA_HITO_KM - TOLERANCIA_KM);
  }

  /// Calcular próximo número de hito basado en distancia acumulada
  static int calcularNumeroHito(double distanciaKm) {
    return (distanciaKm / DISTANCIA_HITO_KM).round();
  }

  /// Crear hito con foto opcional
  static Future<void> crearHito({
    required String recorridoId,
    required double distanciaAcumuladaKm,
    required double lat,
    required double lon,
    File? imagenCapturada,
    String? perfilId,
  }) async {
    try {
      final numeroHito = calcularNumeroHito(distanciaAcumuladaKm);
      String? fotoBase64;

      // Convertir imagen a Base64 si fue capturada
      if (imagenCapturada != null) {
        fotoBase64 = await _convertirImagenABase64(imagenCapturada);
      }

      // Guardar en SQLite (siempre, para respaldo offline)
      await OfflineService.guardarHitoPendiente(
        recorridoId: recorridoId,
        perfilId: perfilId ?? ApiService.llaveId,
        numeroHito: numeroHito,
        distanciaAcumuladaKm: distanciaAcumuladaKm,
        lat: lat,
        lon: lon,
        fotoBase64: fotoBase64,
        sincronizadoInterno: 0,
        sincronizadoExterno: 0,
      );

      // Intentar enviar a servidores
      try {
        await ApiService.registrarHito(
          recorridoId: recorridoId,
          numeroHito: numeroHito,
          distanciaAcumuladaKm: distanciaAcumuladaKm,
          lat: lat,
          lon: lon,
          fotoBase64: fotoBase64,
        );

        // Si fue exitoso, marcar como sincronizado en SQLite
        final hitos = await OfflineService.obtenerHitosPendientes();
        for (final hito in hitos) {
          if (hito["recorrido_id"] == recorridoId &&
              hito["numero_hito"] == numeroHito) {
            await OfflineService.marcarHitoSincronizado(hito["id"]);
            break;
          }
        }
      } catch (e) {
        print("Hito guardado offline, se sincronizará después: $e");
      }
    } catch (e) {
      print("Error creando hito: $e");
      rethrow;
    }
  }

  /// Convertir imagen a Base64
  static Future<String> _convertirImagenABase64(File imagenArchivo) async {
    try {
      final bytes = await imagenArchivo.readAsBytes();
      return base64Encode(bytes);
    } catch (e) {
      throw Exception("Error al convertir imagen a Base64: $e");
    }
  }

  /// Comprimir imagen ante de convertir a Base64
  /// NOTA: Requiere instalación de image_picker con size limit
  static Future<String> _convertirImagenABase64Comprimida({
    required File imagenArchivo,
  }) async {
    try {
      final bytes = await imagenArchivo.readAsBytes();

      // Por ahora, solo convertimos a Base64
      // En futuro, agregar compresión con package:image
      if (bytes.lengthInMb() > 2) {
        throw Exception(
          "La imagen excede 2MB. Redimensiona antes de capturar.",
        );
      }

      return base64Encode(bytes);
    } catch (e) {
      throw Exception("Error procesando imagen: $e");
    }
  }

  /// Obtener hitos pendientes de sincronización
  static Future<List<Map<String, dynamic>>> obtenerHitosPendientes() async {
    return await OfflineService.obtenerHitosPendientes();
  }

  /// Sincronizar hitos pendientes
  static Future<void> sincronizarHitosPendientes() async {
    await OfflineService.sincronizarHitosPendientes();
  }

  /// Contar hitos pendientes
  static Future<int> contarHitosPendientes() async {
    return await OfflineService.contarHitosPendientes();
  }
}

extension FileSizeExtension on List<int> {
  double lengthInMb() => length / (1024 * 1024);
}
