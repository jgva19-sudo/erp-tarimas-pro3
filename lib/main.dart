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

  runApp(const ErpTarimasApp());

  // Inicia sincronización en segundo plano sin bloquear el arranque
  Future.microtask(() async {
    try {
      await NubeSync.iniciar();
    } catch (e) {
      debugPrint('Error iniciando NubeSync: $e');
    }
  });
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

  Widget _construirPantallaActual() {
    switch (_indice) {
      case 0:
        return const CotizadorPage();
      case 1:
        return const InventariosPage();
      case 2:
        return const ModelosPage();
      case 3:
        return const ComprasPage();
      case 4:
        return const EmbalajePage();
      case 5:
        return const VentasPage();
      default:
        return const CotizadorPage();
    }
  }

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
              leading: const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Column(
                  children: [
                    CircleAvatar(
                      backgroundColor: AppTheme.verdeBosque,
                      radius: 22,
                      child: Icon(Icons.pallet, color: Colors.white),
                    ),
                    SizedBox(height: 6),
                    Text(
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
            Expanded(child: _construirPantallaActual()),
          ],
        ),
      );
    }

    return Scaffold(
      body: _construirPantallaActual(),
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
