import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../db/db_helper.dart';
import '../utils/calculos_madera.dart';
import '../utils/generador_pdf.dart';
import '../utils/ingenieria_tarimas.dart';
import '../utils/nube_sync.dart';
import '../utils/whatsapp_helper.dart';
import '../widgets/modelador_3d_tarima.dart';

class CotizadorPage extends StatefulWidget {
  const CotizadorPage({super.key});

  @override
  State<CotizadorPage> createState() => _CotizadorPageState();
}

class _CotizadorPageState extends State<CotizadorPage> {
  List<Map<String, dynamic>> _cotizaciones = [];
  bool _cargando = true;

  static const List<Map<String, String>> _tiposProducto = [
    {'nombre': 'Tarima Tacón', 'prefijo': 'TT'},
    {'nombre': 'Tarima Barrote Liso', 'prefijo': 'TBARLI'},
    {'nombre': 'Tarima Barrote Resaque', 'prefijo': 'TBARRE'},
    {'nombre': 'Huacal', 'prefijo': 'THUA'},
    {'nombre': 'Tarima Reciclada', 'prefijo': 'TREC'},
    {'nombre': 'Embalaje Especial', 'prefijo': 'TEMB'},
  ];

  @override
  void initState() {
    super.initState();
    _cargarCotizaciones();
  }

  Future<void> _cargarCotizaciones() async {
    final db = await DBHelper.database;
    final data = await db.query('cotizaciones', orderBy: 'id DESC');
    if (mounted) {
      setState(() {
        _cotizaciones = data;
        _cargando = false;
      });
    }
  }

  Map<String, dynamic> _decodificarInterno(Map<String, dynamic> cot) {
    final raw = txt(cot, 'tipo_producto');
    if (raw.startsWith('{')) {
      try {
        return jsonDecode(raw) as Map<String, dynamic>;
      } catch (_) {}
    }
    return {'tipo': raw};
  }

  Future<void> _aprobarYCrearModelo(Map<String, dynamic> cot) async {
    final decoded = _decodificarInterno(cot);
    final tipoNombre = decoded['tipo']?.toString() ?? 'Tarima Tacón';
    final infoTipo = _tiposProducto.firstWhere(
      (e) => e['nombre'] == tipoNombre,
      orElse: () => _tiposProducto.first,
    );

    final nuevoCodigo = await DBHelper.generarCodigoAscendente(
      tabla: 'modelos',
      prefijo: infoTipo['prefijo']!,
      inicio: 1000001,
    );

    final listaItems = (decoded['items'] as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    double costoMatTotal = 0.0;
    for (final it in listaItems) {
      costoMatTotal += numVal(it, 'subtotal');
    }

    final db = await DBHelper.database;
    final modeloId = await db.insert('modelos', {
      'codigo': nuevoCodigo,
      'nombre': txt(cot, 'nombre_proyecto'),
      'tipo': tipoNombre,
      'largo_in': numVal(cot, 'largo_in'),
      'ancho_in': numVal(cot, 'ancho_in'),
      'alto_in': numVal(cot, 'alto_in'),
      'costo_total': costoMatTotal,
      'precio_sugerido': numVal(cot, 'precio_sin_iva'),
      'stock_terminado': 0.0,
    });

    for (final it in listaItems) {
      int mpId = (it['materia_prima_id'] as num?)?.toInt() ?? 0;
      if (mpId == 0 && txt(it, 'mp_codigo').isNotEmpty) {
        final buscarMp = await db.query(
          'materia_prima',
          where: 'codigo = ?',
          whereArgs: [txt(it, 'mp_codigo')],
        );
        if (buscarMp.isNotEmpty) {
          mpId = (buscarMp.first['id'] as num).toInt();
        }
      }

      await db.insert('modelo_items', {
        'modelo_id': modeloId,
        'materia_prima_id': mpId,
        'descripcion_pieza':
            txt(it, 'mp_nombre', def: txt(it, 'descripcion_pieza')),
        'cantidad': numVal(it, 'cantidad'),
        'detalle_corte': txt(it, 'detalle_corte'),
        'subtotal': numVal(it, 'subtotal'),
      });
    }

    decoded['aprobada'] = true;
    decoded['modelo_codigo'] = nuevoCodigo;
    await db.update(
      'cotizaciones',
      {'tipo_producto': jsonEncode(decoded)},
      where: 'id = ?',
      whereArgs: [cot['id']],
    );

    await NubeSync.sincronizarAhora();
    _cargarCotizaciones();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Modelo creado como $nuevoCodigo'),
          backgroundColor: const Color(0xFF1B5E20),
        ),
      );
      await WhatsAppHelper.enviarReporte(
        context,
        'COTIZACIÓN APROBADA PARA PRODUCCIÓN\n'
        'Cotización: #${txt(cot, 'folio')}\n'
        'Cliente: ${txt(cot, 'cliente_nombre')}\n'
        'Nuevo Modelo: $nuevoCodigo (${txt(cot, 'nombre_proyecto')})\n'
        'Precio Unit. s/IVA: \$${numVal(cot, 'precio_sin_iva').toStringAsFixed(2)}',
      );
    }
  }
  Future<void> _duplicarCotizacion(Map<String, dynamic> cot) async {
    final db = await DBHelper.database;
    final nuevoFolio = await DBHelper.generarFolioDiario('cotizaciones');
    final fechaHoy = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final interno = _decodificarInterno(cot);
    interno['aprobada'] = false;
    interno['modelo_codigo'] = '';

    await db.insert('cotizaciones', {
      'folio': nuevoFolio,
      'cliente_nombre': txt(cot, 'cliente_nombre'),
      'modelo_id': 0,
      'nombre_proyecto': '${txt(cot, 'nombre_proyecto')} (Copia)',
      'tipo_producto': jsonEncode(interno),
      'largo_in': numVal(cot, 'largo_in'),
      'ancho_in': numVal(cot, 'ancho_in'),
      'alto_in': numVal(cot, 'alto_in'),
      'fecha': fechaHoy,
      'precio_sin_iva': numVal(cot, 'precio_sin_iva'),
      'iva': numVal(cot, 'iva'),
      'total_con_iva': numVal(cot, 'total_con_iva'),
    });

    await NubeSync.sincronizarAhora();
    await _cargarCotizaciones();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Cotización duplicada como #$nuevoFolio'),
          backgroundColor: const Color(0xFF1B5E20),
        ),
      );
    }
  }

  Future<void> _convertirCotizacionAVenta(Map<String, dynamic> cot) async {
    final cantCtrl = TextEditingController(text: '10');
    final db = await DBHelper.database;
    final interno = _decodificarInterno(cot);
    final codModelo = interno['modelo_codigo']?.toString() ?? '';

    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Pasar Cotización #${txt(cot, 'folio')} a Venta'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Cliente: ${txt(cot, 'cliente_nombre')}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            Text('Modelo: ${txt(cot, 'nombre_proyecto')}'),
            Text(
                'Precio Unit. s/IVA: \$${numVal(cot, 'precio_sin_iva').toStringAsFixed(2)}'),
            const SizedBox(height: 10),
            TextField(
              controller: cantCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Cantidad de piezas a vender',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1B5E20),
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              final cant = double.tryParse(cantCtrl.text) ?? 0;
              if (cant <= 0) return;

              int? modeloId;
              if (codModelo.isNotEmpty) {
                final resMod = await db.query('modelos',
                    where: 'codigo = ?', whereArgs: [codModelo]);
                if (resMod.isNotEmpty) {
                  final disp = numVal(resMod.first, 'stock_terminado');
                  if (cant > disp) {
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(
                          content: Text(
                              'VENTA BLOQUEADA: Solo hay ${disp.toStringAsFixed(0)} pzas terminadas de $codModelo.'),
                          backgroundColor: Colors.red.shade700,
                        ),
                      );
                    }
                    return;
                  }
                  modeloId = resMod.first['id'] as int;
                }
              }

              final cliRes = await db.query('clientes',
                  where: 'nombre = ?',
                  whereArgs: [txt(cot, 'cliente_nombre')]);
              final cli =
                  cliRes.isNotEmpty ? cliRes.first : <String, dynamic>{};

              final pUnit = numVal(cot, 'precio_sin_iva');
              final sub = cant * pUnit;
              final iva = sub * 0.16;
              final total = sub + iva;
              final folioVenta =
                  'V-${DateFormat('yyMMddHHmm').format(DateTime.now())}';
              final fechaHoy = DateFormat('yyyy-MM-dd').format(DateTime.now());

              final ventaId = await db.insert('ventas', {
                'folio': folioVenta,
                'cliente_id': cli['id'] ?? 0,
                'cliente_nombre': txt(cot, 'cliente_nombre'),
                'cliente_rfc': txt(cli, 'rfc'),
                'cliente_cp': txt(cli, 'cp'),
                'direccion_entrega': txt(cli, 'direccion_entrega'),
                'regimen_receptor': txt(cli, 'regimen_fiscal',
                    def: '601 - General de Ley Personas Morales'),
                'uso_cfdi': txt(cli, 'uso_cfdi',
                    def: 'G01 - Adquisición de mercancías'),
                'forma_pago': '03 - Transferencia electrónica de fondos',
                'metodo_pago': 'PUE - Pago en una sola exhibición',
                'uuid_sat': '',
                'fecha': fechaHoy,
                'estatus': 'PENDIENTE PAGO',
                'subtotal': sub,
                'iva': iva,
                'total': total,
              });

              await db.insert('venta_items', {
                'venta_id': ventaId,
                'modelo_id': modeloId,
                'descripcion':
                    '${codModelo.isNotEmpty ? '$codModelo - ' : ''}${txt(cot, 'nombre_proyecto')}',
                'cantidad': cant,
                'precio_unitario': pUnit,
                'subtotal': sub,
              });

              if (modeloId != null) {
                await db.rawUpdate(
                  'UPDATE modelos SET stock_terminado = MAX(0, COALESCE(stock_terminado, 0) - ?) WHERE id = ?',
                  [cant, modeloId],
                );
              }

              await NubeSync.sincronizarAhora();
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                        'Venta #$folioVenta creada por \$${total.toStringAsFixed(2)}. Lista en Ventas / Siigo.'),
                    backgroundColor: const Color(0xFF1B5E20),
                  ),
                );
              }
            },
            child: const Text('Generar Venta'),
          ),
        ],
      ),
    );
  }

  Future<void> _exportarPdfCon3D(
    Map<String, dynamic> cot, {
    bool compartirDirecto = false,
  }) async {
    final decoded = _decodificarInterno(cot);
    final tipoLimpio = decoded['tipo']?.toString() ?? txt(cot, 'tipo_producto');
    final tablasSup = (decoded['tablas_sup'] as num?)?.toInt() ?? 7;
    final tablasInf = (decoded['tablas_inf'] as num?)?.toInt() ?? 3;
    final cantSoportes = (decoded['cant_soportes'] as num?)?.toInt() ?? 9;
    final tablasSoporte = (decoded['tablas_soporte'] as num?)?.toInt() ?? 3;
    final captureKey = GlobalKey();

    if (!mounted) return;
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        Future.delayed(const Duration(milliseconds: 350), () async {
          final imgBytes = await Modelador3DTarima.capturarImagen(captureKey);
          if (ctx.mounted) Navigator.pop(ctx);

          final datosPdf = Map<String, dynamic>.from(cot);
          datosPdf['tipo_limpio'] = tipoLimpio;
          datosPdf['dirigido_a'] = decoded['dirigido_a']?.toString() ?? '';
          datosPdf['condiciones_pago'] =
              decoded['condiciones_pago']?.toString() ??
                  '50% anticipo al confirmar pedido y 50% contra entrega.';

          final items = (decoded['items'] as List<dynamic>? ?? [])
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();

          await GeneradorPdf.imprimirCotizacion(
            datosPdf,
            items,
            compartirDirecto,
            imgBytes,
          );
        });

        return AlertDialog(
          title: const Text('Generando Plano 3D...'),
          content: SizedBox(
            width: 320,
            child: Modelador3DTarima(
              boundaryKey: captureKey,
              tipoProducto: tipoLimpio,
              largoIn: numVal(cot, 'largo_in', def: 48),
              anchoIn: numVal(cot, 'ancho_in', def: 40),
              altoIn: numVal(cot, 'alto_in'),
              tablasSup: tablasSup,
              tablasInf: tablasInf,
              cantSoportes: cantSoportes,
              tablasSoporte: tablasSoporte,
            ),
          ),
        );
      },
    );
  }

  Future<void> _abrirFormularioCotizacion({
    Map<String, dynamic>? cotExistente,
  }) async {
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

    final esEdicion = cotExistente != null;
    final datosInternos =
        esEdicion ? _decodificarInterno(cotExistente) : <String, dynamic>{};

    final nombresTipos = _tiposProducto.map((e) => e['nombre']!).toList();
    String tipoProducto =
        datosInternos['tipo']?.toString() ?? nombresTipos.first;
    if (!nombresTipos.contains(tipoProducto)) {
      tipoProducto = nombresTipos.first;
    }

    final clienteCtrl = TextEditingController(
        text: esEdicion ? txt(cotExistente, 'cliente_nombre') : '');
    final dirigidoACtrl = TextEditingController(
        text: datosInternos['dirigido_a']?.toString() ?? '');
    final proyectoCtrl = TextEditingController(
        text: esEdicion ? txt(cotExistente, 'nombre_proyecto') : '');
    final largoGralCtrl = TextEditingController(
        text: esEdicion && numVal(cotExistente, 'largo_in') > 0
            ? numVal(cotExistente, 'largo_in').toString()
            : '48');
    final anchoGralCtrl = TextEditingController(
        text: esEdicion && numVal(cotExistente, 'ancho_in') > 0
            ? numVal(cotExistente, 'ancho_in').toString()
            : '40');
    final altoGralCtrl = TextEditingController(
        text: esEdicion && numVal(cotExistente, 'alto_in') > 0
            ? numVal(cotExistente, 'alto_in').toString()
            : '36');

    int tablasSup3D = (datosInternos['tablas_sup'] as num?)?.toInt() ?? 7;
    int tablasInf3D = (datosInternos['tablas_inf'] as num?)?.toInt() ?? 3;
    int cantSoportes3D = (datosInternos['cant_soportes'] as num?)?.toInt() ?? 9;
    int tablasSoporte3D =
        (datosInternos['tablas_soporte'] as num?)?.toInt() ?? 3;

    final condicionesPagoCtrl = TextEditingController(
        text: datosInternos['condiciones_pago']?.toString() ??
            '50% anticipo al confirmar pedido y 50% contra entrega.');

    int mpId = materias.first['id'] as int;
    final largoCorteCtrl = TextEditingController();
    final cantCtrl = TextEditingController(text: '1');

    List<Map<String, dynamic>> materialesCot = [];
    if (datosInternos['items'] is List) {
      materialesCot = (datosInternos['items'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    }

    final transporteCtrl = TextEditingController(
        text: (datosInternos['transporte'] ?? 0).toString());
    final certificacionCtrl = TextEditingController(
        text: (datosInternos['certificacion'] ?? 0).toString());
    final utilidadPctCtrl = TextEditingController(
        text: (datosInternos['utilidad_pct'] ?? 30).toString());

    bool precioManualActivo = datosInternos['precio_manual'] == true;
    final precioFinalCtrl = TextEditingController(
      text: esEdicion
          ? numVal(cotExistente, 'precio_sin_iva').toStringAsFixed(2)
          : '0.00',
    );

    final boundary3DKey = GlobalKey();

    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateSheet) {
          final esHuacal = tipoProducto.toLowerCase().contains('huacal') ||
              tipoProducto.toLowerCase().contains('embalaje');

          final largo3D = CalculosMadera.parsearFraccion(largoGralCtrl.text);
          final ancho3D = CalculosMadera.parsearFraccion(anchoGralCtrl.text);
          final alto3D =
              esHuacal ? CalculosMadera.parsearFraccion(altoGralCtrl.text) : 0.0;

          double costoMaterialesConIva = 0;
          for (final it in materialesCot) {
            costoMaterialesConIva += numVal(it, 'subtotal');
          }
          final desgloseMat =
              CalculosMadera.desglosarIvaIncluido(costoMaterialesConIva);
          final costoMateriales = desgloseMat['subtotal']!;

          final mpActual = materias.firstWhere((e) => e['id'] == mpId);
          final esMaderaActual = txt(mpActual, 'categoria') == 'Madera';
          final largoCorteIn =
              CalculosMadera.parsearFraccion(largoCorteCtrl.text);
          final cantPiezas = CalculosMadera.parsearFraccion(cantCtrl.text);

          double cUnitPreview = numVal(mpActual, 'costo_unitario');
          double ptPreview = numVal(mpActual, 'pies_tablares_unidad');

          if (esMaderaActual && largoCorteIn > 0) {
            ptPreview = CalculosMadera.calcularPiesTablares(
              gruesoIn: numVal(mpActual, 'grueso_in'),
              anchoIn: numVal(mpActual, 'ancho_in'),
              largoIn: largoCorteIn,
            );
            final cPt = numVal(mpActual, 'costo_pie_tablar');
            if (cPt > 0) {
              cUnitPreview = ptPreview * cPt;
            } else if (numVal(mpActual, 'largo_in') > 0) {
              cUnitPreview = numVal(mpActual, 'costo_unitario') *
                  (largoCorteIn / numVal(mpActual, 'largo_in'));
            }
          }

          final transporte =
              CalculosMadera.parsearFraccion(transporteCtrl.text);
          final certificacion =
              CalculosMadera.parsearFraccion(certificacionCtrl.text);
          final costoBaseTotal = costoMateriales + transporte + certificacion;
          final margenPct =
              CalculosMadera.parsearFraccion(utilidadPctCtrl.text);

          final precioSugeridoSinIva =
              costoBaseTotal * (1 + (margenPct / 100));
          if (!precioManualActivo) {
            precioFinalCtrl.text = precioSugeridoSinIva.toStringAsFixed(2);
          }

          final precioSinIvaFinal =
              CalculosMadera.parsearFraccion(precioFinalCtrl.text);
          final ivaFinal = precioSinIvaFinal * 0.16;
          final totalConIvaFinal = precioSinIvaFinal + ivaFinal;
          return Padding(
            padding: EdgeInsets.only(
              left: 14,
              right: 14,
              top: 12,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 14,
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        esEdicion
                            ? 'Editar Cotización #${txt(cotExistente, 'folio')}'
                            : 'Nueva Cotización con Modelador 3D',
                        style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1B5E20)),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Modelador3DTarima(
                    boundaryKey: boundary3DKey,
                    tipoProducto: tipoProducto,
                    largoIn: largo3D,
                    anchoIn: ancho3D,
                    altoIn: alto3D,
                    tablasSup: tablasSup3D,
                    tablasInf: tablasInf3D,
                    cantSoportes: cantSoportes3D,
                    tablasSoporte: tablasSoporte3D,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            const Text('Tablas Sup:',
                                style: TextStyle(fontSize: 11.5)),
                            IconButton(
                              icon: const Icon(Icons.remove_circle_outline,
                                  size: 18),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => setStateSheet(() {
                                if (tablasSup3D > 1) tablasSup3D--;
                              }),
                            ),
                            Text('$tablasSup3D',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold)),
                            IconButton(
                              icon: const Icon(Icons.add_circle_outline,
                                  size: 18),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => setStateSheet(() {
                                if (tablasSup3D < 20) tablasSup3D++;
                              }),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Row(
                          children: [
                            const Text('Tablas Inf:',
                                style: TextStyle(fontSize: 11.5)),
                            IconButton(
                              icon: const Icon(Icons.remove_circle_outline,
                                  size: 18),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => setStateSheet(() {
                                if (tablasInf3D > 0) tablasInf3D--;
                              }),
                            ),
                            Text('$tablasInf3D',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold)),
                            IconButton(
                              icon: const Icon(Icons.add_circle_outline,
                                  size: 18),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => setStateSheet(() {
                                if (tablasInf3D < 10) tablasInf3D++;
                              }),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Text(
                                tipoProducto.toLowerCase().contains('tac')
                                    ? 'Tacones:'
                                    : 'Barrotes:',
                                style: const TextStyle(fontSize: 11.5)),
                            IconButton(
                              icon: const Icon(Icons.remove_circle_outline,
                                  size: 18),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => setStateSheet(() {
                                if (cantSoportes3D > 2) cantSoportes3D--;
                              }),
                            ),
                            Text('$cantSoportes3D',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold)),
                            IconButton(
                              icon: const Icon(Icons.add_circle_outline,
                                  size: 18),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => setStateSheet(() {
                                if (cantSoportes3D < 16) cantSoportes3D++;
                              }),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Row(
                          children: [
                            const Text('Soporte:',
                                style: TextStyle(fontSize: 11.5)),
                            IconButton(
                              icon: const Icon(Icons.remove_circle_outline,
                                  size: 18),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => setStateSheet(() {
                                if (tablasSoporte3D > 0) tablasSoporte3D--;
                              }),
                            ),
                            Text('$tablasSoporte3D',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold)),
                            IconButton(
                              icon: const Icon(Icons.add_circle_outline,
                                  size: 18),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => setStateSheet(() {
                                if (tablasSoporte3D < 6) tablasSoporte3D++;
                              }),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (esHuacal)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: ActionChip(
                        avatar: const Icon(Icons.two_wheeler, size: 16),
                        label: const Text(
                            'Aplicar medida Huacal Moto (Ancho 90 cm / 35.4")'),
                        onPressed: () => setStateSheet(() {
                          anchoGralCtrl.text = '35.43';
                          if (proyectoCtrl.text.trim().isEmpty) {
                            proyectoCtrl.text = 'Huacal Envío Motocicleta';
                          }
                        }),
                      ),
                    ),
                  DropdownButtonFormField<String>(
                    value: tipoProducto,
                    decoration: const InputDecoration(
                      labelText: 'Tipo de Estructura',
                      border: OutlineInputBorder(),
                    ),
                    items: nombresTipos
                        .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                        .toList(),
                    onChanged: (v) => setStateSheet(() {
                      tipoProducto = v ?? tipoProducto;
                      if (tipoProducto.toLowerCase().contains('tac')) {
                        cantSoportes3D = 9;
                        tablasSoporte3D = 3;
                      } else {
                        cantSoportes3D = 3;
                        tablasSoporte3D = 0;
                      }
                    }),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: clienteCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Empresa / Cliente',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: dirigidoACtrl,
                          decoration: const InputDecoration(
                            labelText: 'Dirigido a (Contacto)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: proyectoCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nombre del Proyecto / Modelo',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: largoGralCtrl,
                          onChanged: (_) => setStateSheet(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Largo (in)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: anchoGralCtrl,
                          onChanged: (_) => setStateSheet(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Ancho (in)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      if (esHuacal) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: altoGralCtrl,
                            onChanged: (_) => setStateSheet(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Alto (in)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const Divider(height: 20),
                  DropdownButtonFormField<int>(
                    value: mpId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Seleccionar Material',
                      border: OutlineInputBorder(),
                    ),
                    items: materias
                        .map((m) => DropdownMenuItem<int>(
                              value: m['id'] as int,
                              child: Text(
                                '${txt(m, 'codigo')} - ${txt(m, 'nombre')} (\$${numVal(m, 'costo_unitario').toStringAsFixed(4)})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ))
                        .toList(),
                    onChanged: (v) => setStateSheet(() => mpId = v ?? mpId),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      if (esMaderaActual) ...[
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: largoCorteCtrl,
                            onChanged: (_) => setStateSheet(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Corte Largo (in)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: cantCtrl,
                          onChanged: (_) => setStateSheet(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Cant. Piezas',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1B5E20),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 15),
                        ),
                        icon: const Icon(Icons.add),
                        label: const Text('Agregar'),
                        onPressed: () {
                          if (cantPiezas <= 0) return;
                          final sub = cUnitPreview * cantPiezas;
                          setStateSheet(() {
                            materialesCot.add({
                              'materia_prima_id': mpId,
                              'mp_codigo': txt(mpActual, 'codigo'),
                              'mp_nombre': txt(mpActual, 'nombre'),
                              'cantidad': cantPiezas,
                              'detalle_corte': esMaderaActual && largoCorteIn > 0
                                  ? 'Corte ${largoCorteCtrl.text.trim()}" (${ptPreview.toStringAsFixed(3)} PT)'
                                  : 'Pieza directa',
                              'subtotal': sub,
                            });
                            largoCorteCtrl.clear();
                            cantCtrl.text = '1';
                          });
                        },
                      ),
                    ],
                  ),
                  if (materialesCot.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    ...materialesCot.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final it = entry.value;
                      return Card(
                        margin: const EdgeInsets.symmetric(vertical: 3),
                        child: ListTile(
                          dense: true,
                          title: Text(
                              '${txt(it, 'mp_codigo')} - ${txt(it, 'mp_nombre')} (x${numVal(it, 'cantidad')})'),
                          subtitle: Text(
                              '${txt(it, 'detalle_corte')} | Subtotal: \$${numVal(it, 'subtotal').toStringAsFixed(2)}'),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete,
                                color: Colors.red, size: 20),
                            onPressed: () =>
                                setStateSheet(() => materialesCot.removeAt(idx)),
                          ),
                        ),
                      );
                    }),
                  ],
                  const Divider(height: 20),
                  Align(
                    alignment: Alignment.centerRight,
                    child: ActionChip(
                      avatar: const Icon(Icons.local_shipping,
                          size: 16, color: Color(0xFF1B5E20)),
                      label: const Text('Calcular Flete por Cubicaje Camión',
                          style: TextStyle(fontSize: 11.5)),
                      onPressed: () async {
                        String unidadSel =
                            IngenieriaTarimas.unidadesTransporte.keys.first;
                        final fleteManualCtrl = TextEditingController();
                        await showDialog(
                          context: ctx,
                          builder: (dCtx) => StatefulBuilder(
                            builder: (dCtx, setStateDlg) {
                              final cub = IngenieriaTarimas.calcularCubicaje(
                                tipoUnidad: unidadSel,
                                largoPiezaIn: largo3D,
                                anchoPiezaIn: ancho3D,
                                altoPiezaIn: esHuacal ? alto3D : 5.5,
                                costoFleteTotal:
                                    CalculosMadera.parsearFraccion(
                                        fleteManualCtrl.text),
                              );
                              return AlertDialog(
                                title:
                                    const Text('Cubicaje Logístico y Fletes'),
                                content: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    DropdownButtonFormField<String>(
                                      value: unidadSel,
                                      isExpanded: true,
                                      items: IngenieriaTarimas
                                          .unidadesTransporte.keys
                                          .map((u) => DropdownMenuItem(
                                              value: u, child: Text(u)))
                                          .toList(),
                                      onChanged: (v) =>
                                          setStateDlg(() => unidadSel = v!),
                                    ),
                                    TextField(
                                      controller: fleteManualCtrl,
                                      onChanged: (_) => setStateDlg(() {}),
                                      decoration: const InputDecoration(
                                          labelText:
                                              'Costo Flete Viaje (\$) (Opc.)'),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                        '• Piezas por cama: ${cub['piezas_por_cama']} | Estibas: ${cub['estibas_alto']}'),
                                    Text(
                                      '• Capacidad total: ${cub['capacidad_total']} piezas/viaje',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold),
                                    ),
                                    Text(
                                      '• Flete prorrateado: \$${(cub['flete_por_pieza'] as double).toStringAsFixed(2)} / pieza',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF1B5E20)),
                                    ),
                                  ],
                                ),
                                actions: [
                                  TextButton(
                                      onPressed: () => Navigator.pop(dCtx),
                                      child: const Text('Cancelar')),
                                  ElevatedButton(
                                    onPressed: () {
                                      setStateSheet(() {
                                        transporteCtrl.text =
                                            (cub['flete_por_pieza'] as double)
                                                .toStringAsFixed(2);
                                      });
                                      Navigator.pop(dCtx);
                                    },
                                    child: const Text('Aplicar a Cotización'),
                                  ),
                                ],
                              );
                            },
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: transporteCtrl,
                          onChanged: (_) => setStateSheet(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Transporte / Flete (\$)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: certificacionCtrl,
                          onChanged: (_) => setStateSheet(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Certificado NIMF-15 (\$)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: utilidadPctCtrl,
                          onChanged: (_) => setStateSheet(() {
                            precioManualActivo = false;
                          }),
                          decoration: const InputDecoration(
                            labelText: 'Utilidad Deseada (%)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: precioFinalCtrl,
                          onChanged: (_) =>
                              setStateSheet(() => precioManualActivo = true),
                          decoration: const InputDecoration(
                            labelText: 'Precio Venta s/IVA (\$)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: condicionesPagoCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Condiciones de Pago',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.green.shade50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.green.shade300),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            'Costo Madera s/IVA: \$${costoMateriales.toStringAsFixed(2)} | Extras: \$${(transporte + certificacion).toStringAsFixed(2)}'),
                        Text(
                          'Precio Unitario s/IVA: \$${precioSinIvaFinal.toStringAsFixed(2)}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          'TOTAL CON IVA (16%): \$${totalConIvaFinal.toStringAsFixed(2)}',
                          style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1B5E20)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1B5E20),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    icon: const Icon(Icons.picture_as_pdf),
                    label: Text(
                      esEdicion
                          ? 'GUARDAR CAMBIOS Y GENERAR PDF 3D'
                          : 'GUARDAR COTIZACIÓN Y PDF 3D',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    onPressed: () async {
                      if (clienteCtrl.text.trim().isEmpty ||
                          proyectoCtrl.text.trim().isEmpty) {
ScaffoldMessenger.of(context).showSnackBar(
const SnackBar(
content: Text(
'Ingresa el cliente y el nombre del proyecto.')),
);
return;
}
final Uint8List? captura3D =
await Modelador3DTarima.capturarImagen(
boundary3DKey);
final folio = esEdicion
? txt(cotExistente, 'folio')
: await DBHelper.generarFolioDiario('cotizaciones');
final fecha = esEdicion
? txt(cotExistente, 'fecha')
: DateFormat('yyyy-MM-dd').format(DateTime.now());
final jsonInterno = jsonEncode({
'tipo': tipoProducto,
'dirigido_a': dirigidoACtrl.text.trim(),
'condiciones_pago': condicionesPagoCtrl.text.trim(),
'transporte': transporte,
'certificacion': certificacion,
'utilidad_pct': margenPct,
'precio_manual': precioManualActivo,
'tablas_sup': tablasSup3D,
'tablas_inf': tablasInf3D,
'cant_soportes': cantSoportes3D,
'tablas_soporte': tablasSoporte3D,
'items': materialesCot,
'aprobada': datosInternos['aprobada'] == true,
'modelo_codigo': datosInternos['modelo_codigo'] ?? '',
});
final registro = {
'folio': folio,
'cliente_nombre': clienteCtrl.text.trim(),
'modelo_id': 0,
'nombre_proyecto': proyectoCtrl.text.trim(),
'tipo_producto': jsonInterno,
'largo_in': largo3D,
'ancho_in': ancho3D,
'alto_in': alto3D,
'fecha': fecha,
'precio_sin_iva': precioSinIvaFinal,
'iva': ivaFinal,
'total_con_iva': totalConIvaFinal,
};
if (esEdicion) {
await db.update(
'cotizaciones',
registro,
where: 'id = ?',
whereArgs: [cotExistente['id']],
);
} else {
await db.insert('cotizaciones', registro);
}
await NubeSync.sincronizarAhora();
if (ctx.mounted) Navigator.pop(ctx);
await _cargarCotizaciones();
final datosPdf = Map<String, dynamic>.from(registro);
datosPdf['tipo_limpio'] = tipoProducto;
datosPdf['dirigido_a'] = dirigidoACtrl.text.trim();
datosPdf['condiciones_pago'] =
condicionesPagoCtrl.text.trim();
await GeneradorPdf.imprimirCotizacion(
datosPdf,
materialesCot,
false,
captura3D,
);
},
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
return Scaffold(
appBar: AppBar(
title: const Text('Cotizador 3D de Tarimas y Huacales'),
actions: [
IconButton(
icon: const Icon(Icons.sync),
onPressed: () async {
await NubeSync.sincronizarAhora();
await _cargarCotizaciones();
},
),
],
),
floatingActionButton: FloatingActionButton.extended(
onPressed: () => _abrirFormularioCotizacion(),
icon: const Icon(Icons.view_in_ar),
label: const Text('Cotizar en 3D'),
),
body: _cargando
? const Center(child: CircularProgressIndicator())
: _cotizaciones.isEmpty
? const Center(
child: Text(
'Toca "Cotizar en 3D" para diseñar y cotizar una tarima o huacal.'))
: ListView.builder(
padding: const EdgeInsets.only(bottom: 80),
itemCount: _cotizaciones.length,
itemBuilder: (ctx, i) {
final cot = _cotizaciones[i];
final interno = _decodificarInterno(cot);
final tipoLimpio = interno['tipo']?.toString() ??
txt(cot, 'tipo_producto');
final aprobada = interno['aprobada'] == true;
final codModelo =
interno['modelo_codigo']?.toString() ?? '';
return Card(
margin: const EdgeInsets.symmetric(
horizontal: 12, vertical: 6),
child: Padding(
padding: const EdgeInsets.all(10),
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Row(
mainAxisAlignment: MainAxisAlignment.spaceBetween,
children: [
Text(
'#${txt(cot, 'folio')} - ${txt(cot, 'cliente_nombre')}',
style: const TextStyle(
fontWeight: FontWeight.bold,
fontSize: 14),
),
Container(
padding: const EdgeInsets.symmetric(
horizontal: 8, vertical: 3),
decoration: BoxDecoration(
color: aprobada
? Colors.green.shade100
: Colors.amber.shade100,
borderRadius: BorderRadius.circular(6),
),
child: Text(
aprobada
? 'APROBADA ($codModelo)'
: 'PENDIENTE',
style: TextStyle(
fontSize: 11,
fontWeight: FontWeight.bold,
color: aprobada
? Colors.green.shade900
: Colors.orange.shade900,
),
),
),
],
),
const SizedBox(height: 4),
Text(
'${txt(cot, 'nombre_proyecto')} ($tipoLimpio | ${numVal(cot, 'largo_in')}" x ${numVal(cot, 'ancho_in')}"${numVal(cot, 'alto_in') > 0 ? ' x ${numVal(cot, 'alto_in')}"' : ''})',
),
Text(
'P. Unit. s/IVA: \$${numVal(cot, 'precio_sin_iva').toStringAsFixed(2)} | Total c/IVA: \$${numVal(cot, 'total_con_iva').toStringAsFixed(2)}',
style: const TextStyle(
fontWeight: FontWeight.bold,
color: Color(0xFF1B5E20)),
),
const Divider(),
Wrap(
spacing: 6,
children: [
OutlinedButton.icon(
icon: const Icon(Icons.edit, size: 16),
label: const Text('Editar / 3D'),
onPressed: () => _abrirFormularioCotizacion(
cotExistente: cot),
),
OutlinedButton.icon(
icon: const Icon(Icons.copy, size: 16),
label: const Text('Duplicar'),
onPressed: () => _duplicarCotizacion(cot),
),
OutlinedButton.icon(
icon: const Icon(Icons.point_of_sale,
size: 16, color: Color(0xFF1B5E20)),
label: const Text('A Venta'),
onPressed: () =>
_convertirCotizacionAVenta(cot),
),
OutlinedButton.icon(
icon: const Icon(Icons.picture_as_pdf,
size: 16),
label: const Text('PDF 3D'),
onPressed: () => _exportarPdfCon3D(cot),
),
OutlinedButton.icon(
icon: const Icon(Icons.share, size: 16),
label: const Text('Enviar'),
onPressed: () => _exportarPdfCon3D(cot,
compartirDirecto: true),
),
if (!aprobada)
ElevatedButton.icon(
style: ElevatedButton.styleFrom(
backgroundColor: const Color(0xFF1B5E20),
foregroundColor: Colors.white,
),
icon: const Icon(Icons.check_circle,
size: 16),
label: const Text('Aprobar a Producción'),
onPressed: () =>
_aprobarYCrearModelo(cot),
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
