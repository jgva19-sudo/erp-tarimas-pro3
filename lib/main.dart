import 'package:flutter/material.dart';
import 'screens/materia_prima_page.dart';
import 'screens/modelos_page.dart';
import 'screens/compras_page.dart';
import 'screens/cotizador_page.dart';
import 'screens/ventas_page.dart';
import 'screens/embalaje_page.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ErpTarimasApp());
}

class ErpTarimasApp extends StatelessWidget {
  const ErpTarimasApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ERP Tarimas Pro',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF1B5E20),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF1B5E20),
          foregroundColor: Colors.white,
          centerTitle: false,
        ),
      ),
      home: const HomeNavigationPage(),
    );
  }
}

class HomeNavigationPage extends StatefulWidget {
  const HomeNavigationPage({super.key});

  @override
  State<HomeNavigationPage> createState() => _HomeNavigationPageState();
}

class _HomeNavigationPageState extends State<HomeNavigationPage> {
  int _selectedIndex = 0;

  static const List<Widget> _pages = <Widget>[
    MateriaPrimaPage(),
    ModelosPage(),
    ComprasPage(),
    CotizadorPage(),
    VentasPage(),
    EmbalajePage(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _pages[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (int index) {
          setState(() {
            _selectedIndex = index;
          });
        },
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2),
            label: 'Almacén',
          ),
          NavigationDestination(
            icon: Icon(Icons.carpenter_outlined),
            selectedIcon: Icon(Icons.carpenter),
            label: 'Modelos',
          ),
          NavigationDestination(
            icon: Icon(Icons.shopping_cart_outlined),
            selectedIcon: Icon(Icons.shopping_cart),
            label: 'Compras',
          ),
          NavigationDestination(
            icon: Icon(Icons.calculate_outlined),
            selectedIcon: Icon(Icons.calculate),
            label: 'Cotizar',
          ),
          NavigationDestination(
            icon: Icon(Icons.point_of_sale_outlined),
            selectedIcon: Icon(Icons.point_of_sale),
            label: 'Ventas',
          ),
          NavigationDestination(
            icon: Icon(Icons.local_shipping_outlined),
            selectedIcon: Icon(Icons.local_shipping),
            label: 'Embalaje',
          ),
        ],
      ),
    );
  }
}
