import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../db/db_helper.dart';

class RespaldoHelper {
  static Future<void> mostrarMenuRespaldo(BuildContext context) async {
    await showModalBottomSheet(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Respaldo y Sincronización de Datos',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            const Text(
              'Exporta tu base de datos completa (.db) para enviarla por WhatsApp o pasarla entre tu celular y tu laptop.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.share, color: Color(0xFF1B5E20)),
              title: const Text('Exportar y Enviar Respaldo (.db)'),
              subtitle: const Text('Guarda o manda todos tus inventarios y clientes'),
              onTap: () async {
                Navigator.pop(ctx);
                await _exportarBaseDatos(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.restore, color: Colors.orange),
              title: const Text('Restaurar Respaldo desde Archivo (.db)'),
              subtitle: const Text('Carga una copia guardada anteriormente'),
              onTap: () async {
                Navigator.pop(ctx);
                await _importarBaseDatos(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  static Future<void> _exportarBaseDatos(BuildContext context) async {
    try {
      await DBHelper.database;
      final rutaReal = await DBHelper.obtenerRutaBD();
      final dbOrigen = File(rutaReal);
      if (!await dbOrigen.exists()) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No se encontró la base de datos.')),
          );
        }
        return;
      }

      final tempDir = await getTemporaryDirectory();
      final fecha = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
      final archivoCopia =
          File(p.join(tempDir.path, 'Respaldo_ERP_Tarimas_$fecha.db'));
      await dbOrigen.copy(archivoCopia.path);

      await Share.shareXFiles(
        [XFile(archivoCopia.path)],
        subject: 'Respaldo ERP Tarimas $fecha',
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al exportar respaldo: $e')),
        );
      }
    }
  }

  static Future<void> _importarBaseDatos(BuildContext context) async {
    try {
      final res = await FilePicker.platform.pickFiles(type: FileType.any);
      if (res == null || res.files.single.path == null) return;

      final origen = File(res.files.single.path!);
      await DBHelper.cerrarBD();
      final rutaDestino = await DBHelper.obtenerRutaBD();
      await origen.copy(rutaDestino);
      await DBHelper.database;

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'Respaldo restaurado correctamente. Reinicia la app para ver los datos.'),
            backgroundColor: Color(0xFF1B5E20),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al restaurar respaldo: $e')),
        );
      }
    }
  }
}
