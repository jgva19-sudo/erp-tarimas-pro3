import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../db/db_helper.dart';
import '../utils/calculos_madera.dart';
import '../utils/generador_pdf.dart';
import '../utils/nube_sync.dart';
import '../utils/whatsapp_helper.dart';
import 'catalogos_page.dart';

class ComprasPage extends StatefulWidget {
  const ComprasPage({super.key});

  @override
  State<ComprasPage> createState() => _ComprasPageState();
}

class _ComprasPageState extends State<ComprasPage> {
  List<Map<String, dynamic>> _compras = [];
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    _cargarCompras();
  }

  Future<void> _cargarCompras() async {
    final db = await DBHelper.database;
    final data = await db.rawQuery('''
      SELECT c.*, p.nombre as proveedor_nombre, p.contacto as proveedor_contacto
      FROM compras c
      LEFT JOIN proveedores p ON c.proveedor_id = p.id
      ORDER BY c.id DESC
    ''');
    if (mounted) {
      setState(() {
        _compras = data;
        _cargando = false;
      });
    }
  }

  String _extraerEstatusLimpio(String rawEstatus) {
    if (rawEstatus.contains('||')) {
      return rawEstatus.split('||').first;
    }
    return rawEstatus;
  }

  String _extraerDirigidoA(Map<String, dynamic> compra) {
    final rawEstatus = txt(compra, 'estatus');
    if (rawEstatus.contains('||')) {
      return rawEstatus.split('||').last;
    }
    return txt(compra, 'proveedor_contacto');
  }

  /// ESCÁNER OCR DE REMISIONES CON CÁMARA O GALERÍA
  Future<void> _escanearRemisionOcr(
    BuildContext ctx,
    TextEditingController cantCtrl,
    TextEditingController costoCtrl,
  ) async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      ScaffoldMessenger.of(ctx).showSnackBar(
        const SnackBar(
            content: Text(
                'El escáner OCR con cámara funciona desde la app del celular Android.')),
      );
      return;
    }

    final picker = ImagePicker();
    final fuente = await showDialog<ImageSource>(
      context: ctx,
      builder: (dCtx) => AlertDialog(
        title: const Text('Escanear Remisión / Nota'),
        content: const Text('¿De dónde deseas tomar la foto de la nota?'),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.photo_library),
            label: const Text('Galería'),
            onPressed: () => Navigator.pop(dCtx, ImageSource.gallery),
          ),
          ElevatedButton.icon(
            icon: const Icon(Icons.camera_alt),
            label: const Text('Cámara'),
            onPressed: () => Navigator.pop(dCtx, ImageSource.camera),
          ),
        ],
      ),
    );

    if (fuente == null) return;
    final foto = await picker.pickImage(source: fuente, imageQuality: 85);
    if (foto == null) return;

    final inputImage = InputImage.fromFilePath(foto.path);
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final recognized = await recognizer.processImage(inputImage);
      final textoLeido = recognized.text;

      // Extraer números detectados para sugerir cantidad y costo
      final nums = RegExp(r'\d+(?:\.\d+)?')
          .allMatches(textoLeido)
          .map((m) => double.tryParse(m.group(0) ?? '') ?? 0)
          .where((v) => v > 0)
          .toList();

      if (!ctx.mounted) return;
      await showDialog(
        context: ctx,
        builder: (rCtx) => AlertDialog(
          title: const Text('Texto Detectado en Remisión'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  color: Colors.grey.shade100,
                  child: Text(
                    textoLeido.isEmpty
                        ? 'No se detectó texto claro.'
                        : textoLeido,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                if (nums.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Text('Números detectados (toca para aplicar):',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  Wrap(
                    spacing: 6,
                    children: nums.take(8).map((n) {
                      return ActionChip(
                        label: Text('Cant: $n'),
                        onPressed: () {
                          cantCtrl.text = n.toString();
                          Navigator.pop(rCtx);
                        },
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(rCtx),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      );
    } finally {
      await recognizer.close();
    }
  }

  /// PEDIDO RÁPIDO DE FALTANTES EN ROJO
  Future<void> _pedirFaltantesRapido() async {
    final db = await DBHelper.database;
    final sinStock = await db.query(
      'materia_prima',
      where: 'COALESCE(stock, 0) <= 5',
      orderBy: 'codigo ASC',
    );

    if (sinStock.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('¡Todo el almacén tiene existencias suficientes!'),
          backgroundColor: Color(0xFF1B5E20),
        ),
      );
      return;
    }

    final listaTxt = sinStock
        .map((m) =>
            '• [${txt(m, 'codigo')}] ${txt(m, 'nombre')} (Actual: ${numVal(m, 'stock')} ${txt(m, 'unidad')})')
        .join('\n');

    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Materiales Agotados / Bajos'),
        content: SingleChildScrollView(
          child: Text(
              'Los siguientes materiales están agotados o por terminarse:\n\n$listaTxt'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cerrar')),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1B5E20),
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.send),
            label: const Text('Pedir por WhatsApp'),
            onPressed: () async {
              Navigator.pop(ctx);
              await WhatsAppHelper.enviarReporte(
                context,
                '🪵 *SOLICITUD DE COTIZACIÓN / PEDIDO MATERIA PRIMA*\n'
                'Empresa: SOLUCIONES INTEGRALES E INNOVACIONES\n\n'
                '*Materiales requeridos:*\n$listaTxt',
              );
            },
          ),
        ],
      ),
    );
  }
  Future<void> _nuevaOrdenCompra() async {
    final db = await DBHelper.database;
    final proveedores = await db.query('proveedores', orderBy: 'nombre ASC');
    final materias = await db.query('materia_prima', orderBy: 'codigo ASC');

    if (proveedores.isEmpty || materias.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text(
                'Registra al menos 1 proveedor en Catálogos y 1 materia prima primero.')),
      );
      return;
    }

    int provId = proveedores.first['id'] as int;
    final dirigidoACtrl = TextEditingController(
      text: txt(proveedores.first, 'contacto'),
    );
    int mpId = materias.first['id'] as int;
    final cantCtrl = TextEditingController(text: '1');
    final costoPtCtrl = TextEditingController(
      text: numVal(materias.first, 'costo_pie_tablar').toString(),
    );
    List<Map<String, dynamic>> carrito = [];

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateSheet) {
          double totalConIva = 0;
          for (final it in carrito) {
            totalConIva += numVal(it, 'subtotal');
          }
          final imp = CalculosMadera.desglosarIvaIncluido(totalConIva);

          return Padding(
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
                      const Expanded(
                        child: Text(
                          'Nueva Orden de Compra (c/IVA)',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.document_scanner,
                            size: 16, color: Color(0xFF1B5E20)),
                        label: const Text('Escanear OCR',
                            style: TextStyle(fontSize: 11.5)),
                        onPressed: () =>
                            _escanearRemisionOcr(ctx, cantCtrl, costoPtCtrl),
                      ),
                    ],
                  ),
                  DropdownButtonFormField<int>(
                    value: provId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Proveedor'),
                    items: proveedores.map((p) {
                      return DropdownMenuItem<int>(
                        value: p['id'] as int,
                        child:
                            Text('${txt(p, 'codigo')} - ${txt(p, 'nombre')}'),
                      );
                    }).toList(),
                    onChanged: (v) {
                      final provSel =
                          proveedores.firstWhere((e) => e['id'] == v);
                      setStateSheet(() {
                        provId = v!;
                        dirigidoACtrl.text = txt(provSel, 'contacto');
                      });
                    },
                  ),
                  TextField(
                    controller: dirigidoACtrl,
                    decoration: const InputDecoration(
                      labelText: 'Dirigido a (Nombre / Puesto)',
                      helperText: 'Ej. Sr. Roberto Gómez - Ventas Aserradero',
                    ),
                  ),
                  DropdownButtonFormField<int>(
                    value: mpId,
                    isExpanded: true,
                    decoration:
                        const InputDecoration(labelText: 'Materia Prima'),
                    items: materias.map((m) {
                      final stk = numVal(m, 'stock');
                      final hay = stk > 5;
                      return DropdownMenuItem<int>(
                        value: m['id'] as int,
                        child: Row(
                          children: [
                            Icon(
                              hay ? Icons.check_circle : Icons.warning,
                              color: hay ? Colors.green : Colors.red,
                              size: 15,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                '${txt(m, 'codigo')} - ${txt(m, 'nombre')} (Stock: $stk)',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                    onChanged: (v) {
                      final sel = materias.firstWhere((e) => e['id'] == v);
                      setStateSheet(() {
                        mpId = v!;
                        costoPtCtrl.text =
                            numVal(sel, 'costo_pie_tablar').toString();
                      });
                    },
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: cantCtrl,
                          decoration: const InputDecoration(
                              labelText: 'Cant. (ej: 50 o 10 1/2)'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: costoPtCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: const InputDecoration(
                              labelText: 'Costo c/IVA PT / Caja (\$)'),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_circle,
                            color: Color(0xFF1B5E20), size: 32),
                        onPressed: () {
                          final mp =
                              materias.firstWhere((e) => e['id'] == mpId);
                          final cant =
                              CalculosMadera.parsearFraccion(cantCtrl.text);
                          final cPt =
                              double.tryParse(costoPtCtrl.text) ?? 0.0;
                          if (cant <= 0) return;

                          final esMadera = txt(mp, 'categoria') == 'Madera';
                          final ptOPzas = numVal(mp, 'pies_tablares_unidad');
                          final cUnit = esMadera
                              ? (ptOPzas * cPt)
                              : (ptOPzas > 0 ? (cPt / ptOPzas) : cPt);
                          final sub = cant * cUnit;

                          setStateSheet(() {
                            carrito.add({
                              'materia_prima_id': mp['id'],
                              'mp_codigo': txt(mp, 'codigo'),
                              'mp_nombre': txt(mp, 'nombre'),
                              'cantidad': cant,
                              'costo_pie_tablar': cPt,
                              'costo_unitario': cUnit,
                              'subtotal': sub,
                            });
                          });
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...carrito.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final it = entry.value;
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                          '${numVal(it, 'cantidad')}x ${txt(it, 'mp_codigo')} ${txt(it, 'mp_nombre')}'),
                      subtitle: Text(
                          'C. Unit c/IVA: \$${numVal(it, 'costo_unitario').toStringAsFixed(2)} | Sub: \$${numVal(it, 'subtotal').toStringAsFixed(2)}'),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete,
                            color: Colors.red, size: 18),
                        onPressed: () =>
                            setStateSheet(() => carrito.removeAt(idx)),
                      ),
                    );
                  }),
                  const Divider(),
                  Text('Subtotal s/IVA: \$${imp['subtotal']!.toStringAsFixed(2)}'),
                  Text('IVA (16%): \$${imp['iva']!.toStringAsFixed(2)}'),
                  Text(
                    'TOTAL C/IVA: \$${imp['total']!.toStringAsFixed(2)}',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1B5E20),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: carrito.isEmpty
                          ? null
                          : () async {
                              final folio = await DBHelper.generarFolioDiario(
                                  'compras');
final fecha = DateFormat('yyyy-MM-dd')
.format(DateTime.now());
final dirTxt = dirigidoACtrl.text.trim();
final estatusGuardar = dirTxt.isNotEmpty
? 'PENDIENTE||$dirTxt'
: 'PENDIENTE';
final compraId = await db.insert('compras', {
'folio': folio,
'proveedor_id': provId,
'fecha': fecha,
'estatus': estatusGuardar,
'subtotal': imp['subtotal'],
'iva': imp['iva'],
'total': imp['total'],
});
final lineas = [];
for (final it in carrito) {
await db.insert('compra_items', {
'compra_id': compraId,
'materia_prima_id': it['materia_prima_id'],
'cantidad': it['cantidad'],
'costo_pie_tablar': it['costo_pie_tablar'],
'costo_unitario': it['costo_unitario'],
'subtotal': it['subtotal'],
});
lineas.add(
'• ${numVal(it, 'cantidad')}x ${txt(it, 'mp_codigo')} ${txt(it, 'mp_nombre')}');
}
await NubeSync.sincronizarAhora();
if (ctx.mounted) Navigator.pop(ctx);
_cargarCompras();
if (mounted) {
final provSel = proveedores
.firstWhere((e) => e['id'] == provId);
await WhatsAppHelper.enviarReporte(
context,
'🛒 ORDEN DE COMPRA #$folio\n'
'Proveedor: ${txt(provSel, 'nombre')}\n'
'Total c/IVA: \$${imp['total']!.toStringAsFixed(2)}\n\n'
'Materiales solicitados:\n${lineas.join('\n')}',
);
}
},
child: const Text('Generar Orden de Compra'),
),
),
],
),
),
);
},
),
);
}
    Future<void> _recibirYCorregirCompra(Map<String, dynamic> compra) async {
    final db = await DBHelper.database;
    final items = await db.rawQuery('''
      SELECT ci.*, mp.codigo as mp_codigo, mp.nombre as mp_nombre
      FROM compra_items ci
      LEFT JOIN materia_prima mp ON ci.materia_prima_id = mp.id
      WHERE ci.compra_id = ?
    ''', [compra['id']]);
    final materias = await db.query('materia_prima', orderBy: 'codigo ASC');
    if (materias.isEmpty) return;

    final yaEstabaRecibida =
        _extraerEstatusLimpio(txt(compra, 'estatus')).startsWith('RECIBIDA');
    final cantRecibidaCtrls = items
        .map((it) => TextEditingController(
            text: numVal(it, 'cantidad').toString()))
        .toList();

    int mpExtraId = materias.first['id'] as int;
    final cantExtraCtrl = TextEditingController(text: '1');
    final costoExtraCtrl = TextEditingController(
        text: numVal(materias.first, 'costo_pie_tablar').toString());
    final List<Map<String, dynamic>> adicionales = [];

    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateSheet) {
          return Padding(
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
                  Text(
                    yaEstabaRecibida
                        ? 'Corregir Ingreso #${txt(compra, 'folio')}'
                        : 'Recibir Mercancía #${txt(compra, 'folio')}',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const Divider(),
                  ...List.generate(items.length, (i) {
                    final it = items[i];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: Text(
                                '${txt(it, 'mp_codigo')} - ${txt(it, 'mp_nombre')}'),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: cantRecibidaCtrls[i],
                              decoration: const InputDecoration(
                                labelText: 'Recibido',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  const Divider(),
                  const Text('Agregar material extra recibido (opcional):',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  DropdownButtonFormField<int>(
                    value: mpExtraId,
                    isExpanded: true,
                    items: materias
                        .map((m) => DropdownMenuItem<int>(
                              value: m['id'] as int,
                              child: Text(
                                  '${txt(m, 'codigo')} - ${txt(m, 'nombre')}'),
                            ))
                        .toList(),
                    onChanged: (v) {
                      final sel = materias.firstWhere((e) => e['id'] == v);
                      setStateSheet(() {
                        mpExtraId = v!;
                        costoExtraCtrl.text =
                            numVal(sel, 'costo_pie_tablar').toString();
                      });
                    },
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: cantExtraCtrl,
                          decoration:
                              const InputDecoration(labelText: 'Cant. Extra'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: costoExtraCtrl,
                          decoration: const InputDecoration(
                              labelText: 'Costo c/IVA PT'),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_circle,
                            color: Color(0xFF1B5E20), size: 30),
                        onPressed: () {
                          final mp = materias
                              .firstWhere((e) => e['id'] == mpExtraId);
                          final cant = CalculosMadera.parsearFraccion(
                              cantExtraCtrl.text);
                          final cPt =
                              double.tryParse(costoExtraCtrl.text) ?? 0.0;
                          if (cant <= 0) return;

                          final esMadera = txt(mp, 'categoria') == 'Madera';
                          final ptOPzas = numVal(mp, 'pies_tablares_unidad');
                          final cUnit = esMadera
                              ? (ptOPzas * cPt)
                              : (ptOPzas > 0 ? (cPt / ptOPzas) : cPt);

                          setStateSheet(() {
                            adicionales.add({
                              'materia_prima_id': mp['id'],
                              'mp_codigo': txt(mp, 'codigo'),
                              'mp_nombre': txt(mp, 'nombre'),
                              'cantidad': cant,
                              'costo_pie_tablar': cPt,
                              'costo_unitario': cUnit,
                              'subtotal': cant * cUnit,
                            });
                          });
                        },
                      ),
                    ],
                  ),
                  ...adicionales.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final ad = entry.value;
                    return ListTile(
                      dense: true,
                      title: Text(
                          '+ ${numVal(ad, 'cantidad')}x ${txt(ad, 'mp_codigo')} ${txt(ad, 'mp_nombre')}'),
                      subtitle: Text(
                          'Costo extra c/IVA: \$${numVal(ad, 'subtotal').toStringAsFixed(2)}'),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete,
                            color: Colors.red, size: 18),
                        onPressed: () =>
                            setStateSheet(() => adicionales.removeAt(idx)),
                      ),
                    );
                  }),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.check_circle),
                      label: Text(yaEstabaRecibida
                          ? 'Guardar Corrección y Ajustar Inventario'
                          : 'Confirmar Ingreso y Desglosar Total'),
                      onPressed: () async {
                        bool huboExtra = adicionales.isNotEmpty;
                        double nuevoTotalConIva = 0.0;

                        if (yaEstabaRecibida) {
                          for (final it in items) {
                            final cantAnterior = numVal(it, 'cantidad');
                            await db.rawUpdate(
                              'UPDATE materia_prima SET stock = MAX(0, COALESCE(stock, 0) - ?) WHERE id = ?',
                              [cantAnterior, it['materia_prima_id']],
                            );
                          }
                        }

                        for (int i = 0; i < items.length; i++) {
                          final it = items[i];
                          final cantPedida = numVal(it, 'cantidad');
                          final cantRecibida = CalculosMadera.parsearFraccion(
                              cantRecibidaCtrls[i].text);
                          if (cantRecibida != cantPedida) huboExtra = true;

                          final cUnit = numVal(it, 'costo_unitario');
                          final nuevoSubItem = cantRecibida * cUnit;
                          nuevoTotalConIva += nuevoSubItem;

                          if (cantRecibida <= 0) {
                            await db.delete('compra_items',
                                where: 'id = ?', whereArgs: [it['id']]);
                          } else {
                            await db.update(
                              'compra_items',
                              {
                                'cantidad': cantRecibida,
                                'subtotal': nuevoSubItem,
                              },
                              where: 'id = ?',
                              whereArgs: [it['id']],
                            );

                            await db.rawUpdate(
                              'UPDATE materia_prima SET stock = COALESCE(stock, 0) + ?, costo_pie_tablar = ?, costo_unitario = ? WHERE id = ?',
                              [
                                cantRecibida,
                                numVal(it, 'costo_pie_tablar'),
cUnit,
it['materia_prima_id'],
],
);
}
}
for (final ad in adicionales) {
final subAd = numVal(ad, 'subtotal');
final cantAd = numVal(ad, 'cantidad');
nuevoTotalConIva += subAd;
await db.insert('compra_items', {
'compra_id': compra['id'],
'materia_prima_id': ad['materia_prima_id'],
'cantidad': cantAd,
'costo_pie_tablar': numVal(ad, 'costo_pie_tablar'),
'costo_unitario': numVal(ad, 'costo_unitario'),
'subtotal': subAd,
});
await db.rawUpdate(
'UPDATE materia_prima SET stock = COALESCE(stock, 0) + ? WHERE id = ?',
[cantAd, ad['materia_prima_id']],
);
}
final impFinal = CalculosMadera.desglosarIvaIncluido(
nuevoTotalConIva);
final dirigidoPrevio = _extraerDirigidoA(compra);
final baseEst = yaEstabaRecibida
? 'RECIBIDA (CORREGIDA)'
: (huboExtra ? 'RECIBIDA (+EXTRA)' : 'RECIBIDA');
final nuevoEstatus = dirigidoPrevio.isNotEmpty
? '$baseEst||$dirigidoPrevio'
: baseEst;
await db.update(
'compras',
{
'estatus': nuevoEstatus,
'subtotal': impFinal['subtotal'],
'iva': impFinal['iva'],
'total': impFinal['total'],
},
where: 'id = ?',
whereArgs: [compra['id']],
);
await NubeSync.sincronizarAhora();
if (ctx.mounted) Navigator.pop(ctx);
_cargarCompras();
},
),
),
],
),
),
);
},
),
);
}
    Future<void> _procesarPdfCompra(
    Map<String, dynamic> compra, {
    required bool compartirDirecto,
  }) async {
    final db = await DBHelper.database;
    final items = await db.rawQuery('''
      SELECT ci.*, mp.codigo as mp_codigo, mp.nombre as mp_nombre
      FROM compra_items ci
      LEFT JOIN materia_prima mp ON ci.materia_prima_id = mp.id
      WHERE ci.compra_id = ?
    ''', [compra['id']]);

    final copiaCompra = Map<String, dynamic>.from(compra);
    copiaCompra['estatus'] = _extraerEstatusLimpio(txt(compra, 'estatus'));
    copiaCompra['dirigido_a'] = _extraerDirigidoA(compra);

    await GeneradorPdf.imprimirOrdenCompra(
      copiaCompra,
      items,
      compartirDirecto: compartirDirecto,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Compras Materia Prima'),
        actions: [
          IconButton(
            icon: const Icon(Icons.warning_amber_rounded),
            tooltip: 'Pedir Faltantes en Rojo',
            onPressed: _pedirFaltantesRapido,
          ),
          IconButton(
            icon: const Icon(Icons.contacts),
            tooltip: 'Catálogo Proveedores y Clientes',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const CatalogosPage(tabInicial: 1),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _nuevaOrdenCompra,
        icon: const Icon(Icons.add_shopping_cart),
        label: const Text('Orden Compra'),
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _compras.isEmpty
              ? const Center(
                  child: Text('No hay órdenes de compra registradas.'))
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 80),
                  itemCount: _compras.length,
                  itemBuilder: (ctx, i) {
                    final c = _compras[i];
                    final estLimpio =
                        _extraerEstatusLimpio(txt(c, 'estatus'));
                    final recibida = estLimpio.startsWith('RECIBIDA');
                    return Card(
                      margin: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Orden #${txt(c, 'folio')} - ${txt(c, 'proveedor_nombre', def: 'Proveedor')}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            Text(
                              'Fecha: ${txt(c, 'fecha')} | Total c/IVA: \$${numVal(c, 'total').toStringAsFixed(2)} | $estLimpio',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: recibida
                                    ? const Color(0xFF1B5E20)
                                    : Colors.orange.shade900,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () =>
                                        _recibirYCorregirCompra(c),
                                    child: Text(
                                      recibida ? 'Corregir' : 'Recibir',
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () => _procesarPdfCompra(c,
                                        compartirDirecto: false),
                                    child: const Text('Ver PDF',
                                        style: TextStyle(fontSize: 11)),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: ElevatedButton(
                                    onPressed: () => _procesarPdfCompra(c,
                                        compartirDirecto: true),
                                    child: const Text('Enviar',
                                        style: TextStyle(fontSize: 11)),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
