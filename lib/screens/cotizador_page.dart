import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../db/db_helper.dart';
import '../utils/calculos_madera.dart';
import '../utils/generador_pdf.dart';

class CotizadorPage extends StatefulWidget {
  const CotizadorPage({super.key});

  @override
  State<CotizadorPage> createState() => _CotizadorPageState();
}

class _CotizadorPageState extends State<CotizadorPage> {
  List<Map<String, dynamic>> _cotizaciones = [];
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    _cargarCotizaciones();
  }

  Future<void> _cargarCotizaciones() async {
    final db = await DBHelper.database;
    final data = await db.query('cotizaciones', orderBy: 'id DESC');
    setState(() {
      _cotizaciones = data;
      _cargando = false;
    });
  }

  Future<void> _nuevaCotizacion() async {
    final db = await DBHelper.database;
    final modelos = await db.query('modelos', orderBy: 'nombre ASC');

    if (modelos.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Primero crea al menos un modelo en la pestaña Modelos.')),
      );
      return;
    }

    int modeloId = modelos.first['id'] as int;
    final clienteCtrl = TextEditingController();
    final proyectoCtrl = TextEditingController(text: txt(modelos.first, 'nombre'));
    final precioCtrl = TextEditingController(
      text: numVal(modelos.first, 'precio_sugerido') > 0
          ? numVal(modelos.first, 'precio_sugerido').toStringAsFixed(2)
          : (numVal(modelos.first, 'costo_total') * 1.30).toStringAsFixed(2),
    );

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDlg) {
          final modActual = modelos.firstWhere((e) => e['id'] == modeloId);
          final costoMat = numVal(modActual, 'costo_total');
          final precioSinIva = double.tryParse(precioCtrl.text) ?? 0.0;
          final imp = CalculosMadera.calcularImpuestos(precioSinIva);
          final utilidad = precioSinIva - costoMat;

          return AlertDialog(
            title: const Text('Nueva Cotización'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: clienteCtrl,
                    decoration: const InputDecoration(labelText: 'Cliente / Prospecto'),
                  ),
                  DropdownButtonFormField<int>(
                    value: modeloId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Modelo Base'),
                    items: modelos.map((m) {
                      return DropdownMenuItem<int>(
                        value: m['id'] as int,
                        child: Text('${txt(m, 'codigo')} - ${txt(m, 'nombre')}'),
                      );
                    }).toList(),
                    onChanged: (v) {
                      final sel = modelos.firstWhere((e) => e['id'] == v);
                      final sugerido = numVal(sel, 'precio_sugerido') > 0
                          ? numVal(sel, 'precio_sugerido')
                          : (numVal(sel, 'costo_total') * 1.30);
                      setStateDlg(() {
                        modeloId = v!;
                        proyectoCtrl.text = txt(sel, 'nombre');
                        precioCtrl.text = sugerido.toStringAsFixed(2);
                      });
                    },
                  ),
                  TextField(
                    controller: proyectoCtrl,
                    decoration: const InputDecoration(labelText: 'Nombre del Proyecto'),
                  ),
                  const SizedBox(height: 8),
                  Text('Costo de materiales del modelo: \$${costoMat.toStringAsFixed(2)}',
                      style: const TextStyle(fontSize: 13, color: Colors.grey)),
                  TextField(
                    controller: precioCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Precio Unitario sin IVA (\$)'),
                    onChanged: (_) => setStateDlg(() {}),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(8),
                    color: Colors.green.shade50,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Utilidad bruta: \$${utilidad.toStringAsFixed(2)}'),
                        Text('IVA (16%): \$${imp['iva']!.toStringAsFixed(2)}'),
                        Text('Total con IVA: \$${imp['total']!.toStringAsFixed(2)}',
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
              ElevatedButton(
                onPressed: () async {
                  if (clienteCtrl.text.trim().isEmpty) return;
                  final folio = await DBHelper.generarFolioDiario('cotizaciones');
                  final fecha = DateFormat('yyyy-MM-dd').format(DateTime.now());

                  await db.insert('cotizaciones', {
                    'folio': folio,
                    'cliente_nombre': clienteCtrl.text.trim(),
                    'modelo_id': modeloId,
                    'nombre_proyecto': proyectoCtrl.text.trim(),
                    'tipo_producto': txt(modActual, 'tipo'),
                    'largo_in': numVal(modActual, 'largo_in'),
                    'ancho_in': numVal(modActual, 'ancho_in'),
                    'fecha': fecha,
                    'precio_sin_iva': imp['subtotal'],
                    'iva': imp['iva'],
                    'total_con_iva': imp['total'],
                  });

                  if (ctx.mounted) Navigator.pop(ctx);
                  _cargarCotizaciones();
                },
                child: const Text('Guardar'),
              ),
            ],
          );
        },
      ),
    );
  }
  Future<void> _verPdfCotizacion(Map<String, dynamic> cot) async {
    final db = await DBHelper.database;
    final items = await db.rawQuery('''
      SELECT mi.*, mp.codigo as mp_codigo, mp.nombre as mp_nombre
      FROM modelo_items mi
      LEFT JOIN materia_prima mp ON mi.materia_prima_id = mp.id
      WHERE mi.modelo_id = ?
    ''', [cot['modelo_id']]);

    await GeneradorPdf.imprimirCotizacion(cot, items);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cotizador Técnico')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _nuevaCotizacion,
        icon: const Icon(Icons.add),
        label: const Text('Cotización'),
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _cotizaciones.isEmpty
              ? const Center(child: Text('No hay cotizaciones registradas.'))
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 80),
                  itemCount: _cotizaciones.length,
                  itemBuilder: (ctx, i) {
                    final c = _cotizaciones[i];
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: ListTile(
                        title: Text('Cot. #${txt(c, 'folio')} - ${txt(c, 'cliente_nombre')}',
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(
                          '${txt(c, 'nombre_proyecto')} (${numVal(c, 'largo_in')}" x ${numVal(c, 'ancho_in')}")\nTotal c/IVA: \$${numVal(c, 'total_con_iva').toStringAsFixed(2)} | Fecha: ${txt(c, 'fecha')}',
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.picture_as_pdf, color: Colors.red),
                          tooltip: 'Generar PDF',
                          onPressed: () => _verPdfCotizacion(c),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
