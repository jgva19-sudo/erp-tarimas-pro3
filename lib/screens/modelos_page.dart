import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../db/db_helper.dart';
import '../utils/calculos_madera.dart';
import '../utils/generador_pdf.dart';
import '../utils/whatsapp_helper.dart';

class ModelosPage extends StatefulWidget {
  const ModelosPage({super.key});

  @override
  State<ModelosPage> createState() => _ModelosPageState();
}

class _ModelosPageState extends State<ModelosPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  List<Map<String, dynamic>> _modelos = [];
  List<Map<String, dynamic>> _ordenes = [];
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _tabCtrl.addListener(() => setState(() {}));
    _cargarTodo();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }
  Future<void> _cargarTodo() async {
    final db = await DBHelper.database;
    final mods = await db.query('modelos', orderBy: 'id DESC');
    final ords = await db.rawQuery('''
      SELECT o.*, m.codigo as mod_codigo, m.nombre as mod_nombre
      FROM ordenes_fabricacion o
      LEFT JOIN modelos m ON o.modelo_id = m.id
      ORDER BY o.id DESC
    ''');
    setState(() {
      _modelos = mods;
      _ordenes = ords;
      _cargando = false;
    });
  }

  double _extraerLargoCorteIn(String detalleCorte) {
    final match = RegExp(r'Corte\s+([0-9\s/\.]+)').firstMatch(detalleCorte);
    if (match == null) return 0.0;
    return CalculosMadera.parsearFraccion(match.group(1) ?? '');
  }

  Map<String, double> _calcularConsumoAlmacen({
    required Map<String, dynamic> itemDespiece,
    required double cantLote,
  }) {
    final piezasPorTarima = numVal(itemDespiece, 'cantidad');
    final totalPiezas = piezasPorTarima * cantLote;
    final esMadera = txt(itemDespiece, 'mp_categoria') == 'Madera';
    final largoTablaAlmacen = numVal(itemDespiece, 'mp_largo_in');
    final largoCorte = _extraerLargoCorteIn(txt(itemDespiece, 'detalle_corte'));

    int piezasPorTabla = 1;
    if (esMadera &&
        largoTablaAlmacen > 0 &&
        largoCorte > 0 &&
        largoCorte <= largoTablaAlmacen) {
      piezasPorTabla = (largoTablaAlmacen / largoCorte).floor();
      if (piezasPorTabla < 1) piezasPorTabla = 1;
    }

    final tablasRequeridas = totalPiezas / piezasPorTabla;
    return {
      'total_piezas': totalPiezas,
      'piezas_por_tabla': piezasPorTabla.toDouble(),
      'tablas_requeridas': tablasRequeridas,
    };
  }
  Future<void> _nuevoModelo() async {
    final db = await DBHelper.database;
    final materias = await db.query('materia_prima', orderBy: 'codigo ASC');
    if (materias.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Primero registra materia prima en Almacén.')),
      );
      return;
    }

    final codCtrl = TextEditingController(
        text: 'MOD-${(_modelos.length + 1).toString().padLeft(3, '0')}');
    final nomCtrl = TextEditingController();
    String tipoSel = 'Tarima';
    final largoModCtrl = TextEditingController(text: '48');
    final anchoModCtrl = TextEditingController(text: '40');
    final margenCtrl = TextEditingController(text: '30');

    int mpSelId = materias.first['id'] as int;
    final cantPiezaCtrl = TextEditingController(text: '1');
    final largoCorteCtrl = TextEditingController();
    List<Map<String, dynamic>> despiece = [];

    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateSheet) {
          double costoMatTotal = 0;
          for (final d in despiece) {
            costoMatTotal += numVal(d, 'subtotal');
          }
          final margen = double.tryParse(margenCtrl.text) ?? 30.0;
          final precioSug = costoMatTotal * (1 + (margen / 100.0));

          final mpActual = materias.firstWhere((e) => e['id'] == mpSelId);
          final esMaderaActual = txt(mpActual, 'categoria') == 'Madera';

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
                  const Text('Nuevo Modelo / Producto Terminado',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  Row(
                    children: [
                      Expanded(
                          child: TextField(
                              controller: codCtrl,
                              decoration:
                                  const InputDecoration(labelText: 'Código'))),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: tipoSel,
                          decoration: const InputDecoration(labelText: 'Tipo'),
                          items: const [
                            DropdownMenuItem(
                                value: 'Tarima', child: Text('Tarima')),
                            DropdownMenuItem(
                                value: 'Huacal', child: Text('Huacal')),
                            DropdownMenuItem(
                                value: 'Embalaje', child: Text('Embalaje')),
                          ],
                          onChanged: (v) => setStateSheet(() => tipoSel = v!),
                        ),
                      ),
                    ],
                  ),
                  TextField(
                      controller: nomCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Nombre del Modelo (ej. Tarima Estándar)')),
                  Row(
                    children: [
                      Expanded(
                          child: TextField(
                              controller: largoModCtrl,
                              decoration:
                                  const InputDecoration(labelText: 'Largo"'))),
                      const SizedBox(width: 8),
                      Expanded(
                          child: TextField(
                              controller: anchoModCtrl,
                              decoration:
                                  const InputDecoration(labelText: 'Ancho"'))),
                      const SizedBox(width: 8),
                      Expanded(
                          child: TextField(
                        controller: margenCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: '% Utilidad'),
                        onChanged: (_) => setStateSheet(() {}),
                      )),
                    ],
                  ),
                  const Divider(height: 18),
                  const Text('Agregar Materia Prima al Despiece:',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  DropdownButtonFormField<int>(
                    value: mpSelId,
                    isExpanded: true,
                    decoration:
                        const InputDecoration(labelText: 'Materia Prima'),
                    items: materias.map((m) {
                      return DropdownMenuItem<int>(
                        value: m['id'] as int,
                        child: Text(
                            '${txt(m, 'codigo')} - ${txt(m, 'nombre')} (Largo: ${numVal(m, 'largo_in')}")'),
                      );
                    }).toList(),
                    onChanged: (v) => setStateSheet(() {
                      mpSelId = v!;
                      largoCorteCtrl.clear();
                    }),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: cantPiezaCtrl,
                          decoration: const InputDecoration(
                              labelText: 'Piezas x Tarima'),
                        ),
                      ),
                      if (esMaderaActual) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: largoCorteCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Largo corte" (opc)',
                            ),
                          ),
                        ),
                      ],
                      IconButton(
                        icon: const Icon(Icons.add_circle,
                            color: Color(0xFF1B5E20), size: 32),
                        onPressed: () {
                          final mp =
                              materias.firstWhere((e) => e['id'] == mpSelId);
                          final cant = CalculosMadera.parsearFraccion(
                              cantPiezaCtrl.text);
                          if (cant <= 0) return;

                          final esMad = txt(mp, 'categoria') == 'Madera';
                          final largoCorte = CalculosMadera.parsearFraccion(
                              largoCorteCtrl.text);

                          double cUnit = numVal(mp, 'costo_unitario');
                          String det = 'Pieza completa';

                          if (esMad && largoCorte > 0) {
                            final ptCorte = CalculosMadera.calcularPiesTablares(
                              gruesoIn: numVal(mp, 'grueso_in'),
                              anchoIn: numVal(mp, 'ancho_in'),
                              largoIn: largoCorte,
                            );
                            cUnit = CalculosMadera.calcularCostoMadera(
                              piesTablares: ptCorte,
                              costoPorPieTablar: numVal(mp, 'costo_pie_tablar'),
                            );
                            final largoTabla = numVal(mp, 'largo_in');
                            final pzasTabla = largoTabla >= largoCorte
                                ? (largoTabla / largoCorte).floor()
                                : 1;
                            det =
                                'Corte ${largoCorteCtrl.text.trim()}" ($pzasTabla pzas/tabla)';
                          }

                          setStateSheet(() {
                            despiece.add({
                              'materia_prima_id': mp['id'],
                              'mp_codigo': txt(mp, 'codigo'),
                              'mp_nombre': txt(mp, 'nombre'),
                              'cantidad': cant,
                              'detalle_corte': det,
                              'subtotal': cant * cUnit,
                            });
                            largoCorteCtrl.clear();
                          });
                        },
                      ),
                    ],
                  ),
                  ...despiece.map((d) => ListTile(
                        dense: true,
                        title: Text(
                            '${numVal(d, 'cantidad')}x ${txt(d, 'mp_nombre')}'),
                        subtitle: Text(txt(d, 'detalle_corte')),
                        trailing: Text(
                            '\$${numVal(d, 'subtotal').toStringAsFixed(2)}'),
                      )),
                  const Divider(),
                  Text(
                      'Costo Materiales (c/IVA): \$${costoMatTotal.toStringAsFixed(2)} | Precio Sugerido: \$${precioSug.toStringAsFixed(2)}',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: despiece.isEmpty
                          ? null
                          : () async {
                              if (nomCtrl.text.trim().isEmpty) return;
                              final modId = await db.insert('modelos', {
                                'codigo': codCtrl.text.trim(),
                                'nombre': nomCtrl.text.trim(),
                                'tipo': tipoSel,
                                'largo_in': CalculosMadera.parsearFraccion(
                                    largoModCtrl.text),
                                'ancho_in': CalculosMadera.parsearFraccion(
                                    anchoModCtrl.text),
                                'costo_total': costoMatTotal,
                                'precio_sugerido': precioSug,
                                'stock_terminado': 0.0,
                              });
                              for (final d in despiece) {
                                await db.insert('modelo_items', {
                                  'modelo_id': modId,
                                  'materia_prima_id': d['materia_prima_id'],
                                  'descripcion_pieza': d['mp_nombre'],
                                  'cantidad': d['cantidad'],
                                  'detalle_corte': d['detalle_corte'],
                                  'subtotal': d['subtotal'],
                                });
                              }
                              if (ctx.mounted) Navigator.pop(ctx);
                              _cargarTodo();
                            },
                      child: const Text('Guardar Modelo'),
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
  Future<void> _seleccionarModeloParaNuevaOrden() async {
    if (_modelos.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Primero crea o aprueba al menos 1 modelo.')),
      );
      return;
    }
    int modIdSel = _modelos.first['id'] as int;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDlg) => AlertDialog(
          title: const Text('Nueva Orden de Fabricación'),
          content: DropdownButtonFormField<int>(
            value: modIdSel,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Seleccionar Modelo'),
            items: _modelos.map((m) {
              return DropdownMenuItem<int>(
                value: m['id'] as int,
                child: Text('${txt(m, 'codigo')} - ${txt(m, 'nombre')}'),
              );
            }).toList(),
            onChanged: (v) => setStateDlg(() => modIdSel = v!),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () {
                final modObj =
                    _modelos.firstWhere((e) => e['id'] == modIdSel);
                Navigator.pop(ctx);
                _lanzarOrdenFabricacion(modObj);
              },
              child: const Text('Continuar'),
            ),
          ],
        ),
      ),
    );
  }
  Future<void> _lanzarOrdenFabricacion(Map<String, dynamic> modelo) async {
    final db = await DBHelper.database;
    final despiece = await db.rawQuery('''
      SELECT mi.*, mp.codigo as mp_codigo, mp.nombre as mp_nombre, mp.stock,
             mp.categoria as mp_categoria, mp.largo_in as mp_largo_in
      FROM modelo_items mi
      LEFT JOIN materia_prima mp ON mi.materia_prima_id = mp.id
      WHERE mi.modelo_id = ?
    ''', [modelo['id']]);

    final cantCtrl = TextEditingController(text: '10');
    final notasCtrl = TextEditingController();

    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDlg) {
          final cantPreview = double.tryParse(cantCtrl.text) ?? 0.0;
          return AlertDialog(
            title: Text('Orden Fabricación: ${txt(modelo, 'nombre')}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: cantCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'Cantidad de Tarimas / Piezas a producir'),
                    onChanged: (_) => setStateDlg(() {}),
                  ),
                  TextField(
                    controller: notasCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Notas / Lote / Cliente'),
                  ),
                  const SizedBox(height: 10),
                  const Text('Consumo real de almacén (por tabla entera):',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  const Divider(),
                  ...despiece.map((d) {
                    final calc = _calcularConsumoAlmacen(
                      itemDespiece: d,
                      cantLote: cantPreview,
                    );
                    final tablasReq = calc['tablas_requeridas']!;
                    final pzasPorTabla = calc['piezas_por_tabla']!.toInt();
                    final totalPzas = calc['total_piezas']!;
                    final disp = numVal(d, 'stock');
                    final alcanza = disp >= tablasReq;

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        pzasPorTabla > 1
                            ? '• ${txt(d, 'mp_nombre')}: ${totalPzas.toStringAsFixed(0)} cortes ($pzasPorTabla/tabla) = ${tablasReq.toStringAsFixed(2)} tablas (Disp: ${disp.toStringAsFixed(2)})'
                            : '• ${txt(d, 'mp_nombre')}: ${tablasReq.toStringAsFixed(2)} pzas (Disp: ${disp.toStringAsFixed(2)})',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: alcanza ? Colors.black87 : Colors.red,
                          fontWeight:
                              alcanza ? FontWeight.normal : FontWeight.bold,
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancelar')),
              ElevatedButton(
                onPressed: () async {
                  final cantLote = double.tryParse(cantCtrl.text) ?? 0;
                  if (cantLote <= 0) return;

                  for (final d in despiece) {
                    final calc = _calcularConsumoAlmacen(
                      itemDespiece: d,
                      cantLote: cantLote,
                    );
                    final req = calc['tablas_requeridas']!;
                    final disp = numVal(d, 'stock');
                    if (disp < req) {
                      if (ctx.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            backgroundColor: Colors.red,
                            content: Text(
                                'Stock insuficiente de ${txt(d, 'mp_nombre')}: req ${req.toStringAsFixed(2)} tablas/pzas, disp ${disp.toStringAsFixed(2)}'),
                          ),
                        );
                      }
                      return;
                    }
                  }

                  for (final d in despiece) {
                    final calc = _calcularConsumoAlmacen(
                      itemDespiece: d,
                      cantLote: cantLote,
                    );
                    final req = calc['tablas_requeridas']!;
                    await db.rawUpdate(
                      'UPDATE materia_prima SET stock = MAX(0, COALESCE(stock, 0) - ?) WHERE id = ?',
                      [req, d['materia_prima_id']],
                    );
                  }

                  final folio =
                      await DBHelper.generarFolioDiario('ordenes_fabricacion');
                  final fecha = DateFormat('yyyy-MM-dd').format(DateTime.now());

                  await db.insert('ordenes_fabricacion', {
                    'folio': folio,
                    'modelo_id': modelo['id'],
                    'cantidad': cantLote,
                    'fecha': fecha,
                    'estatus': 'EN PROCESO',
                    'notas': notasCtrl.text.trim(),
                  });

                  if (ctx.mounted) Navigator.pop(ctx);
                  _cargarTodo();
                  _tabCtrl.animateTo(1);

                  if (mounted) {
                    await WhatsAppHelper.enviarReporte(
                      context,
                      '🏭 *ORDEN DE FABRICACIÓN LANZADA*\n'
                      'Folio: *#$folio*\n'
                      'Modelo: ${txt(modelo, 'codigo')} - ${txt(modelo, 'nombre')}\n'
                      'Cantidad: *${cantLote.toStringAsFixed(0)} piezas*\n'
                      'Fecha: $fecha\n'
                      'Estatus: EN PROCESO (Material descontado por aprovechamiento)',
                    );
                  }
                },
                child: const Text('Lanzar a Producción'),
              ),
            ],
          );
        },
      ),
    );
  }
  Future<void> _terminarOrden(Map<String, dynamic> orden) async {
    final db = await DBHelper.database;
    final cant = numVal(orden, 'cantidad');
    await db.update('ordenes_fabricacion', {'estatus': 'TERMINADA'},
        where: 'id = ?', whereArgs: [orden['id']]);
    await db.rawUpdate(
      'UPDATE modelos SET stock_terminado = COALESCE(stock_terminado, 0) + ? WHERE id = ?',
      [cant, orden['modelo_id']],
    );
    _cargarTodo();
    if (!mounted) return;
    await WhatsAppHelper.enviarReporte(
      context,
      '✅ *PRODUCCIÓN TERMINADA*\n'
      'Orden: *#${txt(orden, 'folio')}*\n'
      'Modelo: ${txt(orden, 'mod_codigo')} - ${txt(orden, 'mod_nombre')}\n'
      'Ingreso a Producto Terminado: *+${cant.toStringAsFixed(0)} piezas*',
    );
  }

  Future<void> _verPdfOrden(Map<String, dynamic> orden) async {
    final db = await DBHelper.database;
    final despiece = await db.rawQuery('''
      SELECT mi.*, mp.codigo as mp_codigo, mp.nombre as mp_nombre,
             mp.categoria as mp_categoria, mp.largo_in as mp_largo_in
      FROM modelo_items mi
      LEFT JOIN materia_prima mp ON mi.materia_prima_id = mp.id
      WHERE mi.modelo_id = ?
    ''', [orden['modelo_id']]);

    final List<Map<String, dynamic>> despieceAjustado = despiece.map((d) {
      final copia = Map<String, dynamic>.from(d);
      final calc = _calcularConsumoAlmacen(itemDespiece: d, cantLote: 1.0);
      copia['cantidad'] = calc['tablas_requeridas'];
      return copia;
    }).toList();

    await GeneradorPdf.imprimirOrdenFabricacion(orden, despieceAjustado);
  }
  @override
  Widget build(BuildContext context) {
    final enOrdenes = _tabCtrl.index == 1;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Modelos y Producción'),
        bottom: TabBar(
          controller: _tabCtrl,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.amberAccent,
          tabs: [
            const Tab(icon: Icon(Icons.carpenter), text: 'Catálogo Modelos'),
            Tab(
              icon: const Icon(Icons.precision_manufacturing),
              text: 'Órdenes Fab. (${_ordenes.length})',
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed:
            enOrdenes ? _seleccionarModeloParaNuevaOrden : _nuevoModelo,
        icon: Icon(enOrdenes ? Icons.precision_manufacturing : Icons.add),
        label: Text(enOrdenes ? 'Nueva Orden Fab.' : 'Nuevo Modelo'),
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabCtrl,
              children: [
                _modelos.isEmpty
                    ? const Center(child: Text('No hay modelos registrados.'))
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 80),
                        itemCount: _modelos.length,
                        itemBuilder: (ctx, i) {
                          final m = _modelos[i];
                          final stockTerm = numVal(m, 'stock_terminado');
                          final costoTxt =
                              numVal(m, 'costo_total').toStringAsFixed(2);
                          final precioTxt =
                              numVal(m, 'precio_sugerido').toStringAsFixed(2);
                          return Card(
                            margin: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            child: ListTile(
                              title: Text(
                                  '${txt(m, 'codigo')} - ${txt(m, 'nombre')}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                              subtitle: Text(
                                '${txt(m, 'tipo')} (${numVal(m, 'largo_in')}" x ${numVal(m, 'ancho_in')}") | Terminado: ${stockTerm.toStringAsFixed(0)} pzas\nCosto Mat: \$$costoTxt | P. Sug: \$$precioTxt',
                              ),
                              trailing: ElevatedButton.icon(
                                icon: const Icon(Icons.play_arrow, size: 18),
                                label: const Text('Producir'),
                                onPressed: () => _lanzarOrdenFabricacion(m),
                              ),
                            ),
                          );
                        },
                      ),
                _ordenes.isEmpty
                    ? const Center(
                        child: Text('No hay órdenes de fabricación.'))
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 80),
                        itemCount: _ordenes.length,
                        itemBuilder: (ctx, i) {
                          final o = _ordenes[i];
                          final enProceso = txt(o, 'estatus') == 'EN PROCESO';
                          final cantTxt =
                              numVal(o, 'cantidad').toStringAsFixed(0);
                          return Card(
                            margin: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            child: ListTile(
                              title: Text(
                                  'Orden #${txt(o, 'folio')} - ${txt(o, 'mod_nombre')}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                              subtitle: Text(
                                  'Cant: $cantTxt pzas | Fecha: ${txt(o, 'fecha')} | ${txt(o, 'estatus')}'),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (enProceso)
                                    IconButton(
                                      icon: const Icon(Icons.check_circle,
                                          color: Colors.green),
                                      tooltip: 'Terminar Orden',
                                      onPressed: () => _terminarOrden(o),
                                    ),
                                  IconButton(
                                    icon: const Icon(Icons.picture_as_pdf,
                                        color: Colors.red),
                                    tooltip: 'Imprimir Orden PDF',
                                    onPressed: () => _verPdfOrden(o),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ],
            ),
    );
  }
}
