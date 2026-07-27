import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import 'package:rutacity/src/services/apis_service.dart';

class OfflineService {
  static Database? _database;
  static bool _sincronizando = false;

  static Future<Database> obtenerBaseDeDatos() async {
    if (_database != null) {
      return _database!;
    }

    final rutaBasesDeDatos = await getDatabasesPath();
    final ruta = join(rutaBasesDeDatos, "rutacity_offline.db");

    _database = await openDatabase(
      ruta,
      version: 3,
      onCreate: (db, version) async {
        await db.execute("""
          CREATE TABLE ubicaciones_pendientes (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            recorrido_id TEXT NOT NULL,
            perfil_id TEXT NOT NULL,
            lat REAL NOT NULL,
            lon REAL NOT NULL,
            fecha_guardado TEXT NOT NULL,
            sincronizado_interno INTEGER DEFAULT 0,
            sincronizado_externo INTEGER DEFAULT 0
          )
        """);

        await db.execute("""
          CREATE TABLE hitos_pendientes (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            recorrido_id TEXT NOT NULL,
            perfil_id TEXT NOT NULL,
            numero_hito INTEGER NOT NULL,
            distancia_acumulada_km REAL NOT NULL,
            lat REAL NOT NULL,
            lon REAL NOT NULL,
            foto_base64 TEXT,
            fecha_guardado TEXT NOT NULL,
            sincronizado_interno INTEGER DEFAULT 0,
            sincronizado_externo INTEGER DEFAULT 0
          )
        """);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute("""
            CREATE TABLE IF NOT EXISTS hitos_pendientes (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              recorrido_id TEXT NOT NULL,
              perfil_id TEXT NOT NULL,
              numero_hito INTEGER NOT NULL,
              distancia_acumulada_km REAL NOT NULL,
              lat REAL NOT NULL,
              lon REAL NOT NULL,
              foto_base64 TEXT,
              fecha_guardado TEXT NOT NULL,
              sincronizado_interno INTEGER DEFAULT 0,
              sincronizado_externo INTEGER DEFAULT 0
            )
          """);
        }

        if (oldVersion < 3) {
          await db.execute(
            "ALTER TABLE ubicaciones_pendientes ADD COLUMN perfil_id TEXT NOT NULL DEFAULT ''",
          );
          await db.execute(
            "ALTER TABLE ubicaciones_pendientes ADD COLUMN sincronizado_interno INTEGER DEFAULT 0",
          );
          await db.execute(
            "ALTER TABLE ubicaciones_pendientes ADD COLUMN sincronizado_externo INTEGER DEFAULT 0",
          );
          await db.execute(
            "ALTER TABLE hitos_pendientes ADD COLUMN perfil_id TEXT NOT NULL DEFAULT ''",
          );
          await db.execute(
            "ALTER TABLE hitos_pendientes ADD COLUMN sincronizado_interno INTEGER DEFAULT 0",
          );
          await db.execute(
            "ALTER TABLE hitos_pendientes ADD COLUMN sincronizado_externo INTEGER DEFAULT 0",
          );
        }
      },
    );

    return _database!;
  }

  // ========== UBICACIONES ==========
  static Future<void> guardarUbicacionPendiente({
    required String recorridoId,
    required String perfilId,
    required double lat,
    required double lon,
    required int sincronizadoInterno,
    required int sincronizadoExterno,
  }) async {
    final db = await obtenerBaseDeDatos();

    await db.insert("ubicaciones_pendientes", {
      "recorrido_id": recorridoId,
      "perfil_id": perfilId,
      "lat": lat,
      "lon": lon,
      "fecha_guardado": DateTime.now().toIso8601String(),
      "sincronizado_interno": sincronizadoInterno,
      "sincronizado_externo": sincronizadoExterno,
    });
  }

  static Future<List<Map<String, dynamic>>>
  obtenerUbicacionesPendientes() async {
    final db = await obtenerBaseDeDatos();

    return await db.query(
      "ubicaciones_pendientes",
      where: "sincronizado_interno = 0 OR sincronizado_externo = 0",
      orderBy: "id ASC",
    );
  }

  static Future<void> eliminarUbicacionPendiente(int id) async {
    final db = await obtenerBaseDeDatos();

    await db.delete("ubicaciones_pendientes", where: "id = ?", whereArgs: [id]);
  }

  static Future<int> contarUbicacionesPendientes() async {
    final db = await obtenerBaseDeDatos();
    final resultado = await db.rawQuery(
      "SELECT COUNT(*) as total FROM ubicaciones_pendientes WHERE sincronizado_interno = 0 OR sincronizado_externo = 0",
    );

    final total = resultado.first["total"];
    if (total is int) return total;
    if (total is num) return total.toInt();
    return 0;
  }

  static Future<void> actualizarUbicacionSincronizacion(
    int id, {
    int? sincronizadoInterno,
    int? sincronizadoExterno,
  }) async {
    final db = await obtenerBaseDeDatos();
    final values = <String, Object>{};

    if (sincronizadoInterno != null) {
      values["sincronizado_interno"] = sincronizadoInterno;
    }
    if (sincronizadoExterno != null) {
      values["sincronizado_externo"] = sincronizadoExterno;
    }

    if (values.isEmpty) return;

    await db.update(
      "ubicaciones_pendientes",
      values,
      where: "id = ?",
      whereArgs: [id],
    );
  }

  static Future<void> sincronizarUbicacionesPendientes() async {
    if (_sincronizando) return;

    _sincronizando = true;

    try {
      final pendientes = await obtenerUbicacionesPendientes();

      for (final ubicacion in pendientes) {
        final id = ubicacion["id"];
        final recorridoId = ubicacion["recorrido_id"];
        final perfilId = ubicacion["perfil_id"];
        final lat = ubicacion["lat"];
        final lon = ubicacion["lon"];
        final internoSync = ubicacion["sincronizado_interno"];
        final externoSync = ubicacion["sincronizado_externo"];

        if (id is! int ||
            recorridoId is! String ||
            perfilId is! String ||
            lat is! num ||
            lon is! num) {
          continue;
        }

        bool internoOk = internoSync is int && internoSync == 1;
        bool externoOk = externoSync is int && externoSync == 1;

        if (!internoOk) {
          try {
            await ApiService.registrarPosicionRecorridoInterno(
              recorridoId: recorridoId,
              lat: lat.toDouble(),
              lon: lon.toDouble(),
            );
            internoOk = true;
            await actualizarUbicacionSincronizacion(id, sincronizadoInterno: 1);
          } catch (e) {
            print("Error sincronizando posición interna $id: $e");
          }
        }

        if (!externoOk) {
          try {
            await ApiService.registrarPosicionRecorridoExterno(
              recorridoId: recorridoId,
              lat: lat.toDouble(),
              lon: lon.toDouble(),
            );
            externoOk = true;
            await actualizarUbicacionSincronizacion(id, sincronizadoExterno: 1);
          } catch (e) {
            print("Error sincronizando posición externa $id: $e");
          }
        }

        if (internoOk && externoOk) {
          await eliminarUbicacionPendiente(id);
          continue;
        }

        break;
      }
    } finally {
      _sincronizando = false;
    }
  }

  // ========== HITOS ==========
  static Future<void> guardarHitoPendiente({
    required String recorridoId,
    required String perfilId,
    required int numeroHito,
    required double distanciaAcumuladaKm,
    required double lat,
    required double lon,
    String? fotoBase64,
    required int sincronizadoInterno,
    required int sincronizadoExterno,
  }) async {
    final db = await obtenerBaseDeDatos();

    await db.insert("hitos_pendientes", {
      "recorrido_id": recorridoId,
      "perfil_id": perfilId,
      "numero_hito": numeroHito,
      "distancia_acumulada_km": distanciaAcumuladaKm,
      "lat": lat,
      "lon": lon,
      "foto_base64": fotoBase64,
      "fecha_guardado": DateTime.now().toIso8601String(),
      "sincronizado_interno": sincronizadoInterno,
      "sincronizado_externo": sincronizadoExterno,
    });
  }

  static Future<List<Map<String, dynamic>>> obtenerHitosPendientes() async {
    final db = await obtenerBaseDeDatos();

    return await db.query(
      "hitos_pendientes",
      where: "sincronizado_interno = 0 OR sincronizado_externo = 0",
      orderBy: "numero_hito ASC",
    );
  }

  static Future<void> actualizarHitoSincronizacion(
    int id, {
    int? sincronizadoInterno,
    int? sincronizadoExterno,
  }) async {
    final db = await obtenerBaseDeDatos();
    final values = <String, Object>{};

    if (sincronizadoInterno != null) {
      values["sincronizado_interno"] = sincronizadoInterno;
    }
    if (sincronizadoExterno != null) {
      values["sincronizado_externo"] = sincronizadoExterno;
    }

    if (values.isEmpty) return;

    await db.update(
      "hitos_pendientes",
      values,
      where: "id = ?",
      whereArgs: [id],
    );
  }

  static Future<void> eliminarHitoPendiente(int id) async {
    final db = await obtenerBaseDeDatos();

    await db.delete("hitos_pendientes", where: "id = ?", whereArgs: [id]);
  }

  static Future<void> marcarHitoSincronizado(int id) async {
    await actualizarHitoSincronizacion(
      id,
      sincronizadoInterno: 1,
      sincronizadoExterno: 1,
    );
  }

  static Future<int> contarHitosPendientes() async {
    final db = await obtenerBaseDeDatos();
    final resultado = await db.rawQuery(
      "SELECT COUNT(*) as total FROM hitos_pendientes WHERE sincronizado_interno = 0 OR sincronizado_externo = 0",
    );

    final total = resultado.first["total"];
    if (total is int) return total;
    if (total is num) return total.toInt();
    return 0;
  }

  static Future<void> sincronizarHitosPendientes() async {
    if (_sincronizando) return;

    _sincronizando = true;

    try {
      final pendientes = await obtenerHitosPendientes();

      for (final hito in pendientes) {
        final id = hito["id"];
        final recorridoId = hito["recorrido_id"];
        final numeroHito = hito["numero_hito"];
        final distancia = hito["distancia_acumulada_km"];
        final lat = hito["lat"];
        final lon = hito["lon"];
        final fotoBase64 = hito["foto_base64"];

        if (id is! int ||
            recorridoId is! String ||
            numeroHito is! int ||
            distancia is! num ||
            lat is! num ||
            lon is! num) {
          continue;
        }

        final internoSync = hito["sincronizado_interno"];
        final externoSync = hito["sincronizado_externo"];
        var internoOk = internoSync is int && internoSync == 1;
        var externoOk = externoSync is int && externoSync == 1;

        if (!internoOk) {
          try {
            await ApiService.registrarHitoInterno(
              recorridoId: recorridoId,
              numeroHito: numeroHito,
              distanciaAcumuladaKm: distancia.toDouble(),
              lat: lat.toDouble(),
              lon: lon.toDouble(),
              fotoBase64: fotoBase64 as String?,
            );
            internoOk = true;
            await actualizarHitoSincronizacion(id, sincronizadoInterno: 1);
          } catch (e) {
            print("Error sincronizando hito interno $id: $e");
          }
        }

        if (!externoOk) {
          try {
            await ApiService.registrarHitoExterno(
              recorridoId: recorridoId,
              numeroHito: numeroHito,
              distanciaAcumuladaKm: distancia.toDouble(),
              lat: lat.toDouble(),
              lon: lon.toDouble(),
              fotoBase64: fotoBase64 as String?,
            );
            externoOk = true;
            await actualizarHitoSincronizacion(id, sincronizadoExterno: 1);
          } catch (e) {
            print("Error sincronizando hito externo $id: $e");
          }
        }

        if (internoOk && externoOk) {
          await eliminarHitoPendiente(id);
          continue;
        }

        break;
      }
    } finally {
      _sincronizando = false;
    }
  }
}
