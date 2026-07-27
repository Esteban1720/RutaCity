import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart' as geo;
import 'package:image_picker/image_picker.dart' hide ImageSource;
import 'package:image_picker/image_picker.dart' as img_picker show ImageSource;
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import 'package:rutacity/src/services/apis_service.dart';
import 'package:rutacity/src/services/offline_service.dart';
import 'package:rutacity/src/services/hitos_service.dart';
import 'package:rutacity/src/services/caducidad_service.dart';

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

class _RecorridoActivoState extends State<RecorridoActivo>
    with WidgetsBindingObserver {
  static const String _rutaSourceId = "ruta-activa-source";
  static const String _rutaLayerId = "ruta-activa-layer";
  static const String _ubicacionSourceId = "carro-source";
  static const String _ubicacionLayerId = "carro-layer";
  static const String _ubicacionPulseLayerId = "carro-pulse-layer";
  static const String _destinoSourceId = "destino-source";
  static const String _destinoLayerId = "destino-layer";
  static const String _rutaDesvioSourceId = "ruta-desvio-source";
  static const String _rutaDesvioLayerId = "ruta-desvio-layer";
  static const double _distanciaMinimaParaFinalizarMetros = 35;
  static const double _distanciaActualizacionRutaAccesoMetros = 100;
  bool _calculandoRutaDeDesvio = false;

  MapboxMap? mapboxMap;
  StreamSubscription<geo.Position>? _posicionSubscription;
  StreamSubscription<geo.ServiceStatus>? _servicioUbicacionSubscription;
  Timer? _timerDuracion;
  Timer? _timerSincronizacion;
  Timer? _timerValidacionCaducidad;
  Timer? _ubicacionPulseTimer;
  double _ubicacionPulsePhase = 0.0;
  bool _capaPulsoAnadida = false;
  Map<String, dynamic>? _rutaGeometry;
  Map<String, dynamic>? _rutaDesvioGeometry;
  geo.Position? _ultimaPosicion;
  geo.Position? _ultimaPosicionRutaDesvio;
  geo.Position? _ultimaPosicionRenderizada;
  int _ubicacionAnimacionId = 0;
  String? _ultimaPosicionId;
  double _rutaLongitudKm = 0.0;
  bool _promptFotoFinalMostrado = false;
  bool _estiloMapaCargado = false;
  geo.Position? _posicionPendienteParaMapa;
  Duration _duracionRecorrido = Duration.zero;
  double _kilometrosRecorridos = 0;
  double _ultimaDistanciaHitoKm = 0.0;
  bool _mapaInicialCentrado = false;
  bool _ubicacionInicialCentrada = false;
  bool _cargandoMapa = true;
  // Controlar si la cámara debe seguir la ubicación automáticamente
  bool _seguirUbicacion = true;
  // Evitar detectar como interacción del usuario los movimientos programáticos
  bool _programmaticCameraMove = false;
  bool _finalizando = false;
  int _ubicacionesPendientes = 0;
  int _hitosPendientes = 0;
  bool _vistaCerrada = false;
  bool _recorridoSuspendido = false;
  bool _ubicacionTiempoRealIniciado = false;
  DateTime? _fechaInicio;

  bool get _isMapSupported {
    return !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _fechaInicio =
        _extraerFechaInicioDeRecorrido(widget.recorridoActivo) ??
        DateTime.now();
    _duracionRecorrido = _fechaInicio != null
        ? DateTime.now().difference(_fechaInicio!)
        : Duration.zero;
    _iniciarContador();
    _iniciarSincronizacionOffline();
    _iniciarValidacionCaducidad();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _vistaCerrada) return;
      _prepararRuta();
    });
  }

  @override
  void dispose() {
    _vistaCerrada = true;
    WidgetsBinding.instance.removeObserver(this);
    mapboxMap = null;
    _timerDuracion?.cancel();
    _timerSincronizacion?.cancel();
    _timerValidacionCaducidad?.cancel();
    _ubicacionPulseTimer?.cancel();
    _posicionSubscription?.cancel();
    _servicioUbicacionSubscription?.cancel();
    super.dispose();
  }

  Future<void> _desactivarControlesMapbox(MapboxMap mapa) async {
    try {
      await mapa.compass.updateSettings(
        CompassSettings(enabled: false, visibility: false, clickable: false),
      );
      await mapa.logo.updateSettings(LogoSettings(enabled: false));
      await mapa.attribution.updateSettings(
        AttributionSettings(enabled: false, clickable: false),
      );
    } catch (e, st) {
      debugPrint('No se pudieron desactivar los controles de Mapbox: $e\n$st');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _reintentarUbicacionSiDisponible();
    }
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
    final textoRuta = widget.rutaSeleccionada["nombre_ruta"]?.toString().trim();
    final descripcionRuta = textoRuta != null && textoRuta.isNotEmpty
        ? textoRuta
        : "Ruta seleccionada";
    final placaTexto =
        widget.vehiculoSeleccionado["placa"]?.toString() ?? "Sin placa";
    final marcaTexto =
        widget.vehiculoSeleccionado["marca"]?.toString() ?? "Sin marca";
    final descripcionVehiculo = "$placaTexto - $marcaTexto";

    return Scaffold(
      appBar: AppBar(
        title: const Text("Recorrido activo"),
        backgroundColor: const Color.fromARGB(255, 255, 225, 182),
      ),
      body: Stack(
        children: [
          _isMapSupported
              ? MapWidget(
                  styleUri: MapboxStyles.OUTDOORS,
                  textureView: false,
                  androidHostingMode: AndroidPlatformViewHostingMode.HC,
                  onMapCreated: (map) {
                    if (_vistaCerrada || !mounted) return;
                    mapboxMap = map;
                    final messenger = ScaffoldMessenger.of(context);

                    Future.microtask(() async {
                      try {
                        await _desactivarControlesMapbox(map);
                      } catch (e, st) {
                        debugPrint(
                          'Error desactivando controles de Mapbox: $e\n$st',
                        );
                      }
                    });
                  },
                  onCameraChangeListener: (event) {
                    // Si el movimiento fue provocado por el código, ignorarlo.
                    if (_programmaticCameraMove) return;
                    if (_seguirUbicacion) {
                      setState(() {
                        _seguirUbicacion = false;
                      });
                    }
                  },
                  onStyleLoadedListener: (event) {
                    if (_vistaCerrada || !mounted) return;
                    _estiloMapaCargado = true;

                    Future.microtask(() async {
                      try {
                        if (_rutaGeometry != null) {
                          await _dibujarRutaSeleccionada();
                        }

                        final posicionPendiente =
                            _posicionPendienteParaMapa ?? _ultimaPosicion;
                        if (posicionPendiente != null) {
                          await _actualizarUbicacionEnMapa(posicionPendiente);
                          _posicionPendienteParaMapa = null;
                        }

                        if (!_ubicacionTiempoRealIniciado) {
                          await _iniciarUbicacionTiempoReal();
                        }
                      } catch (e, st) {
                        debugPrint(
                          'Error al cargar estilo o dibujar ruta: $e\n$st',
                        );
                      }
                    });
                  },
                )
              : Container(
                  color: const Color.fromARGB(255, 235, 242, 250),
                  child: const Center(
                    child: Text(
                      'Mapa no disponible en esta plataforma.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16, color: Colors.black54),
                    ),
                  ),
                ),
          // Botón para reanudar el seguimiento si el usuario movió el mapa manualmente
          Positioned(
            right: 16,
            bottom: 160,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 200),
              opacity: _seguirUbicacion ? 0.0 : 1.0,
              child: IgnorePointer(
                ignoring: _seguirUbicacion,
                child: FloatingActionButton(
                  mini: true,
                  backgroundColor: Colors.white,
                  foregroundColor: const Color.fromARGB(255, 41, 128, 255),
                  onPressed: () async {
                    if (!mounted) return;
                    setState(() {
                      _seguirUbicacion = true;
                    });
                    final posicion =
                        _ultimaPosicionRenderizada ?? _ultimaPosicion;
                    if (posicion != null && mapboxMap != null) {
                      try {
                        if (_rutaGeometry != null) {
                          await _centrarCamaraEnCamino(posicion);
                        } else {
                          await _centrarCamaraEnPosicionInicial(posicion);
                        }
                      } catch (_) {}
                    }
                  },
                  child: const Icon(Icons.my_location),
                ),
              ),
            ),
          ),
          Positioned(
            top: 16,
            left: 16,
            right: 16,
            child: Column(
              children: [
                Row(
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
                if (_fechaInicio != null && !_recorridoSuspendido)
                  _buildAlertaCaducidad(_fechaInicio!),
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
                        descripcionRuta,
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
                      if (_hitosPendientes > 0) ...[
                        const SizedBox(height: 6),
                        Text(
                          "Hitos pendientes: $_hitosPendientes",
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color.fromARGB(255, 0, 100, 200),
                          ),
                        ),
                      ],
                      if (_recorridoSuspendido) ...[
                        const SizedBox(height: 6),
                        Text(
                          "⚠️ Recorrido suspendido por exceso de tiempo",
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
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
                      backgroundColor: const Color.fromARGB(255, 192, 52, 42),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                    child: _finalizando
                        ? const CircularProgressIndicator(color: Colors.white)
                        : const Text(
                            "Finalizar Recorrido",
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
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

  Widget _buildAlertaCaducidad(DateTime fechaInicio) {
    final minutosRestantes = CaducidadService.minutosRestantes(
      fechaInicio: fechaInicio,
    );
    final color = CaducidadService.obtenerColorAlerta(fechaInicio: fechaInicio);
    final tiempoFormato = CaducidadService.formatearTiempoRestanteLargo(
      minutosRestantes,
    );

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color, width: 2),
      ),
      child: Row(
        children: [
          Icon(Icons.timer_off, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Límite de 24 horas",
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
                Text(
                  tiempoFormato,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
              ],
            ),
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

  DateTime? _extraerFechaInicioDeRecorrido(Map<String, dynamic> recorrido) {
    if (recorrido['data'] is Map<String, dynamic>) {
      final nested = Map<String, dynamic>.from(recorrido['data']);
      final fecha = _extraerFechaInicioDeRecorrido(nested);
      if (fecha != null) return fecha;
    }

    final posibleClaves = [
      'fecha_inicio',
      'fechaInicio',
      'fecha_inicio_at',
      'fechaInicioAt',
      'started_at',
      'startedAt',
      'created_at',
      'createdAt',
      'start_date',
      'startDate',
      'start_time',
      'startTime',
      'inicio_at',
      'iniciado_at',
    ];

    for (final clave in posibleClaves) {
      final valor = recorrido[clave];
      if (valor == null) continue;

      if (valor is DateTime) {
        return valor;
      }

      if (valor is String && valor.isNotEmpty) {
        final fecha = DateTime.tryParse(valor);
        if (fecha != null) {
          return fecha;
        }
      }

      if (valor is int) {
        if (valor < 1000000000000) {
          return DateTime.fromMillisecondsSinceEpoch(valor * 1000);
        }
        return DateTime.fromMillisecondsSinceEpoch(valor);
      }

      if (valor is double) {
        final millis = valor.toInt();
        if (millis < 1000000000000) {
          return DateTime.fromMillisecondsSinceEpoch(millis * 1000);
        }
        return DateTime.fromMillisecondsSinceEpoch(millis);
      }
    }

    return null;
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

  void _iniciarValidacionCaducidad() {
    _timerValidacionCaducidad = Timer.periodic(const Duration(minutes: 1), (_) {
      if (_vistaCerrada || !mounted || _fechaInicio == null) return;

      // Verificar si debe ser suspendido
      final debeSuspender = CaducidadService.deberiaSerSuspendido(
        fechaInicio: _fechaInicio!,
      );

      if (debeSuspender && !_recorridoSuspendido) {
        _suspenderRecorrido();
      }

      // Actualizar UI cada minuto
      setState(() {});
    });
  }

  void _suspenderRecorrido() {
    setState(() {
      _recorridoSuspendido = true;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        duration: Duration(seconds: 10),
        backgroundColor: Color.fromARGB(255, 192, 52, 42),
        content: Text("⚠️ Recorrido suspendido: Excedió el límite de 24 horas"),
      ),
    );
  }

  Future<void> _sincronizarPendientes() async {
    await OfflineService.sincronizarUbicacionesPendientes();
    await OfflineService.sincronizarHitosPendientes();
    await _cargarCantidadPendientes();
    await _cargarCantidadHitosPendientes();
  }

  Future<void> _cargarCantidadHitosPendientes() async {
    final total = await OfflineService.contarHitosPendientes();

    if (!mounted || _vistaCerrada) return;

    setState(() {
      _hitosPendientes = total;
    });
  }

  Future<void> _verificarYCrearHito(geo.Position posicion) async {
    // Verificar si debe crear un hito basado en la distancia acumulada
    if (!HitosService.debeCrearHito(
      distanciaActualKm: _kilometrosRecorridos,
      ultimaDistanciaHitoKm: _ultimaDistanciaHitoKm,
    )) {
      return;
    }

    final numeroHito = HitosService.calcularNumeroHito(_kilometrosRecorridos);
    _ultimaDistanciaHitoKm = _kilometrosRecorridos;

    // Mostrar diálogo para capturar foto (opcional)
    if (!mounted || _vistaCerrada) return;

    _mostrarDialogoCapturarHito(
      numeroHito: numeroHito,
      distanciaKm: _kilometrosRecorridos,
      lat: posicion.latitude,
      lon: posicion.longitude,
    );
  }

  void _mostrarDialogoCapturarHito({
    required int numeroHito,
    required double distanciaKm,
    required double lat,
    required double lon,
  }) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text("📍 ¡Hito Alcanzado!"),
          content: Text(
            "Hito #$numeroHito a ${distanciaKm.toStringAsFixed(2)} km",
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                _registrarHitoSinFoto(numeroHito, distanciaKm, lat, lon);
              },
              child: const Text("Omitir"),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(context);
                await _capturarFotoYRegistrarHito(
                  numeroHito,
                  distanciaKm,
                  lat,
                  lon,
                );
              },
              child: const Text("Capturar Foto"),
            ),
          ],
        );
      },
    );
  }

  Future<void> _mostrarDialogoCapturarFotoRuta({
    required String titulo,
    required String mensaje,
    required bool forzarCaptura,
  }) async {
    if (!mounted || _vistaCerrada) return;

    return showDialog<void>(
      context: context,
      barrierDismissible: !forzarCaptura,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(titulo),
          content: Text(mensaje),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
              },
              child: const Text("Omitir"),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(context);
                await _capturarYSubirFotoPosicion();
              },
              child: const Text("Capturar foto"),
            ),
          ],
        );
      },
    );
  }

  Future<void> _capturarYSubirFotoPosicion() async {
    if (_vistaCerrada || !mounted) return;
    final imagePicker = ImagePicker();
    final pickedFile = await imagePicker.pickImage(
      source: img_picker.ImageSource.camera,
      maxWidth: 1200,
      maxHeight: 1200,
      imageQuality: 70,
    );

    if (pickedFile == null) {
      return;
    }

    final imageFile = File(pickedFile.path);

    try {
      final base64Image = await _procesarImagenParaApi(imageFile);
      final positionId = _ultimaPosicionId;

      if (positionId == null || positionId.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "La foto no se pudo subir porque no se obtuvo el ID de la posición.",
            ),
          ),
        );
        return;
      }

      await ApiService.subirImagenPosicion(
        posicionId: positionId,
        imagenBase64: base64Image,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Foto de posición subida correctamente.")),
      );
      // Después de subir la foto final, finalizar automáticamente el recorrido
      try {
        await _finalizarRuta();
      } catch (_) {}
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Error al subir la foto: $e")));
    }
  }

  Future<String> _procesarImagenParaApi(File imageFile) async {
    final bytes = await imageFile.readAsBytes();
    if (bytes.length <= 5 * 1024 * 1024) {
      return base64Encode(bytes);
    }

    final resizedFile = await _redimensionarImagenHastaLimite(imageFile);
    final resizedBytes = await resizedFile.readAsBytes();

    if (resizedBytes.length > 5 * 1024 * 1024) {
      throw Exception("No fue posible reducir la imagen por debajo de 5 MB.");
    }

    return base64Encode(resizedBytes);
  }

  Future<bool> _subirImagenAPosicionExterna(File imageFile) async {
    final posicionId = _ultimaPosicionId;
    if (posicionId == null || posicionId.isEmpty) {
      return false;
    }

    final imagenBase64 = await _procesarImagenParaApi(imageFile);
    await ApiService.subirImagenPosicion(
      posicionId: posicionId,
      imagenBase64: imagenBase64,
    );
    return true;
  }

  Future<File> _redimensionarImagenHastaLimite(File imageFile) async {
    final originalBytes = await imageFile.readAsBytes();
    final codec = await ui.instantiateImageCodec(originalBytes);
    final frame = await codec.getNextFrame();
    final originalImage = frame.image;

    final maxBytes = 5 * 1024 * 1024;
    var targetWidth = originalImage.width;
    var targetHeight = originalImage.height;
    var resizedBytes = originalBytes;
    var scaleFactor = 0.8;

    while (resizedBytes.length > maxBytes &&
        targetWidth > 300 &&
        targetHeight > 300) {
      targetWidth = (targetWidth * scaleFactor).round();
      targetHeight = (targetHeight * scaleFactor).round();

      final resizeCodec = await ui.instantiateImageCodec(
        originalBytes,
        targetWidth: targetWidth,
        targetHeight: targetHeight,
      );
      final resizeFrame = await resizeCodec.getNextFrame();
      final byteData = await resizeFrame.image.toByteData(
        format: ui.ImageByteFormat.png,
      );

      if (byteData == null) {
        break;
      }

      resizedBytes = byteData.buffer.asUint8List();
      scaleFactor *= 0.8;
    }

    final tempFile = File(
      '${Directory.systemTemp.path}/rutacity_image_${DateTime.now().millisecondsSinceEpoch}.png',
    );
    await tempFile.writeAsBytes(resizedBytes);
    return tempFile;
  }

  Future<void> _capturarFotoYRegistrarHito(
    int numeroHito,
    double distanciaKm,
    double lat,
    double lon,
  ) async {
    try {
      final imagePicker = ImagePicker();
      final pickedFile = await imagePicker.pickImage(
        source: img_picker.ImageSource.camera,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 70,
      );

      if (pickedFile == null) {
        _registrarHitoSinFoto(numeroHito, distanciaKm, lat, lon);
        return;
      }

      final imageFile = File(pickedFile.path);
      final recorridoId = widget.recorridoActivo["id"];
      var fotoExternaEnviada = false;
      String? errorFotoExterna;

      try {
        fotoExternaEnviada = await _subirImagenAPosicionExterna(imageFile);
      } catch (e) {
        errorFotoExterna = e.toString();
      }

      if (recorridoId is! String || recorridoId.isEmpty) return;

      await HitosService.crearHito(
        recorridoId: recorridoId,
        distanciaAcumuladaKm: distanciaKm,
        lat: lat,
        lon: lon,
        imagenCapturada: imageFile,
        perfilId: null,
      );

      await _cargarCantidadHitosPendientes();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            fotoExternaEnviada
                ? "Hito #$numeroHito registrado y foto enviada a la API externa"
                : "Hito #$numeroHito registrado. No se subió la foto externa${errorFotoExterna != null ? ': $errorFotoExterna' : ''}",
          ),
          duration: const Duration(seconds: 4),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Error capturando foto: $e")));
    }
  }

  void _registrarHitoSinFoto(
    int numeroHito,
    double distanciaKm,
    double lat,
    double lon,
  ) async {
    try {
      final recorridoId = widget.recorridoActivo["id"];

      if (recorridoId is! String || recorridoId.isEmpty) return;

      await HitosService.crearHito(
        recorridoId: recorridoId,
        distanciaAcumuladaKm: distanciaKm,
        lat: lat,
        lon: lon,
        imagenCapturada: null,
        perfilId: null,
      );

      await _cargarCantidadHitosPendientes();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Hito #$numeroHito registrado"),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      print("Error registrando hito: $e");
    }
  }

  Future<void> _prepararRuta() async {
    try {
      Map<String, dynamic>? geometry = await _parseGeometry(
        widget.rutaSeleccionada["shape"],
      );

      final id = widget.rutaSeleccionada["id"];

      if (geometry == null && id != null) {
        try {
          final rutaDetalle = await ApiService.getRutaDetalle(id.toString());
          geometry = await _parseGeometry(rutaDetalle["shape"]);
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
          geometry = await _parseGeometry(rutaEncontrada["shape"]);
        }
      }

      if (geometry == null) {
        throw Exception("La ruta no tiene geometria valida.");
      }

      if (!mounted || _vistaCerrada) return;

      setState(() {
        _rutaGeometry = geometry;
        _rutaLongitudKm = _calcularLongitudRutaKm(geometry);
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
    if (_ubicacionTiempoRealIniciado) return;

    debugPrint('[RecorridoActivo] Iniciando ubicación en tiempo real...');
    _escucharEstadoServicioUbicacion();

    final permisosOk = await _asegurarPermisosUbicacion();
    if (!permisosOk) {
      debugPrint('[RecorridoActivo] Permisos de ubicación no concedidos');
      if (!mounted || _vistaCerrada) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Activa los permisos de ubicación.")),
      );
      return;
    }

    // Obtener posición inicial de forma INSTANTÁNEA usando última posición conocida
    try {
      debugPrint('[RecorridoActivo] Obteniendo última posición conocida...');
      final posicionConocida = await geo.Geolocator.getLastKnownPosition();
      if (posicionConocida != null && !_vistaCerrada) {
        debugPrint(
          '[RecorridoActivo] Última posición conocida (instantáneo): ${posicionConocida.latitude}, ${posicionConocida.longitude}',
        );
        _ultimaPosicion = posicionConocida;
        // Mostrar ubicación de forma INSTANTÁNEA sin esperar animación
        unawaited(_actualizarUbicacionEnMapa(posicionConocida));
        unawaited(_registrarPosicion(posicionConocida));
      }
    } catch (e) {
      debugPrint('[RecorridoActivo] Error obteniendo última posición: $e');
    }

    // Obtener posición actual más precisa EN BACKGROUND (sin bloquear)
    unawaited(() async {
      try {
        debugPrint('[RecorridoActivo] Obteniendo posición actual precisa...');
        final posicionActual =
            await geo.Geolocator.getCurrentPosition(
              locationSettings: const geo.LocationSettings(
                accuracy: geo.LocationAccuracy.high,
              ),
            ).timeout(
              const Duration(seconds: 5),
              onTimeout: () {
                debugPrint(
                  '[RecorridoActivo] Timeout obteniendo posición actual',
                );
                throw TimeoutException('Timeout obteniendo ubicación actual.');
              },
            );

        if (!_vistaCerrada && _ultimaPosicion != posicionActual) {
          debugPrint(
            '[RecorridoActivo] Posición actual obtenida: ${posicionActual.latitude}, ${posicionActual.longitude}',
          );
          _ultimaPosicion = posicionActual;
          await _actualizarUbicacionEnMapa(posicionActual);
          unawaited(_registrarPosicion(posicionActual));
        }
      } catch (e) {
        debugPrint('[RecorridoActivo] Error obteniendo posición actual: $e');
      }
    }());

    // Iniciar stream de posiciones de forma INMEDIATA
    await _posicionSubscription?.cancel();
    if (_vistaCerrada || !mounted) return;
    debugPrint('[RecorridoActivo] Iniciando stream de posiciones...');
    final stream = geo.Geolocator.getPositionStream(
      locationSettings: const geo.LocationSettings(
        accuracy: geo.LocationAccuracy.high,
        distanceFilter: 3,
      ),
    );
    _posicionSubscription = stream.listen(
      (posicion) async {
        try {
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

              // Registrar la posición primero para obtener el ID externo antes del hito
              if (!_recorridoSuspendido) {
                await _registrarPosicion(posicion);
                await _verificarYCrearHito(posicion);
              }
            }
          }

          _ultimaPosicion = posicion;
          if (_vistaCerrada || !mounted) return;
          await _actualizarUbicacionEnMapa(posicion);
          if (_vistaCerrada || !mounted) return;
          // ya registramos la posición arriba cuando había posición anterior
          // unawaited(_registrarPosicion(posicion));
        } catch (error, stack) {
          debugPrint(
            '[RecorridoActivo] Error en stream de posición: $error\n$stack',
          );
        }
      },
      onError: (error) {
        debugPrint('[RecorridoActivo] Error en stream de ubicación: $error');
      },
    );
    _ubicacionTiempoRealIniciado = true;
    debugPrint('[RecorridoActivo] Ubicación en tiempo real iniciada');
  }

  void _escucharEstadoServicioUbicacion() {
    _servicioUbicacionSubscription ??= geo.Geolocator.getServiceStatusStream()
        .listen((estado) {
          if (estado == geo.ServiceStatus.enabled) {
            _reintentarUbicacionSiDisponible();
            return;
          }

          _posicionSubscription?.cancel();
          _posicionSubscription = null;
          _ubicacionTiempoRealIniciado = false;
        });
  }

  Future<void> _reintentarUbicacionSiDisponible() async {
    if (!mounted || _vistaCerrada || mapboxMap == null) return;

    final servicioActivo = await geo.Geolocator.isLocationServiceEnabled();
    if (!servicioActivo) return;

    await _iniciarUbicacionTiempoReal();
  }

  Future<String?> _registrarPosicion(geo.Position posicion) async {
    final recorridoId = widget.recorridoActivo["id"];
    if (recorridoId is! String || recorridoId.isEmpty) return null;

    try {
      final resultado = await ApiService.registrarPosicionRecorrido(
        recorridoId: recorridoId,
        lat: posicion.latitude,
        lon: posicion.longitude,
      );

      final internoOk = resultado["internoOk"] == true;
      final externoOk = resultado["externoOk"] == true;
      final posicionId = resultado["externalId"] as String?;

      if (posicionId != null && posicionId.isNotEmpty) {
        _ultimaPosicionId = posicionId;
      }

      if (!internoOk || !externoOk) {
        await OfflineService.guardarUbicacionPendiente(
          recorridoId: recorridoId,
          perfilId: ApiService.llaveId,
          lat: posicion.latitude,
          lon: posicion.longitude,
          sincronizadoInterno: internoOk ? 1 : 0,
          sincronizadoExterno: externoOk ? 1 : 0,
        );
        await _cargarCantidadPendientes();
      }

      await _sincronizarPendientes();
      return posicionId;
    } catch (e) {
      await OfflineService.guardarUbicacionPendiente(
        recorridoId: recorridoId,
        perfilId: ApiService.llaveId,
        lat: posicion.latitude,
        lon: posicion.longitude,
        sincronizadoInterno: 0,
        sincronizadoExterno: 0,
      );

      await _cargarCantidadPendientes();
      return null;
    }
  }

  Future<void> _actualizarUbicacionEnMapa(geo.Position posicion) async {
    final mapa = mapboxMap;
    if (_vistaCerrada || mapa == null) {
      debugPrint(
        '[RecorridoActivo] No se puede actualizar ubicación: mapa=$mapa',
      );
      return;
    }
    if (!_estiloMapaCargado) {
      debugPrint(
        '[RecorridoActivo] Estilo aún no cargado, guardando posición pendiente',
      );
      _posicionPendienteParaMapa = posicion;
      return;
    }

    debugPrint(
      '[RecorridoActivo] Actualizando ubicación en mapa: ${posicion.latitude}, ${posicion.longitude}',
    );
    final origen = _ultimaPosicionRenderizada ?? _ultimaPosicion ?? posicion;
    _ultimaPosicion = posicion;

    await _animarUbicacionEnMapa(mapa: mapa, desde: origen, hacia: posicion);

    await _dibujarLineaAccesoARuta(posicion);

    // Centrar la cámara sólo si el seguimiento está habilitado o si
    // todavía no se ha hecho el centrado inicial.
    if (_seguirUbicacion || !_ubicacionInicialCentrada) {
      _ubicacionInicialCentrada = true;
      try {
        if (_rutaGeometry != null) {
          await _centrarCamaraEnCamino(posicion);
        } else {
          await _centrarCamaraEnPosicionInicial(posicion);
        }
      } catch (_) {
        // Ignorar errores de cámara para no romper la actualización de posición.
      }
    }
  }

  Future<void> _animarUbicacionEnMapa({
    required MapboxMap mapa,
    required geo.Position desde,
    required geo.Position hacia,
  }) async {
    _ubicacionAnimacionId++;
    final animacionId = _ubicacionAnimacionId;

    // Primera actualización es más rápida (100ms), las siguientes son normales (500ms)
    final esLaPrimera = _ultimaPosicionRenderizada == null;
    final duracion = esLaPrimera
        ? const Duration(milliseconds: 100)
        : const Duration(milliseconds: 500);

    const pasos = 5;
    final pasoDuracion = Duration(
      milliseconds: duracion.inMilliseconds ~/ pasos,
    );

    if (desde.latitude == hacia.latitude &&
        desde.longitude == hacia.longitude) {
      _ultimaPosicionRenderizada = hacia;
      await _actualizarFuenteUbicacion(mapa, hacia.longitude, hacia.latitude);
      return;
    }

    for (var paso = 1; paso <= pasos; paso++) {
      if (_vistaCerrada || animacionId != _ubicacionAnimacionId) return;

      final t = paso / pasos;
      final lon = ui.lerpDouble(desde.longitude, hacia.longitude, t)!;
      final lat = ui.lerpDouble(desde.latitude, hacia.latitude, t)!;

      await _actualizarFuenteUbicacion(mapa, lon, lat);
      await Future.delayed(pasoDuracion);
    }

    if (_vistaCerrada || animacionId != _ubicacionAnimacionId) return;
    _ultimaPosicionRenderizada = hacia;
  }

  Future<void> _actualizarFuenteUbicacion(
    MapboxMap mapa,
    double lng,
    double lat,
  ) async {
    final geoJson = {
      "type": "FeatureCollection",
      "features": [
        {
          "type": "Feature",
          "properties": {"tipo": "carro"},
          "geometry": {
            "type": "Point",
            "coordinates": [lng, lat],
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
      // Solo intentar añadir la capa de pulso si aún no existe
      if (!_capaPulsoAnadida) {
        try {
          _asegurarTimerPulso();
          _capaPulsoAnadida = true;
        } catch (_) {
          // Ignorar errores al añadir la capa
        }
      }
      return;
    } catch (_) {
      if (_vistaCerrada || mapboxMap == null) return;
    }

    try {
      await mapa.style.addSource(
        GeoJsonSource(id: _ubicacionSourceId, data: jsonEncode(geoJson)),
      );

      // Agregar capa de pulso primero (debajo)
      try {
        await mapa.style.addLayer(
          CircleLayer(
            id: _ubicacionPulseLayerId,
            sourceId: _ubicacionSourceId,
            circleColor: const Color.fromARGB(255, 41, 128, 255).toARGB32(),
            circleRadius: 14.0,
            circleOpacity: 0.5,
          ),
        );
      } catch (_) {}

      // Agregar capa del marcador (círculo más pequeño con borde blanco)
      await mapa.style.addLayer(
        CircleLayer(
          id: _ubicacionLayerId,
          sourceId: _ubicacionSourceId,
          circleColor: const Color.fromARGB(255, 41, 128, 255).toARGB32(),
          circleRadius: 8.0,
          circleStrokeColor: const Color.fromARGB(
            255,
            255,
            255,
            255,
          ).toARGB32(),
          circleStrokeWidth: 2.5,
          circleOpacity: 0.95,
        ),
      );

      _capaPulsoAnadida = true;
      // Arrancar animación de pulso
      try {
        _asegurarTimerPulso();
      } catch (_) {}
    } catch (_) {
      // Ignore if the source or layer is already present or cannot be created.
    }
  }

  void _asegurarTimerPulso() {
    // Solo crear el timer si aún no existe
    if (_ubicacionPulseTimer != null) return;

    _ubicacionPulseTimer = Timer.periodic(const Duration(milliseconds: 180), (
      timer,
    ) {
      if (_vistaCerrada || mapboxMap == null) {
        timer.cancel();
        _ubicacionPulseTimer = null;
        return;
      }
      _ubicacionPulsePhase += 0.35;
      final ratio = (sin(_ubicacionPulsePhase) + 1) / 2; // 0..1
      final radius = ui.lerpDouble(10.0, 26.0, ratio)!;
      final opacity = ui.lerpDouble(0.6, 0.0, ratio)!;
      try {
        unawaited(
          mapboxMap!.style.setStyleLayerProperty(
            _ubicacionPulseLayerId,
            'circle-radius',
            radius,
          ),
        );
        unawaited(
          mapboxMap!.style.setStyleLayerProperty(
            _ubicacionPulseLayerId,
            'circle-opacity',
            opacity,
          ),
        );
      } catch (_) {
        // ignore errores en tiempo de ejecución
      }
    });
  }

  Future<void> _dibujarRutaSeleccionada() async {
    final mapa = mapboxMap;
    if (_vistaCerrada || mapa == null || _rutaGeometry == null) return;

    final geoJson = {"type": "Feature", "geometry": _rutaGeometry};
    final geoJsonString = await compute(_encodeJsonIsolate, geoJson);

    try {
      await mapa.style.setStyleSourceProperty(
        _rutaSourceId,
        "data",
        geoJsonString,
      );
      return;
    } catch (_) {
      if (_vistaCerrada || mapboxMap == null) return;
    }

    try {
      await mapa.style.addSource(
        GeoJsonSource(id: _rutaSourceId, data: geoJsonString),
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
    } catch (_) {
      // Ignore if the source or layer already exists or cannot be created.
    }

    await _dibujarPuntoFinal();
    if (_ultimaPosicion != null) {
      await _dibujarLineaAccesoARuta(_ultimaPosicion!);
      if (!_ubicacionInicialCentrada) {
        await _centrarCamaraEnPosicionInicial(_ultimaPosicion!);
      }
    } else {
      await _centrarCamaraEnRuta(_rutaGeometry!);
    }
  }

  // Realiza setCamera marcando el movimiento como programático para
  // evitar que el listener lo interprete como interacción del usuario.
  Future<void> _setCamera(MapboxMap mapa, CameraOptions options) async {
    _programmaticCameraMove = true;
    try {
      await mapa.setCamera(options);
    } catch (_) {
      // Ignorar errores de plataforma
    } finally {
      Future.delayed(const Duration(milliseconds: 300)).then((_) {
        _programmaticCameraMove = false;
      });
    }
  }

  Future<void> _limpiarRutaDeDesvio() async {
    final mapa = mapboxMap;
    if (_vistaCerrada || mapa == null) return;

    try {
      await mapa.style.setStyleSourceProperty(
        _rutaDesvioSourceId,
        "data",
        jsonEncode({"type": "FeatureCollection", "features": []}),
      );
    } catch (_) {
      // Ignore if the source is not available yet or removal fails.
    }
  }

  double? _distanciaMinimaAlRuta(geo.Position posicion) {
    final coordinates = _rutaGeometry?['coordinates'];
    if (coordinates is! List || coordinates.isEmpty) return null;

    final int step = coordinates.length > 300
        ? max(1, coordinates.length ~/ 300)
        : 1;

    double minDistance = double.infinity;
    for (var i = 0; i < coordinates.length; i += step) {
      final point = coordinates[i];
      if (point is List && point.length >= 2) {
        final lng = (point[0] as num).toDouble();
        final lat = (point[1] as num).toDouble();
        final distance = geo.Geolocator.distanceBetween(
          posicion.latitude,
          posicion.longitude,
          lat,
          lng,
        );
        if (distance < minDistance) {
          minDistance = distance;
        }
      }
    }

    return minDistance.isFinite ? minDistance : null;
  }

  Future<void> _dibujarRutaDeDesvio() async {
    final mapa = mapboxMap;
    if (_vistaCerrada || mapa == null || _rutaDesvioGeometry == null) return;

    // Asegurar que la geometría de desvío comienza en la ubicación actual del usuario
    final origenPos = _ultimaPosicionRutaDesvio ?? _ultimaPosicion;
    if (origenPos != null) {
      void ensureStartsAtOrigin(Map<dynamic, dynamic>? geom) {
        if (geom == null) return;
        final tipo = geom['type'];
        if (tipo == 'LineString' && geom['coordinates'] is List) {
          final coords = geom['coordinates'] as List;
          if (coords.isEmpty) {
            coords.insert(0, [origenPos.longitude, origenPos.latitude]);
          } else {
            final first = coords.first;
            if (first is List && first.length >= 2) {
              final fx = (first[0] as num).toDouble();
              final fy = (first[1] as num).toDouble();
              if ((fx - origenPos.longitude).abs() > 0.0001 ||
                  (fy - origenPos.latitude).abs() > 0.0001) {
                coords.insert(0, [origenPos.longitude, origenPos.latitude]);
              }
            } else {
              coords.insert(0, [origenPos.longitude, origenPos.latitude]);
            }
          }
        } else if (tipo == 'Feature' && geom['geometry'] is Map) {
          ensureStartsAtOrigin(geom['geometry'] as Map<dynamic, dynamic>);
        } else if (tipo == 'FeatureCollection' && geom['features'] is List) {
          for (final f in geom['features'] as List) {
            if (f is Map && f['geometry'] is Map) {
              ensureStartsAtOrigin(f['geometry'] as Map<dynamic, dynamic>);
              break;
            }
          }
        }
      }

      try {
        ensureStartsAtOrigin(_rutaDesvioGeometry);
      } catch (_) {}
    }

    final geoJson = {"type": "Feature", "geometry": _rutaDesvioGeometry};
    final geoJsonString = await compute(_encodeJsonIsolate, geoJson);

    try {
      await mapa.style.setStyleSourceProperty(
        _rutaDesvioSourceId,
        "data",
        geoJsonString,
      );
      return;
    } catch (_) {
      if (_vistaCerrada || mapboxMap == null) return;
    }

    try {
      await mapa.style.addSource(
        GeoJsonSource(id: _rutaDesvioSourceId, data: geoJsonString),
      );
      await mapa.style.addLayer(
        LineLayer(
          id: _rutaDesvioLayerId,
          sourceId: _rutaDesvioSourceId,
          // Cambiado a rojo para coincidir con la lógica de la app
          lineColor: const Color.fromARGB(255, 192, 52, 42).toARGB32(),
          lineWidth: 5.0,
          lineOpacity: 0.9,
          lineDasharray: [2.0, 2.0],
        ),
      );
    } catch (_) {
      // Ignore if the source or layer already exists or cannot be created.
    }
  }

  Future<void> _dibujarLineaAccesoARuta(geo.Position posicion) async {
    final mapa = mapboxMap;
    // Usar el primer punto de la ruta como destino del desvío (conectar al inicio de la ruta azul)
    final destinoPunto = _primerPuntoRuta();
    if (_vistaCerrada || mapa == null || destinoPunto == null) {
      debugPrint(
        '[RecorridoActivo] No se puede dibujar acceso a ruta: mapa=$mapa, destino=$destinoPunto',
      );
      return;
    }

    final distanciaAlRuta = _distanciaMinimaAlRuta(posicion);
    debugPrint(
      '[RecorridoActivo] Distancia a ruta: ${distanciaAlRuta?.toStringAsFixed(2)} m',
    );
    if (distanciaAlRuta != null &&
        distanciaAlRuta <= _distanciaActualizacionRutaAccesoMetros) {
      debugPrint(
        '[RecorridoActivo] Usuario está dentro del rango de ruta, limpiando desvío',
      );
      _rutaDesvioGeometry = null;
      _ultimaPosicionRutaDesvio = posicion;
      await _limpiarRutaDeDesvio();
      return;
    }

    final lng = destinoPunto[0];
    final lat = destinoPunto[1];
    if (lng is! num || lat is! num) {
      debugPrint('[RecorridoActivo] Punto destino inválido');
      return;
    }

    final necesitaRecalcularRuta =
        _rutaDesvioGeometry == null ||
        _ultimaPosicionRutaDesvio == null ||
        geo.Geolocator.distanceBetween(
              _ultimaPosicionRutaDesvio!.latitude,
              _ultimaPosicionRutaDesvio!.longitude,
              posicion.latitude,
              posicion.longitude,
            ) >=
            _distanciaActualizacionRutaAccesoMetros;

    if (necesitaRecalcularRuta) {
      // Evitar múltiples cálculos simultáneos
      if (_calculandoRutaDeDesvio) {
        debugPrint('[RecorridoActivo] Ya hay un cálculo de ruta en progreso');
        return;
      }
      _calculandoRutaDeDesvio = true;
      debugPrint('[RecorridoActivo] Calculando ruta de desvío...');

      try {
        _rutaDesvioGeometry =
            await ApiService.getRutaDesdeCalles(
              origenLng: posicion.longitude,
              origenLat: posicion.latitude,
              destinoLng: lng.toDouble(),
              destinoLat: lat.toDouble(),
            ).timeout(
              const Duration(seconds: 5),
              onTimeout: () {
                debugPrint(
                  '[RecorridoActivo] Timeout en cálculo de ruta de desvío',
                );
                throw TimeoutException('Timeout obteniendo ruta de desvío');
              },
            );
        debugPrint(
          '[RecorridoActivo] Ruta de desvío calculada: ${_rutaDesvioGeometry != null}',
        );
      } catch (e) {
        debugPrint('[RecorridoActivo] Error obteniendo ruta de desvío: $e');
        _rutaDesvioGeometry = null;
      } finally {
        _calculandoRutaDeDesvio = false;
      }

      _ultimaPosicionRutaDesvio = posicion;
    }

    await _dibujarRutaDeDesvio();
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
      return;
    } catch (_) {
      if (_vistaCerrada || mapboxMap == null) return;
    }

    try {
      await mapa.style.addSource(
        GeoJsonSource(id: _destinoSourceId, data: jsonEncode(geoJson)),
      );
      await mapa.style.addLayer(
        CircleLayer(
          id: _destinoLayerId,
          sourceId: _destinoSourceId,
          circleColor: const Color.fromARGB(255, 224, 72, 58).toARGB32(),
          circleRadius: 9.0,
          circleStrokeColor: const Color.fromARGB(
            255,
            255,
            255,
            255,
          ).toARGB32(),
          circleStrokeWidth: 2.0,
          circleOpacity: 0.95,
        ),
      );
    } catch (_) {
      // Ignore if the source or layer already exists or cannot be created.
    }
  }

  Future<void> _centrarCamaraEnRuta(Map<String, dynamic> geometry) async {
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

    await _setCamera(
      mapa,
      CameraOptions(
        center: Point(coordinates: Position(centerLng, centerLat)),
        zoom: 13.5,
      ),
    );
  }

  Future<void> _centrarCamaraEnPosicionInicial(geo.Position posicion) async {
    final mapa = mapboxMap;
    if (_vistaCerrada || mapa == null) return;

    _mapaInicialCentrado = true;
    await _setCamera(
      mapa,
      CameraOptions(
        center: Point(
          coordinates: Position(posicion.longitude, posicion.latitude),
        ),
        zoom: 18.5,
        pitch: 45.0,
        padding: MbxEdgeInsets(
          top: 16.0,
          left: 16.0,
          right: 16.0,
          bottom: 220.0,
        ),
      ),
    );
  }

  Future<void> _centrarCamaraEnCamino(geo.Position posicion) async {
    final mapa = mapboxMap;
    final coordinates = _rutaGeometry?['coordinates'];
    if (_vistaCerrada ||
        mapa == null ||
        coordinates is! List ||
        coordinates.isEmpty) {
      return;
    }

    int nearestIndex = 0;
    double nearestDistance = double.infinity;
    final int step = coordinates.length > 200
        ? max(1, coordinates.length ~/ 200)
        : 1;

    for (var i = 0; i < coordinates.length; i += step) {
      final point = coordinates[i];
      if (point is List && point.length >= 2) {
        final lng = (point[0] as num).toDouble();
        final lat = (point[1] as num).toDouble();
        final distance = geo.Geolocator.distanceBetween(
          posicion.latitude,
          posicion.longitude,
          lat,
          lng,
        );
        if (distance < nearestDistance) {
          nearestDistance = distance;
          nearestIndex = i;
        }
      }
    }

    final nextIndex = (nearestIndex + 1 < coordinates.length)
        ? nearestIndex + 1
        : nearestIndex;

    final nextPoint = coordinates[nextIndex];
    if (nextPoint is! List || nextPoint.length < 2) return;

    final nextLng = (nextPoint[0] as num).toDouble();
    final nextLat = (nextPoint[1] as num).toDouble();

    final bearing = _calcularBearing(
      posicion.latitude,
      posicion.longitude,
      nextLat,
      nextLng,
    );

    final routeDistance = geo.Geolocator.distanceBetween(
      posicion.latitude,
      posicion.longitude,
      nextLat,
      nextLng,
    );

    double zoom = 18.0;
    if (routeDistance > 1000) {
      zoom = 16.8;
    } else if (routeDistance > 400) {
      zoom = 17.4;
    }

    await _setCamera(
      mapa,
      CameraOptions(
        center: Point(
          coordinates: Position(posicion.longitude, posicion.latitude),
        ),
        zoom: zoom,
        bearing: bearing,
        pitch: 45.0,
        padding: MbxEdgeInsets(
          top: 16.0,
          left: 16.0,
          right: 16.0,
          bottom: 220.0,
        ),
      ),
    );
  }

  double _calcularBearing(double lat1, double lon1, double lat2, double lon2) {
    final phi1 = lat1 * (3.141592653589793 / 180.0);
    final phi2 = lat2 * (3.141592653589793 / 180.0);
    final deltaLambda = (lon2 - lon1) * (3.141592653589793 / 180.0);
    final y = sin(deltaLambda) * cos(phi2);
    final x = cos(phi1) * sin(phi2) - sin(phi1) * cos(phi2) * cos(deltaLambda);
    final theta = atan2(y, x);
    return (theta * (180.0 / 3.141592653589793) + 360.0) % 360.0;
  }

  double _calcularLongitudRutaKm(Map<String, dynamic>? geometry) {
    if (geometry == null) return 0.0;
    final coordinates = geometry["coordinates"];
    if (coordinates is! List || coordinates.length < 2) return 0.0;

    double distancia = 0.0;
    for (var i = 0; i < coordinates.length - 1; i++) {
      final actual = coordinates[i];
      final siguiente = coordinates[i + 1];
      if (actual is List &&
          siguiente is List &&
          actual.length >= 2 &&
          siguiente.length >= 2) {
        final lng1 = (actual[0] as num).toDouble();
        final lat1 = (actual[1] as num).toDouble();
        final lng2 = (siguiente[0] as num).toDouble();
        final lat2 = (siguiente[1] as num).toDouble();
        distancia += geo.Geolocator.distanceBetween(lat1, lng1, lat2, lng2);
      }
    }

    return distancia / 1000.0;
  }

  Future<void> _centrarCamaraEnRecorridoCompleto(geo.Position posicion) async {
    final mapa = mapboxMap;
    final coordinates = _rutaGeometry?["coordinates"];
    if (_vistaCerrada ||
        mapa == null ||
        coordinates is! List ||
        coordinates.isEmpty) {
      return;
    }

    _mapaInicialCentrado = true;

    double minLng = posicion.longitude;
    double maxLng = posicion.longitude;
    double minLat = posicion.latitude;
    double maxLat = posicion.latitude;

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
    final span = [
      (maxLng - minLng).abs(),
      (maxLat - minLat).abs(),
    ].reduce((a, b) => a > b ? a : b);

    double zoom = 14.0;
    if (span > 0.08) {
      zoom = 11.5;
    } else if (span > 0.04) {
      zoom = 12.5;
    } else if (span > 0.02) {
      zoom = 13.2;
    }

    await _setCamera(
      mapa,
      CameraOptions(
        center: Point(coordinates: Position(centerLng, centerLat)),
        zoom: zoom,
      ),
    );
  }

  Future<Map<String, dynamic>?> _parseGeometry(dynamic shape) async {
    try {
      return await compute(_extraerGeometryDeShapeIsolate, shape);
    } catch (_) {
      return _extraerGeometryDeShape(shape);
    }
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
      final allPoints = parsedShape.every(
        (item) =>
            item is List &&
            item.length >= 2 &&
            item[0] is num &&
            item[1] is num,
      );
      if (allPoints) {
        return {"type": "LineString", "coordinates": parsedShape};
      }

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

  List<dynamic>? _primerPuntoRuta() {
    final coordinates = _rutaGeometry?["coordinates"];
    if (coordinates is List && coordinates.isNotEmpty) {
      final primero = coordinates.first;
      if (primero is List && primero.length >= 2) {
        return primero;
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
    if (_recorridoSuspendido) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color.fromARGB(255, 192, 52, 42),
          content: Text(
            "No se puede finalizar: Recorrido suspendido por exceso de tiempo",
          ),
        ),
      );
      return;
    }

    final recorridoId = widget.recorridoActivo["id"];
    if (recorridoId is! String || recorridoId.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("No se encontró el recorrido.")),
      );
      return;
    }

    if (_llegoAlPuntoFinal() && !_promptFotoFinalMostrado) {
      _promptFotoFinalMostrado = true;
      await _mostrarDialogoCapturarFotoRuta(
        titulo: "Foto final",
        mensaje:
            "Has llegado al punto final. Toma una foto antes de finalizar el recorrido.",
        forzarCaptura: false,
      );
    }

    setState(() {
      _finalizando = true;
    });

    try {
      final exito = await ApiService.finalizarRecorrido(recorridoId);

      if (exito) {
        if (!mounted) return;
        Navigator.pop(context, true);
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Error al finalizar el recorrido.")),
        );
      }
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

Map<String, dynamic>? _extraerGeometryDeShapeIsolate(dynamic shape) {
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
    final allPoints = parsedShape.every(
      (item) =>
          item is List && item.length >= 2 && item[0] is num && item[1] is num,
    );
    if (allPoints) {
      return {"type": "LineString", "coordinates": parsedShape};
    }

    for (final item in parsedShape) {
      final geometry = _extraerGeometryDeShapeIsolate(item);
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
    final geometry = _extraerGeometryDeShapeIsolate(shapeMap[key]);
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
    return _extraerGeometryDeShapeIsolate(shapeMap["geometry"]);
  }

  if (tipo == "FeatureCollection" && shapeMap["features"] is List) {
    for (final feature in shapeMap["features"] as List) {
      final geometry = _extraerGeometryDeShapeIsolate(feature);
      if (geometry != null) {
        return geometry;
      }
    }
  }

  return null;
}

String _encodeJsonIsolate(dynamic value) {
  return jsonEncode(value);
}
