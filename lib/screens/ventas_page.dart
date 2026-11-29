import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import '../db/db_helper.dart';
import '../utils/calculos_madera.dart';
import '../utils/generador_pdf.dart';

class VentasPage extends StatefulWidget {
  const VentasPage({super.key});

  @override
  State<VentasPage> createState() => _VentasPageState();
}

class _VentasPageState extends State<VentasPage> {
  List<Map<String, dynamic>> _ventas = [];
  double _totalVentas = 0.0;
  double _totalCompras = 0.0;
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    _cargarVentasYResumen();
  }

  Future<void> _cargarVentasYResumen() async {
    final db = await DBHelper.database;
    final data = await db.rawQuery('''
      SELECT v.*, c.nombre as cliente_nombre, c.rfc as cliente_rfc,
             c.cp as cliente_cp, c.direccion_entrega
      FROM ventas v
      LEFT JOIN clientes c ON v.cliente_id = c.id
      ORDER BY v.id DESC
    ''');

    final sumV = await db.rawQuery('SELECT SUM(total) as tot FROM ventas');
    final sumC = await db.rawQuery('SELECT SUM(total) as tot FROM compras');

    setState(() {
      _ventas = data;
      _totalVentas = (sumV.first['tot'] as num?)?.toDouble() ?? 0.0;
      _totalCompras = (sumC.first['tot'] as num?)?.toDouble() ?? 0.0;
      _cargando = false;
    });
  }

  Future<void> _menuRespaldo() async {
    const rutaDescargas = '/storage/emulated/0/Download/respaldo_erp_tarimas.db';
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Respaldo de Base de Datos'),
        content: const Text(
          'Exporta tu base de datos a Descargas / WhatsApp / Drive, o restaura el archivo "respaldo_erp_tarimas.db" desde tu carpeta Descargas.',
        ),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.upload_file, color: Colors.green),
            label: const Text('Exportar Copia'),
            onPressed: () async {
              Navigator.pop(ctx);
              await DBHelper.database;
              final ruta = await DBHelper.obtenerRutaBD();
              try {
                await File(ruta).copy(rutaDescargas);
              } catch (_) {}
              await Share.shareXFiles(
                [XFile(ruta)],
                text: 'Respaldo ERP Tarimas Pro - ${DateFormat('yyyy-MM-dd').format(DateTime.now())}',
              );
            },
          ),
          TextButton.icon(
            icon: const Icon(Icons.restore, color: Colors.orange),
            label: const Text('Restaurar Copia'),
            onPressed: () async {
              Navigator.pop(ctx);
              final archivo = File(rutaDescargas);
              if (await archivo.exists()) {
                await DBHelper.restaurarBD(rutaDescargas);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Respaldo restaurado desde Descargas.')),
                  );
                }
                _cargarVentasYResumen();
              } else {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Coloca respaldo_erp_tarimas.db en Descargas primero.')),
                  );
                }
              }
            },
          ),
        ],
      ),
    );
  }
