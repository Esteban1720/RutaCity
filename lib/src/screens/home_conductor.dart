import 'package:flutter/material.dart';
import 'dart:async';

import 'package:rutacity/src/components/endrawer_menu.dart';
import 'package:rutacity/src/services/apis_service.dart';
import 'package:rutacity/src/services/auth_service.dart';

class HomeConductor extends StatefulWidget {
  const HomeConductor({super.key});

  @override
  State<HomeConductor> createState() => _HomeConductorState();
}

class _HomeConductorState extends State<HomeConductor>
    with WidgetsBindingObserver {
  Map<String, dynamic>? usuario;
  List<Map<String, dynamic>> vehiculos = [];
  List<Map<String, dynamic>> rutas = [];
  List<Map<String, dynamic>> recorridos = [];
  Map<String, dynamic>? vehiculoSeleccionado;
  Map<String, dynamic>? rutaSeleccionada;
  bool cargandoDatos = true;
  bool _finalizandoEmergencia = false;
  Timer? _rutasRefreshTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _cargarPantalla();

    // Refrescar rutas periódicamente para detectar cambios hechos desde
    // otros dispositivos sin necesidad de relogin.
    _rutasRefreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) {
        cargarRutas();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _rutasRefreshTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Cuando la app vuelve al foreground, recargar rutas.
      cargarRutas();
    }
  }

  @override
  Widget build(BuildContext context) {
    final nombre = usuario?['nombre'];
    final textoNombre = nombre is String && nombre.isNotEmpty
        ? nombre
        : 'Cargando...';

    return PopScope(
      canPop: false,
      child: Scaffold(
        endDrawer: EndrawerMenu(usuario: usuario),
        appBar: AppBar(
          automaticallyImplyLeading: false,
          backgroundColor: const Color.fromARGB(255, 255, 225, 182),
          title: _buildTituloAppBar(),
        ),
        body: cargandoDatos
            ? const Center(child: CircularProgressIndicator())
            : Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Color.fromARGB(255, 249, 249, 249),
                      Color.fromARGB(255, 255, 225, 182),
                    ],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
                child: SafeArea(
                  child: Column(
                    children: [
                      const SizedBox(height: 16),
                      Center(
                        child: Text(
                          'Conductor $textoNombre',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          children: [
                            _buildResumenCard(),
                            const SizedBox(height: 16),
                            _buildVehiculoCard(),
                            const SizedBox(height: 16),
                            _buildRutaCard(),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 16,
                        ),
                        child: Column(
                          children: [
                            _buildBotonRecorrido(),
                            const SizedBox(height: 12),
                            _buildBotonEmergencia(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildTituloAppBar() {
    return const Text(
      'Servicio de Recoleccion',
      style: TextStyle(fontSize: 22),
    );
  }

  Widget _buildResumenCard() {
    final recorrido = _recorridoDeRutaSeleccionada();
    final rutaFinalizada = recorrido != null && _recorridoFinalizado(recorrido);
    final recorridoEnCurso = recorrido != null && _recorridoActivo(recorrido);

    String estadoRuta = 'Sin ruta seleccionada';
    Color colorEstado = Colors.black54;

    if (rutaSeleccionada != null) {
      if (rutaFinalizada) {
        estadoRuta = 'Estado: finalizada';
        colorEstado = const Color.fromARGB(255, 192, 52, 42);
      } else if (recorridoEnCurso) {
        estadoRuta = 'Estado: en curso';
        colorEstado = const Color.fromARGB(255, 194, 137, 23);
      } else {
        estadoRuta = 'Estado: disponible';
        colorEstado = const Color.fromARGB(255, 32, 146, 70);
      }
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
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
        children: [
          const Text(
            'Resumen del recorrido',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            estadoRuta,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: colorEstado,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVehiculoCard() {
    String textoVehiculo = 'Abrir lista de vehiculos';

    if (vehiculoSeleccionado != null) {
      final placa = vehiculoSeleccionado?['placa'];
      final marca = vehiculoSeleccionado?['marca'];
      final placaTexto = placa is String && placa.isNotEmpty
          ? placa
          : 'Sin placa';
      final marcaTexto = marca is String && marca.isNotEmpty ? marca : '';

      textoVehiculo = marcaTexto.isEmpty
          ? placaTexto
          : '$placaTexto - $marcaTexto';
    }

    return _buildSelectorCard(
      titulo: 'Vehiculo',
      subtitulo: 'Selecciona el vehiculo para operar',
      valorSeleccionado: textoVehiculo,
      onTap: _mostrarSelectorVehiculos,
    );
  }

  Widget _buildRutaCard() {
    String textoRuta = 'Abrir lista de rutas';
    String? textoEstado;
    Color? colorEstado;

    if (rutaSeleccionada != null) {
      final nombre = rutaSeleccionada?['nombre_ruta'];
      textoRuta = nombre is String && nombre.isNotEmpty
          ? nombre
          : 'Ruta seleccionada';

      final recorrido = _recorridoDeRutaSeleccionada();
      final rutaFinalizada =
          recorrido != null && _recorridoFinalizado(recorrido);
      final recorridoEnCurso = recorrido != null && _recorridoActivo(recorrido);

      if (rutaFinalizada) {
        textoEstado = 'Estado: finalizada';
        colorEstado = const Color.fromARGB(255, 192, 52, 42);
      } else if (recorridoEnCurso) {
        textoEstado = 'Estado: en curso';
        colorEstado = const Color.fromARGB(255, 194, 137, 23);
      } else {
        textoEstado = 'Estado: disponible';
        colorEstado = const Color.fromARGB(255, 32, 146, 70);
      }
    }

    return _buildSelectorCard(
      titulo: 'Ruta',
      subtitulo: 'Selecciona la ruta disponible',
      valorSeleccionado: textoRuta,
      estadoRuta: textoEstado,
      colorEstadoRuta: colorEstado,
      onTap: _mostrarSelectorRutas,
    );
  }

  Widget _buildSelectorCard({
    required String titulo,
    required String subtitulo,
    required String valorSeleccionado,
    String? estadoRuta,
    Color? colorEstadoRuta,
    required VoidCallback onTap,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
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
        children: [
          Text(
            titulo,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Text(
            subtitulo,
            style: const TextStyle(fontSize: 13, color: Colors.black54),
          ),
          if (estadoRuta != null) ...[
            const SizedBox(height: 6),
            Text(
              estadoRuta,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: colorEstadoRuta ?? Colors.black54,
              ),
            ),
          ],
          const SizedBox(height: 14),
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
              decoration: BoxDecoration(
                color: const Color.fromARGB(255, 248, 248, 248),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: const Color.fromARGB(255, 216, 216, 216),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      valorSeleccionado,
                      style: const TextStyle(fontSize: 15),
                    ),
                  ),
                  const Icon(Icons.keyboard_arrow_down_rounded),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBotonRecorrido() {
    final recorrido = _recorridoDeRutaSeleccionada();
    final recorridoEnCurso = recorrido != null && _recorridoActivo(recorrido);

    String textoBoton = 'Iniciar recorrido';
    if (recorridoEnCurso) {
      textoBoton = 'Continuar recorrido';
    }

    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: _puedeIniciarRecorrido() ? _iniciarRecorrido : null,
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 16),
          backgroundColor: const Color.fromARGB(255, 32, 146, 70),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        child: Text(
          textoBoton,
          style: const TextStyle(color: Colors.white, fontSize: 16),
        ),
      ),
    );
  }

  Widget _buildBotonEmergencia() {
    final tieneRecorridoActivo = _ultimoRecorridoActivo() != null;

    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: tieneRecorridoActivo && !_finalizandoEmergencia
            ? _finalizarRecorridoEmergencia
            : null,
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 16),
          backgroundColor: const Color.fromARGB(255, 208, 43, 38),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        child: Text(
          _finalizandoEmergencia
              ? 'Finalizando recorrido...'
              : 'Emergencia: finalizar recorrido activo',
          style: const TextStyle(color: Colors.white, fontSize: 16),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  Future<void> _cargarPantalla() async {
    await cargarUsuario();
    await cargarVehiculos();
    await cargarRutas();
    await cargarRecorridos();
    _restaurarRecorridoActivo();

    if (!mounted) return;

    setState(() {
      cargandoDatos = false;
    });
  }

  String? _rutaSeleccionadaId() {
    final id = rutaSeleccionada?['id'];
    if (id is String && id.isNotEmpty) return id;
    return null;
  }

  String? _vehiculoSeleccionadoId() {
    final id = vehiculoSeleccionado?['id'];
    if (id is String && id.isNotEmpty) return id;
    return null;
  }

  Map<String, dynamic>? _ultimoRecorridoActivo() {
    for (final recorrido in recorridos.reversed) {
      if (_recorridoActivo(recorrido)) {
        return recorrido;
      }
    }

    return null;
  }

  void _restaurarRecorridoActivo() {
    final recorrido = _ultimoRecorridoActivo();
    if (recorrido == null) return;

    final rutaId = recorrido['ruta_id'];
    final vehiculoId = recorrido['vehiculo_id'];

    final rutaEncontrada = _buscarPorId(rutas, rutaId);
    final vehiculoEncontrado = _buscarPorId(vehiculos, vehiculoId);

    if (rutaEncontrada == null && vehiculoEncontrado == null) return;

    setState(() {
      rutaSeleccionada = rutaEncontrada ?? rutaSeleccionada;
      vehiculoSeleccionado = vehiculoEncontrado ?? vehiculoSeleccionado;
    });
  }

  Map<String, dynamic>? _buscarPorId(
    List<Map<String, dynamic>> lista,
    Object? idBuscado,
  ) {
    for (final item in lista) {
      final idActual = item['id'];
      if (idBuscado is String && idActual is String && idActual == idBuscado) {
        return item;
      }
    }

    return null;
  }

  Map<String, dynamic>? _recorridoDeRutaSeleccionada() {
    final rutaId = _rutaSeleccionadaId();
    if (rutaId == null) return null;

    // Primero buscar si hay un recorrido ACTIVO para la ruta seleccionada
    for (final recorrido in recorridos.reversed) {
      final recorridoRutaId = recorrido['ruta_id'];
      if (recorridoRutaId is String && recorridoRutaId == rutaId) {
        if (_recorridoActivo(recorrido)) {
          return recorrido;
        }
      }
    }

    // No hay recorridos activos: permitir iniciar uno nuevo
    return null;
  }

  bool _recorridoFinalizado(Map<String, dynamic> recorrido) {
    final estado = recorrido['estado'];
    if (estado is String) {
      final valor = estado.toLowerCase();
      if (valor == 'finalizado' ||
          valor == 'finalizada' ||
          valor == 'completado') {
        return true;
      }
    }

    for (final key in const [
      'finalizado_at',
      'fecha_fin',
      'finished_at',
      'ended_at',
      'finalizado_en',
    ]) {
      final valor = recorrido[key];
      if (valor is String && valor.isNotEmpty) {
        return true;
      }
    }

    return false;
  }

  bool _recorridoActivo(Map<String, dynamic> recorrido) {
    if (_recorridoFinalizado(recorrido)) return false;

    final estado = recorrido['estado'];
    if (estado is String) {
      final valor = estado.toLowerCase();
      if (valor == 'activo' || valor == 'en_curso' || valor == 'iniciado') {
        return true;
      }
    }

    final activo = recorrido['activo'];
    if (activo is bool) return activo;

    return true;
  }

  bool _rutaFinalizada() {
    final recorrido = _recorridoDeRutaSeleccionada();
    if (recorrido == null) return false;
    return _recorridoFinalizado(recorrido);
  }

  Future<void> _mostrarSelectorVehiculos() async {
    final seleccionado = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        if (vehiculos.isEmpty) {
          return const SizedBox(
            height: 180,
            child: Center(child: Text('No hay vehiculos disponibles.')),
          );
        }

        return ListView.separated(
          shrinkWrap: true,
          itemCount: vehiculos.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final vehiculo = vehiculos[index];
            final placa = vehiculo['placa'];
            final marca = vehiculo['marca'];
            final textoPlaca = placa is String && placa.isNotEmpty
                ? placa
                : 'Sin placa';
            final textoMarca = marca is String && marca.isNotEmpty
                ? marca
                : 'Sin marca';

            return ListTile(
              leading: const Icon(Icons.directions_car),
              title: Text(textoPlaca),
              subtitle: Text(textoMarca),
              onTap: () {
                Navigator.pop(context, vehiculo);
              },
            );
          },
        );
      },
    );

    if (seleccionado == null || !mounted) return;

    setState(() {
      vehiculoSeleccionado = seleccionado;
    });
  }

  Future<void> _mostrarSelectorRutas() async {
    final seleccionado = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        if (rutas.isEmpty) {
          return const SizedBox(
            height: 180,
            child: Center(child: Text('No hay rutas disponibles.')),
          );
        }

        return ListView.separated(
          shrinkWrap: true,
          itemCount: rutas.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final ruta = rutas[index];
            final nombre = ruta['nombre_ruta'];
            final textoNombre = nombre is String && nombre.isNotEmpty
                ? nombre
                : 'Ruta sin nombre';

            return ListTile(
              leading: const Icon(Icons.alt_route),
              title: Text(textoNombre),
              onTap: () {
                Navigator.pop(context, ruta);
              },
            );
          },
        );
      },
    );

    if (seleccionado == null || !mounted) return;

    setState(() {
      rutaSeleccionada = seleccionado;
    });
  }

  bool _puedeIniciarRecorrido() {
    return vehiculoSeleccionado != null && rutaSeleccionada != null;
  }

  Future<void> _iniciarRecorrido() async {
    if (!_puedeIniciarRecorrido()) return;

    final recorridoExistente = _recorridoDeRutaSeleccionada();

    try {
      Map<String, dynamic> recorridoSeleccionado;

      if (recorridoExistente != null && _recorridoActivo(recorridoExistente)) {
        recorridoSeleccionado = recorridoExistente;
      } else {
        final rutaId = _rutaSeleccionadaId();
        final vehiculoId = _vehiculoSeleccionadoId();

        if (rutaId == null || vehiculoId == null) {
          throw Exception('Seleccion invalida de ruta o vehiculo.');
        }

        recorridoSeleccionado = await ApiService.iniciarRecorrido(
          rutaId: rutaId,
          vehiculoId: vehiculoId,
        );

        await cargarRecorridos();
      }

      if (!mounted) return;

      final finalizado = await Navigator.pushNamed(
        context,
        '/recorrido_activo',
        arguments: {
          'vehiculoSeleccionado': vehiculoSeleccionado!,
          'rutaSeleccionada': rutaSeleccionada!,
          'recorridoActivo': recorridoSeleccionado,
        },
      );

      if (finalizado == true) {
        await cargarRecorridos();
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error iniciando recorrido: $e')));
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

  Future<void> cargarVehiculos() async {
    try {
      final data = await ApiService.getVehiculos();

      if (!mounted) return;

      setState(() {
        vehiculos = data;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error cargando vehiculos: $e')));
    }
  }

  Future<void> cargarRutas() async {
    try {
      final data = await ApiService.getRutas();

      if (!mounted) return;

      setState(() {
        rutas = data;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error cargando rutas: $e')));
    }
  }

  Future<void> cargarRecorridos() async {
    try {
      final data = await ApiService.getMisRecorridos();

      if (!mounted) return;

      setState(() {
        recorridos = data;
      });

      _restaurarRecorridoActivo();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error cargando recorridos: $e')));
    }
  }

  Future<void> _finalizarRecorridoEmergencia() async {
    final recorridoActivo = _ultimoRecorridoActivo();
    if (recorridoActivo == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No hay ningún recorrido activo.')),
      );
      return;
    }

    final recorridoId = recorridoActivo['id'];
    if (recorridoId is! String || recorridoId.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('El recorrido activo no tiene ID válido.'),
        ),
      );
      return;
    }

    final confirmado = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Confirmar emergencia'),
          content: const Text(
            '¿Deseas finalizar el recorrido activo ahora? Esta acción no se puede deshacer.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancelar'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Finalizar'),
            ),
          ],
        );
      },
    );

    if (confirmado != true) return;

    setState(() {
      _finalizandoEmergencia = true;
    });

    try {
      final exito = await ApiService.finalizarRecorrido(recorridoId);
      if (!mounted) return;

      if (exito) {
        await cargarRecorridos();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Recorrido activo finalizado correctamente.'),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Error al finalizar el recorrido activo.'),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error de emergencia: $e')));
    } finally {
      if (!mounted) return;
      setState(() {
        _finalizandoEmergencia = false;
      });
    }
  }
}
