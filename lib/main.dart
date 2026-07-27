import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import 'app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (!kIsWeb) {
    _configurarMapbox();
  }

  runApp(MyApp());
}

void _configurarMapbox() {
  // Por seguridad, no incluir tokens en el código. Sustituye esto
  // por una variable segura o usa `--dart-define` en compilación.
  const String mapboxToken = 'YOUR_MAPBOX_ACCESS_TOKEN';
  if (mapboxToken != 'YOUR_MAPBOX_ACCESS_TOKEN') {
    MapboxOptions.setAccessToken(mapboxToken);
  }
}
