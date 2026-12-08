import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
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
    final taconesFrontales =
        (decoded['tacones_frontales'] as num?)?.toInt() ?? 3;
    final filasHaciaAtras =
        (decoded['filas_hacia_atras'] as num?)?.toInt() ?? 3;
    final tablasEnlace = (decoded['tablas_enlace'] as num?)?.toInt() ?? 3;
    final entrelazarTacones = decoded['entrelazar_tacones'] != false;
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
              taconesFrontales: taconesFrontales,
              filasHaciaAtras: filasHaciaAtras,
              tablasEnlace: tablasEnlace,
              entrelazarTacones: entrelazarTacones,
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
    int taconesFrontales3D =
        (datosInternos['tacones_frontales'] as num?)?.toInt() ?? 3;
    int filasHaciaAtras3D =
        (datosInternos['filas_hacia_atras'] as num?)?.toInt() ?? 3;
    int tablasEnlace3D =
        (datosInternos['tablas_enlace'] as num?)?.toInt() ?? 3;
    bool entrelazarTacones3D = datosInternos['entrelazar_tacones'] != false;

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
          final esTacon = tipoProducto.toLowerCase().contains('tacón') ||
              tipoProducto.toLowerCase().contains('tacon');

          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
              left: 16,
              right: 16,
              top: 12,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        esEdicion
                            ? 'Editar Cotización #${txt(cotExistente, 'folio')}'
                            : 'Nueva Cotización con CAD 3D',
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(ctx)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    value: tipoProducto,
                    decoration: const InputDecoration(
                      labelText: 'Tipo de Producto',
                      border: OutlineInputBorder(),
                    ),
                    items: nombresTipos
                        .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setStateSheet(() => tipoProducto = v);
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: largoGralCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Fondo / Largo (")',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setStateSheet(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: anchoGralCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Frente / Ancho (")',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setStateSheet(() {}),
                        ),
                      ),
                      if (esHuacal) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: altoGralCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Alto (")',
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (_) => setStateSheet(() {}),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Estructura y Armado 3D:',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Expanded(
                              child: _controlContador(
                                titulo: 'Tablas Sup.',
                                valor: tablasSup3D,
                                onMenos: () => setStateSheet(() =>
                                    tablasSup3D = (tablasSup3D - 1).clamp(2, 16)),
                                onMas: () => setStateSheet(() =>
                                    tablasSup3D = (tablasSup3D + 1).clamp(2, 16)),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: _controlContador(
                                titulo: 'Tablas Inf.',
                                valor: tablasInf3D,
                                onMenos: () => setStateSheet(() =>
                                    tablasInf3D = (tablasInf3D - 1).clamp(0, 8)),
                                onMas: () => setStateSheet(() =>
                                    tablasInf3D = (tablasInf3D + 1).clamp(0, 8)),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: _controlContador(
                                titulo: esTacon
                                    ? 'Tacones Frente'
                                    : 'Barrotes Frente',
                                valor: taconesFrontales3D,
                                onMenos: () => setStateSheet(() =>
                                    taconesFrontales3D =
                                        (taconesFrontales3D - 1).clamp(2, 6)),
                                onMas: () => setStateSheet(() =>
                                    taconesFrontales3D =
                                        (taconesFrontales3D + 1).clamp(2, 6)),
                              ),
                            ),
                            const SizedBox(width: 6),
                            if (esTacon)
                              Expanded(
                                child: _controlContador(
                                  titulo: 'Filas Atrás',
                                  valor: filasHaciaAtras3D,
                                  onMenos: () => setStateSheet(() =>
                                      filasHaciaAtras3D =
                                          (filasHaciaAtras3D - 1).clamp(2, 6)),
                                  onMas: () => setStateSheet(() =>
                                      filasHaciaAtras3D =
                                          (filasHaciaAtras3D + 1).clamp(2, 6)),
                                ),
                              )
                            else
                              const Expanded(child: SizedBox()),
                          ],
                        ),
                        if (esTacon) ...[
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Expanded(
                                child: CheckboxListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  title: const Text(
                                    'Entrelazar tacones (tablas amarre)',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                  value: entrelazarTacones3D,
                                  onChanged: (v) => setStateSheet(
                                      () => entrelazarTacones3D = v ?? true),
                                ),
                              ),
                              if (entrelazarTacones3D)
                                SizedBox(
                                  width: 125,
                                  child: _controlContador(
                                    titulo: 'Tablas Amarre',
                                    valor: tablasEnlace3D,
                                    onMenos: () => setStateSheet(() =>
                                        tablasEnlace3D =
                                            (tablasEnlace3D - 1).clamp(2, 6)),
                                    onMas: () => setStateSheet(() =>
                                        tablasEnlace3D =
                                            (tablasEnlace3D + 1).clamp(2, 6)),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Modelador3DTarima(
                    boundaryKey: boundary3DKey,
                    tipoProducto: tipoProducto,
                    largoIn: largo3D > 0 ? largo3D : 48,
                    anchoIn: ancho3D > 0 ? ancho3D : 40,
                    altoIn: alto3D,
                    tablasSup: tablasSup3D,
                    tablasInf: tablasInf3D,
                    taconesFrontales: taconesFrontales3D,
                    filasHaciaAtras: filasHaciaAtras3D,
                    tablasEnlace: tablasEnlace3D,
entrelazarTacones: entrelazarTacones3D,
),
const SizedBox(height: 8),
TextField(
controller: clienteCtrl,
decoration: const InputDecoration(
labelText: 'Cliente / Empresa *',
border: OutlineInputBorder(),
),
),
const SizedBox(height: 8),
Row(
children: [
Expanded(
child: TextField(
controller: dirigidoACtrl,
decoration: const InputDecoration(
labelText: 'Atención a (Contacto)',
border: OutlineInputBorder(),
),
),
),
const SizedBox(width: 8),
Expanded(
child: TextField(
controller: proyectoCtrl,
decoration: const InputDecoration(
labelText: 'Nombre Modelo / Proyecto *',
border: OutlineInputBorder(),
),
),
),
],
),
const Divider(height: 20),
const Text('Agregar Materia Prima / Cortes',
style: TextStyle(fontWeight: FontWeight.bold)),
const SizedBox(height: 6),
DropdownButtonFormField(
value: mpId,
isExpanded: true,
decoration: const InputDecoration(
labelText: 'Materia Prima (Almacén)',
border: OutlineInputBorder(),
),
items: materias
.map((m) => DropdownMenuItem(
value: m['id'] as int,
child: Text(
'${txt(m, 'codigo')} - ${txt(m, 'nombre')}',
overflow: TextOverflow.ellipsis,
),
))
.toList(),
onChanged: (v) {
if (v != null) {
setStateSheet(() => mpId = v);
}
},
),
const SizedBox(height: 6),
Row(
children: [
if (esMaderaActual) ...[
Expanded(
child: TextField(
controller: largoCorteCtrl,
decoration: const InputDecoration(
labelText: 'Largo corte (")',
border: OutlineInputBorder(),
),
onChanged: () => setStateSheet(() {}),
),
),
const SizedBox(width: 6),
],
Expanded(
child: TextField(
controller: cantCtrl,
keyboardType: TextInputType.number,
decoration: const InputDecoration(
labelText: 'Cantidad',
border: OutlineInputBorder(),
),
onChanged: () => setStateSheet(() {}),
),
),
const SizedBox(width: 6),
ElevatedButton.icon(
style: ElevatedButton.styleFrom(
backgroundColor: const Color(0xFF1B5E20),
foregroundColor: Colors.white,
padding: const EdgeInsets.symmetric(
horizontal: 12, vertical: 14),
),
onPressed: () {
if (cantPiezas <= 0) return;
final sub = cUnitPreview * cantPiezas;
final det = esMaderaActual && largoCorteIn > 0
? 'Corte ${largoCorteIn.toStringAsFixed(2)}" (${ptPreview.toStringAsFixed(2)} PT/pz)'
: txt(mpActual, 'unidad_medida', def: 'Pieza');
setStateSheet(() {
materialesCot.add({
'materia_prima_id': mpActual['id'],
'mp_codigo': txt(mpActual, 'codigo'),
'mp_nombre': txt(mpActual, 'nombre'),
'cantidad': cantPiezas,
'detalle_corte': det,
'costo_unitario': cUnitPreview,
'subtotal': sub,
});
largoCorteCtrl.clear();
cantCtrl.text = '1';
});
},
icon: const Icon(Icons.add),
label: const Text('Agregar'),
),
],
),
                                    if (materialesCot.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    ...materialesCot.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final it = entry.value;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 4),
                        child: ListTile(
                          dense: true,
                          title: Text(
                            '${numVal(it, 'cantidad')}x ${txt(it, 'mp_nombre')}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            '${txt(it, 'detalle_corte')} | \$${numVal(it, 'subtotal').toStringAsFixed(2)}',
                          ),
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
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: transporteCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Flete / Transp. (\$)',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setStateSheet(() {}),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: certificacionCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Sello HT (\$)',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setStateSheet(() {}),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: utilidadPctCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Margen (%)',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) {
                            precioManualActivo = false;
                            setStateSheet(() {});
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: precioFinalCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Precio Unitario s/IVA (\$)',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) {
                            precioManualActivo = true;
                            setStateSheet(() {});
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'Costo Base: \$${costoBaseTotal.toStringAsFixed(2)}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          Text(
                            'IVA 16%: \$${ivaFinal.toStringAsFixed(2)}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          Text(
                            'Total c/IVA: \$${totalConIvaFinal.toStringAsFixed(2)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1B5E20),
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: condicionesPagoCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Condiciones Comerciales / Pago',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1B5E20),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: () async {
                        if (clienteCtrl.text.trim().isEmpty ||
                            proyectoCtrl.text.trim().isEmpty) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(
                              content: Text(
                                  'Captura el Cliente y el Nombre del Modelo.'),
                            ),
                          );
                          return;
                        }

                        final paqueteInterno = {
                          'tipo': tipoProducto,
                          'dirigido_a': dirigidoACtrl.text.trim(),
                          'tablas_sup': tablasSup3D,
                          'tablas_inf': tablasInf3D,
                          'tacones_frontales': taconesFrontales3D,
                          'filas_hacia_atras': filasHaciaAtras3D,
                          'tablas_enlace': tablasEnlace3D,
                          'entrelazar_tacones': entrelazarTacones3D,
                          'condiciones_pago': condicionesPagoCtrl.text.trim(),
                          'transporte': transporte,
                          'certificacion': certificacion,
                          'utilidad_pct': margenPct,
                          'precio_manual': precioManualActivo,
                          'aprobada': datosInternos['aprobada'] == true,
                          'modelo_codigo':
                              datosInternos['modelo_codigo']?.toString() ?? '',
                          'items': materialesCot,
                        };

                        final registro = {
                          'cliente_nombre': clienteCtrl.text.trim(),
                          'modelo_id': 0,
                          'nombre_proyecto': proyectoCtrl.text.trim(),
                          'tipo_producto': jsonEncode(paqueteInterno),
                          'largo_in': largo3D > 0 ? largo3D : 48.0,
                          'ancho_in': ancho3D > 0 ? ancho3D : 40.0,
                          'alto_in': alto3D,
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
                          registro['folio'] =
                              await DBHelper.generarFolioDiario('cotizaciones');
                          registro['fecha'] =
                              DateFormat('yyyy-MM-dd').format(DateTime.now());
                          await db.insert('cotizaciones', registro);
                        }

                        await NubeSync.sincronizarAhora();
                        if (ctx.mounted) Navigator.pop(ctx);
                        await _cargarCotizaciones();
                      },
                      icon: const Icon(Icons.save),
                      label: Text(esEdicion
                          ? 'Actualizar Cotización'
                          : 'Guardar Cotización'),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _controlContador({
    required String titulo,
    required int valor,
    required VoidCallback onMenos,
    required VoidCallback onMas,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              '$titulo: $valor',
style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
overflow: TextOverflow.ellipsis,
),
),
Row(
mainAxisSize: MainAxisSize.min,
children: [
InkWell(
onTap: onMenos,
child: const Padding(
padding: EdgeInsets.all(4),
child: Icon(Icons.remove_circle_outline, size: 18),
),
),
InkWell(
onTap: onMas,
child: const Padding(
padding: EdgeInsets.all(4),
child: Icon(Icons.add_circle_outline, size: 18),
),
),
],
),
],
),
);
}
@override
Widget build(BuildContext context) {
return Scaffold(
appBar: AppBar(
title: const Text('Cotizador e Ingeniería 3D'),
backgroundColor: const Color(0xFF1B5E20),
foregroundColor: Colors.white,
),
floatingActionButton: FloatingActionButton.extended(
backgroundColor: const Color(0xFF1B5E20),
foregroundColor: Colors.white,
onPressed: () => _abrirFormularioCotizacion(),
icon: const Icon(Icons.add),
label: const Text('Nueva Cotización'),
),
body: _cargando
? const Center(child: CircularProgressIndicator())
: _cotizaciones.isEmpty
? const Center(child: Text('No hay cotizaciones registradas.'))
: ListView.builder(
padding: const EdgeInsets.all(10),
itemCount: _cotizaciones.length,
itemBuilder: (ctx, i) {
final c = _cotizaciones[i];
final interno = _decodificarInterno(c);
final tipoLimpio =
interno['tipo']?.toString() ?? txt(c, 'tipo_producto');
final aprobada = interno['aprobada'] == true;
final modCod = interno['modelo_codigo']?.toString() ?? '';
return Card(
margin: const EdgeInsets.only(bottom: 10),
child: Padding(
padding: const EdgeInsets.all(12),
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Row(
mainAxisAlignment: MainAxisAlignment.spaceBetween,
children: [
Text(
'Folio #${txt(c, 'folio')} • ${txt(c, 'fecha')}',
style: const TextStyle(
fontWeight: FontWeight.bold,
color: Color(0xFF1B5E20)),
),
if (aprobada)
Chip(
label: Text('Aprobada ($modCod)',
style: const TextStyle(
color: Colors.white, fontSize: 11)),
backgroundColor: const Color(0xFF1B5E20),
padding: EdgeInsets.zero,
),
],
),
Text(
txt(c, 'cliente_nombre'),
style: const TextStyle(
fontSize: 16, fontWeight: FontWeight.bold),
),
Text(
'$tipoLimpio: ${txt(c, 'nombre_proyecto')} (${numVal(c, 'largo_in')}" x ${numVal(c, 'ancho_in')}")',
),
const SizedBox(height: 4),
Text(
'Unit. s/IVA: $${numVal(c, 'precio_sin_iva').toStringAsFixed(2)} | Total c/IVA: $${numVal(c, 'total_con_iva').toStringAsFixed(2)}',
style:
const TextStyle(fontWeight: FontWeight.w600),
),
const Divider(),
Wrap(
spacing: 6,
runSpacing: 4,
children: [
OutlinedButton.icon(
onPressed: () =>
_abrirFormularioCotizacion(cotExistente: c),
icon: const Icon(Icons.edit, size: 16),
label: const Text('Editar'),
),
OutlinedButton.icon(
onPressed: () => _exportarPdfCon3D(c),
icon: const Icon(Icons.picture_as_pdf,
size: 16),
label: const Text('PDF 3D'),
),
OutlinedButton.icon(
onPressed: () => _exportarPdfCon3D(c,
compartirDirecto: true),
icon: const Icon(Icons.share, size: 16),
label: const Text('Compartir'),
),
OutlinedButton.icon(
onPressed: () => _duplicarCotizacion(c),
icon: const Icon(Icons.copy, size: 16),
label: const Text('Duplicar'),
),
if (!aprobada)
ElevatedButton.icon(
style: ElevatedButton.styleFrom(
backgroundColor: Colors.orange.shade800,
foregroundColor: Colors.white,
),
onPressed: () => _aprobarYCrearModelo(c),
icon: const Icon(Icons.check_circle,
size: 16),
label: const Text('Aprobar Modelo'),
),
ElevatedButton.icon(
style: ElevatedButton.styleFrom(
backgroundColor: const Color(0xFF1B5E20),
foregroundColor: Colors.white,
),
onPressed: () => _convertirCotizacionAVenta(c),
icon: const Icon(Icons.point_of_sale,
size: 16),
label: const Text('Pasar a Venta'),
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
