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
      version: 1,
      onCreate: (db, version) async {
        await db.execute("""
          CREATE TABLE ubicaciones_pendientes (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            recorrido_id TEXT NOT NULL,
            lat REAL NOT NULL,
            lon REAL NOT NULL,
            fecha_guardado TEXT NOT NULL
          )
        """);
      },
    );

    return _database!;
  }

  static Future<void> guardarUbicacionPendiente({
    required String recorridoId,
    required double lat,
    required double lon,
  }) async {
    final db = await obtenerBaseDeDatos();

    await db.insert("ubicaciones_pendientes", {
      "recorrido_id": recorridoId,
      "lat": lat,
      "lon": lon,
      "fecha_guardado": DateTime.now().toIso8601String(),
    });
  }

  static Future<List<Map<String, dynamic>>>
  obtenerUbicacionesPendientes() async {
    final db = await obtenerBaseDeDatos();

    return await db.query("ubicaciones_pendientes", orderBy: "id ASC");
  }

  static Future<void> eliminarUbicacionPendiente(int id) async {
    final db = await obtenerBaseDeDatos();

    await db.delete("ubicaciones_pendientes", where: "id = ?", whereArgs: [id]);
  }

  static Future<int> contarUbicacionesPendientes() async {
    final db = await obtenerBaseDeDatos();
    final resultado = await db.rawQuery(
      "SELECT COUNT(*) as total FROM ubicaciones_pendientes",
    );

    final total = resultado.first["total"];
    if (total is int) return total;
    if (total is num) return total.toInt();
    return 0;
  }

  static Future<void> sincronizarUbicacionesPendientes() async {
    if (_sincronizando) return;

    _sincronizando = true;

    try {
      final pendientes = await obtenerUbicacionesPendientes();

      for (final ubicacion in pendientes) {
        final id = ubicacion["id"];
        final recorridoId = ubicacion["recorrido_id"];
        final lat = ubicacion["lat"];
        final lon = ubicacion["lon"];

        if (id is! int ||
            recorridoId is! String ||
            lat is! num ||
            lon is! num) {
          continue;
        }

        try {
          await ApiService.registrarPosicionRecorrido(
            recorridoId: recorridoId,
            lat: lat.toDouble(),
            lon: lon.toDouble(),
          );

          await eliminarUbicacionPendiente(id);
        } catch (_) {
          break;
        }
      }
    } finally {
      _sincronizando = false;
    }
  }
}
