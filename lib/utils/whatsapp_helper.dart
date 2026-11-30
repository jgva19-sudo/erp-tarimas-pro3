import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../db/db_helper.dart';

class WhatsAppHelper {
  static Future<void> enviarReporte(
    BuildContext context,
    String mensaje,
  ) async {
    final db = await DBHelper.database;
    final cfg = await DBHelper.obtenerConfig();
    String telefono = txt(cfg, 'telefono').replaceAll(RegExp(r'[^0-9]'), '');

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
              labelText: 'Tu número con lada (Ej. 524111234567)',
              helperText: 'Se guardará para tus reportes automáticos',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () async {
                final limpio =
                    telCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
                if (limpio.length < 10) return;
                await db.update(
                  'config',
                  {'telefono': limpio},
                  where: 'id = 1',
                );
                telefono = limpio;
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
    final urlApp = Uri.parse('whatsapp://send?phone=$telefono&text=$textoCodificado');
    final urlWeb = Uri.parse('https://wa.me');

    if (await canLaunchUrl(urlApp)) {
      await launchUrl(urlApp, mode: LaunchMode.externalApplication);
    } else {
      await launchUrl(urlWeb, mode: LaunchMode.externalApplication);
    }
  }
}
