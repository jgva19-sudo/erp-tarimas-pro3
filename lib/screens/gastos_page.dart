import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../db/db_helper.dart';
import '../utils/nube_sync.dart';
import '../utils/whatsapp_helper.dart';

class GastosPage extends StatefulWidget {
  const GastosPage({super.key});

  @override
  State<GastosPage> createState() => _GastosPageState();
}

class _GastosPageState extends State<GastosPage> {
  List<Map<String, dynamic>> _gastos = [];
  bool _cargando = true;

  static const List<String> _categoriasGasto = [
    'Luz / Energía Eléctrica (CFE)',
    'Renta de Bodega / Local',
    'Gasolina / Diésel',
    'Mantenimiento / Reparaciones',
    'Nómina / Mano de Obra Indirecta',
    'Otros Gastos Indirectos',
  ];

  @override
  void initState() {
    super.initState();
    _cargarGastos();
  }

  Future<void> _asegurarTablaGastos() async {
    final db = await DBHelper.database;
    await db.execute('''
      CREATE TABLE IF NOT EXISTS gastos_indirectos (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        folio TEXT,
        categoria TEXT,
        concepto TEXT,
        proveedor TEXT,
        fecha TEXT,
        subtotal REAL,
        iva REAL,
        total REAL,
        tiene_factura INTEGER DEFAULT 1
      )
    ''');
  }

  Future<void> _cargarGastos() async {
    await _asegurarTablaGastos();
    final db = await DBHelper.database;
    final data = await db.query('gastos_indirectos', orderBy: 'id DESC');
    if (mounted) {
      setState(() {
        _gastos = data;
        _cargando = false;
      });
    }
  }
  /// Escanea un recibo (CFE, ticket gasolina, nota) y extrae el importe mayor detectado
  Future<Map<String, dynamic>?> _escanearReciboOcr(ImageSource origen) async {
    if (!Platform.isAndroid && !Platform.isIOS) return null;
    try {
      final picker = ImagePicker();
      final foto = await picker.pickImage(source: origen, imageQuality: 85);
      if (foto == null) return null;

      final inputImage = InputImage.fromFilePath(foto.path);
      final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
      final RecognizedText recognized =
          await recognizer.processImage(inputImage);
      await recognizer.close();

      final textoCompleto = recognized.text;
      final regImporte =
          RegExp(r'\$?\s*([0-9]{1,3}(?:,[0-9]{3})*\.[0-9]{2}|[0-9]+\.[0-9]{2})');

      double montoMayor = 0.0;
      for (final m in regImporte.allMatches(textoCompleto)) {
        final limpio = (m.group(1) ?? '').replaceAll(',', '');
        final val = double.tryParse(limpio) ?? 0.0;
        if (val > montoMayor && val < 500000) {
          montoMayor = val;
        }
      }

      String categoriaDetectada = '';
      final upper = textoCompleto.toUpperCase();
      if (upper.contains('CFE') ||
          upper.contains('COMISION FEDERAL') ||
          upper.contains('KWH')) {
        categoriaDetectada = 'Luz / Energía Eléctrica (CFE)';
      } else if (upper.contains('PEMEX') ||
          upper.contains('GASOLINA') ||
          upper.contains('MAGNA') ||
          upper.contains('PREMIUM') ||
          upper.contains('DIESEL') ||
          upper.contains('LITROS')) {
        categoriaDetectada = 'Gasolina / Diésel';
      } else if (upper.contains('RENTA') || upper.contains('ARRENDAMIENTO')) {
        categoriaDetectada = 'Renta de Bodega / Local';
      }

      return {
        'monto': montoMayor,
        'categoria': categoriaDetectada,
        'texto': textoCompleto,
      };
    } catch (_) {
      return null;
    }
  }
  Future<void> _nuevoGasto() async {
    await _asegurarTablaGastos();
    final db = await DBHelper.database;

    String categoriaSel = _categoriasGasto.first;
    final conceptoCtrl = TextEditingController();
    final provCtrl = TextEditingController(text: 'CFE / Suministrador');
    final totalCtrl = TextEditingController();
    final fechaCtrl = TextEditingController(
      text: DateFormat('yyyy-MM-dd').format(DateTime.now()),
    );
    bool conFacturaIva = true;
    bool escaneando = false;

    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateSheet) {
          final totalNum = double.tryParse(totalCtrl.text) ?? 0.0;
          final subNum = conFacturaIva ? (totalNum / 1.16) : totalNum;
          final ivaNum = totalNum - subNum;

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
                  const Text('Registrar Gasto Indirecto',
                      style:
                          TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  if (Platform.isAndroid || Platform.isIOS)
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.camera_alt),
                            label: Text(escaneando
                                ? 'Leyendo...'
                                : 'Escanear Recibo (Cámara)'),
                            onPressed: escaneando
                                ? null
                                : () async {
                                    setStateSheet(() => escaneando = true);
                                    final res = await _escanearReciboOcr(
                                        ImageSource.camera);
                                    setStateSheet(() {
                                      escaneando = false;
                                      if (res != null) {
                                        final m = (res['monto'] as double);
                                        if (m > 0) {
                                          totalCtrl.text = m.toStringAsFixed(2);
                                        }
                                        final catDet =
                                            res['categoria'].toString();
                                        if (catDet.isNotEmpty) {
                                          categoriaSel = catDet;
                                        }
                                      }
                                    });
                                  },
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          icon: const Icon(Icons.photo_library,
                              color: Color(0xFF1B5E20)),
                          tooltip: 'Leer foto de Galería',
                          onPressed: escaneando
                              ? null
                              : () async {
                                  setStateSheet(() => escaneando = true);
                                  final res = await _escanearReciboOcr(
                                      ImageSource.gallery);
                                  setStateSheet(() {
                                    escaneando = false;
                                    if (res != null) {
                                      final m = (res['monto'] as double);
                                      if (m > 0) {
                                        totalCtrl.text = m.toStringAsFixed(2);
                                      }
                                      final catDet =
                                          res['categoria'].toString();
                                      if (catDet.isNotEmpty) {
                                        categoriaSel = catDet;
                                      }
                                    }
                                  });
                                },
                        ),
                      ],
                    ),
                  DropdownButtonFormField<String>(
                    value: categoriaSel,
                    isExpanded: true,
                    decoration:
                        const InputDecoration(labelText: 'Categoría de Gasto'),
                    items: _categoriasGasto.map((c) {
                      return DropdownMenuItem<String>(value: c, child: Text(c));
                    }).toList(),
                    onChanged: (v) {
                      if (v == null) return;
                      setStateSheet(() {
                        categoriaSel = v;
                        if (v.contains('CFE')) {
                          provCtrl.text = 'CFE';
                        } else if (v.contains('Gasolina')) {
                          provCtrl.text = 'Gasolinera';
                        } else if (v.contains('Renta')) {
                          provCtrl.text = 'Arrendador Bodega';
                        }
                      });
                    },
                  ),
                  TextField(
                    controller: conceptoCtrl,
                    decoration: const InputDecoration(
                        labelText:
                            'Concepto / Periodo (ej. Recibo Luz Nov-Dic)'),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: provCtrl,
                          decoration:
                              const InputDecoration(labelText: 'Proveedor'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: fechaCtrl,
                          decoration: const InputDecoration(
                              labelText: 'Fecha (AAAA-MM-DD)'),
                        ),
                      ),
                    ],
                  ),
                  TextField(
                    controller: totalCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1B5E20)),
                    decoration: const InputDecoration(
                        labelText: 'Importe Total Pagado (\$) *'),
                    onChanged: (_) => setStateSheet(() {}),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Desglosar IVA 16% (Con Factura)'),
                    value: conFacturaIva,
                    onChanged: (v) => setStateSheet(() => conFacturaIva = v),
                  ),
                  Text(
                    'Subtotal: \$${subNum.toStringAsFixed(2)} | IVA Acreditable: \$${ivaNum.toStringAsFixed(2)}',
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.save),
                      label: const Text('Guardar Gasto Indirecto'),
                      onPressed: () async {
                        if (totalNum <= 0) return;
                        final folio =
                            'GI-${DateFormat('yyMMddHHmm').format(DateTime.now())}';
                        final descFinal = conceptoCtrl.text.trim().isEmpty
                            ? categoriaSel
                            : conceptoCtrl.text.trim();

                        await db.insert('gastos_indirectos', {
                          'folio': folio,
                          'categoria': categoriaSel,
                          'concepto': descFinal,
                          'proveedor': provCtrl.text.trim(),
                          'fecha': fechaCtrl.text.trim(),
                          'subtotal': subNum,
                          'iva': ivaNum,
                          'total': totalNum,
                          'tiene_factura': conFacturaIva ? 1 : 0,
                        });

                        await NubeSync.sincronizarAhora();
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _cargarGastos();

                        if (mounted) {
                          await WhatsAppHelper.enviarReporte(
                            context,
                            '🧾 *GASTO INDIRECTO REGISTRADO*\n'
                            'Folio: *#$folio*\n'
                            'Categoría: $categoriaSel\n'
                            'Concepto: $descFinal\n'
                            'Fecha: ${fechaCtrl.text.trim()}\n'
                            'Total: *\$${totalNum.toStringAsFixed(2)}*',
                          );
                        }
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
  @override
  Widget build(BuildContext context) {
    double totalAcumulado = 0;
    for (final g in _gastos) {
      totalAcumulado += numVal(g, 'total');
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Gastos Indirectos'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _nuevoGasto,
        icon: const Icon(Icons.receipt_long),
        label: const Text('Nuevo Gasto'),
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Card(
                  color: Colors.orange.shade50,
                  margin: const EdgeInsets.all(12),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('TOTAL GASTOS INDIRECTOS:',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 13)),
                        Text(
                          '\$${totalAcumulado.toStringAsFixed(2)}',
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Colors.orange.shade900),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: _gastos.isEmpty
                      ? const Center(
                          child: Text(
                              'No hay gastos indirectos (Luz, Renta, Gasolina) registrados.'))
                      : ListView.builder(
                          padding: const EdgeInsets.only(bottom: 80),
                          itemCount: _gastos.length,
                          itemBuilder: (ctx, i) {
                            final g = _gastos[i];
                            return Card(
                              margin: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 5),
                              child: ListTile(
                                leading: const CircleAvatar(
                                  backgroundColor: Color(0xFFFFF3E0),
                                  child: Icon(Icons.receipt,
                                      color: Colors.deepOrange),
                                ),
                                title: Text(
                                  '${txt(g, 'categoria')} — \$${numVal(g, 'total').toStringAsFixed(2)}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13.5),
                                ),
                                subtitle: Text(
                                  '${txt(g, 'concepto')} | ${txt(g, 'fecha')} | ${txt(g, 'proveedor')}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete_outline,
                                      color: Colors.red),
                                  onPressed: () async {
                                    final db = await DBHelper.database;
                                    await db.delete('gastos_indirectos',
                                        where: 'id = ?', whereArgs: [g['id']]);
                                    await NubeSync.sincronizarAhora();
                                    _cargarGastos();
                                  },
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}
