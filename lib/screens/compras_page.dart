import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../db/db_helper.dart';
import '../utils/calculos_madera.dart';
import '../utils/generador_pdf.dart';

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
      SELECT c.*, p.nombre as proveedor_nombre
      FROM compras c
      LEFT JOIN proveedores p ON c.proveedor_id = p.id
      ORDER BY c.id DESC
    ''');
    setState(() {
      _compras = data;
      _cargando = false;
    });
  }

  Future<void> _nuevoProveedor() async {
    final codCtrl = TextEditingController();
    final nomCtrl = TextEditingController();
    final rfcCtrl = TextEditingController();
    final telCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nuevo Proveedor'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: codCtrl, decoration: const InputDecoration(labelText: 'Código Único (Ej. PROV-01)')),
              TextField(controller: nomCtrl, decoration: const InputDecoration(labelText: 'Razón Social / Nombre')),
              TextField(controller: rfcCtrl, decoration: const InputDecoration(labelText: 'RFC')),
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
              await db.insert('proveedores', {
                'codigo': codCtrl.text.trim().isEmpty
                    ? 'PROV-${DateTime.now().millisecondsSinceEpoch.toString().substring(8)}'
                    : codCtrl.text.trim(),
                'nombre': nomCtrl.text.trim(),
                'rfc': rfcCtrl.text.trim(),
                'telefono': telCtrl.text.trim(),
                'contacto': '',
              });
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Proveedor registrado')),
                );
              }
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
  }

  Future<void> _nuevaOrdenCompra() async {
    final db = await DBHelper.database;
    final proveedores = await db.query('proveedores', orderBy: 'nombre ASC');
    final materias = await db.query('materia_prima', orderBy: 'nombre ASC');

    if (proveedores.isEmpty || materias.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Registra al menos 1 proveedor y 1 materia prima primero.')),
      );
      return;
    }

    int provId = proveedores.first['id'] as int;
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
                  const Text('Nueva Orden de Compra (Materia Prima)',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  DropdownButtonFormField<int>(
                    value: provId,
                    decoration: const InputDecoration(labelText: 'Proveedor'),
                    items: proveedores.map((p) {
                      return DropdownMenuItem<int>(
                        value: p['id'] as int,
                        child: Text('${txt(p, 'codigo')} - ${txt(p, 'nombre')}'),
                      );
                    }).toList(),
                    onChanged: (v) => setStateSheet(() => provId = v!),
                  ),
                  DropdownButtonFormField<int>(
                    value: mpId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Materia Prima'),
                    items: materias.map((m) {
                      return DropdownMenuItem<int>(
                        value: m['id'] as int,
                        child: Text('${txt(m, 'codigo')} - ${txt(m, 'nombre')} (${numVal(m, 'pies_tablares_unidad').toStringAsFixed(2)} PT)'),
                      );
                    }).toList(),
                    onChanged: (v) {
                      final sel = materias.firstWhere((e) => e['id'] == v);
                      setStateSheet(() {
                        mpId = v!;
                        costoPtCtrl.text = numVal(sel, 'costo_pie_tablar').toString();
                      });
                    },
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: cantCtrl,
                          decoration: const InputDecoration(labelText: 'Cant. (ej: 50 o 10 1/2)'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: costoPtCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'Costo x PT / Unit (\$)'),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_circle, color: Color(0xFF1B5E20), size: 32),
                        onPressed: () {
                          final mp = materias.firstWhere((e) => e['id'] == mpId);
                          final cant = CalculosMadera.parsearFraccion(cantCtrl.text);
                          final cPt = double.tryParse(costoPtCtrl.text) ?? 0.0;
                          if (cant <= 0) return;

                          final esMadera = txt(mp, 'categoria') == 'Madera';
                          final ptUnidad = numVal(mp, 'pies_tablares_unidad');
                          final cUnit = esMadera ? (ptUnidad * cPt) : cPt;
                          final sub = cant * cUnit;

                          setStateSheet(() {
                            carrito.add({
                              'materia_prima_id': mp['id'],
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
                  ...carrito.map((it) => ListTile(
                        dense: true,
                        title: Text('${numVal(it, 'cantidad')}x ${txt(it, 'mp_nombre')}'),
                        subtitle: Text('C. Unit: \$${numVal(it, 'costo_unitario').toStringAsFixed(2)}'),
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
                              final folio = await DBHelper.generarFolioDiario('compras');
                              final fecha = DateFormat('yyyy-MM-dd').format(DateTime.now());
                              final compraId = await db.insert('compras', {
                                'folio': folio,
                                'proveedor_id': provId,
                                'fecha': fecha,
                                'estatus': 'PENDIENTE',
                                'subtotal': imp['subtotal'],
                                'iva': imp['iva'],
                                'total': imp['total'],
                              });

                              for (final it in carrito) {
                                await db.insert('compra_items', {
                                  'compra_id': compraId,
                                  'materia_prima_id': it['materia_prima_id'],
                                  'cantidad': it['cantidad'],
                                  'costo_pie_tablar': it['costo_pie_tablar'],
                                  'costo_unitario': it['costo_unitario'],
                                  'subtotal': it['subtotal'],
                                });
                              }

                              if (ctx.mounted) Navigator.pop(ctx);
                              _cargarCompras();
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

  Future<void> _recibirCompra(Map<String, dynamic> compra) async {
    final db = await DBHelper.database;
    final items = await db.rawQuery('''
      SELECT ci.*, mp.nombre as mp_nombre, mp.stock
      FROM compra_items ci
      LEFT JOIN materia_prima mp ON ci.materia_prima_id = mp.id
      WHERE ci.compra_id = ?
    ''', [compra['id']]);

    final extraCtrl = TextEditingController(text: '0');

    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Recibir Orden #${txt(compra, 'folio')}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Al confirmar se sumará la mercancía al almacén y se actualizará el costo de la materia prima.'),
            const SizedBox(height: 8),
            TextField(
              controller: extraCtrl,
              decoration: const InputDecoration(
                labelText: 'Piezas extra recibidas en el primer renglón (opcional)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () async {
              final extra = CalculosMadera.parsearFraccion(extraCtrl.text);
              for (int i = 0; i < items.length; i++) {
                final it = items[i];
                final cantRecibida = numVal(it, 'cantidad') + (i == 0 ? extra : 0.0);
                final nuevoStock = numVal(it, 'stock') + cantRecibida;

                await db.update(
                  'materia_prima',
                  {
                    'stock': nuevoStock,
                    'costo_pie_tablar': numVal(it, 'costo_pie_tablar'),
                    'costo_unitario': numVal(it, 'costo_unitario'),
                  },
                  where: 'id = ?',
                  whereArgs: [it['materia_prima_id']],
                );
              }
              await db.update(
                'compras',
                {'estatus': extra > 0 ? 'RECIBIDA (+EXTRA)' : 'RECIBIDA'},
                where: 'id = ?',
                whereArgs: [compra['id']],
              );
              if (ctx.mounted) Navigator.pop(ctx);
              _cargarCompras();
            },
            child: const Text('Confirmar Ingreso'),
          ),
        ],
      ),
    );
  }

  Future<void> _verPdfCompra(Map<String, dynamic> compra) async {
    final db = await DBHelper.database;
    final items = await db.rawQuery('''
      SELECT ci.*, mp.codigo as mp_codigo, mp.nombre as mp_nombre
      FROM compra_items ci
      LEFT JOIN materia_prima mp ON ci.materia_prima_id = mp.id
      WHERE ci.compra_id = ?
    ''', [compra['id']]);
    await GeneradorPdf.imprimirOrdenCompra(compra, items);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Compras Materia Prima'),
        actions: [
          IconButton(
            icon: const Icon(Icons.person_add),
            tooltip: 'Nuevo Proveedor',
            onPressed: _nuevoProveedor,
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
              ? const Center(child: Text('No hay órdenes de compra registradas.'))
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 80),
                  itemCount: _compras.length,
                  itemBuilder: (ctx, i) {
                    final c = _compras[i];
                    final esPendiente = txt(c, 'estatus') == 'PENDIENTE';
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: ListTile(
                        title: Text('Orden #${txt(c, 'folio')} - ${txt(c, 'proveedor_nombre')}',
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(
                            'Fecha: ${txt(c, 'fecha')} | Total: \$${numVal(c, 'total').toStringAsFixed(2)}\nEstatus: ${txt(c, 'estatus')}'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (esPendiente)
                              IconButton(
                                icon: const Icon(Icons.check_circle, color: Colors.orange),
                                tooltip: 'Recibir en Almacén',
                                onPressed: () => _recibirCompra(c),
                              ),
                            IconButton(
                              icon: const Icon(Icons.picture_as_pdf, color: Colors.red),
                              tooltip: 'PDF Orden',
                              onPressed: () => _verPdfCompra(c),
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
