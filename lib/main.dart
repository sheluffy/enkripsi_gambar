import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'encrypt_tab.dart';
import 'decrypt_tab.dart';

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorSchemeSeed: const Color(0xFF3B5BDB),
          useMaterial3: true,
        ),
        home: const HomePage(),
      );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Uint8List? lastFile;

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            bottom: const TabBar(
              tabs: [
                Tab(icon: Icon(Icons.lock), text: 'Enkripsi'),
                Tab(icon: Icon(Icons.lock_open), text: 'Dekripsi'),
              ],
            ),
          ),
          body: TabBarView(
            children: [
              EncryptTab(onDone: (f) => setState(() => lastFile = f)),
              DecryptTab(lastFile: lastFile),
            ],
          ),
        ),
      );
}