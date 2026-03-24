import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart' as geo;
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import 'package:rutacity/src/services/apis_service.dart';
import 'package:rutacity/src/services/offline_service.dart';

class RecorridoActivo extends StatefulWidget {
  const RecorridoActivo({
    super.key,
    required this.vehiculoSeleccionado,
    required this.rutaSeleccionada,
    required this.recorridoActivo,
  });

  final Map<String, dynamic> vehiculoSeleccionado;
  final Map<String, dynamic> rutaSeleccionada;
  final Map<String, dynamic> recorridoActivo;

  @override
  State<RecorridoActivo> createState() => _RecorridoActivoState();
}

class _RecorridoActivoState extends State<RecorridoActivo> {
  static const String _rutaSourceId = "ruta-activa-source";
  static const String _rutaLayerId = "ruta-activa-layer";
  static const String _ubicacionSourceId = "carro-source";
  static const String _ubicacionLayerId = "carro-layer";
  static const String _destinoSourceId = "destino-source";
  static const String _destinoLayerId = "destino-layer";
  static const double _distanciaMinimaParaFinalizarMetros = 35;

  MapboxMap? mapboxMap;
  StreamSubscription<geo.Position>? _posicionSubscription;
  Timer? _timerDuracion;
  Timer? _timerSincronizacion;
  Map<String, dynamic>? _rutaGeometry;
  geo.Position? _ultimaPosicion;
  Duration _duracionRecorrido = Duration.zero;
  double _kilometrosRecorridos = 0;
  bool _mapaInicialCentrado = false;
  bool _cargandoMapa = true;
  bool _finalizando = false;
  int _ubicacionesPendientes = 0;
  bool _vistaCerrada = false;

  @override
  void initState() {
    super.initState();
    _iniciarContador();
    _iniciarSincronizacionOffline();
    _prepararRuta();
  }

  @override
  void dispose() {
    _vistaCerrada = true;
    mapboxMap = null;
    _timerDuracion?.cancel();
    _timerSincronizacion?.cancel();
    _posicionSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final distanciaFinal = _distanciaAlPuntoFinalMetros();
    final puedeFinalizar = _llegoAlPuntoFinal();
    final horas = _duracionRecorrido.inHours.toString().padLeft(2, "0");
    final minutos = (_duracionRecorrido.inMinutes % 60).toString().padLeft(
      2,
      "0",
    );
    final segundos = (_duracionRecorrido.inSeconds % 60).toString().padLeft(
      2,
      "0",
    );
    final textoDuracion = "$horas:$minutos:$segundos";
    final nombreRuta = widget.rutaSeleccionada["nombre_ruta"];
    final textoRuta = nombreRuta is String && nombreRuta.isNotEmpty
        ? nombreRuta
        : "Ruta seleccionada";
    final placa = widget.vehiculoSeleccionado["placa"];
    final marca = widget.vehiculoSeleccionado["marca"];
    final placaTexto = placa is String ? placa : "Sin placa";
    final marcaTexto = marca is String ? marca : "Sin marca";
    final descripcionVehiculo = "$placaTexto - $marcaTexto";

    return Scaffold(
      appBar: AppBar(
        title: const Text("Recorrido activo"),
        backgroundColor: const Color.fromARGB(255, 255, 225, 182),
      ),
      body: Stack(
        children: [
          MapWidget(
            styleUri: MapboxStyles.STANDARD,
            onMapCreated: (map) async {
              if (_vistaCerrada || !mounted) return;
              mapboxMap = map;

              if (_rutaGeometry != null) {
                await _dibujarRutaSeleccionada();
              }

              await _iniciarUbicacionTiempoReal();
            },
          ),
          Positioned(
            top: 16,
            left: 16,
            right: 16,
            child: Row(
              children: [
                Expanded(
                  child: _buildInfoBox(
                    titulo: "Kilometros",
                    valor: "${_kilometrosRecorridos.toStringAsFixed(2)} km",
                    alineacion: CrossAxisAlignment.start,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildInfoBox(
                    titulo: "Duracion",
                    valor: textoDuracion,
                    alineacion: CrossAxisAlignment.end,
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 20,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black12,
                        blurRadius: 12,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        textoRuta,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        descripcionVehiculo,
                        style: const TextStyle(
                          fontSize: 14,
                          color: Colors.black54,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        puedeFinalizar
                            ? "Ya llegaste al punto final."
                            : distanciaFinal == null
                            ? "Aun no se detecta cercania al punto final."
                            : "Faltan ${distanciaFinal.toStringAsFixed(0)} m para finalizar.",
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: puedeFinalizar
                              ? const Color.fromARGB(255, 32, 146, 70)
                              : const Color.fromARGB(255, 194, 137, 23),
                        ),
                      ),
                      if (_ubicacionesPendientes > 0) ...[
                        const SizedBox(height: 6),
                        Text(
                          "Pendientes por sincronizar: $_ubicacionesPendientes",
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color.fromARGB(255, 192, 52, 42),
                          ),
                        ),
                      ],
                      if (_cargandoMapa) ...[
                        const SizedBox(height: 12),
                        const LinearProgressIndicator(),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _finalizando ? null : _finalizarRuta,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color.fromARGB(255, 214, 46, 46),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    child: _finalizando
                        ? const SizedBox(
                            height: 22,
                            width: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            puedeFinalizar
                                ? "Finalizar ruta"
                                : "Salir del recorrido",
                          ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoBox({
    required String titulo,
    required String valor,
    required CrossAxisAlignment alineacion,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: alineacion,
        children: [
          Text(
            titulo,
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
          const SizedBox(height: 4),
          Text(
            valor,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  void _iniciarContador() {
    _timerDuracion = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;

      setState(() {
        _duracionRecorrido += const Duration(seconds: 1);
      });
    });
  }

  void _iniciarSincronizacionOffline() {
    _cargarCantidadPendientes();

    _timerSincronizacion = Timer.periodic(const Duration(seconds: 20), (
      _,
    ) async {
      await _sincronizarPendientes();
    });
  }

  Future<void> _cargarCantidadPendientes() async {
    final total = await OfflineService.contarUbicacionesPendientes();

    if (!mounted || _vistaCerrada) return;

    setState(() {
      _ubicacionesPendientes = total;
    });
  }

  Future<void> _sincronizarPendientes() async {
    await OfflineService.sincronizarUbicacionesPendientes();
    await _cargarCantidadPendientes();
  }

  Future<void> _prepararRuta() async {
    try {
      Map<String, dynamic>? geometry = _extraerGeometryDeShape(
        widget.rutaSeleccionada["shape"],
      );

      final id = widget.rutaSeleccionada["id"];

      if (geometry == null && id != null) {
        try {
          final rutaDetalle = await ApiService.getRutaDetalle(id.toString());
          geometry = _extraerGeometryDeShape(rutaDetalle["shape"]);
        } catch (_) {}
      }

      if (geometry == null) {
        final rutasActualizadas = await ApiService.getRutas();
        final rutaEncontrada = rutasActualizadas
            .cast<Map<String, dynamic>?>()
            .firstWhere(
              (item) =>
                  item != null &&
                  ((id != null && item["id"]?.toString() == id.toString()) ||
                      (item["nombre_ruta"]?.toString() ==
                          widget.rutaSeleccionada["nombre_ruta"]?.toString())),
              orElse: () => null,
            );

        if (rutaEncontrada != null) {
          geometry = _extraerGeometryDeShape(rutaEncontrada["shape"]);
        }
      }

      if (geometry == null) {
        throw Exception("La ruta no tiene geometria valida.");
      }

      if (!mounted || _vistaCerrada) return;

      setState(() {
        _rutaGeometry = geometry;
        _cargandoMapa = false;
      });

      if (mapboxMap != null) {
        await _dibujarRutaSeleccionada();
      }
    } catch (e) {
      if (!mounted || _vistaCerrada) return;

      setState(() {
        _cargandoMapa = false;
      });

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Error cargando la ruta: $e")));
    }
  }

  Future<bool> _asegurarPermisosUbicacion() async {
    final servicioActivo = await geo.Geolocator.isLocationServiceEnabled();
    if (!servicioActivo) return false;

    var permiso = await geo.Geolocator.checkPermission();
    if (permiso == geo.LocationPermission.denied) {
      permiso = await geo.Geolocator.requestPermission();
    }

    if (permiso == geo.LocationPermission.denied ||
        permiso == geo.LocationPermission.deniedForever) {
      return false;
    }

    return true;
  }

  Future<void> _iniciarUbicacionTiempoReal() async {
    if (_vistaCerrada || mapboxMap == null) return;

    final permisosOk = await _asegurarPermisosUbicacion();
    if (!permisosOk) {
      if (!mounted || _vistaCerrada) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Activa los permisos de ubicaciÃ³n.")),
      );
      return;
    }

    try {
      final posicionInicial = await geo.Geolocator.getCurrentPosition(
        locationSettings: const geo.LocationSettings(
          accuracy: geo.LocationAccuracy.high,
        ),
      );

      if (!_vistaCerrada) {
        await _registrarPosicion(posicionInicial);
        await _actualizarUbicacionEnMapa(posicionInicial);
      }
    } catch (_) {}

    await _posicionSubscription?.cancel();
    if (_vistaCerrada || !mounted) return;
    _posicionSubscription =
        geo.Geolocator.getPositionStream(
          locationSettings: const geo.LocationSettings(
            accuracy: geo.LocationAccuracy.high,
            distanceFilter: 3,
          ),
        ).listen((posicion) async {
          if (_ultimaPosicion != null) {
            final metros = geo.Geolocator.distanceBetween(
              _ultimaPosicion!.latitude,
              _ultimaPosicion!.longitude,
              posicion.latitude,
              posicion.longitude,
            );

            if (mounted && !_vistaCerrada) {
              setState(() {
                _kilometrosRecorridos += metros / 1000;
              });
            }
          }

          _ultimaPosicion = posicion;
          if (_vistaCerrada || !mounted) return;
          await _registrarPosicion(posicion);
          if (_vistaCerrada || !mounted) return;
          await _actualizarUbicacionEnMapa(posicion);
        });
  }

  Future<void> _registrarPosicion(geo.Position posicion) async {
    final recorridoId = widget.recorridoActivo["id"];
    if (recorridoId is! String || recorridoId.isEmpty) return;

    try {
      await ApiService.registrarPosicionRecorrido(
        recorridoId: recorridoId,
        lat: posicion.latitude,
        lon: posicion.longitude,
      );

      await _sincronizarPendientes();
    } catch (_) {
      await OfflineService.guardarUbicacionPendiente(
        recorridoId: recorridoId,
        lat: posicion.latitude,
        lon: posicion.longitude,
      );

      await _cargarCantidadPendientes();
    }
  }

  Future<void> _actualizarUbicacionEnMapa(geo.Position posicion) async {
    final mapa = mapboxMap;
    if (_vistaCerrada || mapa == null) return;

    final geoJson = {
      "type": "FeatureCollection",
      "features": [
        {
          "type": "Feature",
          "properties": {"tipo": "carro"},
          "geometry": {
            "type": "Point",
            "coordinates": [posicion.longitude, posicion.latitude],
          },
        },
      ],
    };

    try {
      await mapa.style.setStyleSourceProperty(
        _ubicacionSourceId,
        "data",
        jsonEncode(geoJson),
      );
    } catch (_) {
      if (_vistaCerrada || mapboxMap == null) return;
      await mapa.style.addSource(
        GeoJsonSource(id: _ubicacionSourceId, data: jsonEncode(geoJson)),
      );

      await mapa.style.addLayer(
        CircleLayer(
          id: _ubicacionLayerId,
          sourceId: _ubicacionSourceId,
          circleColor: const Color.fromARGB(255, 41, 128, 255).toARGB32(),
          circleRadius: 8.0,
          circleStrokeColor:
              const Color.fromARGB(255, 255, 255, 255).toARGB32(),
          circleStrokeWidth: 2.0,
          circleOpacity: 0.95,
        ),
      );
    }

    if (!_mapaInicialCentrado && _rutaGeometry == null) {
      _mapaInicialCentrado = true;
      await mapa.setCamera(
        CameraOptions(
          center: Point(
            coordinates: Position(posicion.longitude, posicion.latitude),
          ),
          zoom: 15.5,
        ),
      );
    }
  }

  Future<void> _dibujarRutaSeleccionada() async {
    final mapa = mapboxMap;
    if (_vistaCerrada || mapa == null || _rutaGeometry == null) return;

    final geoJson = {"type": "Feature", "geometry": _rutaGeometry};

    try {
      await mapa.style.setStyleSourceProperty(
        _rutaSourceId,
        "data",
        jsonEncode(geoJson),
      );
    } catch (_) {
      if (_vistaCerrada || mapboxMap == null) return;
      await mapa.style.addSource(
        GeoJsonSource(id: _rutaSourceId, data: jsonEncode(geoJson)),
      );

      await mapa.style.addLayer(
        LineLayer(
          id: _rutaLayerId,
          sourceId: _rutaSourceId,
          lineColor: const Color.fromARGB(255, 30, 115, 255).toARGB32(),
          lineWidth: 6.5,
          lineOpacity: 0.9,
        ),
      );
    }

    await _dibujarPuntoFinal();
    _centrarCamaraEnRuta(_rutaGeometry!);
  }

  Future<void> _dibujarPuntoFinal() async {
    final mapa = mapboxMap;
    if (_vistaCerrada || mapa == null || _rutaGeometry == null) return;

    final ultimoPunto = _ultimoPuntoRuta();
    if (ultimoPunto == null || ultimoPunto.length < 2) return;

    final lng = ultimoPunto[0];
    final lat = ultimoPunto[1];

    if (lng is! num || lat is! num) return;

    final geoJson = {
      "type": "FeatureCollection",
      "features": [
        {
          "type": "Feature",
          "properties": {"tipo": "destino"},
          "geometry": {
            "type": "Point",
            "coordinates": [lng.toDouble(), lat.toDouble()],
          },
        },
      ],
    };

    try {
      await mapa.style.setStyleSourceProperty(
        _destinoSourceId,
        "data",
        jsonEncode(geoJson),
      );
    } catch (_) {
      if (_vistaCerrada || mapboxMap == null) return;
      await mapa.style.addSource(
        GeoJsonSource(id: _destinoSourceId, data: jsonEncode(geoJson)),
      );

      await mapa.style.addLayer(
        CircleLayer(
          id: _destinoLayerId,
          sourceId: _destinoSourceId,
          circleColor: const Color.fromARGB(255, 224, 72, 58).toARGB32(),
          circleRadius: 9.0,
          circleStrokeColor:
              const Color.fromARGB(255, 255, 255, 255).toARGB32(),
          circleStrokeWidth: 2.0,
          circleOpacity: 0.95,
        ),
      );
    }
  }

  void _centrarCamaraEnRuta(Map<String, dynamic> geometry) {
    final mapa = mapboxMap;
    final coordinates = geometry["coordinates"];
    if (_vistaCerrada ||
        mapa == null ||
        coordinates is! List ||
        coordinates.isEmpty) {
      return;
    }

    _mapaInicialCentrado = true;

    double minLng = double.infinity;
    double maxLng = double.negativeInfinity;
    double minLat = double.infinity;
    double maxLat = double.negativeInfinity;

    for (final point in coordinates) {
      if (point is List && point.length >= 2) {
        final lng = (point[0] as num).toDouble();
        final lat = (point[1] as num).toDouble();
        if (lng < minLng) minLng = lng;
        if (lng > maxLng) maxLng = lng;
        if (lat < minLat) minLat = lat;
        if (lat > maxLat) maxLat = lat;
      }
    }

    final centerLng = (minLng + maxLng) / 2;
    final centerLat = (minLat + maxLat) / 2;

    mapa.setCamera(
      CameraOptions(
        center: Point(coordinates: Position(centerLng, centerLat)),
        zoom: 13.5,
      ),
    );
  }

  Map<String, dynamic>? _extraerGeometryDeShape(dynamic shape) {
    dynamic parsedShape = shape;

    for (int i = 0; i < 3; i++) {
      if (parsedShape is String && parsedShape.trim().isNotEmpty) {
        final candidate = parsedShape.trim();
        if (!(candidate.startsWith("{") || candidate.startsWith("["))) {
          break;
        }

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
        if (geometry != null) {
          return geometry;
        }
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

    final tipo = shapeMap["type"]?.toString();

    if (tipo == "LineString" && shapeMap["coordinates"] is List) {
      return shapeMap;
    }

    if (tipo == "MultiLineString" && shapeMap["coordinates"] is List) {
      final multiCoordinates = shapeMap["coordinates"] as List;
      if (multiCoordinates.isNotEmpty && multiCoordinates.first is List) {
        return {"type": "LineString", "coordinates": multiCoordinates.first};
      }
    }

    if (tipo == "Feature" && shapeMap["geometry"] != null) {
      return _extraerGeometryDeShape(shapeMap["geometry"]);
    }

    if (tipo == "FeatureCollection" && shapeMap["features"] is List) {
      for (final feature in shapeMap["features"] as List) {
        final geometry = _extraerGeometryDeShape(feature);
        if (geometry != null) {
          return geometry;
        }
      }
    }

    return null;
  }

  List<dynamic>? _ultimoPuntoRuta() {
    final coordinates = _rutaGeometry?["coordinates"];
    if (coordinates is List && coordinates.isNotEmpty) {
      final ultimo = coordinates.last;
      if (ultimo is List && ultimo.length >= 2) {
        return ultimo;
      }
    }
    return null;
  }

  bool _llegoAlPuntoFinal() {
    final ultimoPunto = _ultimoPuntoRuta();
    if (_ultimaPosicion == null || ultimoPunto == null) return false;

    final lng = ultimoPunto[0];
    final lat = ultimoPunto[1];
    if (lng is! num || lat is! num) return false;

    final distancia = geo.Geolocator.distanceBetween(
      _ultimaPosicion!.latitude,
      _ultimaPosicion!.longitude,
      lat.toDouble(),
      lng.toDouble(),
    );

    return distancia <= _distanciaMinimaParaFinalizarMetros;
  }

  double? _distanciaAlPuntoFinalMetros() {
    final ultimoPunto = _ultimoPuntoRuta();
    if (_ultimaPosicion == null || ultimoPunto == null) return null;

    final lng = ultimoPunto[0];
    final lat = ultimoPunto[1];
    if (lng is! num || lat is! num) return null;

    return geo.Geolocator.distanceBetween(
      _ultimaPosicion!.latitude,
      _ultimaPosicion!.longitude,
      lat.toDouble(),
      lng.toDouble(),
    );
  }

  Future<void> _finalizarRuta() async {
    if (!_llegoAlPuntoFinal()) {
      if (!mounted) return;
      Navigator.pop(context, false);
      return;
    }

    final recorridoId = widget.recorridoActivo["id"];
    if (recorridoId is! String || recorridoId.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("No se encontro el recorrido.")),
      );
      return;
    }

    setState(() {
      _finalizando = true;
    });

    try {
      await ApiService.finalizarRecorrido(recorridoId);

      if (!mounted) return;

      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Error finalizando ruta: $e")));
    } finally {
      if (mounted) {
        setState(() {
          _finalizando = false;
        });
      }
    }
  }
}
