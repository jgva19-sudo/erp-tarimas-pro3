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
    _tabCtrl.addListener(() {
      if (mounted) setState(() {});
    });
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
    if (mounted) {
      setState(() {
        _modelos = mods;
        _ordenes = ords;
        _cargando = false;
      });
    }
  }

  Future<String> _generarFolioOrdenAscendente() async {
    final db = await DBHelper.database;
    final res = await db.rawQuery(
      "SELECT folio FROM ordenes_fabricacion WHERE folio LIKE 'OF-%'",
    );
    int maxNum = 0;
    for (final row in res) {
      final f = txt(row, 'folio');
      final partes = f.split('-');
      if (partes.length == 2) {
        final actual = int.tryParse(partes.last) ?? 0;
        if (actual > maxNum) maxNum = actual;
      }
    }
    final siguiente = (maxNum + 1).toString().padLeft(5, '0');
    return 'OF-$siguiente';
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
      'piezas_tarima': piezasPorTarima,
      'total_piezas': totalPiezas,
      'piezas_por_tabla': piezasPorTabla.toDouble(),
      'tablas_requeridas': tablasRequeridas,
    };
  }

  List<Map<String, dynamic>> _agruparConsumoPorMateriaPrima({
    required List<Map<String, dynamic>> despiece,
    required double cantLote,
  }) {
    final Map<int, Map<String, dynamic>> agrupado = {};

    for (final d in despiece) {
      final mpId = (d['materia_prima_id'] as int?) ?? 0;
      final calc = _calcularConsumoAlmacen(
        itemDespiece: d,
        cantLote: cantLote,
      );
      final tablasReq = calc['tablas_requeridas']!;
      final totalCortes = calc['total_piezas']!;
      final pzasPorTabla = calc['piezas_por_tabla']!.toInt();
      final pzasTarima = calc['piezas_tarima']!;

      final lineaDetalle = pzasPorTabla > 1
          ? '${pzasTarima.toStringAsFixed(2)}/tarima (${txt(d, 'detalle_corte')}) → ${totalCortes.toStringAsFixed(0)} cortes ÷ $pzasPorTabla = ${tablasReq.toStringAsFixed(2)} tablas'
          : '${pzasTarima.toStringAsFixed(2)}/tarima (${txt(d, 'detalle_corte')}) → ${tablasReq.toStringAsFixed(2)} pzas';

      if (!agrupado.containsKey(mpId)) {
        agrupado[mpId] = {
          'materia_prima_id': mpId,
          'mp_codigo': txt(d, 'mp_codigo'),
          'mp_nombre': txt(d, 'mp_nombre'),
          'stock': numVal(d, 'stock'),
          'tablas_requeridas': tablasReq,
          'detalles': <String>[lineaDetalle],
        };
      } else {
        agrupado[mpId]!['tablas_requeridas'] =
            (agrupado[mpId]!['tablas_requeridas'] as double) + tablasReq;
        (agrupado[mpId]!['detalles'] as List<String>).add(lineaDetalle);
      }
    }

    return agrupado.values.toList();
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
  Future<void> _abrirFormularioOrdenFabricacion(
      {Map<String, dynamic>? modeloInicial}) async {
    if (_modelos.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Primero crea o aprueba al menos 1 modelo.')),
      );
      return;
    }

    final db = await DBHelper.database;
    final folioNuevo = await _generarFolioOrdenAscendente();
    int modIdSel = modeloInicial != null
        ? (modeloInicial['id'] as int)
        : (_modelos.first['id'] as int);

    final cantCtrl = TextEditingController(text: '10');
    final notasCtrl = TextEditingController();

    Future<List<Map<String, dynamic>>> cargarDespieceModelo(int mId) async {
      return await db.rawQuery('''
        SELECT mi.*, mp.codigo as mp_codigo, mp.nombre as mp_nombre, mp.stock,
               mp.categoria as mp_categoria, mp.largo_in as mp_largo_in
        FROM modelo_items mi
        LEFT JOIN materia_prima mp ON mi.materia_prima_id = mp.id
        WHERE mi.modelo_id = ?
      ''', [mId]);
    }

    List<Map<String, dynamic>> despieceActual =
        await cargarDespieceModelo(modIdSel);

    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateSheet) {
          final cantLote = double.tryParse(cantCtrl.text) ?? 0.0;
          final modActual = _modelos.firstWhere((e) => e['id'] == modIdSel);

          final consumosAgrupados = _agruparConsumoPorMateriaPrima(
            despiece: despieceActual,
            cantLote: cantLote,
          );

          bool todoDisponible = cantLote > 0 && consumosAgrupados.isNotEmpty;
          for (final itemAg in consumosAgrupados) {
            final reqTotal = numVal(itemAg, 'tablas_requeridas');
            final disp = numVal(itemAg, 'stock');
            if (disp < reqTotal) {
              todoDisponible = false;
            }
          }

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
                      const Text('Nueva Orden de Fabricación',
                          style: TextStyle(
                              fontSize: 17, fontWeight: FontWeight.bold)),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.green.shade100,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Folio: $folioNuevo',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1B5E20)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<int>(
                    value: modIdSel,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: '1. Modelo a Fabricar',
                      border: OutlineInputBorder(),
                    ),
                    items: _modelos.map((m) {
                      return DropdownMenuItem<int>(
                        value: m['id'] as int,
                        child: Text(
                            '${txt(m, 'codigo')} - ${txt(m, 'nombre')}'),
                      );
                    }).toList(),
                    onChanged: (v) async {
                      if (v == null) return;
                      final nuevoDesp = await cargarDespieceModelo(v);
                      setStateSheet(() {
                        modIdSel = v;
                        despieceActual = nuevoDesp;
                      });
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: cantCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: '2. Cantidad de Piezas / Tarimas',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setStateSheet(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: notasCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Lote / Cliente (Opc)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 20, thickness: 1.5),
                  Text(
                    '3. DESGLOSE SUMADO POR MATERIA PRIMA (${cantLote.toStringAsFixed(0)} PZAS):',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: Color(0xFF1B5E20)),
                  ),
                  const SizedBox(height: 6),
                  if (consumosAgrupados.isEmpty)
                    const Text(
                      'Este modelo no tiene materiales asignados en su despiece.',
                      style: TextStyle(color: Colors.red),
                    )
                  else
                    ...consumosAgrupados.map((itemAg) {
                      final tablasReq = numVal(itemAg, 'tablas_requeridas');
                      final disp = numVal(itemAg, 'stock');
                      final alcanza = disp >= tablasReq;
                      final faltante = tablasReq - disp;
                      final detalles =
                          (itemAg['detalles'] as List<String>);

                      return Card(
                        color: alcanza
                            ? Colors.green.shade50
                            : Colors.red.shade50,
                        margin: const EdgeInsets.only(bottom: 6),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${txt(itemAg, 'mp_codigo')} - ${txt(itemAg, 'mp_nombre')}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                              ...detalles.map((det) => Text(
                                    '• $det',
                                    style: const TextStyle(fontSize: 11.5),
                                  )),
                              const Divider(height: 8),
                              Text(
                                'TOTAL A DESCONTAR DE INVENTARIO: ${tablasReq.toStringAsFixed(2)}',
                                style: const TextStyle(
                                    fontSize: 12, fontWeight: FontWeight.bold),
                              ),
                              Text(
                                alcanza
                                    ? '✔ Disponible en almacén: ${disp.toStringAsFixed(2)} (Sobrante: ${(disp - tablasReq).toStringAsFixed(2)})'
                                    : '✖ Disponible: ${disp.toStringAsFixed(2)} — FALTAN ${faltante.toStringAsFixed(2)} en almacén',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: alcanza
                                      ? const Color(0xFF1B5E20)
                                      : Colors.red,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.precision_manufacturing),
                      label: Text(todoDisponible
                          ? 'Lanzar Orden $folioNuevo y Descontar Almacén'
                          : 'Revisa Cantidad o Stock Insuficiente'),
                      onPressed: !todoDisponible
                          ? null
                          : () async {
                              try {
                                await db.transaction((txn) async {
                                  for (final itemAg in consumosAgrupados) {
                                    final mpId = itemAg['materia_prima_id'];
                                    final reqTotal =
                                        numVal(itemAg, 'tablas_requeridas');
                                    final resMp = await txn.query(
                                      'materia_prima',
                                      columns: ['stock', 'nombre'],
                                      where: 'id = ?',
                                      whereArgs: [mpId],
                                    );
                                    if (resMp.isEmpty) {
                                      throw Exception(
                                          'Materia prima no encontrada.');
                                    }
                                    final stockActual =
                                        numVal(resMp.first, 'stock');
                                    if (stockActual < reqTotal) {
                                      throw Exception(
                                          'Stock insuficiente de ${txt(resMp.first, 'nombre')}: disponible ${stockActual.toStringAsFixed(2)}, requerido ${reqTotal.toStringAsFixed(2)}');
                                    }
                                  }

                                  for (final itemAg in consumosAgrupados) {
                                    final reqTotal =
                                        numVal(itemAg, 'tablas_requeridas');
                                    await txn.rawUpdate(
                                      'UPDATE materia_prima SET stock = MAX(0, COALESCE(stock, 0) - ?) WHERE id = ?',
                                      [reqTotal, itemAg['materia_prima_id']],
                                    );
                                  }

                                  final fecha = DateFormat('yyyy-MM-dd')
                                      .format(DateTime.now());
                                  await txn.insert('ordenes_fabricacion', {
                                    'folio': folioNuevo,
                                    'modelo_id': modActual['id'],
                                    'cantidad': cantLote,
                                    'fecha': fecha,
                                    'estatus': 'EN PROCESO',
                                    'notas': notasCtrl.text.trim(),
                                  });
                                });

                                if (ctx.mounted) Navigator.pop(ctx);
                                await _cargarTodo();
                                _tabCtrl.animateTo(1);

                                if (mounted) {
                                  final fecha = DateFormat('yyyy-MM-dd')
                                      .format(DateTime.now());
                                  await WhatsAppHelper.enviarReporte(
                                    context,
                                    '🏭 *ORDEN DE FABRICACIÓN LANZADA*\n'
                                    'Folio: *$folioNuevo*\n'
                                    'Modelo: ${txt(modActual, 'codigo')} - ${txt(modActual, 'nombre')}\n'
                                    'Cantidad a producir: *${cantLote.toStringAsFixed(0)} piezas*\n'
                                    'Fecha: $fecha\n'
                                    'Estatus: EN PROCESO',
                                  );
                                }
                              } catch (e) {
                                if (ctx.mounted) {
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    SnackBar(
                                      content: Text(e
                                          .toString()
                                          .replaceAll('Exception: ', '')),
                                      backgroundColor: Colors.red,
                                    ),
                                  );
                                }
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
      'Orden: *${txt(orden, 'folio')}*\n'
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
        onPressed: enOrdenes
            ? () => _abrirFormularioOrdenFabricacion()
            : _nuevoModelo,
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
                                onPressed: () =>
                                    _abrirFormularioOrdenFabricacion(
                                        modeloInicial: m),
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
                                  '${txt(o, 'folio')} - ${txt(o, 'mod_nombre')}',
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
