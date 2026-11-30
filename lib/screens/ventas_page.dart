import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import '../db/db_helper.dart';
import '../utils/calculos_madera.dart';
import '../utils/generador_pdf.dart';
import '../utils/whatsapp_helper.dart';
import 'catalogos_page.dart';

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
                text:
                    'Respaldo ERP Tarimas Pro - ${DateFormat('yyyy-MM-dd').format(DateTime.now())}',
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
                    const SnackBar(
                        content: Text('Respaldo restaurado desde Descargas.')),
                  );
                }
                _cargarVentasYResumen();
              } else {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text(
                            'Coloca respaldo_erp_tarimas.db en Descargas primero.')),
                  );
                }
              }
            },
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
        const SnackBar(
            content: Text(
                'Registra al menos 1 cliente en Catálogos y 1 modelo primero.')),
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
                      style:
                          TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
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
                    decoration: const InputDecoration(
                        labelText: 'Modelo (Stock Producto Terminado)'),
                    items: modelos.map((m) {
                      final disp = numVal(m, 'stock_terminado');
                      return DropdownMenuItem<int>(
                        value: m['id'] as int,
                        child: Text(
                            '${txt(m, 'codigo')} - ${txt(m, 'nombre')} (Listas: ${disp.toStringAsFixed(0)})'),
                      );
                    }).toList(),
                    onChanged: (v) {
                      final sel = modelos.firstWhere((e) => e['id'] == v);
                      setStateSheet(() {
                        modeloId = v!;
                        precioCtrl.text = numVal(sel, 'precio_sugerido')
                            .toStringAsFixed(2);
                      });
                    },
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: cantCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration:
                              const InputDecoration(labelText: 'Cantidad'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: precioCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: const InputDecoration(
                              labelText: 'Precio Unit. (\$)'),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_circle,
                            color: Color(0xFF1B5E20), size: 32),
                        onPressed: () async {
                          final mod =
                              modelos.firstWhere((e) => e['id'] == modeloId);
                          final cant = double.tryParse(cantCtrl.text) ?? 0.0;
                          final pUnit = double.tryParse(precioCtrl.text) ?? 0.0;
                          if (cant <= 0) return;

                          // Consulta stock terminado real en base de datos
                          final modFresco = await db.query('modelos',
                              where: 'id = ?', whereArgs: [modeloId]);
                          final stockListo = modFresco.isNotEmpty
                              ? numVal(modFresco.first, 'stock_terminado')
                              : 0.0;

                          double yaEnCarrito = 0.0;
                          for (final it in carrito) {
                            if (it['modelo_id'] == modeloId) {
                              yaEnCarrito += numVal(it, 'cantidad');
                            }
                          }

                          if (stockListo < (cant + yaEnCarrito)) {
                            if (!ctx.mounted) return;
                            await showDialog(
                              context: ctx,
                              builder: (errCtx) => AlertDialog(
                                title: const Text(
                                    'No hay producto disponible para vender'),
                                content: Text(
                                  'No cuentas con suficiente inventario de producto terminado para "${txt(mod, 'nombre')}".\n\n'
                                  '• Disponible en almacén: ${stockListo.toStringAsFixed(0)} pzas\n'
                                  '• Solicitado: ${(cant + yaEnCarrito).toStringAsFixed(0)} pzas\n\n'
                                  'Genera primero una Orden de Fabricación (OF) para producirlas.',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(errCtx),
                                    child: const Text('Entendido'),
                                  ),
                                ],
                              ),
                            );
                            return;
                          }

                          setStateSheet(() {
                            carrito.add({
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
                  const SizedBox(height: 8),
                  ...carrito.map((it) => ListTile(
                        dense: true,
                        title: Text(
                            '${numVal(it, 'cantidad')}x ${txt(it, 'descripcion')}'),
                        trailing: Text(
                            '\$${numVal(it, 'subtotal').toStringAsFixed(2)}'),
                      )),
                  const Divider(),
                  Text(
                      'Subtotal: \$${imp['subtotal']!.toStringAsFixed(2)} | IVA: \$${imp['iva']!.toStringAsFixed(2)}'),
                  Text('TOTAL: \$${imp['total']!.toStringAsFixed(2)}',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: carrito.isEmpty
                          ? null
                          : () async {
                              final folio =
                                  await DBHelper.generarFolioDiario('ventas');
                              final fecha = DateFormat('yyyy-MM-dd')
                                  .format(DateTime.now());
                              final cliSel = clientes
                                  .firstWhere((e) => e['id'] == clienteId);

                              final ventaId = await db.insert('ventas', {
                                'folio': folio,
                                'cliente_id': clienteId,
                                'fecha': fecha,
                                'estatus': 'POR ENTREGAR',
                                'subtotal': imp['subtotal'],
                                'iva': imp['iva'],
                                'total': imp['total'],
                              });

                              final List<String> lineasMsg = [];
                              for (final it in carrito) {
                                await db.insert('venta_items', {
                                  'venta_id': ventaId,
                                  'modelo_id': it['modelo_id'],
                                  'descripcion': it['descripcion'],
                                  'cantidad': it['cantidad'],
                                  'precio_unitario': it['precio_unitario'],
                                  'subtotal': it['subtotal'],
                                });
                                lineasMsg.add(
                                    '• ${numVal(it, 'cantidad').toStringAsFixed(0)}x ${txt(it, 'descripcion')} (\$${numVal(it, 'subtotal').toStringAsFixed(2)})');
                              }

                              if (ctx.mounted) Navigator.pop(ctx);
                              _cargarVentasYResumen();

                              if (mounted) {
                                await WhatsAppHelper.enviarReporte(
                                  context,
                                  '🚚 *NUEVO PEDIDO / VENTA REGISTRADA*\n'
                                  'Folio: *#$folio*\n'
                                  'Cliente: ${txt(cliSel, 'nombre')}\n'
                                  'Fecha: $fecha\n\n'
                                  '*Detalle:*\n${lineasMsg.join('\n')}\n\n'
                                  'Total c/IVA: *\$${imp['total']!.toStringAsFixed(2)}*',
                                );
                              }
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

    // 1. Verificar que haya producto terminado suficiente para toda la venta
    for (final iv in itemsVenta) {
      final cantVendida = numVal(iv, 'cantidad');
      final modeloId = iv['modelo_id'];

      final modRes =
          await db.query('modelos', where: 'id = ?', whereArgs: [modeloId]);
      final stockTerminado =
          modRes.isNotEmpty ? numVal(modRes.first, 'stock_terminado') : 0.0;

      if (stockTerminado < cantVendida) {
        if (!mounted) return;
        await showDialog(
          context: context,
          builder: (errCtx) => AlertDialog(
            title: const Text('No hay producto disponible para entregar'),
            content: Text(
              'No hay suficientes tarimas terminadas de "${txt(iv, 'descripcion')}".\n\n'
              '• Disponible en Producto Terminado: ${stockTerminado.toStringAsFixed(0)} pzas\n'
              '• Requerido en venta: ${cantVendida.toStringAsFixed(0)} pzas',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(errCtx),
                child: const Text('Entendido'),
              ),
            ],
          ),
        );
        return;
      }
    }

    // 2. Descontar del Inventario de Producto Terminado
    for (final iv in itemsVenta) {
      final cantVendida = numVal(iv, 'cantidad');
      final modeloId = iv['modelo_id'];
      await db.rawUpdate(
        'UPDATE modelos SET stock_terminado = MAX(0, stock_terminado - ?) WHERE id = ?',
        [cantVendida, modeloId],
      );
    }

    await db.update('ventas', {'estatus': 'ENTREGADA'},
        where: 'id = ?', whereArgs: [venta['id']]);

    _cargarVentasYResumen();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text(
                'Venta entregada y descontada de Producto Terminado.')),
      );

      await WhatsAppHelper.enviarReporte(
        context,
        '📦 *VENTA ENTREGADA*\n'
        'Folio: *#${txt(venta, 'folio')}*\n'
        'Cliente: ${txt(venta, 'cliente_nombre')}\n'
        'Total: \$${numVal(venta, 'total').toStringAsFixed(2)}\n'
        'Producto descontado de inventario terminado.',
      );
    }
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
            icon: const Icon(Icons.contacts),
            tooltip: 'Catálogo Clientes y Proveedores',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const CatalogosPage(tabInicial: 0),
              ),
            ),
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
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.green)),
                        ],
                      ),
                      Column(
                        children: [
                          const Text('Compras', style: TextStyle(fontSize: 12)),
                          Text('\$${_totalCompras.toStringAsFixed(0)}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.orange)),
                        ],
                      ),
                      Column(
                        children: [
                          const Text('Utilidad',
                              style: TextStyle(fontSize: 12)),
                          Text(
                              '\$${utilidad.toStringAsFixed(0)} (${margen.toStringAsFixed(0)}%)',
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold)),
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
                            final pendiente =
                                txt(v, 'estatus') != 'ENTREGADA';
                            return Card(
                              margin: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              child: ListTile(
                                title: Text(
                                    'Venta #${txt(v, 'folio')} - ${txt(v, 'cliente_nombre')}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold)),
                                subtitle: Text(
                                    'Fecha: ${txt(v, 'fecha')} | Total: \$${numVal(v, 'total').toStringAsFixed(2)}\nEstatus: ${txt(v, 'estatus')}'),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (pendiente)
                                      IconButton(
                                        icon: const Icon(Icons.local_shipping,
                                            color: Colors.blue),
                                        tooltip:
                                            'Entregar y Descontar Terminado',
                                        onPressed: () =>
                                            _entregarYDescontarInventario(v),
                                      ),
                                    IconButton(
                                      icon: const Icon(Icons.picture_as_pdf,
                                          color: Colors.red),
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
