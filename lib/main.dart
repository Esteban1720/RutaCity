import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import 'app.dart';
import 'package:flutter/material.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _configurarMapbox();
  runApp(MyApp());
}

void _configurarMapbox() {
  MapboxOptions.setAccessToken(
    'PEGA_AQUI_TU_TOKEN_DE_MAPBOX',
  );
}
