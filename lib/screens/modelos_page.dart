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

  Future<List<Map<String, dynamic>>> _obtenerDespieceConDimensiones(
      int modeloId) async {
    final db = await DBHelper.database;
    return await db.rawQuery('''
      SELECT mi.*, mp.codigo as mp_codigo, mp.nombre as mp_nombre,
             mp.categoria, mp.grueso_in, mp.ancho_in, mp.largo_in,
             mp.stock, mp.unidad
      FROM modelo_items mi
      LEFT JOIN materia_prima mp ON mi.materia_prima_id = mp.id
      WHERE mi.modelo_id = ?
    ''', [modeloId]);
  }

  Future<void> _verPdfOrdenFabricacion(Map<String, dynamic> ofab) async {
    final despiece = await _obtenerDespieceConDimensiones(
        (ofab['modelo_id'] as num).toInt());
    await GeneradorPdf.imprimirOrdenFabricacion(ofab, despiece);
  }
  Future<List<String>> _verificarFaltantesMateriaPrima(
      int modeloId, double cantidad) async {
    final despiece = await _obtenerDespieceConDimensiones(modeloId);
    if (despiece.isEmpty) {
      return ['El modelo no tiene materiales asignados en su despiece.'];
    }

    final Map<String, double> requeridoPorCodigo = {};
    final Map<String, double> stockPorCodigo = {};
    final Map<String, String> nombrePorCodigo = {};
    final Map<String, String> unidadPorCodigo = {};

    for (final d in despiece) {
      final cod = txt(d, 'mp_codigo', def: 'SIN-COD');
      final esMadera = txt(d, 'categoria') == 'Madera';
      final consumoUnitReal = GeneradorPdf.calcularConsumoRealUnitario(d);
      final req = consumoUnitReal * cantidad;

      requeridoPorCodigo[cod] = (requeridoPorCodigo[cod] ?? 0.0) + req;
      stockPorCodigo[cod] = numVal(d, 'stock');
      nombrePorCodigo[cod] = txt(d, 'mp_nombre');
      unidadPorCodigo[cod] = esMadera ? 'PT' : txt(d, 'unidad', def: 'pzas');
    }

    final List<String> faltantes = [];
    requeridoPorCodigo.forEach((cod, reqTotal) {
      final disp = stockPorCodigo[cod] ?? 0.0;
      final unid = unidadPorCodigo[cod] ?? '';
      if (disp + 0.0001 < reqTotal) {
        faltantes.add(
          '$cod (${nombrePorCodigo[cod]}): Requiere ${reqTotal.toStringAsFixed(2)} $unid | Disponible: ${disp.toStringAsFixed(2)} $unid',
        );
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
    double ptPorTarima = 0.0;

    Future<void> recalcularPTModelo(int mId) async {
      final desp = await _obtenerDespieceConDimensiones(mId);
      double suma = 0.0;
      for (final d in desp) {
        if (txt(d, 'categoria') == 'Madera') {
          suma += GeneradorPdf.calcularConsumoRealUnitario(d);
        }
      }
      ptPorTarima = suma;
    }

    await recalcularPTModelo(modeloId);

    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDlg) {
          final modSel = _modelos.firstWhere((e) => e['id'] == modeloId);
          final cant = double.tryParse(cantCtrl.text) ?? 0.0;
          final costoEst = numVal(modSel, 'costo_total') * cant;
          final totalPTLote = ptPorTarima * cant;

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
                    onChanged: (v) async {
                      if (v == null) return;
                      await recalcularPTModelo(v);
                      setStateDlg(() => modeloId = v);
                    },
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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Madera por tarima: ${ptPorTarima.toStringAsFixed(3)} PT',
                          style: const TextStyle(fontSize: 12),
                        ),
                        Text(
                          'Total madera lote: ${totalPTLote.toStringAsFixed(2)} PT',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: Color(0xFF1B5E20)),
                        ),
                        Text(
                          'Costo estimado MP: \$${costoEst.toStringAsFixed(2)}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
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
                          'No se puede lanzar la orden de fabricación porque falta material en almacén:\n\n• ${faltantes.join('\n• ')}',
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
                      'Cantidad: ${c.toStringAsFixed(0)} pzas (${totalPTLote.toStringAsFixed(2)} PT)\n'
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

    final despiece = await _obtenerDespieceConDimensiones(modeloId);
    double totalPTDescontado = 0.0;

    for (final d in despiece) {
      final consumoUnitReal = GeneradorPdf.calcularConsumoRealUnitario(d);
      final consumoTotalAlmacen = consumoUnitReal * cantProd;
      if (txt(d, 'categoria') == 'Madera') {
        totalPTDescontado += consumoTotalAlmacen;
      }

      await db.rawUpdate(
        'UPDATE materia_prima SET stock = MAX(0, stock - ?) WHERE id = ?',
        [consumoTotalAlmacen, d['materia_prima_id']],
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
            '${txt(orden, 'folio')} terminada: se descontaron ${totalPTDescontado.toStringAsFixed(2)} PT y se sumaron ${cantProd.toStringAsFixed(0)} pzas a Producto Terminado.',
          ),
          backgroundColor: const Color(0xFF1B5E20),
        ),
      );

      await WhatsAppHelper.enviarReporte(
        context,
        '✅ *OF TERMINADA E INGRESADA A INVENTARIO*\n'
        'Orden: *${txt(orden, 'folio')}*\n'
        'Modelo: ${txt(orden, 'mod_codigo')} - ${txt(orden, 'mod_nombre')}\n'
        'Producido: ${cantProd.toStringAsFixed(0)} pzas listas en Producto Terminado\n'
        'Madera descontada de almacén: ${totalPTDescontado.toStringAsFixed(2)} PT',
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
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 6),
                    padding: const EdgeInsets.all(6),
                    color: Colors.amber.shade50,
                    child: Text(
                      'Cálculo pieza: \$${costoUnitarioCalculado.toStringAsFixed(4)} c/u  ×  ${cantPiezas.toStringAsFixed(2)}  =  \$${subtotalPreview.toStringAsFixed(2)}',
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (listaMateriales.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text('Aún no has agregado materiales a la lista.',
                          style: TextStyle(color: Colors.grey)),
                    )
                  else
                    Container(
                      constraints: const BoxConstraints(maxHeight: 160),
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.grey.shade300),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: listaMateriales.length,
                        itemBuilder: (ctx, idx) {
                          final it = listaMateriales[idx];
                          return ListTile(
                            dense: true,
                            title: Text(
                                '${numVal(it, 'cantidad')}x ${txt(it, 'mp_codigo')} ${txt(it, 'mp_nombre')}'),
                            subtitle: Text(txt(it, 'detalle_corte')),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                    '\$${numVal(it, 'subtotal').toStringAsFixed(2)}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold)),
                                IconButton(
                                  icon: const Icon(Icons.delete,
                                      color: Colors.red, size: 20),
                                  onPressed: () {
                                    setStateSheet(() {
                                      listaMateriales.removeAt(idx);
                                    });
                                  },
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
