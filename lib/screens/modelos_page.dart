import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:intl/intl.dart';
import '../db/db_helper.dart';
import '../utils/calculos_madera.dart';
import '../utils/codigos_productos.dart';
import '../utils/etiquetas_qr_pdf.dart';
import '../utils/generador_pdf.dart';
import '../utils/ingenieria_tarimas.dart';
import '../utils/nube_sync.dart';
import '../utils/whatsapp_helper.dart';
import '../widgets/modelador_3d_tarima.dart';
import 'estadisticas_page.dart';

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
      SELECT o.*, m.codigo as mod_codigo, m.nombre as mod_nombre,
             m.tipo as mod_tipo, m.largo_in as mod_largo_in,
             m.ancho_in as mod_ancho_in, m.alto_in as mod_alto_in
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

  Future<Uint8List?> _capturarPlanoModelo({
    required String tipo,
    required double largoIn,
    required double anchoIn,
    required double altoIn,
  }) async {
    if (!mounted) return null;
    final key = GlobalKey();
    final overlay = Overlay.of(context);
    final entry = OverlayEntry(
      builder: (_) => Positioned(
        left: -2500,
        top: -2500,
        child: Material(
          color: Colors.white,
          child: SizedBox(
            width: 780,
            height: 330,
            child: Modelador3DTarima(
              boundaryKey: key,
              tipoProducto: tipo,
              largoIn: largoIn > 0 ? largoIn : 48.0,
              anchoIn: anchoIn > 0 ? anchoIn : 40.0,
              altoIn: altoIn,
              modoLaminaPdf: true,
            ),
          ),
        ),
      ),
    );
    overlay.insert(entry);
    await Future.delayed(const Duration(milliseconds: 160));
    Uint8List? bytes;
    try {
      final boundary =
          key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary != null) {
        final img = await boundary.toImage(pixelRatio: 2.0);
        final bd = await img.toByteData(format: ui.ImageByteFormat.png);
        bytes = bd?.buffer.asUint8List();
      }
    } catch (_) {}
    entry.remove();
    return bytes;
  }

  Future<void> _duplicarModelo(Map<String, dynamic> modOrigen) async {
    final db = await DBHelper.database;
    final prefijo = CodigosProductos.detectarPrefijo(
      '${txt(modOrigen, 'codigo')} ${txt(modOrigen, 'tipo')}',
    );
    final nuevoCod = await CodigosProductos.siguienteCodigo(prefijo);

    final nuevoId = await db.insert('modelos', {
      'codigo': nuevoCod,
      'nombre': '${txt(modOrigen, 'nombre')} (Copia)',
      'tipo': txt(modOrigen, 'tipo'),
      'largo_in': numVal(modOrigen, 'largo_in'),
      'ancho_in': numVal(modOrigen, 'ancho_in'),
      'alto_in': numVal(modOrigen, 'alto_in'),
      'costo_total': numVal(modOrigen, 'costo_total'),
      'precio_sugerido': numVal(modOrigen, 'precio_sugerido'),
      'stock_terminado': 0.0,
    });

    final itemsOrig = await db.query(
      'modelo_items',
      where: 'modelo_id = ?',
      whereArgs: [modOrigen['id']],
    );
    for (final it in itemsOrig) {
      await db.insert('modelo_items', {
        'modelo_id': nuevoId,
        'materia_prima_id': it['materia_prima_id'],
        'descripcion_pieza': it['descripcion_pieza'],
        'cantidad': it['cantidad'],
        'detalle_corte': it['detalle_corte'],
        'subtotal': it['subtotal'],
      });
    }

    await NubeSync.sincronizarAhora();
    await _cargarTodo();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Modelo duplicado con consecutivo $nuevoCod'),
          backgroundColor: const Color(0xFF1B5E20),
        ),
      );
    }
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

    String prefijoSel = 'TT';
    final codInicial = await CodigosProductos.siguienteCodigo(prefijoSel);
    final codCtrl = TextEditingController(text: codInicial);
    final nomCtrl = TextEditingController();
    final largoModCtrl = TextEditingController(text: '48');
    final anchoModCtrl = TextEditingController(text: '40');
    final altoModCtrl = TextEditingController(text: '5.5');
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
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: prefijoSel,
                    decoration: const InputDecoration(
                        labelText: 'Categoría / Tipo de Producto'),
                    items: CodigosProductos.tiposProducto.entries.map((e) {
                      return DropdownMenuItem<String>(
                        value: e.key,
                        child: Text('${e.key} - ${e.value}'),
                      );
                    }).toList(),
                    onChanged: (v) async {
                      if (v == null) return;
                      final sig = await CodigosProductos.siguienteCodigo(v);
                      setStateSheet(() {
                        prefijoSel = v;
                        codCtrl.text = sig;
                        if (v == 'THUA' && altoModCtrl.text == '5.5') {
                          altoModCtrl.text = '36';
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                          flex: 2,
                          child: TextField(
                              controller: codCtrl,
                              decoration: const InputDecoration(
                                  labelText: 'Código Consecutivo'))),
                      const SizedBox(width: 8),
                      Expanded(
                          flex: 3,
                          child: TextField(
                              controller: nomCtrl,
                              decoration: const InputDecoration(
                                  labelText: 'Nombre del Modelo *'))),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                          child: TextField(
                              controller: largoModCtrl,
                              decoration: const InputDecoration(
                                  labelText: 'Largo (in)'))),
                      const SizedBox(width: 6),
                      Expanded(
                          child: TextField(
                              controller: anchoModCtrl,
                              decoration: const InputDecoration(
                                  labelText: 'Ancho (in)'))),
                      const SizedBox(width: 6),
                      Expanded(
                          child: TextField(
                              controller: altoModCtrl,
                              decoration: const InputDecoration(
                                  labelText: 'Alto (in)'))),
                      const SizedBox(width: 6),
                      Expanded(
                          child: TextField(
                              controller: margenCtrl,
                              onChanged: (_) => setStateSheet(() {}),
                              decoration: const InputDecoration(
                                  labelText: 'Margen (%)'))),
                    ],
                  ),
                  const Divider(),
                  DropdownButtonFormField<int>(
                    value: mpSelId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                        labelText: 'Material del Despiece'),
                    items: materias
                        .map((m) => DropdownMenuItem<int>(
                              value: m['id'] as int,
                              child: Text(
                                  '${txt(m, 'codigo')} - ${txt(m, 'nombre')}'),
                            ))
                        .toList(),
                    onChanged: (v) => setStateSheet(() => mpSelId = v!),
                  ),
                  Row(
                    children: [
                      if (esMaderaActual) ...[
                        Expanded(
                          child: TextField(
                            controller: largoCorteCtrl,
                            decoration: const InputDecoration(
                                labelText: 'Largo Corte (in)'),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: TextField(
                          controller: cantPiezaCtrl,
                          decoration:
                              const InputDecoration(labelText: 'Cant/Tarima'),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_circle,
                            color: Color(0xFF1B5E20), size: 32),
                        onPressed: () {
                          final cantPza =
                              CalculosMadera.parsearFraccion(cantPiezaCtrl.text);
                          if (cantPza <= 0) return;

                          final lCorte = CalculosMadera.parsearFraccion(
                              largoCorteCtrl.text);
                          double cUnit = numVal(mpActual, 'costo_unitario');
                          if (esMaderaActual &&
                              lCorte > 0 &&
                              numVal(mpActual, 'largo_in') > 0) {
                            cUnit = cUnit *
                                (lCorte / numVal(mpActual, 'largo_in'));
                          }

                          setStateSheet(() {
                            despiece.add({
                              'materia_prima_id': mpSelId,
                              'descripcion_pieza': txt(mpActual, 'nombre'),
                              'cantidad': cantPza,
                              'detalle_corte': esMaderaActual && lCorte > 0
                                  ? 'Corte ${largoCorteCtrl.text.trim()}"'
                                  : 'Pieza directa',
                              'subtotal': cUnit * cantPza,
                            });
                            largoCorteCtrl.clear();
                          });
                        },
                      ),
                    ],
                  ),
                  ...despiece.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final d = entry.value;
                    return ListTile(
                      dense: true,
                      title: Text(
                          '${numVal(d, 'cantidad')}x ${txt(d, 'descripcion_pieza')} (${txt(d, 'detalle_corte')})'),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete,
                            color: Colors.red, size: 18),
                        onPressed: () =>
                            setStateSheet(() => despiece.removeAt(idx)),
                      ),
                    );
                  }),
                  const Divider(),
                  Text(
                    'Costo Material: \$${costoMatTotal.toStringAsFixed(2)} | Precio Sugerido: \$${precioSug.toStringAsFixed(2)}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () async {
                        if (nomCtrl.text.trim().isEmpty || despiece.isEmpty) {
                          return;
                        }
                        final tipoNombre =
                            CodigosProductos.tiposProducto[prefijoSel] ??
                                'Tarima';
                        final modId = await db.insert('modelos', {
                          'codigo': codCtrl.text.trim().toUpperCase(),
                          'nombre': nomCtrl.text.trim(),
                          'tipo': tipoNombre,
                          'largo_in': CalculosMadera.parsearFraccion(
                              largoModCtrl.text),
                          'ancho_in': CalculosMadera.parsearFraccion(
                              anchoModCtrl.text),
                          'alto_in': CalculosMadera.parsearFraccion(
                              altoModCtrl.text),
                          'costo_total': costoMatTotal,
                          'precio_sugerido': precioSug,
                          'stock_terminado': 0.0,
                        });
                        for (final d in despiece) {
                          await db.insert('modelo_items', {
                            'modelo_id': modId,
                            'materia_prima_id': d['materia_prima_id'],
                            'descripcion_pieza': d['descripcion_pieza'],
                            'cantidad': d['cantidad'],
                            'detalle_corte': d['detalle_corte'],
                            'subtotal': d['subtotal'],
                          });
                        }
                        await NubeSync.sincronizarAhora();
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

  Future<void> _abrirFormularioOrdenFabricacion({
    Map<String, dynamic>? modeloInicial,
  }) async {
    if (_modelos.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Primero crea un modelo de tarima.')),
      );
      return;
    }

    final db = await DBHelper.database;
    final folioNuevo = await _generarFolioOrdenAscendente();
    int modIdSel = (modeloInicial != null
        ? modeloInicial['id']
        : _modelos.first['id']) as int;

    final cantCtrl = TextEditingController(text: '50');
    final operadorCtrl = TextEditingController();
    final destajoPzaCtrl = TextEditingController(text: '8.00');
    String turnoSel = 'Matutino';
    final notasCtrl = TextEditingController();

    Future<List<Map<String, dynamic>>> cargarDespieceModelo(int mId) async {
      return await db.rawQuery('''
        SELECT mi.*, mp.codigo as mp_codigo, mp.nombre as mp_nombre,
               mp.categoria as mp_categoria, mp.largo_in as mp_largo_in,
               mp.stock as stock
        FROM modelo_items mi
        LEFT JOIN materia_prima mp ON mi.materia_prima_id = mp.id
        WHERE mi.modelo_id = ?
      ''', [mId]);
    }

    var despieceActual = await cargarDespieceModelo(modIdSel);

    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateSheet) {
          final cantLote = double.tryParse(cantCtrl.text) ?? 0.0;
          final destajoUnit =
              CalculosMadera.parsearFraccion(destajoPzaCtrl.text);
          final totalDestajo = cantLote * destajoUnit;

          final consumosAgrupados = _agruparConsumoPorMateriaPrima(
            despiece: despieceActual,
            cantLote: cantLote,
          );

          bool todoDisponible = cantLote > 0 && consumosAgrupados.isNotEmpty;
          for (final c in consumosAgrupados) {
            if (numVal(c, 'stock') < numVal(c, 'tablas_requeridas')) {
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
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: cantCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: '2. Cant. Tarimas',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setStateSheet(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: turnoSel,
                          decoration: const InputDecoration(
                            labelText: 'Turno Taller',
                            border: OutlineInputBorder(),
                          ),
                          items: const [
                            DropdownMenuItem(
                                value: 'Matutino', child: Text('Matutino')),
                            DropdownMenuItem(
                                value: 'Vespertino',
                                child: Text('Vespertino')),
                            DropdownMenuItem(
                                value: 'Extra', child: Text('Tiempo Extra')),
                          ],
                          onChanged: (v) => setStateSheet(() => turnoSel = v!),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: operadorCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Operador / Cuadrilla',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: destajoPzaCtrl,
                          onChanged: (_) => setStateSheet(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Destajo \$/pza',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.amber.shade300),
                    ),
                    child: Text(
                      'Mano de Obra (Destajo Total): \$${totalDestajo.toStringAsFixed(2)} (\$${destajoUnit.toStringAsFixed(2)} x ${cantLote.toStringAsFixed(0)} pzas)',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: notasCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Lote / Cliente / Observaciones',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const Divider(height: 18, thickness: 1.5),
                  ...consumosAgrupados.map((itemAg) {
                    final tablasReq = numVal(itemAg, 'tablas_requeridas');
                    final disp = numVal(itemAg, 'stock');
                    final alcanza = disp >= tablasReq;
                    final faltante = tablasReq - disp;
                    final detalles = (itemAg['detalles'] as List<String>);

                    return Card(
                      color:
                          alcanza ? Colors.green.shade50 : Colors.red.shade50,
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
                              alcanza
                                  ? '✔ Disponible: ${disp.toStringAsFixed(2)} | Descontar: ${tablasReq.toStringAsFixed(2)}'
                                  : '✖ Disponible: ${disp.toStringAsFixed(2)} — FALTAN ${faltante.toStringAsFixed(2)}',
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
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1B5E20),
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.precision_manufacturing),
                      label: Text(todoDisponible
                          ? 'Lanzar Orden $folioNuevo y Descontar Almacén'
                          : 'Revisa Cantidad o Stock Insuficiente'),
                      onPressed: !todoDisponible
                          ? null
                          : () async {
                              await db.transaction((txn) async {
                                for (final itemAg in consumosAgrupados) {
                                  final mpId = itemAg['materia_prima_id'];
                                  final reqTotal =
                                      numVal(itemAg, 'tablas_requeridas');
                                  await txn.rawUpdate(
                                    'UPDATE materia_prima SET stock = MAX(0, COALESCE(stock, 0) - ?) WHERE id = ?',
                                    [reqTotal, mpId],
                                  );
                                }
                                final opTxt = operadorCtrl.text.trim().isEmpty
                                    ? 'Sin asignar'
                                    : operadorCtrl.text.trim();
                                final notaTaller =
                                    'Operador: $opTxt | Turno: $turnoSel | Destajo: \$${totalDestajo.toStringAsFixed(2)}'
                                    '${notasCtrl.text.trim().isNotEmpty ? ' | ${notasCtrl.text.trim()}' : ''}';
                                await txn.insert('ordenes_fabricacion', {
                                  'folio': folioNuevo,
                                  'modelo_id': modIdSel,
                                  'cantidad': cantLote,
                                  'fecha': DateFormat('yyyy-MM-dd')
                                      .format(DateTime.now()),
                                  'estatus': 'EN PROCESO',
                                  'notas': notaTaller,
                                });
                              });
                              await NubeSync.sincronizarAhora();
                              if (ctx.mounted) Navigator.pop(ctx);
                              _cargarTodo();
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

  Future<void> _abrirOptimizadorCortes() async {
    final tablaMadreCtrl = TextEditingController(text: '96');
    final cortePrinCtrl = TextEditingController(text: '40');
    final corteSecCtrl = TextEditingController(text: '4');

    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDlg) {
          final res = IngenieriaTarimas.optimizarCorte(
            largoTablaMadreIn:
                CalculosMadera.parsearFraccion(tablaMadreCtrl.text),
            largoCortePrincipalIn:
                CalculosMadera.parsearFraccion(cortePrinCtrl.text),
            largoCorteSecundarioIn:
                CalculosMadera.parsearFraccion(corteSecCtrl.text),
          );
          return AlertDialog(
            title: const Text('Optimizador de Cortes (Cero Merma)'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: tablaMadreCtrl,
                    onChanged: (_) => setStateDlg(() {}),
                    decoration: const InputDecoration(
                        labelText: 'Largo Tabla Almacén (ej. 96 o 108 in)'),
                  ),
                  TextField(
                    controller: cortePrinCtrl,
                    onChanged: (_) => setStateDlg(() {}),
                    decoration: const InputDecoration(
                        labelText: 'Corte Principal (ej. 40 o 48 in)'),
                  ),
                  TextField(
                    controller: corteSecCtrl,
                    onChanged: (_) => setStateDlg(() {}),
                    decoration: const InputDecoration(
                        labelText: 'Aprovechar sobrante en (ej. 4 in tacón)'),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.green.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.green.shade300),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            '• Cortes principales: ${res['piezas_principales']} pzas'),
                        Text(
                            '• Sobrante inicial: ${(res['sobrante_in'] as double).toStringAsFixed(2)}"'),
                        Text(
                            '• Piezas extra rescatadas: ${res['piezas_secundarias']} pzas'),
                        Text(
                            '• Merma final: ${(res['desperdicio_final_in'] as double).toStringAsFixed(2)}"'),
                        Text(
                          'Aprovechamiento: ${(res['aprovechamiento_pct'] as double).toStringAsFixed(1)}%',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1B5E20)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
                    IconButton(
         icon: const Icon(Icons.analytics_outlined),
         tooltip: '¿Qué puedo fabricar con mi Stock?',
         onPressed: () => Navigator.push(
           context,
           MaterialPageRoute(
             builder: (_) => const EstadisticasPage(tabInicial: 1),
           ),
         ),
       ),

              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cerrar')),
              
            ],
          );
        },
      ),
    );
  }

  Future<void> _terminarOrden(Map<String, dynamic> orden) async {
    final db = await DBHelper.database;
    final cant = numVal(orden, 'cantidad');
    await db.update(
      'ordenes_fabricacion',
      {'estatus': 'TERMINADA'},
      where: 'id = ?',
      whereArgs: [orden['id']],
    );
    await db.rawUpdate(
      'UPDATE modelos SET stock_terminado = COALESCE(stock_terminado, 0) + ? WHERE id = ?',
      [cant, orden['modelo_id']],
    );
    await NubeSync.sincronizarAhora();
    _cargarTodo();

    if (!mounted) return;
    final notasTaller = txt(orden, 'notas');
    await WhatsAppHelper.enviarReporte(
      context,
      '✅ *PRODUCCIÓN TERMINADA*\n'
      'Orden: *${txt(orden, 'folio')}*\n'
      'Modelo: ${txt(orden, 'mod_codigo')} - ${txt(orden, 'mod_nombre')}\n'
      'Ingreso a Producto Terminado: *+${cant.toStringAsFixed(0)} piezas*\n'
      '${notasTaller.isNotEmpty ? 'Taller: $notasTaller' : ''}',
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

    final planoBytes = await _capturarPlanoModelo(
      tipo: txt(orden, 'mod_tipo', def: 'Tarima'),
      largoIn: numVal(orden, 'mod_largo_in', def: 48.0),
      anchoIn: numVal(orden, 'mod_ancho_in', def: 40.0),
      altoIn: numVal(orden, 'mod_alto_in', def: 5.5),
    );

    await GeneradorPdf.imprimirOrdenFabricacion(
      orden,
      despieceAjustado,
      planoBytes: planoBytes,
    );
  }

  @override
  Widget build(BuildContext context) {
    final enOrdenes = _tabCtrl.index == 1;

    return Scaffold(
           appBar: AppBar(
        title: const Text('Modelos y Producción'),
        actions: [
          IconButton(
            icon: const Icon(Icons.sync),
            tooltip: 'Sincronizar Modelos con Nube',
            onPressed: () async {
              await NubeSync.sincronizarAhora(context: context);
              await _cargarTodo();
            },
          ),
          IconButton(
            icon: const Icon(Icons.content_cut),
            tooltip: 'Optimizador de Cortes de Madera',
            onPressed: _abrirOptimizadorCortes,
          ),
        ],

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
                          final hayStock = stockTerm > 0;
                          final costoTxt =
                              numVal(m, 'costo_total').toStringAsFixed(2);
                          final precioTxt =
                              numVal(m, 'precio_sugerido').toStringAsFixed(2);
                          return Card(
                            color: hayStock
                                ? Colors.green.shade50
                                : Colors.white,
                            margin: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        hayStock
                                            ? Icons.check_circle
                                            : Icons.inventory_2_outlined,
                                        color: hayStock
                                            ? Colors.green.shade700
                                            : Colors.grey,
                                        size: 18,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          '${txt(m, 'codigo')} - ${txt(m, 'nombre')}',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 15),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${txt(m, 'tipo')} (${numVal(m, 'largo_in')}" x ${numVal(m, 'ancho_in')}") | Terminado: ${stockTerm.toStringAsFixed(0)} pzas\nCosto Mat: \$$costoTxt | P. Sug: \$$precioTxt',
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      OutlinedButton.icon(
                                        icon: const Icon(Icons.copy, size: 16),
                                        label: const Text('Duplicar'),
                                        onPressed: () => _duplicarModelo(m),
                                      ),
                                      const SizedBox(width: 8),
                                      ElevatedButton.icon(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor:
                                              const Color(0xFF1B5E20),
                                          foregroundColor: Colors.white,
                                        ),
                                        icon: const Icon(Icons.play_arrow,
                                            size: 18),
                                        label: const Text('Producir'),
                                        onPressed: () =>
                                            _abrirFormularioOrdenFabricacion(
                                                modeloInicial: m),
                                      ),
                                    ],
                                  ),
                                ],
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
                          final notasTxt = txt(o, 'notas');
                          return Card(
                            margin: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            child: ListTile(
                              title: Text(
                                  '${txt(o, 'folio')} - ${txt(o, 'mod_nombre')}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                              subtitle: Text(
                                'Cant: $cantTxt pzas | Fecha: ${txt(o, 'fecha')} | ${txt(o, 'estatus')}'
                                '${notasTxt.isNotEmpty ? '\n$notasTxt' : ''}',
                              ),
                              isThreeLine: notasTxt.isNotEmpty,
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
                                    icon: const Icon(Icons.qr_code_2,
                                        color: Color(0xFF1B5E20)),
                                    tooltip: 'Etiqueta QR Lote / NIMF-15',
                                    onPressed: () =>
                                        EtiquetasQrPdf.imprimirEtiquetaLote(
                                            orden: o),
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
