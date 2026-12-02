import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../db/db_helper.dart';
import '../utils/calculos_madera.dart';
import '../utils/generador_pdf.dart';
import '../utils/respaldo_helper.dart';
import '../utils/whatsapp_helper.dart';
import 'catalogos_page.dart';

class VentasPage extends StatefulWidget {
  const VentasPage({super.key});

  @override
  State<VentasPage> createState() => _VentasPageState();
}

class _VentasPageState extends State<VentasPage> {
  List<Map<String, dynamic>> _ventas = [];
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    _cargarVentas();
  }

  Future<void> _cargarVentas() async {
    final db = await DBHelper.database;
    final data = await db.query('ventas', orderBy: 'id DESC');
    setState(() {
      _ventas = data;
      _cargando = false;
    });
  }
  Future<void> _nuevaVenta() async {
    final db = await DBHelper.database;
    final clientes = await db.query('clientes', orderBy: 'nombre ASC');
    final modelos = await db.query('modelos', orderBy: 'codigo ASC');

    int? clienteSelId =
        clientes.isNotEmpty ? (clientes.first['id'] as int) : null;
    final clienteCtrl = TextEditingController(
        text: clientes.isNotEmpty ? txt(clientes.first, 'nombre') : '');
    final rfcCtrl = TextEditingController(
        text: clientes.isNotEmpty ? txt(clientes.first, 'rfc') : '');
    final cpCtrl = TextEditingController(
        text: clientes.isNotEmpty ? txt(clientes.first, 'cp') : '');
    final dirCtrl = TextEditingController(
        text: clientes.isNotEmpty
            ? txt(clientes.first, 'direccion_entrega')
            : '');

    int? modeloId = modelos.isNotEmpty ? (modelos.first['id'] as int) : null;
    final cantCtrl = TextEditingController(text: '10');
    final precioUnitCtrl = TextEditingController(
      text: modelos.isNotEmpty
          ? numVal(modelos.first, 'precio_sugerido').toString()
          : '0',
    );
    List<Map<String, dynamic>> partidas = [];

    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateSheet) {
          double subtotal = 0;
          for (final p in partidas) {
            subtotal += numVal(p, 'subtotal');
          }
          final imp = CalculosMadera.calcularImpuestos(subtotal);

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
                  const Text('Nueva Nota de Venta / Remisión',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  if (clientes.isNotEmpty)
                    DropdownButtonFormField<int>(
                      value: clienteSelId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                          labelText: 'Seleccionar Cliente Registrado'),
                      items: clientes.map((c) {
                        return DropdownMenuItem<int>(
                          value: c['id'] as int,
                          child: Text('${txt(c, 'codigo')} - ${txt(c, 'nombre')}'),
                        );
                      }).toList(),
                      onChanged: (v) {
                        final cli = clientes.firstWhere((e) => e['id'] == v);
                        setStateSheet(() {
                          clienteSelId = v;
                          clienteCtrl.text = txt(cli, 'nombre');
                          rfcCtrl.text = txt(cli, 'rfc');
                          cpCtrl.text = txt(cli, 'cp');
                          dirCtrl.text = txt(cli, 'direccion_entrega');
                        });
                      },
                    ),
                  TextField(
                      controller: clienteCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Cliente / Razón Social')),
                  Row(
                    children: [
                      Expanded(
                          flex: 2,
                          child: TextField(
                              controller: rfcCtrl,
                              decoration:
                                  const InputDecoration(labelText: 'RFC'))),
                      const SizedBox(width: 8),
                      Expanded(
                          child: TextField(
                              controller: cpCtrl,
                              decoration:
                                  const InputDecoration(labelText: 'C.P.'))),
                    ],
                  ),
                  TextField(
                      controller: dirCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Dirección de Entrega')),
                  const Divider(),
                  if (modelos.isNotEmpty) ...[
                    DropdownButtonFormField<int>(
                      value: modeloId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                          labelText: 'Modelo (Producto Terminado)'),
                      items: modelos.map((m) {
                        final disp = numVal(m, 'stock_terminado');
                        return DropdownMenuItem<int>(
                          value: m['id'] as int,
                          child: Text(
                              '${txt(m, 'codigo')} - ${txt(m, 'nombre')} (Disp: ${disp.toStringAsFixed(0)})'),
                        );
                      }).toList(),
                      onChanged: (v) {
                        final sel = modelos.firstWhere((e) => e['id'] == v);
                        setStateSheet(() {
                          modeloId = v;
                          precioUnitCtrl.text =
                              numVal(sel, 'precio_sugerido').toString();
                        });
                      },
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: cantCtrl,
                            keyboardType: TextInputType.number,
                            decoration:
                                const InputDecoration(labelText: 'Cantidad'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: precioUnitCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: const InputDecoration(
                                labelText: 'Precio Unit. (\$)'),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.add_circle,
                              color: Color(0xFF1B5E20), size: 32),
                          onPressed: () {
                            final mod =
                                modelos.firstWhere((e) => e['id'] == modeloId);
                            final cant = double.tryParse(cantCtrl.text) ?? 0;
                            final pUnit =
                                double.tryParse(precioUnitCtrl.text) ?? 0;
                            if (cant <= 0) return;
                            setStateSheet(() {
                              partidas.add({
                                'modelo_id': mod['id'],
                                'descripcion':
                                    '${txt(mod, 'codigo')} - ${txt(mod, 'nombre')}',
                                'cantidad': cant,
                                'precio_unitario': pUnit,
                                'subtotal': cant * pUnit,
                              });
                            });
                          },
                        ),
                      ],
                    ),
                  ],
                  ...partidas.map((p) => ListTile(
                        dense: true,
                        title: Text(
                            '${numVal(p, 'cantidad')}x ${txt(p, 'descripcion')}'),
                        trailing: Text(
                            '\$${numVal(p, 'subtotal').toStringAsFixed(2)}'),
                      )),
                  const Divider(),
                  Text('Subtotal: \$${imp['subtotal']!.toStringAsFixed(2)}'),
                  Text('IVA (16%): \$${imp['iva']!.toStringAsFixed(2)}'),
                  Text('TOTAL: \$${imp['total']!.toStringAsFixed(2)}',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: partidas.isEmpty
                          ? null
                          : () async {
                              final folio =
                                  await DBHelper.generarFolioDiario('ventas');
                              final fecha = DateFormat('yyyy-MM-dd')
                                  .format(DateTime.now());

                              final ventaId = await db.insert('ventas', {
                                'folio': folio,
                                'cliente_nombre': clienteCtrl.text.trim(),
                                'cliente_rfc': rfcCtrl.text.trim(),
                                'cliente_cp': cpCtrl.text.trim(),
                                'direccion_entrega': dirCtrl.text.trim(),
                                'fecha': fecha,
                                'estatus': 'PENDIENTE PAGO',
                                'subtotal': imp['subtotal'],
                                'iva': imp['iva'],
                                'total': imp['total'],
                              });

                              final List<String> lineasMsg = [];
                              for (final p in partidas) {
                                await db.insert('venta_items', {
                                  'venta_id': ventaId,
                                  'modelo_id': p['modelo_id'],
                                  'descripcion': p['descripcion'],
                                  'cantidad': p['cantidad'],
                                  'precio_unitario': p['precio_unitario'],
                                  'subtotal': p['subtotal'],
                                });

                                if (p['modelo_id'] != null) {
                                  await db.rawUpdate(
                                    'UPDATE modelos SET stock_terminado = MAX(0, COALESCE(stock_terminado, 0) - ?) WHERE id = ?',
                                    [p['cantidad'], p['modelo_id']],
                                  );
                                }
                                lineasMsg.add(
                                    '• ${numVal(p, 'cantidad').toStringAsFixed(0)}x ${txt(p, 'descripcion')}');
                              }

                              if (ctx.mounted) Navigator.pop(ctx);
                              _cargarVentas();

                              if (mounted) {
                                await WhatsAppHelper.enviarReporte(
                                  context,
                                  '🚚 *NOTA DE VENTA / SALIDA DE TARIMAS*\n'
                                  'Folio: *#$folio*\n'
                                  'Cliente: ${clienteCtrl.text.trim()}\n'
                                  'Fecha: $fecha\n\n'
                                  '*Detalle:*\n${lineasMsg.join('\n')}\n\n'
                                  'Subtotal: \$${imp['subtotal']!.toStringAsFixed(2)}\n'
                                  'IVA: \$${imp['iva']!.toStringAsFixed(2)}\n'
                                  'Total a Cobrar: *\$${imp['total']!.toStringAsFixed(2)}*',
                                );
                              }
                            },
                      child: const Text('Generar Venta y Descontar Inventario'),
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
  Future<void> _marcarPagada(Map<String, dynamic> venta) async {
    final db = await DBHelper.database;
    await db.update('ventas', {'estatus': 'PAGADA'},
        where: 'id = ?', whereArgs: [venta['id']]);
    _cargarVentas();
  }

  Future<void> _procesarPdfVenta(
    Map<String, dynamic> venta, {
    required bool compartirDirecto,
  }) async {
    final db = await DBHelper.database;
    final items = await db
        .query('venta_items', where: 'venta_id = ?', whereArgs: [venta['id']]);
    await GeneradorPdf.imprimirVenta(
      venta,
      items,
      compartirDirecto: compartirDirecto,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ventas y Cobranza'),
        actions: [
          IconButton(
            icon: const Icon(Icons.contacts),
            tooltip: 'Catálogo Clientes y Proveedores',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const CatalogosPage(tabInicial: 0),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.cloud_upload),
            tooltip: 'Respaldo de Datos',
            onPressed: () => RespaldoHelper.mostrarMenuRespaldo(context),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _nuevaVenta,
        icon: const Icon(Icons.point_of_sale),
        label: const Text('Nueva Venta'),
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _ventas.isEmpty
              ? const Center(child: Text('No hay ventas registradas.'))
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 80),
                  itemCount: _ventas.length,
                  itemBuilder: (ctx, i) {
                    final v = _ventas[i];
                    final pendiente = txt(v, 'estatus') != 'PAGADA';
                    final totalTxt = numVal(v, 'total').toStringAsFixed(2);
                    return Card(
                      margin: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Venta #${txt(v, 'folio')} - ${txt(v, 'cliente_nombre')}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            Text(
                              'Fecha: ${txt(v, 'fecha')} | Total: \$$totalTxt | ${txt(v, 'estatus')}',
                              style: const TextStyle(fontSize: 13),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                if (pendiente) ...[
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      icon: const Icon(Icons.attach_money,
                                          color: Colors.orange, size: 16),
                                      label: const Text('Cobrar',
                                          style: TextStyle(fontSize: 12)),
                                      onPressed: () => _marcarPagada(v),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                Expanded(
                                  child: OutlinedButton.icon(
                                    icon: const Icon(Icons.print,
                                        color: Colors.red, size: 16),
                                    label: const Text('Ver PDF',
                                        style: TextStyle(fontSize: 12)),
                                    onPressed: () => _procesarPdfVenta(v,
                                        compartirDirecto: false),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: ElevatedButton.icon(
                                    icon: const Icon(Icons.send, size: 16),
                                    label: const Text('Enviar PDF',
                                        style: TextStyle(fontSize: 12)),
                                    onPressed: () => _procesarPdfVenta(v,
                                        compartirDirecto: true),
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
