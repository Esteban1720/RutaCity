import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart' as geo;
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import 'package:rutacity/src/components/dialogos_administrador.dart';
import 'package:rutacity/src/components/endrawer_menu.dart';
import 'package:rutacity/src/services/apis_service.dart';
import 'package:rutacity/src/services/auth_service.dart';

class HomeAdministrador extends StatefulWidget {
  const HomeAdministrador({super.key});

  @override
  State<HomeAdministrador> createState() => _HomeAdministradorState();
}

class _HomeAdministradorState extends State<HomeAdministrador>
    with WidgetsBindingObserver {
  // Identificadores usados por Mapbox para registrar iconos y capas.
  static const String _ubicacionSourceId = "ubicacion-source";
  static const String _ubicacionLayerId = "ubicacion-layer";
  static const String _ubicacionPulseLayerId = "ubicacion-pulse-layer";
  List<Point> puntosRuta = [];
  MapboxMap? mapboxMap;
  final controller = DraggableScrollableController();
  final controllerUsuario = DraggableScrollableController();
  Map<String, dynamic>? usuario;
  final FocusNode searchFocus = FocusNode();
  final TextEditingController searchController = TextEditingController();
  bool _isDraggingIndicator = false;
  bool _mostrarMenuUsuario = false;
  Timer? _cameraMoveDebounce;
  Map<String, dynamic>? _rutaGeoJson;
  String? _rutaPresionadaId;
  String? _rutaIconoPresionadoId;
  String? _vehiculoPresionadoId;
  String? _vehiculoIconoPresionadoId;
  StreamSubscription<geo.Position>? _posicionSubscription;
  Timer? _ubicacionPulseTimer;
  double _ubicacionPulsePhase = 0.0;
  bool _mapaCentradoEnUbicacion = false;
  bool _isMovingMap = false;
  List<Map<String, dynamic>> rutas = [];
  String tipoLista = "rutas";
  List<Map<String, dynamic>> vehiculos = [];
  bool _ubicacionEnCurso = false;

  bool get _isMapSupported {
    return !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
  }

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);
    searchFocus.addListener(() {
      if (searchFocus.hasFocus) {
        draggablePrincipal("buscar");
      }
    });

    // Actualizar filtrado en tiempo real cuando cambia el texto de búsqueda
    searchController.addListener(() {
      if (mounted) setState(() {});
    });

    _cargarUsuarioRapido();
    _inicializarPantalla();
  }

  Future<void> _inicializarPantalla() async {
    await cargarUsuario();
    await cargarRutas();
  }

  @override
  void didChangeMetrics() {
    final bottom = WidgetsBinding
        .instance
        .platformDispatcher
        .views
        .first
        .viewInsets
        .bottom;
    if (bottom > 0 && searchFocus.hasFocus) {
      draggablePrincipal("teclado_abierto");
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Cuando regresa del background (ej: después de cambiar permisos de ubicación)
      // Reintentar iniciar la ubicación
      if (!_ubicacionEnCurso) {
        _iniciarUbicacionTiempoReal();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cameraMoveDebounce?.cancel();
    _posicionSubscription?.cancel();
    _ubicacionPulseTimer?.cancel();
    searchFocus.dispose();
    searchController.dispose();
    controllerUsuario.dispose();
    super.dispose();
  }

  Future<void> _cargarUsuarioRapido() async {
    final usuarioCache = await AuthService.obtenerUsuarioCache();

    if (!mounted || usuarioCache == null) return;

    setState(() {
      usuario = usuarioCache;
    });
  }

  @override
  Widget build(BuildContext context) {
    final query = searchController.text.trim().toLowerCase();
    final List<Map<String, dynamic>> filteredRutas = query.isEmpty
        ? rutas
        : rutas.where((r) {
            final nombre = (r['nombre_ruta'] ?? '').toString().toLowerCase();
            return nombre.contains(query);
          }).toList();
    final List<Map<String, dynamic>> filteredVehiculos = query.isEmpty
        ? vehiculos
        : vehiculos.where((v) {
            final placa = (v['placa'] ?? '').toString().toLowerCase();
            final marca = (v['marca'] ?? '').toString().toLowerCase();
            final modelo = (v['modelo'] ?? '').toString().toLowerCase();
            return placa.contains(query) ||
                marca.contains(query) ||
                modelo.contains(query);
          }).toList();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        draggablePrincipal("volver");
      },

      child: Scaffold(
        body: Stack(
          children: [
            // MAPA
            GestureDetector(
              onTap: () {
                searchFocus.unfocus();
              },
              child: _isMapSupported
                  ? MapWidget(
                      styleUri: MapboxStyles.OUTDOORS,

                      onMapCreated: (map) async {
                        mapboxMap = map;

                        await Future<void>.delayed(
                          const Duration(milliseconds: 250),
                        );

                        if (!mounted || mapboxMap == null) return;

                        _iniciarUbicacionTiempoReal();
                      },

                      onTapListener: (context) async {
                        final punto = context.point;
                        await agregarPunto(punto);
                      },

                      onCameraChangeListener: (event) {
                        draggablePrincipal("mover_mapa");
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
            ),

            // BOTONES AGREGAR Y ELIMINAR (Esquina superior derecha)
            Positioned(
              top: 16,
              right: 16,
              child: Column(
                children: [
                  SizedBox(height: 80),
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      splashColor: const Color.fromARGB(255, 28, 196, 6),
                      highlightColor: const Color.fromARGB(255, 1, 114, 35),
                      onTap: () {
                        if (puntosRuta.length < 2) {
                          debugPrint("Debes seleccionar al menos 2 puntos");
                          return;
                        }
                        mostrarDialogoGuardarRuta();
                      },
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.accents[9].withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: const [
                            BoxShadow(blurRadius: 1, color: Colors.black26),
                          ],
                        ),
                        child: const Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.add,
                              size: 39,
                              color: Color.fromARGB(255, 255, 255, 255),
                            ),

                            Text("Agregar", style: TextStyle(fontSize: 13)),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      splashColor: Colors.red[300],
                      highlightColor: Colors.red[100],
                      onTap: () {
                        if (puntosRuta.isEmpty) {
                          debugPrint("No has creado la ruta");
                          return;
                        }
                        eliminarPuntos();
                      },
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.accents[15].withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: const [
                            BoxShadow(blurRadius: 1, color: Colors.black26),
                          ],
                        ),
                        child: const Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.remove,
                              size: 39,
                              color: Color.fromARGB(255, 255, 25, 25),
                            ),

                            Text("Eliminar", style: TextStyle(fontSize: 13)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // DRAGGABLE PRINCIPAL
            DraggableScrollableSheet(
              controller: controller, // ← IMPORTANTE
              initialChildSize: 0.4, // ← Ya define la altura inicial
              minChildSize: 0.2,
              maxChildSize: 0.8,
              snap: false,
              builder: (context, scrollController) {
                return Padding(
                  padding: const EdgeInsets.only(),
                  child: Container(
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(20),
                      ),
                      boxShadow: [
                        BoxShadow(blurRadius: 10, color: Colors.black26),
                      ],
                      gradient: LinearGradient(
                        colors: [
                          ui.Color.fromARGB(
                            255,
                            25,
                            65,
                            166,
                          ), // color superior (azul claro)
                          ui.Color.fromARGB(197, 207, 142, 104),
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),

                    child: Column(
                      children: [
                        // INDICADOR INTERACTIVO Y SIEMPRE VISIBLE
                        GestureDetector(
                          onVerticalDragStart: (_) =>
                              draggablePrincipal("arrastre_inicio"),
                          onVerticalDragUpdate: (details) => draggablePrincipal(
                            "arrastre_actualizar",
                            details: details,
                          ),
                          onVerticalDragEnd: (_) =>
                              draggablePrincipal("arrastre_fin"),
                          child: Center(
                            child: Container(
                              margin: const EdgeInsets.all(10),
                              width: 40,
                              height: 5,
                              decoration: BoxDecoration(
                                color: _isDraggingIndicator
                                    ? const ui.Color.fromARGB(255, 6, 190, 129)
                                    : const ui.Color.fromARGB(
                                        255,
                                        250,
                                        249,
                                        249,
                                      ),
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        ),

                        // espacio para el contenido del panel
                        Expanded(
                          child: ListView(
                            controller: scrollController,

                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            children: [
                              /// BARRA DE BUSQUEDA
                              Padding(
                                padding: const EdgeInsets.all(5),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: searchController,
                                        focusNode: searchFocus,
                                        decoration: InputDecoration(
                                          hintText: "Buscar ruta o calle...",
                                          hintStyle: TextStyle(
                                            color: const ui.Color.fromARGB(
                                              255,
                                              255,
                                              251,
                                              251,
                                            ),
                                          ),
                                          prefixIcon: const Icon(
                                            Icons.search,
                                            color: ui.Color.fromARGB(
                                              255,
                                              255,
                                              254,
                                              254,
                                            ),
                                          ),
                                          enabledBorder: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              20,
                                            ),
                                            borderSide: const BorderSide(
                                              color: ui.Color.fromARGB(
                                                255,
                                                246,
                                                245,
                                                245,
                                              ), // color blanco cuando no tiene focus
                                              width: 2,
                                            ),
                                          ),
                                          focusedBorder: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              20,
                                            ),
                                            borderSide: const BorderSide(
                                              color: ui.Color.fromARGB(
                                                255,
                                                255,
                                                255,
                                                255,
                                              ), // color blanco cuando tiene focus
                                              width: 2,
                                            ),
                                          ),
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              20,
                                            ),
                                            borderSide: const BorderSide(
                                              color: ui.Color.fromARGB(
                                                255,
                                                255,
                                                255,
                                                255,
                                              ), // color por defecto
                                              width: 2,
                                            ),
                                          ),
                                        ),
                                        style: const TextStyle(
                                          color: ui.Color.fromARGB(
                                            255,
                                            249,
                                            248,
                                            248,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),

                                    usuario != null
                                        ? IconButton(
                                            icon: CircleAvatar(
                                              backgroundImage: NetworkImage(
                                                usuario!["foto"],
                                              ),
                                              radius: 30,
                                            ),
                                            onPressed: () {
                                              setState(() {
                                                _mostrarMenuUsuario = true;
                                              });
                                              //  Delay para que el sheet se monte primero
                                              Future.delayed(
                                                const Duration(
                                                  milliseconds: 100,
                                                ),
                                                () {
                                                  if (mounted) {
                                                    controllerUsuario.animateTo(
                                                      0.4,
                                                      duration: const Duration(
                                                        milliseconds: 300,
                                                      ),
                                                      curve: Curves.easeOut,
                                                    );
                                                  }
                                                },
                                              );
                                            },
                                          )
                                        : const SizedBox(
                                            width: 50,
                                            child: Center(
                                              child: SizedBox(
                                                width: 20,
                                                height: 20,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                    ),
                                              ),
                                            ),
                                          ),
                                  ],
                                ),
                              ),

                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 0,
                                  vertical: 0,
                                ),
                                child: SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Builder(
                                    builder: (context) {
                                      final bool esRutas = tipoLista == "rutas";
                                      final bool esVehiculos =
                                          tipoLista == "vehiculos";

                                      return Row(
                                        children: [
                                          const SizedBox(width: 10),

                                          // Botón Rutas
                                          OutlinedButton(
                                            style: OutlinedButton.styleFrom(
                                              side: BorderSide(
                                                color: esRutas
                                                    ? const ui.Color.fromARGB(
                                                        255,
                                                        97,
                                                        151,
                                                        111,
                                                      )
                                                    : const ui.Color.fromARGB(
                                                        255,
                                                        255,
                                                        254,
                                                        254,
                                                      ),
                                                width: 2,
                                              ),
                                              backgroundColor: esRutas
                                                  ? const ui.Color.fromARGB(
                                                      255,
                                                      97,
                                                      151,
                                                      111,
                                                    )
                                                  : Colors.transparent,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(20),
                                              ),
                                            ),
                                            onPressed: () {
                                              mostrarRutas();
                                            },
                                            child: Text(
                                              "Rutas",
                                              style: TextStyle(
                                                color: esRutas
                                                    ? Colors.white
                                                    : const ui.Color.fromARGB(
                                                        255,
                                                        7,
                                                        7,
                                                        7,
                                                      ),
                                                fontSize: 14,
                                              ),
                                            ),
                                          ),

                                          const SizedBox(width: 10),

                                          // Botón Vehículos
                                          OutlinedButton(
                                            style: OutlinedButton.styleFrom(
                                              side: BorderSide(
                                                color: esVehiculos
                                                    ? const ui.Color.fromARGB(
                                                        255,
                                                        97,
                                                        151,
                                                        111,
                                                      )
                                                    : const ui.Color.fromARGB(
                                                        255,
                                                        251,
                                                        250,
                                                        250,
                                                      ),
                                                width: 2,
                                              ),
                                              backgroundColor: esVehiculos
                                                  ? const ui.Color.fromARGB(
                                                      255,
                                                      97,
                                                      151,
                                                      111,
                                                    )
                                                  : Colors.transparent,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(20),
                                              ),
                                            ),
                                            onPressed: () {
                                              mostrarVehiculos();
                                            },
                                            child: Text(
                                              "Vehículos",
                                              style: TextStyle(
                                                color: esVehiculos
                                                    ? Colors.white
                                                    : const ui.Color.fromARGB(
                                                        255,
                                                        0,
                                                        0,
                                                        0,
                                                      ),
                                                fontSize: 14,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 10),

                                          OutlinedButton(
                                            style: OutlinedButton.styleFrom(
                                              side: const BorderSide(
                                                color: ui.Color.fromARGB(
                                                  255,
                                                  255,
                                                  255,
                                                  255,
                                                ),
                                                width: 2,
                                              ),
                                              backgroundColor:
                                                  const ui.Color.fromARGB(
                                                    0,
                                                    217,
                                                    255,
                                                    4,
                                                  ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(20),
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                    vertical: 10,
                                                  ),
                                            ),
                                            onPressed: () {
                                              DialogosAdministrador.mostrarCrearVehiculo(
                                                context,
                                              ).then((data) async {
                                                if (data == null) return;
                                                if (!context.mounted) return;
                                                final scaffoldMessenger =
                                                    ScaffoldMessenger.of(
                                                      context,
                                                    );

                                                final placaValida = RegExp(
                                                  r'^[A-Z]{3}-?\d{3}$',
                                                ).hasMatch(data.placa);

                                                if (data.placa.isEmpty) {
                                                  scaffoldMessenger.showSnackBar(
                                                    const SnackBar(
                                                      content: Text(
                                                        "La placa es obligatoria.",
                                                      ),
                                                    ),
                                                  );
                                                  return;
                                                }

                                                if (!placaValida) {
                                                  scaffoldMessenger.showSnackBar(
                                                    const SnackBar(
                                                      content: Text(
                                                        "La placa debe tener formato ABC-123 o ABC123.",
                                                      ),
                                                    ),
                                                  );
                                                  return;
                                                }

                                                final response =
                                                    await ApiService.crearCarro(
                                                      placa: data.placa,
                                                      marca: data.marca,
                                                      modelo: data.modelo,
                                                    );

                                                if (!mounted) return;

                                                if (response.statusCode ==
                                                        201 ||
                                                    response.statusCode ==
                                                        200) {
                                                  await cargarVehiculos();
                                                  if (mounted) {
                                                    setState(() {
                                                      tipoLista = "vehiculos";
                                                    });
                                                  }
                                                  scaffoldMessenger.showSnackBar(
                                                    const SnackBar(
                                                      content: Text(
                                                        "Vehi­culo creado correctamente.",
                                                      ),
                                                    ),
                                                  );
                                                } else {
                                                  scaffoldMessenger.showSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                        "No se pudo crear el vehÃ­culo: ${response.body}",
                                                      ),
                                                    ),
                                                  );
                                                }
                                              });
                                            },
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Image.asset(
                                                  'assets/icon/carro.png',
                                                  width: 24,
                                                  height: 24,
                                                ),
                                                const SizedBox(width: 8),
                                                const Text(
                                                  "Agregar",
                                                  style: TextStyle(
                                                    fontSize: 14,
                                                    color: ui.Color.fromARGB(
                                                      255,
                                                      249,
                                                      249,
                                                      249,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      );
                                    },
                                  ),
                                ),
                              ),
                              //  Lista directa sin FutureBuilder - se actualiza al instante
                              (tipoLista == "rutas"
                                      ? filteredRutas.isEmpty
                                      : filteredVehiculos.isEmpty)
                                  ? Padding(
                                      padding: const EdgeInsets.all(16.0),
                                      child: Text(
                                        tipoLista == "rutas"
                                            ? "No hay rutas disponibles"
                                            : "No hay vehículos disponibles",
                                        style: const TextStyle(
                                          color: Colors.grey,
                                          fontSize: 14,
                                        ),
                                      ),
                                    )
                                  : ListView.builder(
                                      shrinkWrap: true,
                                      physics:
                                          const NeverScrollableScrollPhysics(),
                                      itemCount: tipoLista == "rutas"
                                          ? filteredRutas.length
                                          : filteredVehiculos.length,
                                      itemBuilder: (context, index) {
                                        if (tipoLista == "rutas") {
                                          final ruta = filteredRutas[index];
                                          final rutaId =
                                              ruta["id"]?.toString() ??
                                              ruta["nombre_ruta"]?.toString() ??
                                              "";
                                          final nombre =
                                              ruta["nombre_ruta"] ??
                                              "Ruta sin nombre";

                                          return Material(
                                            color: _rutaPresionadaId == rutaId
                                                ? const ui.Color.fromARGB(
                                                    31,
                                                    251,
                                                    247,
                                                    247,
                                                  )
                                                : Colors.transparent,
                                            child: InkWell(
                                              borderRadius:
                                                  BorderRadius.circular(16),
                                              splashColor:
                                                  const ui.Color.fromARGB(
                                                    31,
                                                    214,
                                                    210,
                                                    210,
                                                  ),
                                              highlightColor:
                                                  const ui.Color.fromARGB(
                                                    31,
                                                    238,
                                                    226,
                                                    226,
                                                  ),
                                              onTap: () async {
                                                await _onRutaTap(ruta);
                                              },
                                              child: ListTile(
                                                title: Text(nombre),
                                                trailing: InkWell(
                                                  borderRadius:
                                                      BorderRadius.circular(20),
                                                  onTap: () async {
                                                    await _onRutaTap(
                                                      ruta,
                                                      desdeIcono: true,
                                                    );
                                                  },
                                                  child: Padding(
                                                    padding:
                                                        const EdgeInsets.all(4),
                                                    child: Transform.translate(
                                                      offset:
                                                          _rutaIconoPresionadoId ==
                                                              rutaId
                                                          ? const Offset(0, -4)
                                                          : Offset.zero,
                                                      child: Image.asset(
                                                        "assets/icon/ruta.png",
                                                        width: 24,
                                                        height: 24,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          );
                                        } else {
                                          final vehiculo =
                                              filteredVehiculos[index];
                                          final vehiculoId =
                                              vehiculo["id"]?.toString() ??
                                              vehiculo["placa"]?.toString() ??
                                              "";

                                          return Material(
                                            color:
                                                _vehiculoPresionadoId ==
                                                    vehiculoId
                                                ? const ui.Color.fromARGB(
                                                    31,
                                                    255,
                                                    253,
                                                    253,
                                                  )
                                                : Colors.transparent,
                                            child: InkWell(
                                              borderRadius:
                                                  BorderRadius.circular(16),

                                              onTap: () async {
                                                await _onVehiculoTap(vehiculo);
                                              },
                                              child: ListTile(
                                                title: Text(
                                                  vehiculo["placa"] ??
                                                      "Sin placa",
                                                ),
                                                subtitle: Text(
                                                  vehiculo["modelo"] ??
                                                      "Sin modelo",
                                                ),
                                                trailing: InkWell(
                                                  borderRadius:
                                                      BorderRadius.circular(20),
                                                  splashColor:
                                                      const Color.fromARGB(
                                                        120,
                                                        0,
                                                        255,
                                                        128,
                                                      ),
                                                  highlightColor:
                                                      const Color.fromARGB(
                                                        80,
                                                        0,
                                                        255,
                                                        128,
                                                      ),
                                                  onTap: () async {
                                                    await _onVehiculoTap(
                                                      vehiculo,
                                                      desdeIcono: true,
                                                    );
                                                  },
                                                  child: Padding(
                                                    padding:
                                                        const EdgeInsets.all(4),
                                                    child: Transform.translate(
                                                      offset:
                                                          _vehiculoIconoPresionadoId ==
                                                              vehiculoId
                                                          ? const Offset(0, -4)
                                                          : Offset.zero,
                                                      child: Image.asset(
                                                        "assets/icon/camion.png",
                                                        width: 30,
                                                        height: 30,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          );
                                        }
                                      },
                                    ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),

            //  DRAGGABLE DEL MENÚ DE USUARIO
            if (_mostrarMenuUsuario)
              NotificationListener<DraggableScrollableNotification>(
                onNotification: (notification) {
                  if (notification.extent < 0.1) {
                    setState(() {
                      _mostrarMenuUsuario = false;
                    });
                  }
                  return false;
                },
                child: DraggableScrollableSheet(
                  controller: controllerUsuario,
                  initialChildSize: 0.4,
                  minChildSize: 0.0,
                  maxChildSize: 0.4,
                  snap: true,
                  snapSizes: const [0.0],
                  builder: (context, scrollController) {
                    return Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            ui.Color.fromARGB(
                              255,
                              25,
                              65,
                              166,
                            ), // color superior (azul claro)
                            ui.Color.fromARGB(255, 207, 142, 104),
                          ],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),

                        boxShadow: [
                          BoxShadow(blurRadius: 10, color: Colors.black26),
                        ],
                      ),
                      child: CustomScrollView(
                        controller: scrollController,
                        slivers: [
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.only(
                                left: 12,
                                right: 4,
                                top: 8,
                                bottom: 8,
                              ),
                              child: Row(
                                children: [
                                  // Avatar
                                  CircleAvatar(
                                    backgroundImage: usuario != null
                                        ? NetworkImage(usuario!["foto"])
                                        : null,
                                    radius: 28,
                                  ),
                                  const SizedBox(width: 12),
                                  // Nombre y Email
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          usuario?["nombre"] ?? "Usuario",
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 40,
                                            fontWeight: FontWeight.bold,
                                            height: 1.0,
                                          ),
                                        ),

                                        Text(
                                          usuario?["email"] ??
                                              "email@example.com",
                                          style: TextStyle(
                                            fontSize: 19,
                                            color: const ui.Color.fromARGB(
                                              255,
                                              153,
                                              153,
                                              153,
                                            ),
                                            height: 1.0,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  // Botón X (compacto)
                                  GestureDetector(
                                    onTap: () {
                                      controllerUsuario.animateTo(
                                        0.0,
                                        duration: const Duration(
                                          milliseconds: 300,
                                        ),
                                        curve: Curves.easeOut,
                                      );
                                    },
                                    child: Container(
                                      decoration: BoxDecoration(
                                        border: Border.all(
                                          color: Colors.grey,
                                          width: 2,
                                        ),
                                        borderRadius: BorderRadius.circular(13),
                                        boxShadow: [
                                          BoxShadow(
                                            blurRadius: 1,
                                            color: Colors.black26,
                                          ),
                                        ],
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.all(8),
                                        child: Icon(
                                          Icons.close,
                                          size: 30,
                                          color: Colors.grey[600],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          SliverList(
                            delegate: SliverChildListDelegate([
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 0,
                                ),
                                child: Column(
                                  children: [
                                    ListTile(
                                      visualDensity: VisualDensity.compact,
                                      title: const Text(
                                        "Editar perfil",
                                        style: TextStyle(color: Colors.white),
                                      ),
                                      onTap: () async {
                                        final actualizado = await Navigator.of(
                                          context,
                                        ).pushNamed('/editarperfil');

                                        if (actualizado == true && mounted) {
                                          await cargarUsuario();
                                        }
                                      },
                                    ),
                                    ListTile(
                                      visualDensity: VisualDensity.compact,
                                      leading: Image.asset(
                                        'assets/icon/cerrar.png',
                                        width: 24,
                                        height: 24,
                                      ),
                                      title: const Text(
                                        'Cerrar Sesión',
                                        style: TextStyle(color: Colors.white),
                                      ),
                                      onTap: () async {
                                        // Limpiar tokens y cache de usuario
                                        await AuthService.limpiarSesion();
                                        if (!context.mounted) return;
                                        Navigator.of(
                                          context,
                                        ).pushNamedAndRemoveUntil(
                                          '/auth',
                                          (route) => false,
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ]),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
          ],
        ),

        endDrawer: EndrawerMenu(usuario: usuario),
      ),
    );
  }

  // para agregar puntos a la ruta, se llama desde el onTap del mapa
  Future<void> agregarPunto(Point punto) async {
    //  Si ya hay 2 puntos, no permitir más
    if (puntosRuta.length >= 2) {
      debugPrint("Debes guardar la ruta antes de agregar otra");
      return;
    }

    setState(() {
      puntosRuta.add(punto);
    });

    try {
      await dibujarMarcadores(); // NUEVO
      await dibujarRuta(); //  ya lo tienes
    } catch (e) {
      debugPrint("Error al dibujar la ruta o los marcadores: $e");
    }
  }

  Future<bool> _asegurarPermisosUbicacion() async {
    final servicioActivo = await geo.Geolocator.isLocationServiceEnabled();
    if (!servicioActivo) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "Activa la ubicación del dispositivo para usar el mapa en tiempo real.",
            ),
            duration: Duration(seconds: 5),
          ),
        );
      }
      return false;
    }

    var permiso = await geo.Geolocator.checkPermission();
    if (permiso == geo.LocationPermission.denied) {
      permiso = await geo.Geolocator.requestPermission();
    }

    if (permiso == geo.LocationPermission.denied ||
        permiso == geo.LocationPermission.deniedForever) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "La app necesita permiso de ubicación para mostrar tu posición.",
            ),
            duration: Duration(seconds: 5),
          ),
        );
      }
      return false;
    }

    return true;
  }

  Future<void> _iniciarUbicacionTiempoReal() async {
    if (mapboxMap == null) return;

    final permisosOk = await _asegurarPermisosUbicacion();
    if (!permisosOk) return;

    _ubicacionEnCurso = true;

    try {
      final posicionInicial = await geo.Geolocator.getCurrentPosition(
        locationSettings: const geo.LocationSettings(
          accuracy: geo.LocationAccuracy.high,
        ),
      );
      await _actualizarUbicacionEnMapa(posicionInicial);
    } catch (e) {
      debugPrint("No se pudo obtener la ubicación inicial: $e");
    }

    // Cancelar suscripción anterior si existe
    await _posicionSubscription?.cancel();

    _posicionSubscription =
        geo.Geolocator.getPositionStream(
          locationSettings: const geo.LocationSettings(
            accuracy: geo.LocationAccuracy.high,
            distanceFilter: 3,
          ),
        ).listen(
          (posicion) async {
            await _actualizarUbicacionEnMapa(posicion);
          },
          onError: (e) {
            debugPrint("Error en stream de ubicación: $e");
            _ubicacionEnCurso = false;
          },
        );
  }

  Future<void> _actualizarUbicacionEnMapa(geo.Position posicion) async {
    if (mapboxMap == null) return;

    final geoJson = {
      "type": "FeatureCollection",
      "features": [
        {
          "type": "Feature",
          "properties": {"tipo": "ubicacion-actual"},
          "geometry": {
            "type": "Point",
            "coordinates": [posicion.longitude, posicion.latitude],
          },
        },
      ],
    };

    try {
      await mapboxMap!.style.setStyleSourceProperty(
        _ubicacionSourceId,
        "data",
        jsonEncode(geoJson),
      );
      await _asegurarCapaPulso(mapboxMap!);
    } catch (_) {
      await mapboxMap!.style.addSource(
        GeoJsonSource(id: _ubicacionSourceId, data: jsonEncode(geoJson)),
      );

      await mapboxMap!.style.addLayer(
        CircleLayer(
          id: _ubicacionLayerId,
          sourceId: _ubicacionSourceId,
          circleColor: const Color.fromARGB(255, 38, 125, 255).toARGB32(),
          circleRadius: 8.0,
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
      await _asegurarCapaPulso(mapboxMap!);
    }

    if (!_mapaCentradoEnUbicacion) {
      _mapaCentradoEnUbicacion = true;
      mapboxMap!.setCamera(
        CameraOptions(
          center: Point(
            coordinates: Position(posicion.longitude, posicion.latitude),
          ),
          zoom: 15.5,
        ),
      );
    }
  }

  Future<void> _asegurarCapaPulso(MapboxMap mapa) async {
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
    } catch (_) {
      // Si ya existe, ignorar
    }

    if (_ubicacionPulseTimer != null) return;

    _ubicacionPulseTimer = Timer.periodic(const Duration(milliseconds: 180), (
      timer,
    ) async {
      if (mapboxMap == null) {
        timer.cancel();
        _ubicacionPulseTimer = null;
        return;
      }

      _ubicacionPulsePhase += 0.35;
      final ratio = (sin(_ubicacionPulsePhase) + 1) / 2;
      final radius = ui.lerpDouble(10.0, 26.0, ratio)!;
      final opacity = ui.lerpDouble(0.6, 0.0, ratio)!;

      try {
        await mapa.style.setStyleLayerProperty(
          _ubicacionPulseLayerId,
          'circle-radius',
          radius,
        );
        await mapa.style.setStyleLayerProperty(
          _ubicacionPulseLayerId,
          'circle-opacity',
          opacity,
        );
      } catch (_) {
        // Ignorar errores de runtime
      }
    });
  }

  Future<void> dibujarMarcadores() async {
    if (mapboxMap == null) return;
    final features = puntosRuta.asMap().entries.map((entry) {
      int index = entry.key;
      Point p = entry.value;

      return {
        "type": "Feature",
        "properties": {"tipo": index == 0 ? "inicio" : "fin"},
        "geometry": {
          "type": "Point",
          "coordinates": [p.coordinates.lng, p.coordinates.lat],
        },
      };
    }).toList();

    final geoJson = {"type": "FeatureCollection", "features": features};

    try {
      await mapboxMap!.style.setStyleSourceProperty(
        "puntos-source",
        "data",
        jsonEncode(geoJson),
      );
    } catch (_) {
      await mapboxMap!.style.addSource(
        GeoJsonSource(id: "puntos-source", data: jsonEncode(geoJson)),
      );

      await mapboxMap!.style.addLayer(
        CircleLayer(
          id: "puntos-inicio-layer",
          sourceId: "puntos-source",
          filter: [
            "==",
            ["get", "tipo"],
            "inicio",
          ],
          circleColor: const Color.fromARGB(255, 35, 179, 84).toARGB32(),
          circleRadius: 7.0,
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

      // 🔴 FIN (ROJO)
      await mapboxMap!.style.addLayer(
        CircleLayer(
          id: "puntos-fin-layer",
          sourceId: "puntos-source",
          filter: [
            "==",
            ["get", "tipo"],
            "fin",
          ],
          circleColor: const Color.fromARGB(255, 221, 62, 50).toARGB32(),
          circleRadius: 7.0,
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
    }
  }

  Map<String, dynamic> generarGeoJson() {
    if (_rutaGeoJson != null) {
      return _rutaGeoJson!;
    }

    return {
      "type": "Feature",
      "geometry": {
        "type": "LineString",
        "coordinates": puntosRuta.map((p) {
          return [p.coordinates.lng, p.coordinates.lat];
        }).toList(),
      },
    };
  }

  Future<void> dibujarRuta() async {
    if (mapboxMap == null || puntosRuta.length < 2) return;

    try {
      final geometry = await ApiService.getRutaDesdeCalles(
        origenLng: puntosRuta.first.coordinates.lng.toDouble(),
        origenLat: puntosRuta.first.coordinates.lat.toDouble(),
        destinoLng: puntosRuta.last.coordinates.lng.toDouble(),
        destinoLat: puntosRuta.last.coordinates.lat.toDouble(),
      );

      _rutaGeoJson = {"type": "Feature", "geometry": geometry};
    } catch (e) {
      debugPrint("Error obteniendo ruta con calles API: $e");
      _rutaGeoJson = null;
      await _renderizarRutaGeoJson({
        "type": "Feature",
        "geometry": {"type": "LineString", "coordinates": []},
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              "No se pudo construir una ruta valida con las calles disponibles.",
            ),
          ),
        );
      }
      return;
    }

    final geoJson = generarGeoJson();
    await _renderizarRutaGeoJson(geoJson);
  }

  Future<void> mostrarRutaEnMapa(Map<String, dynamic> ruta) async {
    try {
      Map<String, dynamic>? geometry = _extraerGeometryDeShape(ruta["shape"]);

      if (geometry == null) {
        final id = ruta["id"];
        if (id != null) {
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
                            ruta["nombre_ruta"]?.toString())),
                orElse: () => null,
              );

          if (rutaEncontrada != null) {
            geometry = _extraerGeometryDeShape(rutaEncontrada["shape"]);
          }
        }
      }

      if (geometry == null) {
        throw Exception("La ruta no tiene geometría válida.");
      }

      _actualizarPuntosInicioYFinDesdeGeometry(geometry);
      _rutaGeoJson = {"type": "Feature", "geometry": geometry};
      await dibujarMarcadores();
      await _renderizarRutaGeoJson(_rutaGeoJson!);
      _centrarCamaraEnRuta(geometry);

      if (mounted) {
        await controller.animateTo(
          0.2,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Error mostrando ruta: $e")));
    }
  }

  void _actualizarPuntosInicioYFinDesdeGeometry(Map<String, dynamic> geometry) {
    final coordinates = geometry["coordinates"];
    if (coordinates is! List || coordinates.length < 2) return;

    final inicio = coordinates.first;
    final fin = coordinates.last;

    if (inicio is! List ||
        fin is! List ||
        inicio.length < 2 ||
        fin.length < 2) {
      return;
    }

    final nuevosPuntos = [
      Point(
        coordinates: Position(
          (inicio[0] as num).toDouble(),
          (inicio[1] as num).toDouble(),
        ),
      ),
      Point(
        coordinates: Position(
          (fin[0] as num).toDouble(),
          (fin[1] as num).toDouble(),
        ),
      ),
    ];

    if (mounted) {
      setState(() {
        puntosRuta = nuevosPuntos;
      });
      return;
    }

    puntosRuta = nuevosPuntos;
  }

  Future<void> _onRutaTap(
    Map<String, dynamic> ruta, {
    bool desdeIcono = false,
  }) async {
    final rutaId =
        ruta["id"]?.toString() ?? ruta["nombre_ruta"]?.toString() ?? "";

    if (mounted) {
      setState(() {
        _rutaPresionadaId = rutaId;
        _rutaIconoPresionadoId = desdeIcono ? rutaId : null;
      });
    }

    await Future.delayed(const Duration(milliseconds: 180));

    if (mounted) {
      setState(() {
        _rutaPresionadaId = null;
        _rutaIconoPresionadoId = null;
      });
    }

    await mostrarRutaEnMapa(ruta);
  }

  Future<void> _onVehiculoTap(
    Map<String, dynamic> vehiculo, {
    bool desdeIcono = false,
  }) async {
    final vehiculoId =
        vehiculo["id"]?.toString() ?? vehiculo["placa"]?.toString() ?? "";

    if (vehiculoId.isEmpty) return;

    if (mounted) {
      setState(() {
        _vehiculoPresionadoId = vehiculoId;
        _vehiculoIconoPresionadoId = desdeIcono ? vehiculoId : null;
      });
    }

    await Future.delayed(const Duration(milliseconds: 180));

    if (mounted) {
      setState(() {
        _vehiculoPresionadoId = null;
        _vehiculoIconoPresionadoId = null;
      });
    }

    await mostrarDetalleVehiculo(vehiculoId);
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
      if (geometry != null) {
        return geometry;
      }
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
        if (geometry != null) {
          return geometry;
        }
      }
    }

    return null;
  }

  Future<void> _renderizarRutaGeoJson(Map<String, dynamic> geoJson) async {
    if (mapboxMap == null) return;

    try {
      await mapboxMap!.style.setStyleSourceProperty(
        "ruta-source",
        "data",
        jsonEncode(geoJson),
      );
    } catch (_) {
      await mapboxMap!.style.addSource(
        GeoJsonSource(id: "ruta-source", data: jsonEncode(geoJson)),
      );

      await mapboxMap!.style.addLayer(
        LineLayer(
          id: "ruta-layer",
          sourceId: "ruta-source",
          lineColor: Colors.blue.toARGB32(),
          lineWidth: 5.0,
        ),
      );
    }
  }

  void _centrarCamaraEnRuta(Map<String, dynamic> geometry) {
    final coordinates = geometry["coordinates"];
    if (mapboxMap == null || coordinates is! List || coordinates.isEmpty) {
      return;
    }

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
    final span = [
      (maxLng - minLng).abs(),
      (maxLat - minLat).abs(),
    ].reduce((a, b) => a > b ? a : b);

    double zoom = 15.5;
    if (span > 0.08) {
      zoom = 11.5;
    } else if (span > 0.04) {
      zoom = 12.5;
    } else if (span > 0.02) {
      zoom = 13.5;
    } else if (span > 0.01) {
      zoom = 14.5;
    }

    mapboxMap!.setCamera(
      CameraOptions(
        center: Point(coordinates: Position(centerLng, centerLat)),
        zoom: zoom,
      ),
    );
  }

  Future<void> guardarRuta(String nombre) async {
    final shape = generarGeoJson();

    final response = await ApiService.guardarRuta(
      nombre: nombre,
      shape: Map<String, dynamic>.from(shape["geometry"]),
    );

    debugPrint('Respuesta: ${response.statusCode}');
    debugPrint('Body: ${response.body}');

    if (response.statusCode == 201) {
      debugPrint(" Ruta guardada");
      //  Limpiar UI inmediatamente
      setState(() {
        rutas.add({"nombre_ruta": nombre});
      });

      //  Limpiar mapa en background
      if (mapboxMap != null) {
        final emptyGeoJson = {"type": "FeatureCollection", "features": []};
        final emptyLineString = {
          "type": "Feature",
          "geometry": {"type": "LineString", "coordinates": []},
        };

        try {
          // Actualizar datos primero
          try {
            await mapboxMap!.style.setStyleSourceProperty(
              "puntos-source",
              "data",
              jsonEncode(emptyGeoJson),
            );
          } catch (_) {}

          try {
            await mapboxMap!.style.setStyleSourceProperty(
              "ruta-source",
              "data",
              jsonEncode(emptyLineString),
            );
          } catch (_) {}

          // Pequeño delay
          await Future.delayed(const Duration(milliseconds: 50));

          // Eliminar layers
          try {
            await mapboxMap!.style.removeStyleLayer("ruta-layer");
          } catch (_) {}
          try {
            await mapboxMap!.style.removeStyleLayer("puntos-layer");
          } catch (_) {}

          // Eliminar sources
          try {
            await mapboxMap!.style.removeStyleSource("ruta-source");
          } catch (_) {}
          try {
            await mapboxMap!.style.removeStyleSource("puntos-source");
          } catch (_) {}
        } catch (e) {
          debugPrint("Error limpiando mapa: $e");
        }
      }

      // Refrescar rutas en background sin bloquear UI
      ApiService.getRutas()
          .then((data) {
            if (mounted) {
              setState(() {
                rutas = data;
              });
            }
          })
          .catchError((e) {
            debugPrint("Error refrescando rutas: $e");
            return null;
          });
    } else {
      debugPrint("Error: ${response.body}");
      // Mostrar error al usuario
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error al guardar ruta: ${response.body}")),
        );
      }
    }
  }

  Future<void> mostrarDialogoGuardarRuta() async {
    searchFocus.unfocus();
    FocusManager.instance.primaryFocus?.unfocus();

    final nombre = await DialogosAdministrador.mostrarGuardarRuta(context);
    if (!mounted || nombre == null || nombre.isEmpty) return;

    await guardarRuta(nombre);
  }

  Future<void> eliminarPuntos() async {
    //  Limpiar del estado inmediatamente
    setState(() {
      puntosRuta.clear();
      _rutaGeoJson = null;
    });

    if (mapboxMap == null) return;

    final emptyGeoJson = {"type": "FeatureCollection", "features": []};
    final emptyLineString = {
      "type": "Feature",
      "geometry": {"type": "LineString", "coordinates": []},
    };

    try {
      //  Actualizar PRIMERO los datos con geometría vacía (fuerza refresh)
      try {
        await mapboxMap!.style.setStyleSourceProperty(
          "puntos-source",
          "data",
          jsonEncode(emptyGeoJson),
        );
      } catch (_) {}

      try {
        await mapboxMap!.style.setStyleSourceProperty(
          "ruta-source",
          "data",
          jsonEncode(emptyLineString),
        );
      } catch (_) {}

      // 🔥 Pequeño delay para asegurar que se actualice el render
      await Future.delayed(const Duration(milliseconds: 50));

      // Luego eliminar layers
      try {
        await mapboxMap!.style.removeStyleLayer("ruta-layer");
      } catch (_) {}
      try {
        await mapboxMap!.style.removeStyleLayer("puntos-layer");
      } catch (_) {}

      // Finalmente eliminar sources
      try {
        await mapboxMap!.style.removeStyleSource("ruta-source");
      } catch (_) {}
      try {
        await mapboxMap!.style.removeStyleSource("puntos-source");
      } catch (_) {}
    } catch (e) {
      debugPrint("Error eliminando capas: $e");
    }
  }

  Future<void> cargarUsuario() async {
    final data = await AuthService.obtenerUsuario();

    if (data == null) {
      if (mounted) {
        Navigator.pushNamedAndRemoveUntil(context, '/auth', (route) => false);
      }
      return;
    }

    setState(() {
      usuario = data;
    });
  }

  Future<void> mostrarRutas() async {
    if (mounted) {
      setState(() {
        tipoLista = "rutas";
      });
    }

    if (rutas.isEmpty) {
      await cargarRutas();
    }
  }

  Future<void> mostrarVehiculos() async {
    if (mounted) {
      setState(() {
        tipoLista = "vehiculos";
      });
    }

    if (vehiculos.isEmpty) {
      await cargarVehiculos();
    }
  }

  Future<void> cargarRutas() async {
    try {
      final data = await ApiService.getRutas();
      debugPrint("Cantidad de rutas cargadas: ${data.length}");

      if (mounted) {
        setState(() {
          rutas = data;
          tipoLista = "rutas";
        });
      }
    } catch (e) {
      debugPrint("Error cargando rutas: $e");

      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text("Error cargando rutas: $e")));
      }
    }
  }

  Future<void> cargarVehiculos() async {
    try {
      final data = await ApiService.getVehiculos();
      if (mounted) {
        setState(() {
          vehiculos = data;
          tipoLista = "vehiculos";
        });
      }
    } catch (e) {
      debugPrint("Error cargando vehículos: $e");
    }
  }

  Future<void> mostrarDetalleVehiculo(String id) async {
    try {
      final vehiculo = await ApiService.getVehiculoDetalle(id);

      // Nota: la monitorización en tiempo real de recorridos (punto morado)
      // fue removida del administrador. No se inicia seguimiento aquí.

      if (!mounted) return;

      final accion = await DialogosAdministrador.mostrarDetalleVehiculo(
        context,
        vehiculo,
      );

      if (!mounted || accion == null) return;

      if (accion == "editar") {
        final data = await DialogosAdministrador.mostrarEditarVehiculo(
          context,
          vehiculo,
        );

        if (data == null) return;

        final placaValida = RegExp(r'^[A-Z]{3}-?\d{3}$').hasMatch(data.placa);

        if (data.placa.isEmpty || !placaValida) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("La placa debe tener formato ABC-123 o ABC123."),
            ),
          );
          return;
        }

        final response = await ApiService.editarCarro(
          id: vehiculo["id"].toString(),
          placa: data.placa,
          marca: data.marca,
          modelo: data.modelo,
        );

        if (!mounted) return;

        if (response.statusCode == 200) {
          await cargarVehiculos();
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Vehi­culo actualizado correctamente."),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                "No se pudo actualizar el vehiculo: ${response.body}",
              ),
            ),
          );
        }
      }

      if (accion == "eliminar") {
        final confirmar =
            await DialogosAdministrador.confirmarEliminacionVehiculo(context);
        if (!mounted) return;
        if (!confirmar) return;

        final response = await ApiService.eliminarCarro(id);
        if (!mounted) return;

        if (response.statusCode == 204 || response.statusCode == 200) {
          await cargarVehiculos();
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Vehículo eliminado correctamente.")),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                "No se pudo eliminar el vehículo: ${response.body}",
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Error cargando detalle: $e")));
    }
  }

  // Seguimiento en tiempo real de recorridos (punto morado) eliminado
  // en la vista de administrador. Las funciones relacionadas fueron removidas.

  void draggablePrincipal(String accion, {DragUpdateDetails? details}) {
    const double tamanoPanelColapsado = 0.2;
    const double tamanoPanelExpandido = 0.8;
    const Duration duracionAnimacionPanel = Duration(milliseconds: 300);

    switch (accion) {
      case "buscar":
        Future.delayed(const Duration(milliseconds: 100), () {
          if (!mounted || !searchFocus.hasFocus) return;

          controller.animateTo(
            tamanoPanelExpandido,
            duration: duracionAnimacionPanel,
            curve: Curves.easeOut,
          );
        });
        break;

      case "teclado_abierto":
        Future.delayed(const Duration(milliseconds: 50), () {
          if (!mounted || !searchFocus.hasFocus) return;

          controller.animateTo(
            tamanoPanelExpandido,
            duration: duracionAnimacionPanel,
            curve: Curves.easeOut,
          );
        });
        break;

      case "volver":
        if (!searchFocus.hasFocus) return;

        searchFocus.unfocus();
        FocusManager.instance.primaryFocus?.unfocus();
        controller.animateTo(
          tamanoPanelColapsado,
          duration: duracionAnimacionPanel,
          curve: Curves.easeOut,
        );
        break;

      case "mover_mapa":
        if (_isMovingMap || !mounted) return;

        if (searchFocus.hasFocus) return;

        final debeColapsar = controller.size > 0.25;
        if (!debeColapsar) return;

        _cameraMoveDebounce?.cancel();
        _cameraMoveDebounce = Timer(const Duration(milliseconds: 180), () {
          if (!mounted || _isMovingMap) return;

          _isMovingMap = true;
          controller.animateTo(
            tamanoPanelColapsado,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
          );

          Future.delayed(const Duration(milliseconds: 240), () {
            _isMovingMap = false;
          });
        });
        break;

      case "arrastre_inicio":
        if (!mounted) return;

        setState(() => _isDraggingIndicator = true);
        break;

      case "arrastre_actualizar":
        if (details == null) return;

        final screenHeight = MediaQuery.of(context).size.height;
        final delta = details.delta.dy / screenHeight;
        final newSize = (controller.size - delta).clamp(0.2, 0.8);
        controller.jumpTo(newSize);
        break;

      case "arrastre_fin":
        if (!mounted) return;

        setState(() => _isDraggingIndicator = false);

        final size = controller.size;
        double target;

        if (size <= 0.3) {
          target = 0.2;
        } else if (size <= 0.6) {
          target = 0.4;
        } else {
          target = 0.8;
        }

        controller.animateTo(
          target,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
        break;
    }
  }
}
