import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../db/db_helper.dart';
import '../utils/calculos_madera.dart';
import '../utils/generador_pdf.dart';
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
    setState(() {
      _compras = data;
      _cargando = false;
    });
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
                  const Text('Nueva Orden de Compra (Precios c/IVA incluido)',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  DropdownButtonFormField<int>(
                    value: provId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Proveedor'),
                    items: proveedores.map((p) {
                      return DropdownMenuItem<int>(
                        value: p['id'] as int,
                        child: Text('${txt(p, 'codigo')} - ${txt(p, 'nombre')}'),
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
                      return DropdownMenuItem<int>(
                        value: m['id'] as int,
                        child: Text('${txt(m, 'codigo')} - ${txt(m, 'nombre')}'),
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
                        title: Text(
                            '${numVal(it, 'cantidad')}x ${txt(it, 'mp_nombre')}'),
                        subtitle: Text(
                            'C. Unit c/IVA: \$${numVal(it, 'costo_unitario').toStringAsFixed(2)}'),
                        trailing: Text(
                            '\$${numVal(it, 'subtotal').toStringAsFixed(2)}'),
                      )),
                  const Divider(),
                  Text(
                      'Subtotal (s/IVA): \$${imp['subtotal']!.toStringAsFixed(2)} | IVA incluido (16%): \$${imp['iva']!.toStringAsFixed(2)}'),
                  Text(
                      'TOTAL ORDEN (c/IVA): \$${imp['total']!.toStringAsFixed(2)}',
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
                                  await DBHelper.generarFolioDiario('compras');
                              final fecha = DateFormat('yyyy-MM-dd')
                                  .format(DateTime.now());
                              final provSel = proveedores
                                  .firstWhere((e) => e['id'] == provId);
                              final dirigidoTxt = dirigidoACtrl.text.trim();
                              final estatusGuardar = dirigidoTxt.isNotEmpty
                                  ? 'PENDIENTE||$dirigidoTxt'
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

                              final List<String> lineasMsg = [];
                              for (final it in carrito) {
                                await db.insert('compra_items', {
                                  'compra_id': compraId,
                                  'materia_prima_id': it['materia_prima_id'],
                                  'cantidad': it['cantidad'],
                                  'costo_pie_tablar': it['costo_pie_tablar'],
                                  'costo_unitario': it['costo_unitario'],
                                  'subtotal': it['subtotal'],
                                });
                                lineasMsg.add(
                                    '• ${numVal(it, 'cantidad')}x ${txt(it, 'mp_nombre')} (\$${numVal(it, 'subtotal').toStringAsFixed(2)})');
                              }

                              if (ctx.mounted) Navigator.pop(ctx);
                              _cargarCompras();

                              if (mounted) {
                                await WhatsAppHelper.enviarReporte(
                                  context,
                                  '🛒 *ORDEN DE COMPRA GENERADA*\n'
                                  'Folio: *#$folio*\n'
                                  'Proveedor: ${txt(provSel, 'nombre')}\n'
                                  '${dirigidoTxt.isNotEmpty ? 'Atención: $dirigidoTxt\n' : ''}'
                                  'Fecha: $fecha\n\n'
                                  '*Materiales:*\n${lineasMsg.join('\n')}\n\n'
                                  'Subtotal: \$${imp['subtotal']!.toStringAsFixed(2)}\n'
                                  'IVA Incluido: \$${imp['iva']!.toStringAsFixed(2)}\n'
                                  'Total c/IVA: *\$${imp['total']!.toStringAsFixed(2)}*',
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
  Future<void> _recibirOCorregirCompra(Map<String, dynamic> compra) async {
    final db = await DBHelper.database;
    final estActual = _extraerEstatusLimpio(txt(compra, 'estatus'));
    final yaEstabaRecibida = estActual != 'PENDIENTE';

    final items = await db.rawQuery('''
      SELECT ci.*, mp.codigo as mp_codigo, mp.nombre as mp_nombre, mp.stock
      FROM compra_items ci
      LEFT JOIN materia_prima mp ON ci.materia_prima_id = mp.id
      WHERE ci.compra_id = ?
    ''', [compra['id']]);

    final todasMaterias =
        await db.query('materia_prima', orderBy: 'codigo ASC');

    final List<TextEditingController> cantRecibidaCtrls = items
        .map((it) =>
            TextEditingController(text: numVal(it, 'cantidad').toString()))
        .toList();

    List<Map<String, dynamic>> adicionales = [];
    int mpExtraId =
        todasMaterias.isNotEmpty ? (todasMaterias.first['id'] as int) : 0;
    final cantExtraCtrl = TextEditingController();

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
                        ? 'Corregir Ingreso Orden #${txt(compra, 'folio')}'
                        : 'Recepción Orden #${txt(compra, 'folio')}',
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    yaEstabaRecibida
                        ? 'Modifica las cantidades correctas (en 0 si no entró). El inventario se ajustará automático:'
                        : 'Escribe la cantidad real recibida por cada material (acepta fracciones):',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const Divider(),
                  ...List.generate(items.length, (i) {
                    final it = items[i];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                    '${txt(it, 'mp_codigo')} - ${txt(it, 'mp_nombre')}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold)),
                                Text(
                                    '${yaEstabaRecibida ? 'Ingresado antes' : 'Pedido'}: ${numVal(it, 'cantidad')} | Stock hoy: ${numVal(it, 'stock').toStringAsFixed(2)}',
                                    style: const TextStyle(
                                        fontSize: 12, color: Colors.grey)),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: cantRecibidaCtrls[i],
                              decoration: const InputDecoration(
                                labelText: 'Cant. Real',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  const Divider(height: 20, thickness: 1.5),
                  const Text(
                      '¿AGREGAR MATERIAL ADICIONAL? (Se sumará al pago e inventario)',
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1B5E20))),
                  if (todasMaterias.isNotEmpty)
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: DropdownButtonFormField<int>(
                            value: mpExtraId,
                            isExpanded: true,
                            decoration: const InputDecoration(
                                labelText: 'Material Adicional'),
                            items: todasMaterias.map((m) {
                              return DropdownMenuItem<int>(
                                value: m['id'] as int,
                                child: Text(
                                    '${txt(m, 'codigo')} - ${txt(m, 'nombre')}'),
                              );
                            }).toList(),
                            onChanged: (v) =>
                                setStateSheet(() => mpExtraId = v!),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: cantExtraCtrl,
                            decoration:
                                const InputDecoration(labelText: 'Cant. Extra'),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.add_circle,
                              color: Color(0xFF1B5E20), size: 32),
                          onPressed: () {
                            final cantEx = CalculosMadera.parsearFraccion(
                                cantExtraCtrl.text);
                            if (cantEx <= 0) return;
                            final mp = todasMaterias
                                .firstWhere((e) => e['id'] == mpExtraId);
                            final cUnit = numVal(mp, 'costo_unitario');
                            setStateSheet(() {
                              adicionales.add({
                                'materia_prima_id': mp['id'],
                                'mp_codigo': txt(mp, 'codigo'),
                                'mp_nombre': txt(mp, 'nombre'),
                                'costo_pie_tablar':
                                    numVal(mp, 'costo_pie_tablar'),
                                'costo_unitario': cUnit,
                                'cantidad': cantEx,
                                'subtotal': cantEx * cUnit,
                              });
                              cantExtraCtrl.clear();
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

                        if (ctx.mounted) Navigator.pop(ctx);
                        _cargarCompras();

                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                '${yaEstabaRecibida ? 'Ingreso corregido' : 'Ingreso confirmado'} e inventario actualizado. Total c/IVA: \$${impFinal['total']!.toStringAsFixed(2)}',
                              ),
                            ),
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
              ? const Center(child: Text('No hay órdenes de compra registradas.'))
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 80),
                  itemCount: _compras.length,
                  itemBuilder: (ctx, i) {
                    final c = _compras[i];
                    final estLimpio = _extraerEstatusLimpio(txt(c, 'estatus'));
                    final dirigidoTxt = _extraerDirigidoA(c);
                    final esPendiente = estLimpio == 'PENDIENTE';
                    final totalTxt = numVal(c, 'total').toStringAsFixed(2);
                    final subTxt = numVal(c, 'subtotal').toStringAsFixed(2);
                    final ivaTxt = numVal(c, 'iva').toStringAsFixed(2);

                    return Card(
                      margin: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Orden #${txt(c, 'folio')} - ${txt(c, 'proveedor_nombre')}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            Text(
                              '${dirigidoTxt.isNotEmpty ? 'Atención: $dirigidoTxt\n' : ''}'
                              'Fecha: ${txt(c, 'fecha')} | Sub: \$$subTxt | IVA: \$$ivaTxt | Total: \$$totalTxt\nEstatus: $estLimpio',
                              style: const TextStyle(fontSize: 13),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    icon: Icon(
                                      esPendiente
                                          ? Icons.check_circle
                                          : Icons.edit_note,
                                      color: esPendiente
                                          ? Colors.orange
                                          : Colors.blue,
                                      size: 16,
                                    ),
                                    label: Text(
                                      esPendiente ? 'Recibir' : 'Corregir',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    onPressed: () =>
                                        _recibirOCorregirCompra(c),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    icon: const Icon(Icons.print,
                                        color: Colors.red, size: 16),
                                    label: const Text('Ver PDF',
                                        style: TextStyle(fontSize: 12)),
                                    onPressed: () => _procesarPdfCompra(c,
                                        compartirDirecto: false),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: ElevatedButton.icon(
                                    icon: const Icon(Icons.send, size: 16),
                                    label: const Text('Enviar PDF',
                                        style: TextStyle(fontSize: 12)),
                                    onPressed: () => _procesarPdfCompra(c,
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
