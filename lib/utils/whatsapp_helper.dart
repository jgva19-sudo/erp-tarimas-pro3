import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../db/db_helper.dart';

class WhatsAppHelper {
  static String _normalizarTelefonoMx(String raw) {
    final digitos = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digitos.length == 10) {
      return '521$digitos';
    }
    if (digitos.length == 12 && digitos.startsWith('52')) {
      return '521${digitos.substring(2)}';
    }
    return digitos;
  }

  static Future<String?> configurarNumero(BuildContext context) async {
    final db = await DBHelper.database;
    final cfg = await DBHelper.obtenerConfig();
    final telCtrl = TextEditingController(text: txt(cfg, 'telefono'));

    if (!context.mounted) return null;
    return await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Número de WhatsApp para Reportes'),
        content: TextField(
          controller: telCtrl,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            labelText: 'Celular a 10 dígitos (Ej. 4111234567)',
            helperText: 'Se guardará automáticamente con clave México (+52)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, null),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () async {
              final norm = _normalizarTelefonoMx(telCtrl.text);
              if (norm.length < 10) return;
              await db.update(
                'config',
                {'telefono': norm},
                where: 'id = 1',
              );
              if (ctx.mounted) Navigator.pop(ctx, norm);
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
  }

  static Future<void> enviarReporte(
    BuildContext context,
    String mensaje,
  ) async {
    final cfg = await DBHelper.obtenerConfig();
    String telefono = _normalizarTelefonoMx(txt(cfg, 'telefono'));

    if (telefono.isEmpty && context.mounted) {
      final nuevoTel = await configurarNumero(context);
      if (nuevoTel == null || nuevoTel.isEmpty) return;
      telefono = nuevoTel;
    }

    final textoCodificado = Uri.encodeComponent(mensaje);
    final urlApi = Uri.parse(
      'https://whatsapp.com',
    );

    try {
      final abrio = await launchUrl(
        urlApi,
        mode: LaunchMode.externalApplication,
      );
      if (!abrio) {
        await Share.share(mensaje);
      }
    } catch (_) {
      await Share.share(mensaje);
    }
  }
}
