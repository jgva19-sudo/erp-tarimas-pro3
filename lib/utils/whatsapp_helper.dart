import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
        title: const Text('Mi Número Principal WhatsApp'),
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
  static Future<void> _abrirWhatsAppConNumero(
      BuildContext context, String telefonoNormalizado, String mensaje) async {
    // Copia el mensaje al portapapeles por seguridad
    await Clipboard.setData(ClipboardData(text: mensaje));
    final textoCodificado = Uri.encodeComponent(mensaje);

    final List<Uri> enlaces = [
      Uri.parse('whatsapp://send?phone=$telefonoNormalizado&text=$textoCodificado'),
      Uri.parse('https://wa.me'),
      Uri.parse('https://whatsapp.com'),
    ];

    bool abierto = false;
    for (final uri in enlaces) {
      try {
        abierto = await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (abierto) break;
      } catch (_) {}
    }

    if (!abierto) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Selecciona WhatsApp en el menú para enviar tu mensaje.'),
          ),
        );
      }
      await Share.share(mensaje);
    }
  }

  static Future<void> enviarReporte(
    BuildContext context,
    String mensaje,
  ) async {
    final db = await DBHelper.database;
    final cfg = await DBHelper.obtenerConfig();
    String miTel = _normalizarTelefonoMx(txt(cfg, 'telefono'));

    final clientes = await db.query('clientes', orderBy: 'nombre ASC');
    final proveedores = await db.query('proveedores', orderBy: 'nombre ASC');

    final List<Map<String, String>> contactos = [];
    if (miTel.isNotEmpty) {
      contactos.add({
        'tipo': 'MI NÚMERO',
        'nombre': 'Mi WhatsApp Principal',
        'telefono': miTel,
      });
    }

    for (final c in clientes) {
      final t = _normalizarTelefonoMx(txt(c, 'telefono'));
      if (t.length >= 10) {
        contactos.add({
          'tipo': 'CLIENTE',
          'nombre': txt(c, 'nombre'),
          'telefono': t,
        });
      }
    }

    for (final p in proveedores) {
      final t = _normalizarTelefonoMx(txt(p, 'telefono'));
      if (t.length >= 10) {
        contactos.add({
          'tipo': 'PROVEEDOR',
          'nombre': txt(p, 'nombre'),
          'telefono': t,
        });
      }
    }

    if (!context.mounted) return;
    final otroTelCtrl = TextEditingController();

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Enviar por WhatsApp a:',
                      style:
                          TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  TextButton.icon(
                    icon: const Icon(Icons.edit, size: 18),
                    label: Text(miTel.isEmpty ? 'Mi Número' : 'Cambiar Mi Tel'),
                    onPressed: () async {
                      final nuevo = await configurarNumero(ctx);
                      if (nuevo != null && ctx.mounted) {
                        Navigator.pop(ctx);
                        if (context.mounted) {
                          await _abrirWhatsAppConNumero(context, nuevo, mensaje);
                        }
                      }
                    },
                  ),
                ],
              ),
              const Divider(),
              if (contactos.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'Aún no hay teléfonos guardados en tu agenda. Escribe un número abajo o guarda el tuyo arriba:',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 220),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: contactos.length,
                    itemBuilder: (_, i) {
                      final ct = contactos[i];
                      final esCliente = ct['tipo'] == 'CLIENTE';
                      final esMio = ct['tipo'] == 'MI NÚMERO';
                      return ListTile(
                        dense: true,
                        leading: Icon(
                          esMio
                              ? Icons.star
                              : (esCliente
                                  ? Icons.business
                                  : Icons.local_shipping),
                          color: const Color(0xFF1B5E20),
                        ),
                        title: Text(ct['nombre'] ?? '',
                            style:
                                const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text('${ct['tipo']} • +${ct['telefono']}'),
                        trailing: const Icon(Icons.send,
                            color: Color(0xFF1B5E20), size: 20),
                        onTap: () async {
                          Navigator.pop(ctx);
                          if (context.mounted) {
                            await _abrirWhatsAppConNumero(
                                context, ct['telefono']!, mensaje);
                          }
                        },
                      );
                    },
                  ),
                ),
              const Divider(),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: otroTelCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                        labelText: 'Otro número (10 dígitos)',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.send, size: 18),
                    label: const Text('Enviar'),
                    onPressed: () async {
                      final norm = _normalizarTelefonoMx(otroTelCtrl.text);
                      if (norm.length < 10) return;
                      Navigator.pop(ctx);
                      if (context.mounted) {
                        await _abrirWhatsAppConNumero(context, norm, mensaje);
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.share, size: 18),
                  label: const Text('Elegir Chat / Grupo directo en WhatsApp'),
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await Share.share(mensaje);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
