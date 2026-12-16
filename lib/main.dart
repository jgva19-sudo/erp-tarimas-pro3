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

  static const List<Map<String, dynamic>> _modulos = [
    {
      'label': 'Cotizar',
      'icon': Icons.request_quote_outlined,
      'selectedIcon': Icons.request_quote,
    },
    {
      'label': 'Almacén',
      'icon': Icons.inventory_2_outlined,
      'selectedIcon': Icons.inventory_2,
    },
    {
      'label': 'Modelos',
      'icon': Icons.carpenter_outlined,
      'selectedIcon': Icons.carpenter,
    },
    {
      'label': 'Compras',
      'icon': Icons.shopping_cart_outlined,
      'selectedIcon': Icons.shopping_cart,
    },
    {
      'label': 'Embalaje',
      'icon': Icons.local_shipping_outlined,
      'selectedIcon': Icons.local_shipping,
    },
    {
      'label': 'Ventas',
      'icon': Icons.point_of_sale_outlined,
      'selectedIcon': Icons.point_of_sale,
    },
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

  void _cambiarModulo(int i) {
    HapticFeedback.selectionClick();
    setState(() => _indice = i);
    NubeSync.sincronizarAhora();
  }

  @override
  Widget build(BuildContext context) {
    final esPantallaAncha = MediaQuery.of(context).size.width >= 780;

    if (esPantallaAncha) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _indice,
              onDestinationSelected: _cambiarModulo,
              extended: MediaQuery.of(context).size.width >= 1100,
              backgroundColor: Colors.white,
              indicatorColor: AppTheme.verdeMentaSuave,
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Column(
                  children: [
                    CircleAvatar(
                      backgroundColor: AppTheme.verdeBosque,
                      radius: 22,
                      child: const Icon(Icons.pallet, color: Colors.white),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'ERP TARIMAS',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.verdeBosque,
                      ),
                    ),
                  ],
                ),
              ),
              destinations: _modulos.map((m) {
                return NavigationRailDestination(
                  icon: Icon(m['icon'] as IconData),
                  selectedIcon: Icon(
                    m['selectedIcon'] as IconData,
                    color: AppTheme.verdeBosque,
                  ),
                  label: Text(m['label'] as String),
                );
              }).toList(),
            ),
            const VerticalDivider(width: 1, thickness: 1),
            Expanded(
              child: IndexedStack(
                index: _indice,
                children: _pantallas,
              ),
            ),
          ],
        ),
      );
    }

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
        onDestinationSelected: _cambiarModulo,
        destinations: _modulos.map((m) {
          return NavigationDestination(
            icon: Icon(m['icon'] as IconData),
            selectedIcon: Icon(
              m['selectedIcon'] as IconData,
              color: AppTheme.verdeBosque,
            ),
            label: m['label'] as String,
          );
        }).toList(),
      ),
    );
  }
}
