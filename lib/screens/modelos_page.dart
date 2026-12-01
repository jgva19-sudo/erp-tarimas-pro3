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
  List<Map<String, dynamic>> _ordenesFab = [];
  bool _cargando = true;

  static const List<Map<String, String>> _tiposModelo = [
    {'nombre': 'Tarima Tacón', 'prefijo': 'TT'},
    {'nombre': 'Tarima Barrote Liso', 'prefijo': 'TBARLI'},
    {'nombre': 'Tarima Barrote Resaque', 'prefijo': 'TBARRE'},
    {'nombre': 'Huacal', 'prefijo': 'THUA'},
    {'nombre': 'Tarima Reciclada', 'prefijo': 'TREC'},
    {'nombre': 'Embalaje Especial', 'prefijo': 'TEMB'},
  ];

  static const List<String> _seccionesDespiece = [
    'Polín / Tacón',
    'Tabla Superior',
    'Tabla Inferior',
    'Barrote / Cargador',
    'Postes / Largueros',
    'Herrajes / Clavos',
  ];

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
    final mods = await db.query('modelos', orderBy: 'codigo ASC');
    final ofs = await db.rawQuery('''
      SELECT ofab.*, m.codigo as mod_codigo, m.nombre as mod_nombre,
             m.largo_in, m.ancho_in
      FROM ordenes_fabricacion ofab
      LEFT JOIN modelos m ON ofab.modelo_id = m.id
      ORDER BY ofab.id DESC
    ''');
    setState(() {
      _modelos = mods;
      _ordenesFab = ofs;
      _cargando = false;
    });
  }

  Map<String, double> _calcularConsumoRealRenglon(
      Map<String, dynamic> d, double cantTarimas) {
    final cantPiezasPorTarima = numVal(d, 'cantidad');
    final esMadera = txt(d, 'categoria') == 'Madera';
    final ptPorUnidadAlmacen = numVal(d, 'pies_tablares_unidad');
    final detalle = txt(d, 'detalle_corte');

    if (!esMadera || ptPorUnidadAlmacen <= 0) {
      final totalPzas = cantPiezasPorTarima * cantTarimas;
      return {'unidades_almacen': totalPzas, 'pies_tablares': 0.0};
    }

    double ptPorPiezaCortada = ptPorUnidadAlmacen;
    final matchCorte = RegExp(r'Corte:\s*([0-9./\s]+)"').firstMatch(detalle);
    if (matchCorte != null) {
      final largoCorteIn =
          CalculosMadera.parsearFraccion(matchCorte.group(1) ?? '');
      if (largoCorteIn > 0) {
        ptPorPiezaCortada = CalculosMadera.calcularPiesTablares(
          gruesoIn: numVal(d, 'grueso_in'),
          anchoIn: numVal(d, 'ancho_in'),
          largoIn: largoCorteIn,
        );
      }
    }

    final ptTotalesLote = ptPorPiezaCortada * cantPiezasPorTarima * cantTarimas;
    final unidadesAlmacen = ptTotalesLote / ptPorUnidadAlmacen;
    return {
      'unidades_almacen': unidadesAlmacen,
      'pies_tablares': ptTotalesLote,
    };
  }
  Future<void> _verPdfOrdenFabricacion(Map<String, dynamic> ofab) async {
    final db = await DBHelper.database;
    final cantLote = numVal(ofab, 'cantidad');
    final rawDespiece = await db.rawQuery('''
      SELECT mi.*, mp.codigo as mp_codigo, mp.nombre as mp_nombre,
             mp.categoria, mp.grueso_in, mp.ancho_in, mp.pies_tablares_unidad
      FROM modelo_items mi
      LEFT JOIN materia_prima mp ON mi.materia_prima_id = mp.id
      WHERE mi.modelo_id = ?
    ''', [ofab['modelo_id']]);

    final List<Map<String, dynamic>> despieceConPT = rawDespiece.map((d) {
      final calc = _calcularConsumoRealRenglon(d, cantLote);
      final ptTot = calc['pies_tablares']!;
      final unidAlm = calc['unidades_almacen']!;
      final textoTotal = ptTot > 0
          ? '${ptTot.toStringAsFixed(2)} PT (${unidAlm.toStringAsFixed(2)} pzas)'
          : '${unidAlm.toStringAsFixed(2)} pzas';

      return {
        ...d,
        'detalle_corte': '${txt(d, 'detalle_corte')} -> Req: $textoTotal',
      };
    }).toList();

    await GeneradorPdf.imprimirOrdenFabricacion(ofab, despieceConPT);
  }

  Future<List<String>> _verificarFaltantesMateriaPrima(
      int modeloId, double cantidad) async {
    final db = await DBHelper.database;
    final despiece = await db.rawQuery('''
      SELECT mi.*, mp.codigo, mp.nombre, mp.stock,
             mp.categoria, mp.grueso_in, mp.ancho_in, mp.pies_tablares_unidad
      FROM modelo_items mi
      LEFT JOIN materia_prima mp ON mi.materia_prima_id = mp.id
      WHERE mi.modelo_id = ?
    ''', [modeloId]);

    if (despiece.isEmpty) {
      return ['El modelo no tiene materiales asignados en su despiece.'];
    }

    final Map<String, double> reqUnidPorCod = {};
    final Map<String, double> reqPtPorCod = {};
    final Map<String, double> stockUnidPorCod = {};
    final Map<String, double> ptUnitPorCod = {};
    final Map<String, String> nombrePorCod = {};

    for (final d in despiece) {
      final cod = txt(d, 'codigo', def: 'SIN-COD');
      final calc = _calcularConsumoRealRenglon(d, cantidad);
      reqUnidPorCod[cod] =
          (reqUnidPorCod[cod] ?? 0.0) + calc['unidades_almacen']!;
      reqPtPorCod[cod] = (reqPtPorCod[cod] ?? 0.0) + calc['pies_tablares']!;
      stockUnidPorCod[cod] = numVal(d, 'stock');
      ptUnitPorCod[cod] = numVal(d, 'pies_tablares_unidad');
      nombrePorCod[cod] = txt(d, 'nombre');
    }

    final List<String> faltantes = [];
    reqUnidPorCod.forEach((cod, reqUnid) {
      final dispUnid = stockUnidPorCod[cod] ?? 0.0;
      if (dispUnid + 0.0001 < reqUnid) {
        final reqPt = reqPtPorCod[cod] ?? 0.0;
        final dispPt = dispUnid * (ptUnitPorCod[cod] ?? 0.0);
        if (reqPt > 0) {
          faltantes.add(
            '$cod (${nombrePorCod[cod]}): Requiere ${reqPt.toStringAsFixed(2)} PT (${reqUnid.toStringAsFixed(2)} tablas) | Disponible: ${dispPt.toStringAsFixed(2)} PT (${dispUnid.toStringAsFixed(2)} tablas)',
          );
        } else {
          faltantes.add(
            '$cod (${nombrePorCod[cod]}): Requiere ${reqUnid.toStringAsFixed(2)} | Disponible: ${dispUnid.toStringAsFixed(2)}',
          );
        }
      }
    });
    return faltantes;
  }
  Future<void> _nuevaOrdenFabricacion() async {
    final db = await DBHelper.database;
    if (_modelos.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content:
                Text('Primero registra al menos 1 modelo con su despiece.')),
      );
      return;
    }

    final folioOF = await DBHelper.generarFolioOF();
    int modeloId = _modelos.first['id'] as int;
    final cantCtrl = TextEditingController(text: '20');
    final notasCtrl = TextEditingController();

    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDlg) {
          final modSel = _modelos.firstWhere((e) => e['id'] == modeloId);
          final cant = double.tryParse(cantCtrl.text) ?? 0.0;
          final costoEst = numVal(modSel, 'costo_total') * cant;

          return AlertDialog(
            title: Text('Nueva Orden: $folioOF'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<int>(
                    value: modeloId,
                    isExpanded: true,
                    decoration:
                        const InputDecoration(labelText: 'Modelo a Fabricar'),
                    items: _modelos.map((m) {
                      return DropdownMenuItem<int>(
                        value: m['id'] as int,
                        child: Text('${txt(m, 'codigo')} - ${txt(m, 'nombre')}'),
                      );
                    }).toList(),
                    onChanged: (v) => setStateDlg(() => modeloId = v!),
                  ),
                  TextField(
                    controller: cantCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                        labelText: 'Cantidad a Producir (piezas)'),
                    onChanged: (_) => setStateDlg(() {}),
                  ),
                  TextField(
                    controller: notasCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Notas / Lote / Turno (Opcional)'),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(8),
                    color: Colors.green.shade50,
                    child: Text(
                      'Costo estimado de materia prima: \$${costoEst.toStringAsFixed(2)}',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancelar')),
              ElevatedButton(
                onPressed: () async {
                  final c = double.tryParse(cantCtrl.text) ?? 0.0;
                  if (c <= 0) return;

                  final faltantes =
                      await _verificarFaltantesMateriaPrima(modeloId, c);
                  if (faltantes.isNotEmpty) {
                    if (!ctx.mounted) return;
                    await showDialog(
                      context: ctx,
                      builder: (errCtx) => AlertDialog(
                        title: const Text('Materia Prima Insuficiente'),
                        content: Text(
                          'No se puede lanzar la orden porque falta material en almacén:\n\n• ${faltantes.join('\n• ')}',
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

                  final fecha = DateFormat('yyyy-MM-dd').format(DateTime.now());
                  await db.insert('ordenes_fabricacion', {
                    'folio': folioOF,
                    'modelo_id': modeloId,
                    'cantidad': c,
                    'fecha': fecha,
                    'estatus': 'EN PROCESO',
                    'notas': notasCtrl.text.trim(),
                  });

                  if (ctx.mounted) Navigator.pop(ctx);
                  _cargarTodo();

                  if (mounted) {
                    await WhatsAppHelper.enviarReporte(
                      context,
                      '🏭 *ORDEN DE FABRICACIÓN PROGRAMADA*\n'
                      'Folio: *$folioOF*\n'
                      'Modelo: ${txt(modSel, 'codigo')} - ${txt(modSel, 'nombre')}\n'
                      'Cantidad: ${c.toStringAsFixed(0)} pzas\n'
                      'Fecha: $fecha\n'
                      'Estatus: EN PROCESO',
                    );
                  }
                },
                child: const Text('Programar Orden'),
              ),
            ],
          );
        },
      ),
    );
  }
  Future<void> _completarOrdenFabricacion(Map<String, dynamic> orden) async {
    final db = await DBHelper.database;
    final cantProd = numVal(orden, 'cantidad');
    final modeloId = (orden['modelo_id'] as num).toInt();

    final faltantes =
        await _verificarFaltantesMateriaPrima(modeloId, cantProd);
    if (faltantes.isNotEmpty) {
      if (!mounted) return;
      await showDialog(
        context: context,
        builder: (errCtx) => AlertDialog(
          title: const Text('Materia Prima Insuficiente'),
          content: Text(
            'No hay suficiente materia prima en almacén para cerrar esta orden:\n\n• ${faltantes.join('\n• ')}',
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

    final despiece = await db.rawQuery('''
      SELECT mi.*, mp.categoria, mp.grueso_in, mp.ancho_in, mp.pies_tablares_unidad
      FROM modelo_items mi
      LEFT JOIN materia_prima mp ON mi.materia_prima_id = mp.id
      WHERE mi.modelo_id = ?
    ''', [modeloId]);

    double ptDescontadosTotales = 0.0;
    for (final d in despiece) {
      final calc = _calcularConsumoRealRenglon(d, cantProd);
      final unidDescontar = calc['unidades_almacen']!;
      ptDescontadosTotales += calc['pies_tablares']!;

      await db.rawUpdate(
        'UPDATE materia_prima SET stock = MAX(0, stock - ?) WHERE id = ?',
        [unidDescontar, d['materia_prima_id']],
      );
    }

    await db.rawUpdate(
      'UPDATE modelos SET stock_terminado = COALESCE(stock_terminado, 0) + ? WHERE id = ?',
      [cantProd, modeloId],
    );

    await db.update(
      'ordenes_fabricacion',
      {'estatus': 'TERMINADA'},
      where: 'id = ?',
      whereArgs: [orden['id']],
    );

    _cargarTodo();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${txt(orden, 'folio')} terminada: descontados ${ptDescontadosTotales.toStringAsFixed(2)} PT y sumadas ${cantProd.toStringAsFixed(0)} pzas a Producto Terminado.',
          ),
          backgroundColor: const Color(0xFF1B5E20),
        ),
      );

      await WhatsAppHelper.enviarReporte(
        context,
        '✅ *OF TERMINADA E INGRESADA A INVENTARIO*\n'
        'Orden: *${txt(orden, 'folio')}*\n'
        'Modelo: ${txt(orden, 'mod_codigo')} - ${txt(orden, 'mod_nombre')}\n'
        'Producido: ${cantProd.toStringAsFixed(0)} pzas listas\n'
        'Consumo Madera: ${ptDescontadosTotales.toStringAsFixed(2)} PT descontados',
      );
    }
  }
  Future<void> _abrirConstructorModelo(
      {Map<String, dynamic>? modeloExistente}) async {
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

    final esEdicion = modeloExistente != null;
    String tipoSeleccionado = esEdicion
        ? txt(modeloExistente, 'tipo', def: 'Tarima Tacón')
        : 'Tarima Tacón';

    String codigoInicial = esEdicion
        ? txt(modeloExistente, 'codigo')
        : await DBHelper.generarCodigoAscendente(
            tabla: 'modelos',
            prefijo: 'TT',
            inicio: 1000001,
          );

    final codCtrl = TextEditingController(text: codigoInicial);
    final nomCtrl = TextEditingController(
        text: esEdicion ? txt(modeloExistente, 'nombre') : 'Tarima Tacón ');
    final largoCtrl = TextEditingController(
        text: esEdicion ? numVal(modeloExistente, 'largo_in').toString() : '');
    final anchoCtrl = TextEditingController(
        text: esEdicion ? numVal(modeloExistente, 'ancho_in').toString() : '');
    final precioCtrl = TextEditingController(
        text: esEdicion
            ? numVal(modeloExistente, 'precio_sugerido').toString()
            : '');
    final stockTermCtrl = TextEditingController(
        text: esEdicion
            ? numVal(modeloExistente, 'stock_terminado').toString()
            : '0');

    List<Map<String, dynamic>> listaMateriales = [];
    if (esEdicion) {
      final previos = await db.rawQuery('''
        SELECT mi.*, mp.codigo as mp_codigo, mp.nombre as mp_nombre, mp.costo_unitario
        FROM modelo_items mi
        LEFT JOIN materia_prima mp ON mi.materia_prima_id = mp.id
        WHERE mi.modelo_id = ?
      ''', [modeloExistente['id']]);
      listaMateriales =
          previos.map((e) => Map<String, dynamic>.from(e)).toList();
    }

    String seccionActual = _seccionesDespiece.first;
    int mpId = materias.first['id'] as int;
    final largoCorteCtrl = TextEditingController();
    final cantCtrl = TextEditingController(text: '1');
    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateSheet) {
          double costoTotal = 0;
          for (final item in listaMateriales) {
            costoTotal += numVal(item, 'subtotal');
          }

          final mpActual = materias.firstWhere((e) => e['id'] == mpId);
          final esMaderaActual = txt(mpActual, 'categoria') == 'Madera';
          final largoCorteIn =
              CalculosMadera.parsearFraccion(largoCorteCtrl.text);
          final cantPiezas = CalculosMadera.parsearFraccion(cantCtrl.text);

          double costoUnitarioCalculado = numVal(mpActual, 'costo_unitario');
          double ptCorte = numVal(mpActual, 'pies_tablares_unidad');

          if (esMaderaActual && largoCorteIn > 0) {
            ptCorte = CalculosMadera.calcularPiesTablares(
              gruesoIn: numVal(mpActual, 'grueso_in'),
              anchoIn: numVal(mpActual, 'ancho_in'),
              largoIn: largoCorteIn,
            );
            costoUnitarioCalculado = CalculosMadera.calcularCostoMadera(
              piesTablares: ptCorte,
              costoPorPieTablar: numVal(mpActual, 'costo_pie_tablar'),
            );
          }
          final subtotalPreview =
              costoUnitarioCalculado * (cantPiezas > 0 ? cantPiezas : 0);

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
                    esEdicion
                        ? 'Editar Modelo y Despiece'
                        : 'Nuevo Modelo con Conversión de Cortes',
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  if (!esEdicion)
                    DropdownButtonFormField<String>(
                      value: tipoSeleccionado,
                      isExpanded: true,
                      decoration:
                          const InputDecoration(labelText: 'Tipo de Producto'),
                      items: _tiposModelo.map((t) {
                        return DropdownMenuItem<String>(
                          value: t['nombre'],
                          child: Text('${t['nombre']} (${t['prefijo']})'),
                        );
                      }).toList(),
                      onChanged: (v) async {
                        if (v == null) return;
                        final info =
                            _tiposModelo.firstWhere((e) => e['nombre'] == v);
                        final nuevoCod = await DBHelper.generarCodigoAscendente(
                          tabla: 'modelos',
                          prefijo: info['prefijo']!,
                          inicio: 1000001,
                        );
                        setStateSheet(() {
                          tipoSeleccionado = v;
                          codCtrl.text = nuevoCod;
                          nomCtrl.text = '$v ';
                        });
                      },
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: codCtrl,
                          decoration:
                              const InputDecoration(labelText: 'Código'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: nomCtrl,
                          decoration: const InputDecoration(
                              labelText: 'Nombre del Modelo'),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: largoCtrl,
                          decoration:
                              const InputDecoration(labelText: 'Largo"'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: anchoCtrl,
                          decoration:
                              const InputDecoration(labelText: 'Ancho"'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: precioCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration:
                              const InputDecoration(labelText: 'P. Venta (\$)'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: stockTermCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration:
                              const InputDecoration(labelText: 'Stock Term.'),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 18, thickness: 1.5),
                  const Text('AGREGAR MATERIALES POR SECCIÓN',
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1B5E20))),
                  DropdownButtonFormField<String>(
                    value: seccionActual,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Sección'),
                    items: _seccionesDespiece.map((s) {
                      return DropdownMenuItem<String>(value: s, child: Text(s));
                    }).toList(),
                    onChanged: (v) => setStateSheet(() => seccionActual = v!),
                  ),
                  DropdownButtonFormField<int>(
                    value: mpId,
                    isExpanded: true,
                    decoration:
                        const InputDecoration(labelText: 'Materia Prima'),
                    items: materias.map((m) {
                      final esMad = txt(m, 'categoria') == 'Madera';
                      return DropdownMenuItem<int>(
                        value: m['id'] as int,
                        child: Text(esMad
                            ? '${txt(m, 'codigo')} - ${txt(m, 'nombre')} (\$${numVal(m, 'costo_pie_tablar').toStringAsFixed(2)}/PT)'
                            : '${txt(m, 'codigo')} - ${txt(m, 'nombre')} (\$${numVal(m, 'costo_unitario').toStringAsFixed(4)}/pza)'),
                      );
                    }).toList(),
                    onChanged: (v) => setStateSheet(() {
                      mpId = v!;
                      largoCorteCtrl.clear();
                    }),
                  ),
                  Row(
                    children: [
                      if (esMaderaActual)
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: largoCorteCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Largo corte" (Ej. 5 o 40)',
                              helperText: 'Vacío = pieza entera',
                            ),
                            onChanged: (_) => setStateSheet(() {}),
                          ),
                        ),
                      if (esMaderaActual) const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: cantCtrl,
                          decoration: InputDecoration(
                            labelText:
                                esMaderaActual ? 'Piezas' : 'Cant. (Ej. 15)',
                          ),
                          onChanged: (_) => setStateSheet(() {}),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_circle,
                            color: Color(0xFF1B5E20), size: 36),
                        tooltip: 'Agregar a la lista',
                        onPressed: () {
                          if (cantPiezas <= 0) return;
                          final corteTexto = esMaderaActual && largoCorteIn > 0
                              ? '$seccionActual | Corte: ${largoCorteCtrl.text.trim()}" (${ptCorte.toStringAsFixed(3)} PT c/u)'
                              : '$seccionActual | \$${costoUnitarioCalculado.toStringAsFixed(4)} c/u';

                          setStateSheet(() {
                            listaMateriales.add({
                              'materia_prima_id': mpActual['id'],
                              'mp_codigo': txt(mpActual, 'codigo'),
                              'mp_nombre': txt(mpActual, 'nombre'),
                              'descripcion_pieza': txt(mpActual, 'nombre'),
                              'cantidad': cantPiezas,
                              'detalle_corte': corteTexto,
                              'subtotal': subtotalPreview,
                            });
                            largoCorteCtrl.clear();
                          });
                        },
                      ),
                    ],
                  ),
                  Text(
                    'Cálculo pieza: \$${costoUnitarioCalculado.toStringAsFixed(4)} c/u  ×  ${cantPiezas.toStringAsFixed(2)}  =  \$${subtotalPreview.toStringAsFixed(2)}',
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  ...listaMateriales.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final it = entry.value;
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                          '${numVal(it, 'cantidad')}x ${txt(it, 'mp_codigo')} ${txt(it, 'mp_nombre')}'),
                      subtitle: Text(txt(it, 'detalle_corte')),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('\$${numVal(it, 'subtotal').toStringAsFixed(2)}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold)),
                          IconButton(
                            icon: const Icon(Icons.delete,
                                color: Colors.red, size: 20),
                            onPressed: () => setStateSheet(
                                () => listaMateriales.removeAt(idx)),
                          ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    color: Colors.green.shade50,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Renglones: ${listaMateriales.length}'),
                        Text(
                            'COSTO TOTAL: \$${costoTotal.toStringAsFixed(2)}',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                                color: Color(0xFF1B5E20))),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () async {
                        if (nomCtrl.text.trim().isEmpty) return;
                        final datosModelo = {
                          'codigo': codCtrl.text.trim(),
                          'nombre': nomCtrl.text.trim(),
                          'tipo': tipoSeleccionado,
                          'largo_in':
                              CalculosMadera.parsearFraccion(largoCtrl.text),
                          'ancho_in':
                              CalculosMadera.parsearFraccion(anchoCtrl.text),
                          'costo_total': costoTotal,
                          'precio_sugerido':
                              double.tryParse(precioCtrl.text) ?? 0.0,
                          'stock_terminado':
                              double.tryParse(stockTermCtrl.text) ?? 0.0,
                        };

                        int modeloId;
                        if (esEdicion) {
                          modeloId = modeloExistente['id'] as int;
                          await db.update('modelos', datosModelo,
                              where: 'id = ?', whereArgs: [modeloId]);
                          await db.delete('modelo_items',
                              where: 'modelo_id = ?', whereArgs: [modeloId]);
                        } else {
                          modeloId = await db.insert('modelos', datosModelo);
                        }

                        for (final it in listaMateriales) {
                          await db.insert('modelo_items', {
                            'modelo_id': modeloId,
                            'materia_prima_id': it['materia_prima_id'],
                            'descripcion_pieza': txt(it, 'mp_nombre',
                                def: txt(it, 'descripcion_pieza')),
                            'cantidad': numVal(it, 'cantidad'),
                            'detalle_corte': txt(it, 'detalle_corte'),
                            'subtotal': numVal(it, 'subtotal'),
                          });
                        }

                        if (ctx.mounted) Navigator.pop(ctx);
                        _cargarTodo();
                      },
                      child: const Text('Guardar Modelo Completo'),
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
    final enCatalogo = _tabCtrl.index == 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Producción y Prod. Terminado'),
        bottom: TabBar(
          controller: _tabCtrl,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.amberAccent,
          tabs: const [
            Tab(icon: Icon(Icons.inventory), text: 'Modelos y Terminado'),
            Tab(
                icon: Icon(Icons.precision_manufacturing),
                text: 'Órdenes Fab. (OF)'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => enCatalogo
            ? _abrirConstructorModelo()
            : _nuevaOrdenFabricacion(),
        icon: const Icon(Icons.add),
        label: Text(enCatalogo ? 'Nuevo Modelo' : 'Orden Fabricación'),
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
                          return Card(
                            margin: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            child: ListTile(
                              title: Text(
                                  '${txt(m, 'codigo')} - ${txt(m, 'nombre')}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                              subtitle: Text(
                                '${txt(m, 'tipo')} | ${numVal(m, 'largo_in')}" x ${numVal(m, 'ancho_in')}"\nCosto Mat: \$${numVal(m, 'costo_total').toStringAsFixed(2)} | Sugerido: \$${numVal(m, 'precio_sugerido').toStringAsFixed(2)}',
                              ),
                              trailing: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '${stockTerm.toStringAsFixed(0)} LISTAS',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                      color: stockTerm > 0
                                          ? const Color(0xFF1B5E20)
                                          : Colors.grey,
                                    ),
                                  ),
                                  const Icon(Icons.edit_note,
                                      color: Color(0xFF1B5E20), size: 20),
                                ],
                              ),
                              onTap: () =>
                                  _abrirConstructorModelo(modeloExistente: m),
                            ),
                          );
                        },
                      ),
                _ordenesFab.isEmpty
                    ? const Center(
                        child:
                            Text('No hay órdenes de fabricación registradas.'))
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 80),
                        itemCount: _ordenesFab.length,
                        itemBuilder: (ctx, i) {
                          final ofab = _ordenesFab[i];
                          final enProceso =
                              txt(ofab, 'estatus') == 'EN PROCESO';
                          final notasTxt = txt(ofab, 'notas');
                          return Card(
                            margin: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${txt(ofab, 'folio')} | ${txt(ofab, 'mod_codigo')} - ${txt(ofab, 'mod_nombre')}',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 15),
                                        ),
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.picture_as_pdf,
                                            color: Colors.red),
                                        tooltip: 'Imprimir PDF Desglose OF',
                                        onPressed: () =>
                                            _verPdfOrdenFabricacion(ofab),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    'Cantidad: ${numVal(ofab, 'cantidad').toStringAsFixed(0)} pzas | Fecha: ${txt(ofab, 'fecha')} | Estatus: ${txt(ofab, 'estatus')}'
                                    '${notasTxt.isNotEmpty ? '\nNotas: $notasTxt' : ''}',
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                  if (enProceso) ...[
                                    const SizedBox(height: 8),
                                    SizedBox(
                                      width: double.infinity,
                                      child: ElevatedButton.icon(
                                        icon: const Icon(Icons.check_circle),
                                        label: const Text('OF Terminada'),
                                        onPressed: () =>
                                            _completarOrdenFabricacion(ofab),
                                      ),
                                    ),
                                  ],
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
