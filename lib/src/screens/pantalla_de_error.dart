import 'package:flutter/material.dart';

class PantallaDeError extends StatelessWidget {
  const PantallaDeError({super.key});

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false, // 🚫 bloquea el botón atrás
      // onPopInvokedWithResult: (didPop, result) {},
      child: Scaffold(
        body: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Image.asset("assets/images/servidorfalla.png", height: 400),
            SizedBox(height: 20),
            Text(
              "Queremos contarte que se cayó tu servidor",
              textAlign: TextAlign.center, //
              style: TextStyle(fontSize: 24),
            ),
          ],
        ),
      ),
    );
  }
}
