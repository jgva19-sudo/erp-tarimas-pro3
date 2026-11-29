import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import '../db/db_helper.dart';
import '../utils/calculos_madera.dart';
import '../utils/generador_pdf.dart';

class VentasPage extends StatefulWidget {
  const VentasPage({super.key});

  @override
  State<VentasPage> createState() => _VentasPageState();
}

class _VentasPageState extends State<VentasPage> {
  List<Map<String, dynamic>> _ventas = [];
  double _totalVentas = 0.0;
  double _totalCompras = 0.0;
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    _cargarVentasYResumen();
  }

  Future<void> _cargarVentasYResumen() async {
    final db = await DBHelper.database;
    final data = await db.rawQuery('''
      SELECT v.*, c.nombre as cliente_nombre, c.rfc as cliente_rfc,
             c.cp as cliente_cp, c.direccion_entrega
      FROM ventas v
      LEFT JOIN clientes c ON v.cliente_id = c.id
      ORDER BY v.id DESC
    ''');

    final sumV = await db.rawQuery('SELECT SUM(total) as tot FROM ventas');
    final sumC = await db.rawQuery('SELECT SUM(total) as tot FROM compras');

    setState(() {
      _ventas = data;
      _totalVentas = (sumV.first['tot'] as num?)?.toDouble() ?? 0.0;
      _totalCompras = (sumC.first['tot'] as num?)?.toDouble() ?? 0.0;
      _cargando = false;
    });
  }

  Future<void> _menuRespaldo() async {
    const rutaDescargas = '/storage/emulated/0/Download/respaldo_erp_tarimas.db';
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Respaldo de Base de Datos'),
        content: const Text(
          'Exporta tu base de datos a Descargas / WhatsApp / Drive, o restaura el archivo "respaldo_erp_tarimas.db" desde tu carpeta Descargas.',
        ),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.upload_file, color: Colors.green),
            label: const Text('Exportar Copia'),
            onPressed: () async {
              Navigator.pop(ctx);
              await DBHelper.database;
              final ruta = await DBHelper.obtenerRutaBD();
              try {
                await File(ruta).copy(rutaDescargas);
              } catch (_) {}
              await Share.shareXFiles(
                [XFile(ruta)],
                text: 'Respaldo ERP Tarimas Pro - ${DateFormat('yyyy-MM-dd').format(DateTime.now())}',
              );
            },
          ),
          TextButton.icon(
            icon: const Icon(Icons.restore, color: Colors.orange),
            label: const Text('Restaurar Copia'),
            onPressed: () async {
              Navigator.pop(ctx);
              final archivo = File(rutaDescargas);
              if (await archivo.exists()) {
                await DBHelper.restaurarBD(rutaDescargas);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Respaldo restaurado desde Descargas.')),
                  );
                }
                _cargarVentasYResumen();
              } else {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Coloca respaldo_erp_tarimas.db en Descargas primero.')),
                  );
                }
              }
            },
          ),
        ],
      ),
    );
  }
  Future<void> _nuevoCliente() async {
    final codCtrl = TextEditingController();
    final nomCtrl = TextEditingController();
    final rfcCtrl = TextEditingController();
    final cpCtrl = TextEditingController();
    final dirFiscalCtrl = TextEditingController();
    final dirEntregaCtrl = TextEditingController();
    final telCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nuevo Cliente'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: codCtrl, decoration: const InputDecoration(labelText: 'Código Único (Ej. CLI-01)')),
              TextField(controller: nomCtrl, decoration: const InputDecoration(labelText: 'Nombre / Razón Social')),
              TextField(controller: rfcCtrl, decoration: const InputDecoration(labelText: 'RFC')),
              TextField(controller: cpCtrl, decoration: const InputDecoration(labelText: 'Código Postal (CP)')),
              TextField(controller: dirFiscalCtrl, decoration: const InputDecoration(labelText: 'Dirección Fiscal')),
              TextField(controller: dirEntregaCtrl, decoration: const InputDecoration(labelText: 'Dirección de Entrega')),
              TextField(controller: telCtrl, decoration: const InputDecoration(labelText: 'Teléfono')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () async {
              if (nomCtrl.text.trim().isEmpty) return;
              final db = await DBHelper.database;
              await db.insert('clientes', {
                'codigo': codCtrl.text.trim().isEmpty
                    ? 'CLI-${DateTime.now().millisecondsSinceEpoch.toString().substring(8)}'
                    : codCtrl.text.trim(),
                'nombre': nomCtrl.text.trim(),
                'rfc': rfcCtrl.text.trim(),
                'cp': cpCtrl.text.trim(),
                'direccion_fiscal': dirFiscalCtrl.text.trim(),
                'direccion_entrega': dirEntregaCtrl.text.trim().isEmpty
                    ? dirFiscalCtrl.text.trim()
                    : dirEntregaCtrl.text.trim(),
                'telefono': telCtrl.text.trim(),
              });
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Cliente registrado')),
                );
              }
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
  }

  Future<void> _nuevaVenta() async {
    final db = await DBHelper.database;
    final clientes = await db.query('clientes', orderBy: 'nombre ASC');
    final modelos = await db.query('modelos', orderBy: 'nombre ASC');

    if (clientes.isEmpty || modelos.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Registra al menos 1 cliente y 1 modelo primero.')),
      );
      return;
    }

    int clienteId = clientes.first['id'] as int;
    int modeloId = modelos.first['id'] as int;
    final cantCtrl = TextEditingController(text: '10');
    final precioCtrl = TextEditingController(
      text: numVal(modelos.first, 'precio_sugerido').toStringAsFixed(2),
    );
    List<Map<String, dynamic>> carrito = [];

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateSheet) {
          double subtotal = 0;
          for (final it in carrito) {
            subtotal += numVal(it, 'subtotal');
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
                  const Text('Nueva Venta / Pedido',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  DropdownButtonFormField<int>(
                    value: clienteId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Cliente'),
                    items: clientes.map((c) {
                      return DropdownMenuItem<int>(
                        value: c['id'] as int,
                        child: Text('${txt(c, 'codigo')} - ${txt(c, 'nombre')}'),
                      );
                    }).toList(),
                    onChanged: (v) => setStateSheet(() => clienteId = v!),
                  ),
                  DropdownButtonFormField<int>(
                    value: modeloId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Modelo de Tarima / Huacal'),
                    items: modelos.map((m) {
                      return DropdownMenuItem<int>(
                        value: m['id'] as int,
                        child: Text('${txt(m, 'codigo')} - ${txt(m, 'nombre')}'),
                      );
                    }).toList(),
                    onChanged: (v) {
                      final sel = modelos.firstWhere((e) => e['id'] == v);
                      setStateSheet(() {
                        modeloId = v!;
                        precioCtrl.text = numVal(sel, 'precio_sugerido').toStringAsFixed(2);
                      });
                    },
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: cantCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'Cantidad'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: precioCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'Precio Unit. (\$)'),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_circle, color: Color(0xFF1B5E20), size: 32),
                        onPressed: () {
                          final mod = modelos.firstWhere((e) => e['id'] == modeloId);
                          final cant = double.tryParse(cantCtrl.text) ?? 0.0;
                          final pUnit = double.tryParse(precioCtrl.text) ?? 0.0;
                          if (cant <= 0) return;

                          setStateSheet(() {
                            carrito.add({
                              'modelo_id': mod['id'],
                              'descripcion': '${txt(mod, 'codigo')} - ${txt(mod, 'nombre')}',
                              'cantidad': cant,
                              'precio_unitario': pUnit,
                              'subtotal': cant * pUnit,
                            });
                          });
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...carrito.map((it) => ListTile(
                        dense: true,
                        title: Text('${numVal(it, 'cantidad')}x ${txt(it, 'descripcion')}'),
                        trailing: Text('\$${numVal(it, 'subtotal').toStringAsFixed(2)}'),
                      )),
                  const Divider(),
                  Text('Subtotal: \$${imp['subtotal']!.toStringAsFixed(2)} | IVA: \$${imp['iva']!.toStringAsFixed(2)}'),
                  Text('TOTAL: \$${imp['total']!.toStringAsFixed(2)}',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: carrito.isEmpty
                          ? null
                          : () async {
                              final folio = await DBHelper.generarFolioDiario('ventas');
                              final fecha = DateFormat('yyyy-MM-dd').format(DateTime.now());
                              final ventaId = await db.insert('ventas', {
                                'folio': folio,
                                'cliente_id': clienteId,
                                'fecha': fecha,
                                'estatus': 'EN PRODUCCIÓN',
                                'subtotal': imp['subtotal'],
                                'iva': imp['iva'],
                                'total': imp['total'],
                              });

                              for (final it in carrito) {
                                await db.insert('venta_items', {
                                  'venta_id': ventaId,
                                  'modelo_id': it['modelo_id'],
                                  'descripcion': it['descripcion'],
                                  'cantidad': it['cantidad'],
                                  'precio_unitario': it['precio_unitario'],
                                  'subtotal': it['subtotal'],
                                });
                              }

                              if (ctx.mounted) Navigator.pop(ctx);
                              _cargarVentasYResumen();
                            },
                      child: const Text('Registrar Venta'),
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

  Future<void> _entregarYDescontarInventario(Map<String, dynamic> venta) async {
    final db = await DBHelper.database;
    final itemsVenta = await db.query('venta_items',
        where: 'venta_id = ?', whereArgs: [venta['id']]);

    for (final iv in itemsVenta) {
      final cantVendida = numVal(iv, 'cantidad');
      final despiece = await db.query('modelo_items',
          where: 'modelo_id = ?', whereArgs: [iv['modelo_id']]);

      for (final d in despiece) {
        final consumoTotal = numVal(d, 'cantidad') * cantVendida;
        await db.rawUpdate(
          'UPDATE materia_prima SET stock = MAX(0, stock - ?) WHERE id = ?',
          [consumoTotal, d['materia_prima_id']],
        );
      }
    }

    await db.update('ventas', {'estatus': 'ENTREGADA'},
        where: 'id = ?', whereArgs: [venta['id']]);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Venta entregada y materia prima descontada del almacén.')),
      );
    }
    _cargarVentasYResumen();
  }

  Future<void> _verPdfVenta(Map<String, dynamic> venta) async {
    final db = await DBHelper.database;
    final items = await db.query('venta_items',
        where: 'venta_id = ?', whereArgs: [venta['id']]);
    await GeneradorPdf.imprimirVenta(venta, items);
  }

  @override
  Widget build(BuildContext context) {
    final utilidad = _totalVentas - _totalCompras;
    final margen = _totalVentas > 0 ? (utilidad / _totalVentas) * 100 : 0.0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ventas y Reportes'),
        actions: [
          IconButton(
            icon: const Icon(Icons.backup),
            tooltip: 'Exportar / Restaurar Respaldo',
            onPressed: _menuRespaldo,
          ),
          IconButton(
            icon: const Icon(Icons.person_add),
            tooltip: 'Nuevo Cliente',
            onPressed: _nuevoCliente,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _nuevaVenta,
        icon: const Icon(Icons.add),
        label: const Text('Nueva Venta'),
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  color: Colors.green.shade50,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      Column(
                        children: [
                          const Text('Ventas', style: TextStyle(fontSize: 12)),
                          Text('\$${_totalVentas.toStringAsFixed(0)}',
                              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
                        ],
                      ),
                      Column(
                        children: [
                          const Text('Compras', style: TextStyle(fontSize: 12)),
                          Text('\$${_totalCompras.toStringAsFixed(0)}',
                              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.orange)),
                        ],
                      ),
                      Column(
                        children: [
                          const Text('Utilidad', style: TextStyle(fontSize: 12)),
                          Text('\$${utilidad.toStringAsFixed(0)} (${margen.toStringAsFixed(0)}%)',
                              style: const TextStyle(fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: _ventas.isEmpty
                      ? const Center(child: Text('No hay ventas registradas.'))
                      : ListView.builder(
                          padding: const EdgeInsets.only(bottom: 80),
                          itemCount: _ventas.length,
                          itemBuilder: (ctx, i) {
                            final v = _ventas[i];
                            final pendiente = txt(v, 'estatus') != 'ENTREGADA';
                            return Card(
                              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              child: ListTile(
                                title: Text('Venta #${txt(v, 'folio')} - ${txt(v, 'cliente_nombre')}',
                                    style: const TextStyle(fontWeight: FontWeight.bold)),
                                subtitle: Text(
                                    'Fecha: ${txt(v, 'fecha')} | Total: \$${numVal(v, 'total').toStringAsFixed(2)}\nEstatus: ${txt(v, 'estatus')}'),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (pendiente)
                                      IconButton(
                                        icon: const Icon(Icons.local_shipping, color: Colors.blue),
                                        tooltip: 'Entregar y Descontar Material',
                                        onPressed: () => _entregarYDescontarInventario(v),
                                      ),
                                    IconButton(
                                      icon: const Icon(Icons.picture_as_pdf, color: Colors.red),
                                      tooltip: 'PDF Nota de Venta',
                                      onPressed: () => _verPdfVenta(v),
                                    ),
                                  ],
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
