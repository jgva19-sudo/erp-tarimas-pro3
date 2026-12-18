import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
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
              subtitle:
                  const Text('Guarda o manda todos tus inventarios y clientes'),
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
            const Divider(),
            ListTile(
              leading: const Icon(Icons.delete_forever, color: Colors.red),
              title: const Text(
                'Reiniciar Datos de Prueba (Nube y Local)',
                style:
                    TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
              ),
              subtitle: const Text(
                  'Borra todos los registros de prueba para iniciar en ceros'),
              onTap: () async {
                Navigator.pop(ctx);
                await _confirmarYBorrarTodo(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  static Future<void> _confirmarYBorrarTodo(BuildContext context) async {
    final confirmCtrl = TextEditingController();
    final proceder = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text(
          '⚠️ Reiniciar Todo a Ceros',
          style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Esta acción eliminará TODOS los registros de prueba en la Nube (Supabase) y en este dispositivo:\n\n'
              '• Cotizaciones, Ventas y Compras\n'
              '• Órdenes de Fabricación y Notas de Embalaje\n'
              '• Modelos, Materia Prima, Clientes y Proveedores\n\n'
              'Para confirmar, escribe la palabra BORRAR abajo:',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: confirmCtrl,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                hintText: 'Escribe BORRAR',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              if (confirmCtrl.text.trim().toUpperCase() == 'BORRAR') {
                Navigator.pop(dCtx, true);
              }
            },
            child: const Text('Eliminar Todo'),
          ),
        ],
      ),
    );

    if (proceder != true) return;

    const tablas = [
      'venta_items',
      'ventas',
      'cotizacion_items',
      'cotizaciones',
      'compra_items',
      'compras',
      'ordenes_fabricacion',
      'notas_embalaje',
      'kardex_ajustes',
      'gastos_indirectos',
      'modelo_items',
      'modelos',
      'materia_prima',
      'clientes',
      'proveedores',
      'catalogo_embalaje',
    ];

    try {
      // 1. Limpiar todas las tablas en Supabase
      final supa = Supabase.instance.client;
      for (final tabla in tablas) {
        try {
          await supa.from(tabla).delete().neq('id', -1);
        } catch (_) {}
      }

      // 2. Limpiar todas las tablas locales en SQLite y reiniciar secuencias
      final db = await DBHelper.database;
      for (final tabla in tablas) {
        try {
          await db.delete(tabla);
        } catch (_) {}
      }
      try {
        await db.execute('DELETE FROM sqlite_sequence');
      } catch (_) {}

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                '✅ Todo limpio (Nube y Local). Cierra y vuelve a abrir la app para iniciar en ceros.'),
            backgroundColor: Color(0xFF1B5E20),
            duration: Duration(seconds: 5),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al limpiar datos: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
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
