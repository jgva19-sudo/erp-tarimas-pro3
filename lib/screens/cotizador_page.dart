import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../db/db_helper.dart';
import '../theme/app_theme.dart';
import '../utils/codigos_productos.dart';
import '../utils/generador_pdf.dart';
import '../utils/ingenieria_tarimas.dart';
import '../utils/nube_sync.dart';
import '../widgets/modelador_3d_tarima.dart';

class CotizadorPage extends StatefulWidget {
  const CotizadorPage({super.key});

  @override
  State<CotizadorPage> createState() => _CotizadorPageState();
}

class _CotizadorPageState extends State<CotizadorPage> {
  List<Map<String, dynamic>> _cotizaciones = [];
  bool _cargando = true;
  bool _accionEnCurso = false;

  @override
  void initState() {
    super.initState();
    _cargarCotizaciones();
  }

  int intVal(Map<String, dynamic> m, String k, {int def = 0}) =>
      int.tryParse(m[k]?.toString() ?? '') ?? def;

  double parsearFraccion(String texto) {
    final s = texto.trim().replaceAll('"', '');
    if (s.isEmpty) return 0.0;
    if (s.contains('/')) {
      final partes = s.split(RegExp(r'\s+'));
      double total = 0.0;
      for (final p in partes) {
        if (p.contains('/')) {
          final frac = p.split('/');
          if (frac.length == 2) {
            final num = double.tryParse(frac[0]) ?? 0.0;
            final den = double.tryParse(frac[1]) ?? 1.0;
            if (den != 0) total += num / den;
          }
        } else {
          total += double.tryParse(p) ?? 0.0;
        }
      }
      return total;
    }
    return double.tryParse(s) ?? 0.0;
  }

  Future<void> _cargarCotizaciones() async {
    if (!mounted) return;
    setState(() => _cargando = true);
    try {
      final db = await DBHelper.database;
      final res = await db.query('cotizaciones', orderBy: 'id DESC');
      if (mounted) {
        setState(() {
          _cotizaciones = res;
          _cargando = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _cotizaciones = [];
          _cargando = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al cargar cotizaciones: $e')),
        );
      }
    }
  }
  Map<String, dynamic> _decodificarInterno(Map<String, dynamic> c) {
    final raw = txt(c, 'tipo_producto').trim();
    if (raw.startsWith('{')) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          return Map<String, dynamic>.from(decoded);
        }
      } catch (_) {}
    }
    return {
      'tipo': raw.isEmpty ? 'Tarima de Tacón' : raw,
      'dirigido_a': '',
      'tablas_sup': 6,
      'tablas_inf': 3,
      'tacones_frontales': 3,
      'filas_hacia_atras': 3,
      'tablas_enlace_sup': 3,
      'tablas_enlace_inf': 2,
      'entrelazar_sup': true,
      'entrelazar_inf': true,
      'con_diagonales': true,
      'condiciones_pago': '50% anticipo, 50% contra entrega',
      'transporte': 0.0,
      'certificacion': 0.0,
      'utilidad_pct': 25.0,
      'desc_100_499_pct': 4.0,
      'desc_500_mas_pct': 8.0,
      'precio_manual': false,
      'aprobada': false,
      'modelo_codigo': '',
      'items': <Map<String, dynamic>>[],
    };
  }

  Future<Uint8List?> _capturarImagen3DOffscreen({
    required String tipoProducto,
    required double largoIn,
    required double anchoIn,
    required double altoIn,
    required int tablasSup,
    required int tablasInf,
    required int taconesFrontales,
    required int filasHaciaAtras,
    required int tablasEnlaceSup,
    required int tablasEnlaceInf,
    required bool entrelazarSup,
    required bool entrelazarInf,
    required bool conDiagonales,
    int hLatPostes = 3,
    int hLatTravesanos = 3,
    String hLatDiagTipo = 'En V (2 por lado)',
    int hCabPostes = 2,
    int hCabTravesanos = 3,
    String hCabDiagTipo = '1 Diagonal (/)',
    int hTapaTablas = 5,
  }) async {
    try {
      final repaintBoundary = RenderRepaintBoundary();
      final renderView = RenderView(
        view: WidgetsBinding.instance.platformDispatcher.views.first,
        child: RenderPositionedBox(
          alignment: Alignment.center,
          child: repaintBoundary,
        ),
        configuration: const ViewConfiguration(
          logicalConstraints: BoxConstraints.tightFor(width: 480, height: 320),
          devicePixelRatio: 2.0,
        ),
      );

      final pipelineOwner = PipelineOwner();
      final buildOwner = BuildOwner(focusManager: FocusManager());
      pipelineOwner.rootNode = renderView;
      renderView.prepareInitialFrame();

      final rootElement = RenderObjectToWidgetAdapter<RenderBox>(
        container: repaintBoundary,
        child: Directionality(
          textDirection: ui.TextDirection.ltr,
          child: MediaQuery(
            data: const MediaQueryData(size: Size(480, 320)),
            child: SizedBox(
              width: 480,
              height: 320,
              child: CustomPaint(
                painter: Tarima3DPainter(
                  tipoProducto: tipoProducto,
                  largoIn: largoIn > 0 ? largoIn : 48,
                  anchoIn: anchoIn > 0 ? anchoIn : 40,
                  altoIn: altoIn,
                  tablasSup: tablasSup,
                  tablasInf: tablasInf,
                  taconesFrontales: taconesFrontales,
                  filasHaciaAtras: filasHaciaAtras,
                  tablasEnlaceSup: tablasEnlaceSup,
                  tablasEnlaceInf: tablasEnlaceInf,
                  entrelazarSup: entrelazarSup,
                  entrelazarInf: entrelazarInf,
                  conDiagonales: conDiagonales,
                  hLatPostes: hLatPostes,
                  hLatTravesanos: hLatTravesanos,
                  hLatDiagTipo: hLatDiagTipo,
                  hCabPostes: hCabPostes,
                  hCabTravesanos: hCabTravesanos,
                  hCabDiagTipo: hCabDiagTipo,
                  hTapaTablas: hTapaTablas,
                  rotY: 0.65,
                  rotX: 0.42,
                ),
              ),
            ),
          ),
        ),
      ).attachToRenderTree(buildOwner);

      buildOwner.buildScope(rootElement);
      buildOwner.finalizeTree();
      pipelineOwner.flushLayout();
      pipelineOwner.flushCompositingBits();
      pipelineOwner.flushPaint();

      final image = await repaintBoundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }
  Future<void> _exportarPdfCon3D(
    Map<String, dynamic> cot, {
    bool compartirDirecto = false,
    bool esInterna = false,
  }) async {
    final interno = _decodificarInterno(cot);
    final tipoLimpio = interno['tipo']?.toString() ?? 'Tarima de Tacón';
    final largo = numVal(cot, 'largo_in', def: 48);
    final ancho = numVal(cot, 'ancho_in', def: 40);
    final alto = numVal(cot, 'alto_in', def: 0);

    final esHuacal = tipoLimpio.toLowerCase().contains('huacal') ||
        tipoLimpio.toLowerCase().contains('caja');
    final pisoPallet = interno['h_piso_pallet'] == true;

    final enlaceSup = intVal(interno, 'tablas_enlace_sup',
        def: intVal(interno, 'tablas_enlace', def: 3));
    final enlaceInf = intVal(interno, 'tablas_enlace_inf', def: 2);
    final entSup = esHuacal && !pisoPallet
        ? false
        : (interno['entrelazar_sup'] ??
            (interno['entrelazar_tacones'] != false));
    final entInf = esHuacal && !pisoPallet
        ? false
        : (interno['entrelazar_inf'] != false);
    final conDiag = interno['con_diagonales'] != false;

    final imgBytes = await _capturarImagen3DOffscreen(
      tipoProducto: tipoLimpio,
      largoIn: largo,
      anchoIn: ancho,
      altoIn: alto,
      tablasSup: esHuacal && !pisoPallet
          ? intVal(interno, 'h_base_tablas', def: 6)
          : intVal(interno, 'tablas_sup', def: 6),
      tablasInf: esHuacal && !pisoPallet
          ? 0
          : intVal(interno, 'tablas_inf', def: 3),
      taconesFrontales: esHuacal && !pisoPallet
          ? intVal(interno, 'h_base_polines', def: 3)
          : intVal(interno, 'tacones_frontales', def: 3),
      filasHaciaAtras: intVal(interno, 'filas_hacia_atras', def: 3),
      tablasEnlaceSup: enlaceSup,
      tablasEnlaceInf: enlaceInf,
      entrelazarSup: entSup == true,
      entrelazarInf: entInf == true,
      conDiagonales: conDiag,
      hLatPostes: intVal(interno, 'h_lat_postes', def: 3),
      hLatTravesanos: intVal(interno, 'h_lat_travesanos', def: 3),
      hLatDiagTipo:
          interno['h_lat_diag_tipo']?.toString() ?? 'En V (2 por lado)',
      hCabPostes: intVal(interno, 'h_cab_postes', def: 2),
      hCabTravesanos: intVal(interno, 'h_cab_travesanos', def: 3),
      hCabDiagTipo: interno['h_cab_diag_tipo']?.toString() ?? '1 Diagonal (/)',
      hTapaTablas: intVal(interno, 'h_tapa_tablas', def: 5),
    );

    final cotParaPdf = Map<String, dynamic>.from(cot);
    cotParaPdf['tipo_producto'] = tipoLimpio;
    cotParaPdf['dirigido_a'] = interno['dirigido_a'] ?? '';
    cotParaPdf['condiciones_pago'] = interno['condiciones_pago'] ?? '';
    cotParaPdf['transporte'] = interno['transporte'] ?? 0;
    cotParaPdf['certificacion'] = interno['certificacion'] ?? 0;
    cotParaPdf['utilidad_pct'] = interno['utilidad_pct'] ?? 25.0;
    cotParaPdf['costo_base_total'] = interno['costo_base_total'] ?? 0.0;
    cotParaPdf['precio_propuesto'] =
        interno['precio_propuesto'] ?? numVal(cot, 'precio_sin_iva');
    cotParaPdf['precio_1_99'] =
        interno['precio_1_99'] ?? numVal(cot, 'precio_sin_iva');
    cotParaPdf['precio_100_499'] =
        interno['precio_100_499'] ?? numVal(cot, 'precio_sin_iva');
    cotParaPdf['precio_500_mas'] =
        interno['precio_500_mas'] ?? numVal(cot, 'precio_sin_iva');
    cotParaPdf['es_interna'] = esInterna;

    final listaItems = (interno['items'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    await GeneradorPdf.imprimirCotizacion(
      cotParaPdf,
      listaItems,
      compartirDirecto,
      imgBytes,
    );
  }

  Future<void> _duplicarCotizacion(Map<String, dynamic> original) async {
    if (_accionEnCurso) return;
    setState(() => _accionEnCurso = true);
    try {
      final db = await DBHelper.database;
      final nuevoFolio = await DBHelper.generarFolioDiario('cotizaciones');
      final hoy = DateFormat('yyyy-MM-dd').format(DateTime.now());
      final interno = _decodificarInterno(original);
      interno['aprobada'] = false;
      interno['modelo_codigo'] = '';

      await db.insert('cotizaciones', {
        'folio': nuevoFolio,
        'fecha': hoy,
        'cliente_nombre': txt(original, 'cliente_nombre'),
        'modelo_id': original['modelo_id'] ?? 0,
        'nombre_proyecto': '${txt(original, 'nombre_proyecto')} (Copia)',
        'tipo_producto': jsonEncode(interno),
        'largo_in': numVal(original, 'largo_in'),
        'ancho_in': numVal(original, 'ancho_in'),
        'alto_in': numVal(original, 'alto_in'),
        'precio_sin_iva': numVal(original, 'precio_sin_iva'),
        'iva': numVal(original, 'iva'),
        'total_con_iva': numVal(original, 'total_con_iva'),
      });

      await NubeSync.sincronizarAhora();
      await _cargarCotizaciones();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Cotización duplicada con folio #$nuevoFolio')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al duplicar: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _accionEnCurso = false);
    }
  }

  Future<void> _aprobarYCrearModelo(Map<String, dynamic> cot) async {
    if (_accionEnCurso) return;
    setState(() => _accionEnCurso = true);
    try {
      final db = await DBHelper.database;
      final interno = _decodificarInterno(cot);
      if (interno['aprobada'] == true) return;

      final tipoLimpio = interno['tipo']?.toString() ?? 'Tarima de Tacón';
      final prefijo = CodigosProductos.detectarPrefijo(tipoLimpio);
      final codigoModelo = await CodigosProductos.siguienteCodigo(prefijo);

      final nuevoModeloId = await db.insert('modelos', {
        'codigo': codigoModelo,
        'nombre': txt(cot, 'nombre_proyecto'),
        'tipo': tipoLimpio,
        'largo_in': numVal(cot, 'largo_in'),
        'ancho_in': numVal(cot, 'ancho_in'),
        'alto_in': numVal(cot, 'alto_in'),
        'costo_total': numVal(cot, 'precio_sin_iva'),
        'precio_sugerido': numVal(cot, 'precio_sin_iva'),
        'stock_terminado': 0,
      });

      final items = (interno['items'] as List?) ?? [];
      for (final it in items) {
        if (it is Map) {
          await db.insert('modelo_items', {
            'modelo_id': nuevoModeloId,
            'materia_prima_id': it['materia_prima_id'] ?? 0,
            'descripcion_pieza': it['mp_nombre'] ?? '',
            'cantidad': it['cantidad'] ?? 1,
            'detalle_corte': it['detalle_corte'] ?? '',
            'subtotal': it['subtotal'] ?? 0,
          });
        }
      }

      interno['aprobada'] = true;
      interno['modelo_codigo'] = codigoModelo;

      await db.update(
        'cotizaciones',
        {
          'modelo_id': nuevoModeloId,
          'tipo_producto': jsonEncode(interno),
        },
        where: 'id = ?',
        whereArgs: [cot['id']],
      );

      await NubeSync.sincronizarAhora();
      await _cargarCotizaciones();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'Modelo dado de alta en catálogo con código $codigoModelo'),
            backgroundColor: AppTheme.verdeBosque,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al aprobar: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _accionEnCurso = false);
    }
  }

  Future<void> _convertirCotizacionAVenta(Map<String, dynamic> cot) async {
    if (_accionEnCurso) return;
    final cantCtrl = TextEditingController(text: '100');
    final interno = _decodificarInterno(cot);
    final p1 = numVal(interno, 'precio_1_99',
        def: numVal(cot, 'precio_sin_iva'));
    final p100 = numVal(interno, 'precio_100_499', def: p1);
    final p500 = numVal(interno, 'precio_500_mas', def: p1);

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Convertir Cotización a Venta'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Cliente: ${txt(cot, 'cliente_nombre')}'),
            Text('Modelo: ${txt(cot, 'nombre_proyecto')}'),
            const SizedBox(height: 6),
            Text(
              'Tarifas: 1-99: \$${p1.toStringAsFixed(2)} | 100-499: \$${p100.toStringAsFixed(2)} | 500+: \$${p500.toStringAsFixed(2)}',
              style:
                  const TextStyle(fontSize: 11.5, color: AppTheme.verdeBosque),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: cantCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Cantidad de piezas a fabricar/vender',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Generar Venta'),
          ),
        ],
      ),
    );

    if (confirmar != true) return;
    setState(() => _accionEnCurso = true);
    try {
      final piezas = int.tryParse(cantCtrl.text.trim()) ?? 1;
      final db = await DBHelper.database;
      final folioVenta = await DBHelper.generarFolioDiario('ventas');
      final hoy = DateFormat('yyyy-MM-dd').format(DateTime.now());
      final unitSinIva = piezas >= 500 ? p500 : (piezas >= 100 ? p100 : p1);
      final subTotal = unitSinIva * piezas;
      final iva = subTotal * 0.16;
      final total = subTotal + iva;

      final nombreCli = txt(cot, 'cliente_nombre').trim();
      int clienteId = 0;
      final cliExist = await db.query(
        'clientes',
        where: 'nombre = ?',
        whereArgs: [nombreCli],
      );
      if (cliExist.isNotEmpty) {
        clienteId = cliExist.first['id'] as int;
      } else {
        clienteId = await db.insert('clientes', {
          'codigo':
              'CLI-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
          'nombre': nombreCli,
        });
      }

      final ventaId = await db.insert('ventas', {
        'folio': folioVenta,
        'cliente_id': clienteId,
        'fecha': hoy,
        'estatus': 'Pendiente',
        'subtotal': subTotal,
        'iva': iva,
        'total': total,
      });

      await db.insert('venta_items', {
        'venta_id': ventaId,
        'modelo_id': cot['modelo_id'] ?? 0,
        'descripcion': txt(cot, 'nombre_proyecto'),
        'cantidad': piezas,
        'precio_unitario': unitSinIva,
        'subtotal': subTotal,
      });

      await NubeSync.sincronizarAhora();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'Venta #$folioVenta generada ($piezas pzas @ \$${unitSinIva.toStringAsFixed(2)}).'),
            backgroundColor: AppTheme.verdeBosque,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al generar venta: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _accionEnCurso = false);
    }
  }

  Future<void> _abrirFormularioCotizacion({
    Map<String, dynamic>? cotExistente,
  }) async {
    try {
      final db = await DBHelper.database;
      final materias = await db.query('materia_prima', orderBy: 'nombre ASC');
      if (materias.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Registra primero materias primas en Almacén.'),
            ),
          );
        }
        return;
      }

      final esEdicion = cotExistente != null;
      final datosInternos = esEdicion
          ? _decodificarInterno(cotExistente)
          : <String, dynamic>{};

      final clienteCtrl = TextEditingController(
        text: esEdicion ? txt(cotExistente, 'cliente_nombre') : '',
      );
      final dirigidoACtrl = TextEditingController(
        text: datosInternos['dirigido_a']?.toString() ?? '',
      );
      final proyectoCtrl = TextEditingController(
        text: esEdicion ? txt(cotExistente, 'nombre_proyecto') : '',
      );
      final largoGralCtrl = TextEditingController(
        text: esEdicion ? txt(cotExistente, 'largo_in') : '48',
      );
      final anchoGralCtrl = TextEditingController(
        text: esEdicion ? txt(cotExistente, 'ancho_in') : '40',
      );
      final altoGralCtrl = TextEditingController(
        text: esEdicion ? txt(cotExistente, 'alto_in') : '30',
      );
      final condicionesPagoCtrl = TextEditingController(
        text: datosInternos['condiciones_pago']?.toString() ??
            '50% anticipo, 50% contra entrega',
      );

      final nombresTipos = [
        'Tarima de Tacón',
        'Tarima Barrote Liso',
        'Tarima Barrote Resaque',
        'Huacal',
        'Tarima Reciclada',
        'Caja Cerrada',
      ];

      String tipoProducto =
          datosInternos['tipo']?.toString() ?? 'Tarima de Tacón';
      if (!nombresTipos.contains(tipoProducto)) {
        nombresTipos.add(tipoProducto);
      }

      int tablasSup3D = intVal(datosInternos, 'tablas_sup', def: 6);
      int tablasInf3D = intVal(datosInternos, 'tablas_inf', def: 3);
      int taconesFrontales3D =
          intVal(datosInternos, 'tacones_frontales', def: 3);
      int filasHaciaAtras3D =
          intVal(datosInternos, 'filas_hacia_atras', def: 3);
      int tablasEnlaceSup3D = intVal(datosInternos, 'tablas_enlace_sup',
          def: intVal(datosInternos, 'tablas_enlace', def: 3));
      int tablasEnlaceInf3D = intVal(datosInternos, 'tablas_enlace_inf', def: 2);
      bool entrelazarSup3D = datosInternos['entrelazar_sup'] ??
          (datosInternos['entrelazar_tacones'] != false);
      bool entrelazarInf3D = datosInternos['entrelazar_inf'] != false;
      bool conDiagonales3D = datosInternos['con_diagonales'] != false;

      // Subensambles de Huacal (Piso Armado vs Pallet + Claros de Diagonales)
      final int defMpId = materias.first['id'] as int;
      bool hPisoPallet = datosInternos['h_piso_pallet'] == true;
      int hBasePolinMpId = intVal(datosInternos, 'h_base_polin_mp', def: defMpId);
      int hBaseTablaMpId = intVal(datosInternos, 'h_base_tabla_mp', def: defMpId);
      int hBasePolines = intVal(datosInternos, 'h_base_polines', def: 3);
           int hBaseTablas = intVal(datosInternos, 'h_base_tablas', def: 6);

      int hLatPosteMpId = intVal(datosInternos, 'h_lat_poste_mp', def: defMpId);
      int hLatTravMpId = intVal(datosInternos, 'h_lat_trav_mp', def: defMpId);
      int hLatDiagMpId = intVal(datosInternos, 'h_lat_diag_mp', def: defMpId);
      int hLatPostes = intVal(datosInternos, 'h_lat_postes', def: 3);
      int hLatTravesanos = intVal(datosInternos, 'h_lat_travesanos', def: 3);
      String hLatDiagTipo =
          datosInternos['h_lat_diag_tipo']?.toString() ?? 'En V (2 por lado)';
      List<int> hLatClarosSel = (datosInternos['h_lat_claros'] as List? ?? [])
          .map((e) => int.tryParse(e.toString()) ?? 0)
          .toList();

      int hCabPosteMpId = intVal(datosInternos, 'h_cab_poste_mp', def: defMpId);
      int hCabTravMpId = intVal(datosInternos, 'h_cab_trav_mp', def: defMpId);
      int hCabDiagMpId = intVal(datosInternos, 'h_cab_diag_mp', def: defMpId);
      int hCabPostes = intVal(datosInternos, 'h_cab_postes', def: 2);
      int hCabTravesanos = intVal(datosInternos, 'h_cab_travesanos', def: 3);
      String hCabDiagTipo =
          datosInternos['h_cab_diag_tipo']?.toString() ?? '1 Diagonal (/)';
      List<int> hCabClarosSel = (datosInternos['h_cab_claros'] as List? ?? [])
          .map((e) => int.tryParse(e.toString()) ?? 0)
          .toList();

      int hTapaCargMpId = intVal(datosInternos, 'h_tapa_carg_mp', def: defMpId);
      int hTapaTablaMpId = intVal(datosInternos, 'h_tapa_tabla_mp', def: defMpId);
      int hTapaCargadores = intVal(datosInternos, 'h_tapa_cargadores', def: 2);
      int hTapaTablas = intVal(datosInternos, 'h_tapa_tablas', def: 5);

      const opcionesDiagonales = [
        'Sin diagonales',
        '1 Diagonal (/)',
        '1 Diagonal (\\)',
        'En V (2 por lado)',
        'En X (Cruz)',
        'Todos los claros',
        'Elegir claros',
      ];
      if (!opcionesDiagonales.contains(hLatDiagTipo)) {
        hLatDiagTipo = 'En V (2 por lado)';
      }
      if (!opcionesDiagonales.contains(hCabDiagTipo)) {
        hCabDiagTipo = '1 Diagonal (/)';
      }

      final transporteCtrl = TextEditingController(
        text: numVal(datosInternos, 'transporte', def: 0).toStringAsFixed(2),
      );
      final certificacionCtrl = TextEditingController(
        text: numVal(datosInternos, 'certificacion', def: 0).toStringAsFixed(2),
      );
      final utilidadPctCtrl = TextEditingController(
        text: numVal(datosInternos, 'utilidad_pct', def: 25).toStringAsFixed(1),
      );
      final desc100Ctrl = TextEditingController(
        text: numVal(datosInternos, 'desc_100_499_pct', def: 4)
            .toStringAsFixed(1),
      );
      final desc500Ctrl = TextEditingController(
        text:
            numVal(datosInternos, 'desc_500_mas_pct', def: 8).toStringAsFixed(1),
      );
      bool precioManualActivo = datosInternos['precio_manual'] == true;
      bool guardando = false;
      final precioFinalCtrl = TextEditingController(
        text: esEdicion
            ? numVal(cotExistente, 'precio_sin_iva').toStringAsFixed(2)
            : '0.00',
      );

      final List<Map<String, dynamic>> materialesCot = [];
      if (datosInternos['items'] is List) {
        for (final item in (datosInternos['items'] as List)) {
          if (item is Map) {
            materialesCot.add(Map<String, dynamic>.from(item));
          }
        }
      }

      int mpId = materias.first['id'] as int;
      final largoCorteCtrl = TextEditingController();
      final cantCtrl = TextEditingController(text: '1');
      final boundary3DKey = GlobalKey();

      Map<String, dynamic> buscarMp(int idBuscado) {
        return materias.firstWhere(
          (m) => m['id'] == idBuscado,
          orElse: () => materias.first,
        );
      }

      Map<String, dynamic> crearItemCalculado({
        required String etiqueta,
        required Map<String, dynamic> mp,
        required double largoIn,
        required double cantidad,
      }) {
        final esMadera = txt(mp, 'categoria').toLowerCase() == 'madera';
        double ptUnit = 0.0;
        double cUnit = numVal(mp, 'costo_unitario');
        if (esMadera) {
          final g = numVal(mp, 'grueso_in');
          final a = numVal(mp, 'ancho_in');
          final costoPt = numVal(mp, 'costo_pie_tablar');
          if (g > 0 && a > 0 && largoIn > 0) {
            ptUnit = (g * a * largoIn) / 144.0;
            cUnit = ptUnit * costoPt;
          }
        }
        final sub = cUnit * cantidad;
        final ptTot = ptUnit * cantidad;
        final det = esMadera && largoIn > 0
            ? 'Corte ${largoIn.toStringAsFixed(2)}" (${ptUnit.toStringAsFixed(2)} PT/pz)'
            : txt(mp, 'unidad', def: 'Pieza');

        return {
          'materia_prima_id': mp['id'],
          'mp_codigo': txt(mp, 'codigo'),
          'mp_nombre': '$etiqueta ${txt(mp, 'nombre')}',
          'cantidad': cantidad,
          'detalle_corte': det,
          'pt_total': ptTot,
          'costo_unitario': cUnit,
          'subtotal': sub,
        };
      }

      int contarDiagonalesPorCara(
          String tipoDiag, int postes, List<int> clarosSel) {
        final claros = (postes - 1).clamp(1, 10);
        switch (tipoDiag) {
          case '1 Diagonal (/)':
          case '1 Diagonal (\\)':
            return 1;
          case 'En V (2 por lado)':
          case 'En X (Cruz)':
            return 2;
          case 'Todos los claros':
            return claros;
          case 'Elegir claros':
            return clarosSel.where((c) => c >= 1 && c <= claros).length;
          default:
            return 0;
        }
      }

      double largoDiagonalIn(
          String tipoDiag, double anchoCara, double altoCara, int postes) {
        final claros = (postes - 1).clamp(1, 10);
        final tramoX = (tipoDiag == 'En V (2 por lado)' && claros == 1)
            ? (anchoCara / 2.0)
            : (anchoCara / claros);
        return math.sqrt((tramoX * tramoX) + (altoCara * altoCara));
      }

      if (!mounted) return;
      await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: AppTheme.fondoCalido,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setStateSheet) {
            final mpActual = buscarMp(mpId);
            final esMaderaActual =
                txt(mpActual, 'categoria').toLowerCase() == 'madera';
            final largoCorteIn = parsearFraccion(largoCorteCtrl.text);
            final cantPiezas = double.tryParse(cantCtrl.text) ?? 0;

            double ptPreview = 0;
            double cUnitPreview = numVal(mpActual, 'costo_unitario');

            if (esMaderaActual) {
              final g = numVal(mpActual, 'grueso_in');
              final a = numVal(mpActual, 'ancho_in');
              final costoPt = numVal(mpActual, 'costo_pie_tablar');
              if (g > 0 && a > 0 && largoCorteIn > 0) {
                ptPreview = (g * a * largoCorteIn) / 144.0;
                cUnitPreview = ptPreview * costoPt;
              }
            }

            double costoMateriales = 0;
            double ptAcumuladosCot = 0;
            for (final item in materialesCot) {
              costoMateriales += numVal(item, 'subtotal');
              ptAcumuladosCot += numVal(item, 'pt_total');
            }
            final transporte = double.tryParse(transporteCtrl.text) ?? 0;
            final certificacion = double.tryParse(certificacionCtrl.text) ?? 0;
            final margenPct = double.tryParse(utilidadPctCtrl.text) ?? 0;
            final desc100Pct = double.tryParse(desc100Ctrl.text) ?? 4.0;
            final desc500Pct = double.tryParse(desc500Ctrl.text) ?? 8.0;

            final costoBaseTotal = costoMateriales + transporte + certificacion;
            final precioCalculadoSugerido =
                costoBaseTotal * (1 + (margenPct / 100));

            if (!precioManualActivo) {
              precioFinalCtrl.text = precioCalculadoSugerido.toStringAsFixed(2);
            }

            final precioSinIvaFinal =
                double.tryParse(precioFinalCtrl.text) ?? precioCalculadoSugerido;
            final precio100_499 =
                precioSinIvaFinal * (1 - (desc100Pct / 100));
            final precio500Mas =
                precioSinIvaFinal * (1 - (desc500Pct / 100));

            final ivaFinal = precioSinIvaFinal * 0.16;
            final totalConIvaFinal = precioSinIvaFinal + ivaFinal;

            final largo3D = parsearFraccion(largoGralCtrl.text);
            final ancho3D = parsearFraccion(anchoGralCtrl.text);
            final alto3D = parsearFraccion(altoGralCtrl.text);
            final esHuacal = tipoProducto.toLowerCase().contains('huacal') ||
                tipoProducto.toLowerCase().contains('caja');
            final esTacon = tipoProducto.toLowerCase().contains('tacón') ||
                tipoProducto.toLowerCase().contains('tacon');

            final ingRes = IngenieriaTarimas.calcularResistenciaYPeso(
              tipoProducto: tipoProducto,
              largoIn: largo3D > 0 ? largo3D : 48,
              anchoIn: ancho3D > 0 ? ancho3D : 40,
              altoIn: alto3D > 0 ? alto3D : 30,
              tablasSup: esHuacal && !hPisoPallet ? hBaseTablas : tablasSup3D,
              tablasInf: esHuacal && !hPisoPallet ? 0 : tablasInf3D,
              taconesFrontales:
                  esHuacal && !hPisoPallet ? hBasePolines : taconesFrontales3D,
              filasHaciaAtras: filasHaciaAtras3D,
              entrelazarSup: esHuacal && !hPisoPallet ? false : entrelazarSup3D,
              entrelazarInf: esHuacal && !hPisoPallet ? false : entrelazarInf3D,
              conDiagonales: conDiagonales3D,
              piesTablaresCotizados: ptAcumuladosCot,
              grosorPromedioIn:
                  esMaderaActual && numVal(mpActual, 'grueso_in') > 0
                      ? numVal(mpActual, 'grueso_in')
                      : 0.75,
              anchoTablaPromedioIn:
                  esMaderaActual && numVal(mpActual, 'ancho_in') > 0
                      ? numVal(mpActual, 'ancho_in')
                      : 3.5,
            );
            Widget selectorMpPequeno({
              required String label,
              required int valorId,
              required ValueChanged<int> alCambiar,
            }) {
              return DropdownButtonFormField<int>(
                value: valorId,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: label,
                  isDense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                ),
                items: materias
                    .map((m) => DropdownMenuItem<int>(
                          value: m['id'] as int,
                          child: Text(
                            '${txt(m, 'codigo')} - ${txt(m, 'nombre')} (${numVal(m, 'grueso_in')}"x${numVal(m, 'ancho_in')}")',
                            style: const TextStyle(fontSize: 12),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v != null) alCambiar(v);
                },
              );
            }

            Widget selectorClarosChips({
              required int postes,
              required List<int> seleccionados,
              required VoidCallback onUpdate,
            }) {
              final numClaros = (postes - 1).clamp(1, 8);
              return Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: List.generate(numClaros, (i) {
                    final claroNum = i + 1;
                    final activo = seleccionados.contains(claroNum);
                    return FilterChip(
                      label: Text('Claro $claroNum',
                          style: const TextStyle(fontSize: 11)),
                      selected: activo,
                      selectedColor: AppTheme.verdeMentaSuave,
                      checkmarkColor: AppTheme.verdeBosque,
                      onSelected: (sel) {
                        if (sel) {
                          if (!seleccionados.contains(claroNum)) {
                            seleccionados.add(claroNum);
                          }
                        } else {
                          seleccionados.remove(claroNum);
                        }
                        onUpdate();
                      },
                    );
                  }),
                ),
              );
            }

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
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade400,
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          esEdicion
                              ? 'Editar Cotización #${txt(cotExistente, 'folio')}'
                              : 'Nueva Cotización con CAD 3D',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.verdeBosque,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: guardando ? null : () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      value: tipoProducto,
                      decoration: const InputDecoration(
                        labelText: 'Tipo de Producto',
                      ),
                      items: nombresTipos
                          .map(
                              (t) => DropdownMenuItem(value: t, child: Text(t)))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          HapticFeedback.selectionClick();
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
                              ),
                              onChanged: (_) => setStateSheet(() {}),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (esHuacal) ...[
                      const SizedBox(height: 8),
                      DropdownButtonFormField<bool>(
                        value: hPisoPallet,
                        decoration: const InputDecoration(
                          labelText: 'Tipo de Base del Huacal',
                          prefixIcon: Icon(Icons.layers, size: 18),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: false,
                            child: Text('Piso Armado (Polines + Tablas)'),
                          ),
                          DropdownMenuItem(
                            value: true,
                            child: Text('Piso tipo Pallet (Tarima completa)'),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            HapticFeedback.selectionClick();
                            setStateSheet(() => hPisoPallet = v);
                          }
                        },
                      ),
                    ],
                    if (!esHuacal || hPisoPallet) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.verdeMentaSuave.withOpacity(0.45),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppTheme.verdeEsmeralda.withOpacity(0.3),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.view_in_ar,
                                    size: 16, color: AppTheme.verdeBosque),
                                const SizedBox(width: 6),
                                Text(
                                  esHuacal
                                      ? 'Configuración de Base tipo Pallet:'
                                      : 'Estructura y Armado 3D:',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                    color: AppTheme.verdeBosque,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: _controlContador(
                                    titulo: 'Tablas Sup.',
                                    valor: tablasSup3D,
                                    onMenos: () => setStateSheet(() =>
                                        tablasSup3D =
                                            (tablasSup3D - 1).clamp(2, 16)),
onMas: () => setStateSheet(() =>
tablasSup3D =
(tablasSup3D + 1).clamp(2, 16)),
),
),
const SizedBox(width: 6),
Expanded(
child: _controlContador(
titulo: 'Tablas Inf.',
valor: tablasInf3D,
onMenos: () => setStateSheet(() =>
tablasInf3D =
(tablasInf3D - 1).clamp(0, 8)),
onMas: () => setStateSheet(() =>
tablasInf3D =
(tablasInf3D + 1).clamp(0, 8)),
),
),
],
),
const SizedBox(height: 6),
Row(
children: [
Expanded(
child: _controlContador(
titulo: (esTacon || esHuacal)
? 'Tacones Frente'
: 'Barrotes Frente',
valor: taconesFrontales3D,
onMenos: () => setStateSheet(() =>
taconesFrontales3D =
(taconesFrontales3D - 1)
.clamp(2, 6)),
onMas: () => setStateSheet(() =>
taconesFrontales3D =
(taconesFrontales3D + 1)
.clamp(2, 6)),
),
),
const SizedBox(width: 6),
if (esTacon || esHuacal)
Expanded(
child: _controlContador(
titulo: 'Filas Atrás',
valor: filasHaciaAtras3D,
onMenos: () => setStateSheet(() =>
filasHaciaAtras3D =
(filasHaciaAtras3D - 1)
.clamp(2, 6)),
onMas: () => setStateSheet(() =>
filasHaciaAtras3D =
(filasHaciaAtras3D + 1)
.clamp(2, 6)),
),
)
else
const Expanded(child: SizedBox()),
],
),
                                                        if (esTacon || esHuacal) ...[
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Expanded(
                                    child: CheckboxListTile(
                                      contentPadding: EdgeInsets.zero,
                                      dense: true,
                                      activeColor: AppTheme.verdeBosque,
                                      title: const Text(
                                        'Entrelazar tacones superior',
                                        style: TextStyle(fontSize: 12),
                                      ),
                                      value: entrelazarSup3D,
                                      onChanged: (v) {
                                        HapticFeedback.selectionClick();
                                        setStateSheet(
                                            () => entrelazarSup3D = v ?? true);
                                      },
                                    ),
                                  ),
                                  if (entrelazarSup3D)
                                    SizedBox(
                                      width: 135,
                                      child: _controlContador(
                                        titulo: 'Amarre Sup.',
                                        valor: tablasEnlaceSup3D,
                                        onMenos: () => setStateSheet(() =>
                                            tablasEnlaceSup3D =
                                                (tablasEnlaceSup3D - 1)
                                                    .clamp(2, 6)),
                                        onMas: () => setStateSheet(() =>
                                            tablasEnlaceSup3D =
                                                (tablasEnlaceSup3D + 1)
                                                    .clamp(2, 6)),
                                      ),
                                    ),
                                ],
                              ),
                              Row(
                                children: [
                                  Expanded(
                                    child: CheckboxListTile(
                                      contentPadding: EdgeInsets.zero,
                                      dense: true,
                                      activeColor: AppTheme.verdeBosque,
                                      title: Text(
                                        tablasEnlaceInf3D == 2
                                            ? 'Entrelazar inf. (2 laterales)'
                                            : 'Entrelazar tacones inferior',
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                      value: entrelazarInf3D,
                                      onChanged: (v) {
                                        HapticFeedback.selectionClick();
                                        setStateSheet(
                                            () => entrelazarInf3D = v ?? true);
                                      },
                                    ),
                                  ),
                                  if (entrelazarInf3D)
                                    SizedBox(
                                      width: 135,
                                      child: _controlContador(
                                        titulo: tablasEnlaceInf3D == 2
                                            ? 'Laterales Inf.'
                                            : 'Amarre Inf.',
                                        valor: tablasEnlaceInf3D,
                                        onMenos: () => setStateSheet(() =>
                                            tablasEnlaceInf3D =
                                                (tablasEnlaceInf3D - 1)
                                                    .clamp(2, 6)),
                                        onMas: () => setStateSheet(() =>
                                            tablasEnlaceInf3D =
                                                (tablasEnlaceInf3D + 1)
                                                    .clamp(2, 6)),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    if (esHuacal) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                              color: AppTheme.maderaAmbar.withOpacity(0.55)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.carpenter,
                                    size: 17, color: AppTheme.maderaAmbar),
                                SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Despiece por Subensambles de Huacal',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                      color: AppTheme.verdeBosque,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            ExpansionTile(
                              tilePadding: EdgeInsets.zero,
                              title: Text(
                                  hPisoPallet
                                      ? '1. BASE (Materiales Pallet)'
                                      : '1. BASE (Piso Armado)',
                                  style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold)),
                              children: [
                                selectorMpPequeno(
                                  label: hPisoPallet
                                      ? 'Material Tacones / Amarres Base'
                                      : 'Material Polines / Cargadores Base',
                                  valorId: hBasePolinMpId,
                                  alCambiar: (v) =>
                                      setStateSheet(() => hBasePolinMpId = v),
                                ),
                                const SizedBox(height: 6),
                                selectorMpPequeno(
                                  label: 'Material Tablas de Piso Base',
                                  valorId: hBaseTablaMpId,
                                  alCambiar: (v) =>
                                      setStateSheet(() => hBaseTablaMpId = v),
                                ),
                                if (!hPisoPallet) ...[
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _controlContador(
                                          titulo: 'Polines Base',
                                          valor: hBasePolines,
                                          onMenos: () => setStateSheet(() =>
                                              hBasePolines =
                                                  (hBasePolines - 1)
                                                      .clamp(2, 8)),
                                          onMas: () => setStateSheet(() =>
                                              hBasePolines =
                                                  (hBasePolines + 1)
                                                      .clamp(2, 8)),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: _controlContador(
                                          titulo: 'Tablas Piso',
                                          valor: hBaseTablas,
                                          onMenos: () => setStateSheet(() =>
                                              hBaseTablas =
                                                  (hBaseTablas - 1)
                                                      .clamp(2, 20)),
                                          onMas: () => setStateSheet(() =>
                                              hBaseTablas =
                                                  (hBaseTablas + 1)
                                                      .clamp(2, 20)),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                                const SizedBox(height: 6),
                              ],
                            ),
ExpansionTile(
tilePadding: EdgeInsets.zero,
title: const Text(
'2. LATERALES (2 Caras Largas)',
style: TextStyle(
fontSize: 12.5,
fontWeight: FontWeight.bold)),
children: [
selectorMpPequeno(
label: 'Material Postes Laterales',
valorId: hLatPosteMpId,
alCambiar: (v) =>
setStateSheet(() => hLatPosteMpId = v),
),
const SizedBox(height: 6),
selectorMpPequeno(
label: 'Material Travesaños Laterales',
valorId: hLatTravMpId,
alCambiar: (v) =>
setStateSheet(() => hLatTravMpId = v),
),
const SizedBox(height: 6),
selectorMpPequeno(
label: 'Material Diagonales Laterales',
valorId: hLatDiagMpId,
alCambiar: (v) =>
setStateSheet(() => hLatDiagMpId = v),
),
const SizedBox(height: 6),
Row(
children: [
Expanded(
child: _controlContador(
titulo: 'Postes / lado',
valor: hLatPostes,
onMenos: () => setStateSheet(() =>
hLatPostes =
(hLatPostes - 1).clamp(2, 8)),
onMas: () => setStateSheet(() =>
hLatPostes =
(hLatPostes + 1).clamp(2, 8)),
),
),
const SizedBox(width: 6),
Expanded(
child: _controlContador(
titulo: 'Travesaños / lado',
valor: hLatTravesanos,
onMenos: () => setStateSheet(() =>
hLatTravesanos =
(hLatTravesanos - 1)
.clamp(2, 8)),
onMas: () => setStateSheet(() =>
hLatTravesanos =
(hLatTravesanos + 1)
.clamp(2, 8)),
),
),
],
),
const SizedBox(height: 6),
DropdownButtonFormField(
value: hLatDiagTipo,
isDense: true,
decoration: const InputDecoration(
labelText:
'Diagonales de Refuerzo (Laterales)',
),
items: opcionesDiagonales
.map((op) => DropdownMenuItem(
value: op,
child: Text(op,
style: const TextStyle(
fontSize: 12))))
.toList(),
onChanged: (v) {
if (v != null) {
setStateSheet(() {
hLatDiagTipo = v;
conDiagonales3D =
v != 'Sin diagonales' ||
hCabDiagTipo !=
'Sin diagonales';
});
}
},
),
if (hLatDiagTipo == 'Elegir claros')
selectorClarosChips(
postes: hLatPostes,
seleccionados: hLatClarosSel,
onUpdate: () => setStateSheet(() {}),
),
const SizedBox(height: 6),
],
),
ExpansionTile(
tilePadding: EdgeInsets.zero,
title: const Text(
'3. CABECERAS / FRENTES (2 Caras Cortas)',
style: TextStyle(
fontSize: 12.5,
fontWeight: FontWeight.bold)),
children: [
selectorMpPequeno(
label: 'Material Postes Cabeceras',
valorId: hCabPosteMpId,
alCambiar: (v) =>
setStateSheet(() => hCabPosteMpId = v),
),
const SizedBox(height: 6),
selectorMpPequeno(
label: 'Material Travesaños Cabeceras',
valorId: hCabTravMpId,
alCambiar: (v) =>
setStateSheet(() => hCabTravMpId = v),
),
const SizedBox(height: 6),
selectorMpPequeno(
label: 'Material Diagonales Cabeceras',
valorId: hCabDiagMpId,
alCambiar: (v) =>
setStateSheet(() => hCabDiagMpId = v),
),
const SizedBox(height: 6),
Row(
children: [
Expanded(
child: _controlContador(
titulo: 'Postes / frente',
valor: hCabPostes,
onMenos: () => setStateSheet(() =>
hCabPostes =
(hCabPostes - 1).clamp(2, 6)),
onMas: () => setStateSheet(() =>
hCabPostes =
(hCabPostes + 1).clamp(2, 6)),
),
),
const SizedBox(width: 6),
Expanded(
child: _controlContador(
titulo: 'Travesaños / frente',
valor: hCabTravesanos,
onMenos: () => setStateSheet(() =>
hCabTravesanos =
(hCabTravesanos - 1)
.clamp(2, 8)),
onMas: () => setStateSheet(() =>
hCabTravesanos =
(hCabTravesanos + 1)
.clamp(2, 8)),
),
),
],
),
const SizedBox(height: 6),
DropdownButtonFormField(
value: hCabDiagTipo,
isDense: true,
decoration: const InputDecoration(
labelText:
'Diagonales de Refuerzo (Cabeceras)',
),
items: opcionesDiagonales
.map((op) => DropdownMenuItem(
value: op,
child: Text(op,
style: const TextStyle(
fontSize: 12))))
.toList(),
onChanged: (v) {
if (v != null) {
setStateSheet(() {
hCabDiagTipo = v;
conDiagonales3D =
v != 'Sin diagonales' ||
hLatDiagTipo !=
'Sin diagonales';
});
}
},
),
if (hCabDiagTipo == 'Elegir claros')
selectorClarosChips(
postes: hCabPostes,
seleccionados: hCabClarosSel,
onUpdate: () => setStateSheet(() {}),
),
const SizedBox(height: 6),
],
),
ExpansionTile(
tilePadding: EdgeInsets.zero,
title: const Text('4. TAPA (Cubierta Superior)',
style: TextStyle(
fontSize: 12.5,
fontWeight: FontWeight.bold)),
children: [
selectorMpPequeno(
label: 'Material Cargadores de Tapa',
valorId: hTapaCargMpId,
alCambiar: (v) =>
setStateSheet(() => hTapaCargMpId = v),
),
const SizedBox(height: 6),
selectorMpPequeno(
label: 'Material Tablas Cubierta Tapa',
valorId: hTapaTablaMpId,
alCambiar: (v) =>
setStateSheet(() => hTapaTablaMpId = v),
),
const SizedBox(height: 6),
Row(
children: [
Expanded(
child: _controlContador(
titulo: 'Cargadores Tapa',
valor: hTapaCargadores,
onMenos: () => setStateSheet(() =>
hTapaCargadores =
(hTapaCargadores - 1)
.clamp(0, 6)),
onMas: () => setStateSheet(() =>
hTapaCargadores =
(hTapaCargadores + 1)
.clamp(0, 6)),
),
),
const SizedBox(width: 6),
Expanded(
child: _controlContador(
titulo: 'Tablas Tapa',
valor: hTapaTablas,
onMenos: () => setStateSheet(() =>
hTapaTablas =
(hTapaTablas - 1).clamp(0, 20)),
onMas: () => setStateSheet(() =>
hTapaTablas =
(hTapaTablas + 1).clamp(0, 20)),
),
),
],
),
const SizedBox(height: 6),
],
),
const SizedBox(height: 6),
SizedBox(
width: double.infinity,
child: ElevatedButton.icon(
style: ElevatedButton.styleFrom(
backgroundColor: AppTheme.verdeBosque,
foregroundColor: Colors.white,
),
icon: const Icon(Icons.auto_fix_high, size: 18),
label: const Text(
'Calcular y Cargar Despiece Completo'),
onPressed: () {
HapticFeedback.mediumImpact();
final L = largo3D > 0 ? largo3D : 48.0;
final W = ancho3D > 0 ? ancho3D : 40.0;
final H = alto3D > 0 ? alto3D : 30.0;
final nuevosItems = <Map<String, dynamic>>[];
if (hPisoPallet) {
final totalTacones =
taconesFrontales3D * filasHaciaAtras3D;
nuevosItems.add(crearItemCalculado(
etiqueta: '[BASE Pallet Tacón]',
mp: buscarMp(hBasePolinMpId),
largoIn: 4.0,
cantidad: totalTacones.toDouble(),
));
final totalTablasPallet = tablasSup3D +
tablasInf3D +
(entrelazarSup3D
? tablasEnlaceSup3D
: 0) +
(entrelazarInf3D
? tablasEnlaceInf3D
: 0);
nuevosItems.add(crearItemCalculado(
etiqueta: '[BASE Pallet Tabla]',
mp: buscarMp(hBaseTablaMpId),
largoIn: W,
cantidad: totalTablasPallet.toDouble(),
));
} else {
if (hBasePolines > 0) {
nuevosItems.add(crearItemCalculado(
etiqueta: '[BASE Polín]',
mp: buscarMp(hBasePolinMpId),
largoIn: L,
cantidad: hBasePolines.toDouble(),
));
}
if (hBaseTablas > 0) {
nuevosItems.add(crearItemCalculado(
etiqueta: '[BASE Piso]',
mp: buscarMp(hBaseTablaMpId),
largoIn: W,
cantidad: hBaseTablas.toDouble(),
));
}
}
if (hLatPostes > 0) {
nuevosItems.add(crearItemCalculado(
etiqueta: '[LATERAL x2 Poste]',
mp: buscarMp(hLatPosteMpId),
largoIn: H,
cantidad: (hLatPostes * 2).toDouble(),
));
}
if (hLatTravesanos > 0) {
nuevosItems.add(crearItemCalculado(
etiqueta: '[LATERAL x2 Trav.]',
mp: buscarMp(hLatTravMpId),
largoIn: L,
cantidad:
(hLatTravesanos * 2).toDouble(),
));
}
final diagLatPorCara = contarDiagonalesPorCara(
hLatDiagTipo, hLatPostes, hLatClarosSel);
if (diagLatPorCara > 0) {
final descClarosLat =
hLatDiagTipo == 'Elegir claros'
? 'Claros ${hLatClarosSel.join(",")}'
: hLatDiagTipo;
nuevosItems.add(crearItemCalculado(
etiqueta:
'[LATERAL x2 Diag. $descClarosLat]',
mp: buscarMp(hLatDiagMpId),
largoIn: largoDiagonalIn(
hLatDiagTipo, L, H, hLatPostes),
cantidad:
(diagLatPorCara * 2).toDouble(),
));
}
if (hCabPostes > 0) {
nuevosItems.add(crearItemCalculado(
etiqueta: '[CABECERA x2 Poste]',
mp: buscarMp(hCabPosteMpId),
largoIn: H,
cantidad: (hCabPostes * 2).toDouble(),
));
}
if (hCabTravesanos > 0) {
nuevosItems.add(crearItemCalculado(
etiqueta: '[CABECERA x2 Trav.]',
mp: buscarMp(hCabTravMpId),
largoIn: W,
cantidad:
(hCabTravesanos * 2).toDouble(),
));
}
final diagCabPorCara = contarDiagonalesPorCara(
hCabDiagTipo, hCabPostes, hCabClarosSel);
if (diagCabPorCara > 0) {
final descClarosCab =
hCabDiagTipo == 'Elegir claros'
? 'Claros ${hCabClarosSel.join(",")}'
: hCabDiagTipo;
nuevosItems.add(crearItemCalculado(
etiqueta:
'[CABECERA x2 Diag. $descClarosCab]',
mp: buscarMp(hCabDiagMpId),
largoIn: largoDiagonalIn(
hCabDiagTipo, W, H, hCabPostes),
cantidad:
(diagCabPorCara * 2).toDouble(),
));
}
if (hTapaCargadores > 0) {
nuevosItems.add(crearItemCalculado(
etiqueta: '[TAPA Cargador]',
mp: buscarMp(hTapaCargMpId),
largoIn: W,
cantidad: hTapaCargadores.toDouble(),
));
}
if (hTapaTablas > 0) {
nuevosItems.add(crearItemCalculado(
etiqueta: '[TAPA Cubierta]',
mp: buscarMp(hTapaTablaMpId),
largoIn: L,
cantidad: hTapaTablas.toDouble(),
));
}
setStateSheet(() {
materialesCot
..clear()
..addAll(nuevosItems);
});
},
),
),
],
),
),
],
                                        const SizedBox(height: 8),
                    Modelador3DTarima(
                      boundaryKey: boundary3DKey,
                      tipoProducto: tipoProducto,
                      largoIn: largo3D > 0 ? largo3D : 48,
                      anchoIn: ancho3D > 0 ? ancho3D : 40,
                      altoIn: alto3D > 0 ? alto3D : 30,
                      tablasSup:
                          esHuacal && !hPisoPallet ? hBaseTablas : tablasSup3D,
                      tablasInf: esHuacal && !hPisoPallet ? 0 : tablasInf3D,
                      taconesFrontales: esHuacal && !hPisoPallet
                          ? hBasePolines
                          : taconesFrontales3D,
                      filasHaciaAtras: filasHaciaAtras3D,
                      tablasEnlaceSup: tablasEnlaceSup3D,
                      tablasEnlaceInf: tablasEnlaceInf3D,
                      entrelazarSup:
                          esHuacal && !hPisoPallet ? false : entrelazarSup3D,
                      entrelazarInf:
                          esHuacal && !hPisoPallet ? false : entrelazarInf3D,
                      conDiagonales: conDiagonales3D,
                      hLatPostes: hLatPostes,
                      hLatTravesanos: hLatTravesanos,
                      hLatDiagTipo: hLatDiagTipo,
                      hCabPostes: hCabPostes,
                      hCabTravesanos: hCabTravesanos,
                      hCabDiagTipo: hCabDiagTipo,
                      hTapaTablas: hTapaTablas,
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: AppTheme.maderaAmbar.withOpacity(0.45)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.engineering,
                                  size: 16, color: AppTheme.maderaAmbar),
                              const SizedBox(width: 6),
                              Text(
                                'Ingeniería y Resistencia Estimada (${(ingRes['pt_estimados'] as double).toStringAsFixed(1)} PT)',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                  color: AppTheme.textoOscuro,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              _chipIngenieria(
                                'Peso Propio',
                                '~${(ingRes['peso_kg'] as double).toStringAsFixed(1)} kg',
                                AppTheme.maderaAmbar,
                              ),
                              _chipIngenieria(
                                'Carga Dinámica',
                                '${(ingRes['carga_dinamica_kg'] as double).toStringAsFixed(0)} kg',
                                AppTheme.verdeBosque,
                              ),
                              _chipIngenieria(
                                'Carga Estática',
                                '${(ingRes['carga_estatica_kg'] as double).toStringAsFixed(0)} kg',
                                AppTheme.verdeEsmeralda,
                              ),
                              _chipIngenieria(
                                'En Rack',
                                '${(ingRes['carga_rack_kg'] as double).toStringAsFixed(0)} kg',
                                Colors.blueGrey.shade700,
                              ),
                              if (esHuacal)
                                _chipIngenieria(
                                  'Apilamiento Tapa',
                                  '${(ingRes['carga_apilamiento_kg'] as double).toStringAsFixed(0)} kg',
                                  Colors.deepOrange.shade700,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: clienteCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Cliente / Empresa *',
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
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: proyectoCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Nombre Modelo / Proyecto *',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 22),
                    const Text(
                      'Agregar Materia Prima / Cortes Extra',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.verdeBosque,
                      ),
                    ),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<int>(
                      value: mpId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Materia Prima (Almacén)',
                      ),
                      items: materias
                          .map((m) => DropdownMenuItem<int>(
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
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        if (esMaderaActual) ...[
                          Expanded(
                            child: TextField(
                              controller: largoCorteCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Largo corte (")',
                              ),
                              onChanged: (val) => setStateSheet(() {}),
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
                            ),
                            onChanged: (val) => setStateSheet(() {}),
                          ),
                        ),
                        const SizedBox(width: 6),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.maderaAmbar,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 14),
                          ),
                          onPressed: () {
                            if (cantPiezas <= 0) return;
                            HapticFeedback.lightImpact();
                            final sub = cUnitPreview * cantPiezas;
                            final ptTotalItem =
                                esMaderaActual ? (ptPreview * cantPiezas) : 0.0;
                            final det = esMaderaActual && largoCorteIn > 0
                                ? 'Corte ${largoCorteIn.toStringAsFixed(2)}" (${ptPreview.toStringAsFixed(2)} PT/pz)'
                                : txt(mpActual, 'unidad', def: 'Pieza');

                            setStateSheet(() {
                              materialesCot.add({
                                'materia_prima_id': mpActual['id'],
                                'mp_codigo': txt(mpActual, 'codigo'),
                                'mp_nombre': txt(mpActual, 'nombre'),
                                'cantidad': cantPiezas,
                                'detalle_corte': det,
                                'pt_total': ptTotalItem,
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
final subTxt =
numVal(it, 'subtotal').toStringAsFixed(2);
return Card(
margin: const EdgeInsets.only(bottom: 6),
child: ListTile(
dense: true,
title: Text(
'${numVal(it, 'cantidad')}x ${txt(it, 'mp_nombre')}',
style:
const TextStyle(fontWeight: FontWeight.bold),
),
subtitle: Text(
'${txt(it, 'detalle_corte')} | $$subTxt',
),
trailing: IconButton(
icon: const Icon(Icons.delete_outline,
color: Colors.red, size: 20),
onPressed: () {
HapticFeedback.lightImpact();
setStateSheet(
() => materialesCot.removeAt(idx));
},
),
),
);
}),
],
const Divider(height: 22),
Row(
children: [
Expanded(
child: TextField(
controller: transporteCtrl,
keyboardType: TextInputType.number,
decoration: const InputDecoration(
labelText: 'Flete / Transp. ($)',
),
onChanged: (val) => setStateSheet(() {}),
),
),
const SizedBox(width: 6),
Expanded(
child: TextField(
controller: certificacionCtrl,
keyboardType: TextInputType.number,
decoration: const InputDecoration(
labelText: 'Sello HT ($)',
),
onChanged: (val) => setStateSheet(() {}),
),
),
const SizedBox(width: 6),
Expanded(
child: TextField(
controller: utilidadPctCtrl,
keyboardType: TextInputType.number,
decoration: const InputDecoration(
labelText: 'Margen (%)',
),
onChanged: (val) {
precioManualActivo = false;
setStateSheet(() {});
},
),
),
],
),
const SizedBox(height: 10),
Container(
padding: const EdgeInsets.all(12),
decoration: BoxDecoration(
color: AppTheme.verdeMentaSuave.withOpacity(0.5),
borderRadius: BorderRadius.circular(14),
border: Border.all(
color: AppTheme.verdeEsmeralda.withOpacity(0.3),
),
),
child: Column(
children: [
Row(
children: [
Expanded(
child: TextField(
controller: precioFinalCtrl,
keyboardType: TextInputType.number,
decoration: const InputDecoration(
labelText: 'Precio Elegido 1-99 s/IVA ($)',
),
onChanged: (val) {
precioManualActivo = true;
setStateSheet(() {});
},
),
),
const SizedBox(width: 12),
Column(
crossAxisAlignment: CrossAxisAlignment.end,
children: [
Text(
'Costo Base: $${costoBaseTotal.toStringAsFixed(2)}',
style: const TextStyle(fontSize: 12),
),
Text(
'IVA 16%: $${ivaFinal.toStringAsFixed(2)}',
style: const TextStyle(fontSize: 12),
),
Text(
'Total c/IVA: $${totalConIvaFinal.toStringAsFixed(2)}',
style: const TextStyle(
fontWeight: FontWeight.bold,
color: AppTheme.verdeBosque,
fontSize: 15,
),
),
],
),
],
),
const SizedBox(height: 8),
Builder(
builder: (_) {
final diff =
precioSinIvaFinal - precioCalculadoSugerido;
final margenReal = costoBaseTotal > 0
? ((precioSinIvaFinal - costoBaseTotal) /
costoBaseTotal) *
100
: 0.0;
final esMayorOIgual = diff >= -0.01;
final colorComp = esMayorOIgual
? AppTheme.verdeBosque
: Colors.red.shade700;
return Container(
width: double.infinity,
padding: const EdgeInsets.symmetric(
horizontal: 10, vertical: 6),
decoration: BoxDecoration(
color: colorComp.withOpacity(0.1),
borderRadius: BorderRadius.circular(8),
border: Border.all(
color: colorComp.withOpacity(0.4)),
),
child: Row(
mainAxisAlignment:
MainAxisAlignment.spaceBetween,
children: [
Text(
'Propuesto: $${precioCalculadoSugerido.toStringAsFixed(2)}',
style: const TextStyle(
fontSize: 11.5,
fontWeight: FontWeight.w600),
),
Text(
'${diff >= 0 ? '+' : ''}$${diff.toStringAsFixed(2)} (Margen real: ${margenReal.toStringAsFixed(1)}%)',
style: TextStyle(
fontSize: 11.5,
fontWeight: FontWeight.bold,
color: colorComp,
),
),
],
),
);
},
),
const Divider(height: 16),
Row(
children: [
Expanded(
child: TextField(
controller: desc100Ctrl,
keyboardType: TextInputType.number,
decoration: const InputDecoration(
labelText: 'Desc. 100-499 (%)',
isDense: true,
),
onChanged: (val) => setStateSheet(() {}),
),
),
const SizedBox(width: 8),
Expanded(
child: TextField(
controller: desc500Ctrl,
keyboardType: TextInputType.number,
decoration: const InputDecoration(
labelText: 'Desc. 500+ (%)',
isDense: true,
),
onChanged: (val) => setStateSheet(() {}),
),
),
],
),
const SizedBox(height: 8),
Row(
mainAxisAlignment: MainAxisAlignment.spaceBetween,
children: [
_chipIngenieria(
'1–99 pzas',
'$${precioSinIvaFinal.toStringAsFixed(2)}',
AppTheme.verdeBosque,
),
_chipIngenieria(
'100–499 pzas',
'$${precio100_499.toStringAsFixed(2)}',
AppTheme.verdeEsmeralda,
),
_chipIngenieria(
'500+ pzas',
'$${precio500Mas.toStringAsFixed(2)}',
AppTheme.maderaAmbar,
),
],
),
],
),
),
const SizedBox(height: 10),
TextField(
controller: condicionesPagoCtrl,
decoration: const InputDecoration(
labelText: 'Condiciones Comerciales / Pago',
),
),
const SizedBox(height: 14),
SizedBox(
width: double.infinity,
child: ElevatedButton.icon(
style: ElevatedButton.styleFrom(
padding: const EdgeInsets.symmetric(vertical: 15),
),
onPressed: guardando
? null
: () async {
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
setStateSheet(() => guardando = true);
try {
HapticFeedback.mediumImpact();
final paqueteInterno = {
'tipo': tipoProducto,
'dirigido_a': dirigidoACtrl.text.trim(),
'tablas_sup': tablasSup3D,
'tablas_inf': tablasInf3D,
'tacones_frontales': taconesFrontales3D,
'filas_hacia_atras': filasHaciaAtras3D,
'tablas_enlace_sup': tablasEnlaceSup3D,
'tablas_enlace_inf': tablasEnlaceInf3D,
'entrelazar_sup': entrelazarSup3D,
'entrelazar_inf': entrelazarInf3D,
'con_diagonales': conDiagonales3D,
'h_piso_pallet': hPisoPallet,
'h_base_polin_mp': hBasePolinMpId,
'h_base_tabla_mp': hBaseTablaMpId,
'h_base_polines': hBasePolines,
'h_base_tablas': hBaseTablas,
'h_lat_poste_mp': hLatPosteMpId,
'h_lat_trav_mp': hLatTravMpId,
'h_lat_diag_mp': hLatDiagMpId,
'h_lat_postes': hLatPostes,
'h_lat_travesanos': hLatTravesanos,
'h_lat_diag_tipo': hLatDiagTipo,
'h_lat_claros': hLatClarosSel,
'h_cab_poste_mp': hCabPosteMpId,
'h_cab_trav_mp': hCabTravMpId,
'h_cab_diag_mp': hCabDiagMpId,
'h_cab_postes': hCabPostes,
'h_cab_travesanos': hCabTravesanos,
'h_cab_diag_tipo': hCabDiagTipo,
'h_cab_claros': hCabClarosSel,
'h_tapa_carg_mp': hTapaCargMpId,
'h_tapa_tabla_mp': hTapaTablaMpId,
'h_tapa_cargadores': hTapaCargadores,
'h_tapa_tablas': hTapaTablas,
'ingenieria': ingRes,
'condiciones_pago':
condicionesPagoCtrl.text.trim(),
'transporte': transporte,
'certificacion': certificacion,
'utilidad_pct': margenPct,
'costo_base_total': costoBaseTotal,
'precio_propuesto':
precioCalculadoSugerido,
'desc_100_499_pct': desc100Pct,
'desc_500_mas_pct': desc500Pct,
'precio_1_99': precioSinIvaFinal,
'precio_100_499': precio100_499,
'precio_500_mas': precio500Mas,
'precio_manual': precioManualActivo,
'aprobada':
datosInternos['aprobada'] == true,
'modelo_codigo':
datosInternos['modelo_codigo']
?.toString() ??
'',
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
                            await DBHelper.generarFolioDiario(
                                'cotizaciones');
                        registro['fecha'] = DateFormat('yyyy-MM-dd')
                            .format(DateTime.now());
                        await db.insert('cotizaciones', registro);
                      }
                      await NubeSync.sincronizarAhora();
                      if (ctx.mounted) Navigator.pop(ctx);
                      await _cargarCotizaciones();
                    } catch (e) {
                      if (ctx.mounted) {
                        setStateSheet(() => guardando = false);
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(
                            content: Text('Error al guardar: $e'),
                            backgroundColor: Colors.red.shade700,
                          ),
                        );
                      }
                    }
                  },
            icon: Icon(guardando
                ? Icons.hourglass_top
                : Icons.save_rounded),
            label: Text(guardando
                ? 'GUARDANDO...'
                : (esEdicion
                    ? 'Actualizar Cotización'
                    : 'Guardar Cotización')),
          ),
        ),
        const SizedBox(height: 18),
      ],
    ),
  ),
);
},
),
);
} catch (e) {
if (mounted) {
ScaffoldMessenger.of(context).showSnackBar(
SnackBar(
content: Text('Error al abrir formulario: $e'),
backgroundColor: Colors.red.shade700,
),
);
}
}
}

  Widget _chipIngenieria(String titulo, String valor, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            titulo,
            style: TextStyle(fontSize: 9.5, color: Colors.grey.shade700),
          ),
          Text(
            valor,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _controlContador({
    required String titulo,
    required int valor,
    required VoidCallback onMenos,
    required VoidCallback onMas,
  }) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.verdeEsmeralda.withOpacity(0.35)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
                  overflow: TextOverflow.ellipsis,
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 150),
                  child: Text(
                    '$valor pzs',
                    key: ValueKey(valor),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.verdeBosque,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  HapticFeedback.lightImpact();
                  onMenos();
                },
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.remove,
                      size: 16, color: AppTheme.textoOscuro),
                ),
              ),
              const SizedBox(width: 4),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  HapticFeedback.lightImpact();
                  onMas();
                },
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppTheme.verdeMentaSuave,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.add,
                      size: 16, color: AppTheme.verdeBosque),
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
    final totalCotizado = _cotizaciones.fold(
        0.0, (sum, item) => sum + numVal(item, 'total_con_iva'));
    final aprobadasCount = _cotizaciones
        .where((c) => _decodificarInterno(c)['aprobada'] == true)
        .length;
    final kpiVolumen = (totalCotizado / 1000).toStringAsFixed(1);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cotizador e Ingeniería 3D'),
        flexibleSpace: Container(
          decoration: const BoxDecoration(gradient: AppTheme.gradientePrincipal),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          HapticFeedback.mediumImpact();
          _abrirFormularioCotizacion();
        },
        icon: const Icon(Icons.add_box_rounded),
        label: const Text('Nueva Cotización',
            style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
            decoration: const BoxDecoration(
              gradient: AppTheme.gradientePrincipal,
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(24),
                bottomRight: Radius.circular(24),
              ),
            ),
            child: Row(
              children: [
                _kpiCard(
                  icono: Icons.description_outlined,
                  titulo: 'Cotizaciones',
                  valor: '${_cotizaciones.length}',
                ),
                const SizedBox(width: 8),
                _kpiCard(
                  icono: Icons.verified_outlined,
                  titulo: 'Aprobadas',
                  valor: '$aprobadasCount',
                ),
                const SizedBox(width: 8),
                _kpiCard(
                  icono: Icons.payments_outlined,
                  titulo: 'Volumen c/IVA',
                  valor: '\$${kpiVolumen}k',
                ),
              ],
            ),
          ),
          Expanded(
            child: _cargando
                ? const Center(child: CircularProgressIndicator())
                : _cotizaciones.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.architecture,
                                size: 64, color: Colors.grey.shade400),
                            const SizedBox(height: 8),
                            Text(
                              'Aún no hay cotizaciones.\nToca "Nueva Cotización" para diseñar en 3D.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.grey.shade600),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 80),
                        itemCount: _cotizaciones.length,
                        itemBuilder: (ctx, i) {
                          final c = _cotizaciones[i];
                          final interno = _decodificarInterno(c);
                          final tipoLimpio = interno['tipo']?.toString() ??
                              txt(c, 'tipo_producto');
                          final aprobada = interno['aprobada'] == true;
                          final modCod =
interno['modelo_codigo']?.toString() ?? '';
final p1 = numVal(interno, 'precio_1_99',
def: numVal(c, 'precio_sin_iva'));
final pPropuesto =
numVal(interno, 'precio_propuesto', def: p1);
final p100 = numVal(interno, 'precio_100_499',
def: p1 * 0.96);
final p500 = numVal(interno, 'precio_500_mas',
def: p1 * 0.92);
final totIvaTxt =
numVal(c, 'total_con_iva').toStringAsFixed(2);
return Card(
margin: const EdgeInsets.only(bottom: 12),
child: Padding(
padding: const EdgeInsets.all(14),
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Row(
mainAxisAlignment:
MainAxisAlignment.spaceBetween,
children: [
Container(
padding: const EdgeInsets.symmetric(
horizontal: 10, vertical: 4),
decoration: BoxDecoration(
color: AppTheme.verdeMentaSuave,
borderRadius:
BorderRadius.circular(20),
),
child: Text(
'Folio #${txt(c, 'folio')} • ${txt(c, 'fecha')}',
style: const TextStyle(
fontWeight: FontWeight.bold,
fontSize: 12,
color: AppTheme.verdeBosque,
),
),
),
Container(
padding: const EdgeInsets.symmetric(
horizontal: 10, vertical: 4),
decoration: BoxDecoration(
color: aprobada
? AppTheme.verdeBosque
: AppTheme.maderaCrema,
borderRadius:
BorderRadius.circular(20),
),
child: Row(
mainAxisSize: MainAxisSize.min,
children: [
Icon(
aprobada
? Icons.check_circle
: Icons.pending_actions,
size: 14,
color: aprobada
? Colors.white
: AppTheme.maderaAmbar,
),
const SizedBox(width: 4),
Text(
aprobada
? 'Aprobada ($modCod)'
: 'En Revisión',
style: TextStyle(
color: aprobada
? Colors.white
: AppTheme.maderaAmbar,
fontWeight: FontWeight.bold,
fontSize: 11,
),
),
],
),
),
],
),
const SizedBox(height: 10),
Text(
txt(c, 'cliente_nombre'),
style: const TextStyle(
fontSize: 17,
fontWeight: FontWeight.bold,
color: AppTheme.textoOscuro,
),
),
const SizedBox(height: 2),
Text(
'$tipoLimpio: ${txt(c, 'nombre_proyecto')} (${numVal(c, 'largo_in')}" x ${numVal(c, 'ancho_in')}")',
style:
TextStyle(color: Colors.grey.shade700),
),
const SizedBox(height: 8),
Container(
padding: const EdgeInsets.all(10),
decoration: BoxDecoration(
color: AppTheme.fondoCalido,
borderRadius: BorderRadius.circular(10),
),
child: Column(
crossAxisAlignment:
CrossAxisAlignment.start,
children: [
Row(
mainAxisAlignment:
MainAxisAlignment.spaceBetween,
children: [
Text(
'Elegido: $${p1.toStringAsFixed(2)} (Prop: $${pPropuesto.toStringAsFixed(2)})',
style: const TextStyle(
fontSize: 12,
fontWeight: FontWeight.w600),
),
Text(
'Total c/IVA: $$totIvaTxt',
style: const TextStyle(
fontWeight: FontWeight.bold,
fontSize: 14.5,
color: AppTheme.verdeBosque,
),
),
],
),
const SizedBox(height: 4),
Text(
'100-499 pzas: $${p100.toStringAsFixed(2)}  •  500+ pzas: $${p500.toStringAsFixed(2)} (s/IVA)',
style: TextStyle(
fontSize: 11.5,
color: Colors.grey.shade700,
),
),
],
),
),
const SizedBox(height: 10),
Wrap(
spacing: 6,
runSpacing: 6,
children: [
OutlinedButton.icon(
onPressed: () =>
_abrirFormularioCotizacion(
cotExistente: c),
icon: const Icon(Icons.edit, size: 16),
label: const Text('Editar'),
),
OutlinedButton.icon(
onPressed: () => _exportarPdfCon3D(c,
esInterna: false),
icon: const Icon(Icons.picture_as_pdf,
size: 16),
label: const Text('PDF Cliente'),
),
OutlinedButton.icon(
style: OutlinedButton.styleFrom(
foregroundColor: AppTheme.maderaAmbar,
),
onPressed: () => _exportarPdfCon3D(c,
esInterna: true),
icon: const Icon(Icons.analytics,
size: 16),
label: const Text('PDF Interna'),
),
OutlinedButton.icon(
onPressed: () => _exportarPdfCon3D(c,
compartirDirecto: true,
esInterna: false),
icon: const Icon(Icons.share, size: 16),
label: const Text('Compartir'),
),
OutlinedButton.icon(
onPressed: _accionEnCurso
? null
: () => _duplicarCotizacion(c),
icon: const Icon(Icons.copy, size: 16),
label: const Text('Duplicar'),
),
if (!aprobada)
ElevatedButton.icon(
style: ElevatedButton.styleFrom(
backgroundColor:
AppTheme.maderaAmbar,
),
onPressed: _accionEnCurso
? null
: () => _aprobarYCrearModelo(c),
icon: const Icon(Icons.check_circle,
size: 16),
label: const Text('Aprobar'),
),
ElevatedButton.icon(
onPressed: _accionEnCurso
? null
: () =>
_convertirCotizacionAVenta(c),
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
),
],
),
);
}
Widget _kpiCard({
required IconData icono,
required String titulo,
required String valor,
}) {
return Expanded(
child: Container(
padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
decoration: BoxDecoration(
color: Colors.white.withOpacity(0.14),
borderRadius: BorderRadius.circular(14),
border: Border.all(color: Colors.white.withOpacity(0.2)),
),
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Icon(icono, color: AppTheme.maderaCrema, size: 18),
const SizedBox(height: 4),
Text(
valor,
style: const TextStyle(
color: Colors.white,
fontSize: 17,
fontWeight: FontWeight.bold,
),
),
Text(
titulo,
style: TextStyle(
color: Colors.white.withOpacity(0.85),
fontSize: 11,
),
),
],
),
),
);
}
}
