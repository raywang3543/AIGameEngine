import 'package:flutter/material.dart';

void main() {
  runApp(const ApiDemoApp());
}

class ApiDemoApp extends StatelessWidget {
  const ApiDemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      title: 'apidemo',
      debugShowCheckedModeBanner: false,
      home: Scaffold(),
    );
  }
}
