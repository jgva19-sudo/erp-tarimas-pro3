import 'theme/app_theme.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'screens/cotizador_page.dart';
import 'screens/inventarios_page.dart';
import 'screens/modelos_page.dart';
import 'screens/compras_page.dart';
import 'screens/embalaje_page.dart';
import 'screens/ventas_page.dart';
import 'utils/nube_sync.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
  runApp(const ErpTarimasApp());
  // Inicia la sincronización en la nube en segundo plano sin trabar el arranque
  NubeSync.iniciar();
}

class ErpTarimasApp extends StatelessWidget {
  const ErpTarimasApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ERP Tarimas Pro',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1B5E20),
          primary: const Color(0xFF1B5E20),
        ),
        useMaterial3: true,
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF1B5E20),
          foregroundColor: Colors.white,
        ),
      ),
      home: const MenuPrincipal(),
    );
  }
}

class MenuPrincipal extends StatefulWidget {
  const MenuPrincipal({super.key});

  @override
  State<MenuPrincipal> createState() => _MenuPrincipalState();
}

class _MenuPrincipalState extends State<MenuPrincipal> {
  int _indice = 0;

  final List<Widget> _pantallas = const [
    CotizadorPage(),
    InventariosPage(),
    ModelosPage(),
    ComprasPage(),
    EmbalajePage(),
    VentasPage(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _pantallas[_indice],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _indice,
        onDestinationSelected: (i) {
          NubeSync.sincronizarAhora();
          setState(() => _indice = i);
        },
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.request_quote), label: 'Cotizar'),
          NavigationDestination(
              icon: Icon(Icons.inventory_2), label: 'Almacén'),
          NavigationDestination(
              icon: Icon(Icons.carpenter), label: 'Modelos'),
          NavigationDestination(
              icon: Icon(Icons.shopping_cart), label: 'Compras'),
          NavigationDestination(
              icon: Icon(Icons.local_shipping), label: 'Embalaje'),
          NavigationDestination(
              icon: Icon(Icons.point_of_sale), label: 'Ventas'),
        ],
      ),
    );
  }
}
