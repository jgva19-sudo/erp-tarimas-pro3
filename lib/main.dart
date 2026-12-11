import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'theme/app_theme.dart';
import 'screens/cotizador_page.dart';
import 'screens/inventarios_page.dart';
import 'screens/modelos_page.dart';
import 'screens/compras_page.dart';
import 'screens/embalaje_page.dart';
import 'screens/ventas_page.dart';
import 'utils/nube_sync.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  try {
    await NubeSync.iniciar();
  } catch (e) {
    debugPrint('Error iniciando NubeSync: $e');
  }

  runApp(const ErpTarimasApp());
}

class ErpTarimasApp extends StatelessWidget {
  const ErpTarimasApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ERP Tarimas Pro',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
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
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 1), () {
      if (mounted) {
        NubeSync.sincronizarAhora(context: context);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _indice,
        children: _pantallas,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _indice,
        backgroundColor: Colors.white,
        indicatorColor: AppTheme.verdeMentaSuave,
        elevation: 8,
        onDestinationSelected: (i) {
          HapticFeedback.selectionClick();
          setState(() => _indice = i);
          NubeSync.sincronizarAhora(context: context);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.request_quote_outlined),
            selectedIcon: Icon(Icons.request_quote, color: AppTheme.verdeBosque),
            label: 'Cotizar',
          ),
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2, color: AppTheme.verdeBosque),
            label: 'Almacén',
          ),
          NavigationDestination(
            icon: Icon(Icons.carpenter_outlined),
            selectedIcon: Icon(Icons.carpenter, color: AppTheme.verdeBosque),
            label: 'Modelos',
          ),
          NavigationDestination(
            icon: Icon(Icons.shopping_cart_outlined),
            selectedIcon: Icon(Icons.shopping_cart, color: AppTheme.verdeBosque),
            label: 'Compras',
          ),
          NavigationDestination(
            icon: Icon(Icons.local_shipping_outlined),
            selectedIcon: Icon(Icons.local_shipping, color: AppTheme.verdeBosque),
            label: 'Embalaje',
          ),
          NavigationDestination(
            icon: Icon(Icons.point_of_sale_outlined),
            selectedIcon: Icon(Icons.point_of_sale, color: AppTheme.verdeBosque),
            label: 'Ventas',
          ),
        ],
      ),
    );
  }
}
