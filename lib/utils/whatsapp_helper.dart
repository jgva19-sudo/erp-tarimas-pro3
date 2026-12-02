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

  static Future<void> enviarReporte(
    BuildContext context,
    String mensaje,
  ) async {
    final db = await DBHelper.database;
    final cfg = await DBHelper.obtenerConfig();
    String telefono = _normalizarTelefonoMx(txt(cfg, 'telefono'));

    if (telefono.isEmpty && context.mounted) {
      final telCtrl = TextEditingController();
      final guardado = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Configurar tu WhatsApp'),
          content: TextField(
            controller: telCtrl,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Tu celular a 10 dígitos (Ej. 4111234567)',
              helperText: 'Se guardará con clave México (+52) para tus reportes',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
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
                telefono = norm;
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: const Text('Guardar y Enviar'),
            ),
          ],
        ),
      );
      if (guardado != true || telefono.isEmpty) return;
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
