import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../db/db_helper.dart';
import '../theme/app_theme.dart';
import '../utils/calculos_madera.dart';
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

  static const List<Map<String, dynamic>> _subensamblesConfig = [
    {'id': 'BASE_PALET', 'label': 'Base / Piso', 'icono': Icons.pallet},
    {'id': 'ACCESORIOS', 'label': 'Refuerzos Caja', 'icono': Icons.architecture},
    {'id': 'LATERALES', 'label': 'Laterales', 'icono': Icons.view_sidebar},
    {'id': 'FRENTES', 'label': 'Frentes', 'icono': Icons.crop_portrait},
    {'id': 'TAPA', 'label': 'Tapa', 'icono': Icons.roofing},
    {'id': 'TODOS', 'label': 'Vista Total', 'icono': Icons.list_alt},
  ];

  @override
  void initState() {
    super.initState();
    _cargarCotizaciones();
  }

  int intVal(Map<String, dynamic> m, String k, {int def = 0}) =>
      int.tryParse(m[k]?.toString() ?? '') ?? def;

  String _pesos(num val) => '\$${val.toStringAsFixed(2)}';

  double _leerEnPulgadas(String texto, bool esCm) {
    final val = CalculosMadera.parsearFraccion(texto);
    if (val <= 0) return 0.0;
    return esCm ? (val / 2.54) : val;
  }

  String _formatearUnidad(double pulg, bool aCm) {
    if (pulg <= 0) return '';
    if (aCm) {
      return (pulg * 2.54).toStringAsFixed(1);
    }
    return pulg.toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '');
  }

  Map<String, dynamic> _leerConfigDiseno(Map<String, dynamic>? cot) {
    if (cot == null) return {};
    final raw = cot['config_diseno']?.toString() ?? '';
    if (raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return {};
  }
  Future<void> _asegurarColumnasCotizaciones() async {
    final db = await DBHelper.database;
    await db.execute('''
      CREATE TABLE IF NOT EXISTS cotizaciones (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        folio TEXT,
        fecha TEXT,
        cliente_nombre TEXT,
        nombre_proyecto TEXT,
        tipo_producto TEXT,
        cantidad_lote REAL DEFAULT 1,
        largo_in REAL DEFAULT 48,
        ancho_in REAL DEFAULT 40,
        alto_in REAL DEFAULT 5.5,
        total_pt REAL DEFAULT 0,
        costo_materiales REAL DEFAULT 0,
        mano_obra REAL DEFAULT 0,
        transporte REAL DEFAULT 0,
        certificacion REAL DEFAULT 0,
        utilidad_pct REAL DEFAULT 30,
        precio_propuesto REAL DEFAULT 0,
        precio_sin_iva REAL DEFAULT 0,
        precio_100_499 REAL DEFAULT 0,
        precio_500_mas REAL DEFAULT 0,
        iva REAL DEFAULT 0,
        total_con_iva REAL DEFAULT 0,
        condiciones_pago TEXT,
        config_diseno TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS cotizacion_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        cotizacion_id INTEGER,
        mp_codigo TEXT,
        mp_nombre TEXT,
        detalle_corte TEXT,
        cantidad REAL DEFAULT 1,
        pt_total REAL DEFAULT 0,
        pt_merma REAL DEFAULT 0,
        largo_madre_in REAL DEFAULT 96,
        costo_unitario REAL DEFAULT 0,
        subtotal REAL DEFAULT 0
      )
    ''');
    for (final sql in [
      'ALTER TABLE cotizaciones ADD COLUMN cantidad_lote REAL DEFAULT 1',
      'ALTER TABLE cotizaciones ADD COLUMN mano_obra REAL DEFAULT 0',
      'ALTER TABLE cotizaciones ADD COLUMN costo_materiales REAL DEFAULT 0',
      'ALTER TABLE cotizaciones ADD COLUMN total_pt REAL DEFAULT 0',
      'ALTER TABLE cotizaciones ADD COLUMN config_diseno TEXT',
      'ALTER TABLE cotizacion_items ADD COLUMN pt_merma REAL DEFAULT 0',
      'ALTER TABLE cotizacion_items ADD COLUMN largo_madre_in REAL DEFAULT 96',
    ]) {
      try {
        await db.execute(sql);
      } catch (_) {}
    }
  }

  Future<int> _guardarSeguro(
    String tabla,
    Map<String, dynamic> datosPropuestos, {
    int? idActualizar,
  }) async {
    final db = await DBHelper.database;
    final info = await db.rawQuery('PRAGMA table_info($tabla)');
    final Map<String, dynamic> datosLimpios = {};

    for (final col in info) {
      final nombreCol = col['name'].toString();
      if (nombreCol == 'id') continue;
      if (datosPropuestos.containsKey(nombreCol)) {
        datosLimpios[nombreCol] = datosPropuestos[nombreCol];
      } else if (idActualizar == null &&
          (col['notnull'] as int? ?? 0) == 1 &&
          col['dflt_value'] == null) {
        final tipo = col['type'].toString().toUpperCase();
        datosLimpios[nombreCol] =
            (tipo.contains('INT') || tipo.contains('REAL')) ? 0 : '';
      }
    }

    if (idActualizar != null) {
      await db.update(tabla, datosLimpios,
          where: 'id = ?', whereArgs: [idActualizar]);
      return idActualizar;
    } else {
      return await db.insert(tabla, datosLimpios);
    }
  }

  Future<void> _cargarCotizaciones() async {
    if (!mounted) return;
    setState(() => _cargando = true);
    try {
      await _asegurarColumnasCotizaciones();
      final db = await DBHelper.database;
      final res = await db.query('cotizaciones',
          orderBy: 'fecha DESC, folio DESC, id DESC');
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

  String _obtenerUnidad(Map<String, dynamic> mp) {
    final cat = (mp['categoria']?.toString() ?? '').toLowerCase();
    if (cat == 'madera') return 'PT';
    final cod = (mp['codigo']?.toString() ?? '').toUpperCase();
    if (cod.startsWith('TA') || cod.startsWith('PO') || cod.startsWith('BA')) {
      return 'PT';
    }
    final u = (mp['unidad']?.toString() ?? '').trim();
    return u.isNotEmpty ? u : 'pza';
  }

  double _obtenerCostoBaseMaterial(Map<String, dynamic> mp, bool esMaderaPT) {
    if (esMaderaPT) {
      final cPt = numVal(mp, 'costo_pie_tablar');
      if (cPt > 0) return cPt;
      final ptUnidad = numVal(mp, 'pies_tablares_unidad');
      final cUnit = numVal(mp, 'costo_unitario');
      if (ptUnidad > 0 && cUnit > 0) return cUnit / ptUnidad;
      return cUnit;
    }
    return numVal(mp, 'costo_unitario');
  }

  String _detectarSubensambleDesdeDetalle(String detalle) {
    final upper = detalle.toUpperCase();
    if (upper.startsWith('[BASE_PALET]') || upper.startsWith('[BASE_HUACAL]')) {
      return 'BASE_PALET';
    }
    if (upper.startsWith('[ACCESORIOS]')) return 'ACCESORIOS';
    if (upper.startsWith('[LATERALES]') || upper.startsWith('[COSTADOS]')) {
      return 'LATERALES';
    }
    if (upper.startsWith('[FRENTES]') || upper.startsWith('[CABECERAS]')) {
      return 'FRENTES';
    }
    if (upper.startsWith('[TAPA')) return 'TAPA';
    return 'BASE_PALET';
  }

  Future<List<Map<String, dynamic>>> _obtenerItemsCotizacion(
      Map<String, dynamic> cot) async {
    final db = await DBHelper.database;
    final cotId = intVal(cot, 'id');
    try {
      final rows = await db.query(
        'cotizacion_items',
        where: 'cotizacion_id = ?',
        whereArgs: [cotId],
      );
      if (rows.isNotEmpty) {
        return rows.map((e) => Map<String, dynamic>.from(e)).toList();
      }
    } catch (_) {}
    return [];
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

  Future<String> _generarFolioCotizacionDiario() async {
    final db = await DBHelper.database;
    final prefijo = DateFormat('ddMMyyyy').format(DateTime.now());
    final res = await db.rawQuery(
      "SELECT folio FROM cotizaciones WHERE folio LIKE '$prefijo.%'",
    );
    int maxConsecutivo = 0;
    for (final row in res) {
      final f = txt(row, 'folio');
      final partes = f.split('.');
      if (partes.length == 2) {
        final actual = int.tryParse(partes.last) ?? 0;
        if (actual > maxConsecutivo) maxConsecutivo = actual;
      }
    }
    final siguiente = (maxConsecutivo + 1).toString().padLeft(2, '0');
    return '$prefijo.$siguiente';
  }

  Future<Uint8List?> _renderizarWidgetPlano(
    Widget widgetPlano, {
    double width = 780,
    double height = 330,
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
            width: width,
            height: height,
            child: RepaintBoundary(
              key: key,
              child: widgetPlano,
            ),
          ),
        ),
      ),
    );
    overlay.insert(entry);
    await Future.delayed(const Duration(milliseconds: 150));
    Uint8List? bytes;
    try {
      final boundary =
          key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary != null) {
        final image = await boundary.toImage(pixelRatio: 2.0);
        final byteData =
            await image.toByteData(format: ui.ImageByteFormat.png);
        bytes = byteData?.buffer.asUint8List();
      }
    } catch (_) {}
    entry.remove();
    return bytes;
  }

  Future<void> _capturarYExportarPdf(
    Map<String, dynamic> cotizacion, {
    bool compartir = false,
    bool esInterna = false,
  }) async {
    if (_accionEnCurso) return;
    setState(() => _accionEnCurso = true);
    try {
      final items = await _obtenerItemsCotizacion(cotizacion);
      items.sort((a, b) {
        const orden = [
          'BASE_PALET',
          'ACCESORIOS',
          'LATERALES',
          'FRENTES',
          'TAPA'
        ];
        final subA = _detectarSubensambleDesdeDetalle(txt(a, 'detalle_corte'));
        final subB = _detectarSubensambleDesdeDetalle(txt(b, 'detalle_corte'));
        return orden.indexOf(subA).compareTo(orden.indexOf(subB));
      });

      final cfg = _leerConfigDiseno(cotizacion);
      final largo = numVal(cotizacion, 'largo_in', def: 48);
      final ancho = numVal(cotizacion, 'ancho_in', def: 40);
      final alto = numVal(cotizacion, 'alto_in', def: 6);
      final tipo = txt(cotizacion, 'tipo_producto', def: 'TARIMA');

      final tieneAccesorios = cfg['accPostesEsquina'] == true ||
          items.any((it) =>
              _detectarSubensambleDesdeDetalle(txt(it, 'detalle_corte')) ==
              'ACCESORIOS');
      final accPosteH = numVal(cfg, 'accAlturaPosteIn', def: 30.0);
      final accMarcoTecho = cfg.containsKey('accLarguerosSup')
          ? (cfg['accLarguerosSup'] == true)
          : items.any((it) =>
              txt(it, 'detalle_corte').toLowerCase().contains('techo'));
      final accGrapas = cfg.containsKey('accGrapas')
          ? (cfg['accGrapas'] == true)
          : tieneAccesorios;

      final hMedInt = cfg['hMedidaInterior'] == true;
      final hBasePol = intVal(cfg, 'hBasePolines', def: 3);
      final hBaseTab = intVal(cfg, 'hBaseTablas', def: 6);
      final hBasePat = cfg['hBasePatinesInf'] == true;
      final hLatPost = intVal(cfg, 'hLatPostes', def: 3);
      final hLatTrav = intVal(cfg, 'hLatTravesanos', def: 3);
      final hLatDiag = txt(cfg, 'hLatDiagTipo', def: 'En V (2 por lado)');
      final hCabPost = intVal(cfg, 'hCabPostes', def: 2);
      final hCabTrav = intVal(cfg, 'hCabTravesanos', def: 3);
      final hCabDiag = txt(cfg, 'hCabDiagTipo', def: '1 Diagonal (/)');
      final hTapaTab = intVal(cfg, 'hTapaTablas', def: 5);
      final hTapaBar = intVal(cfg, 'hTapaBarrotes', def: 2);
      final hConTap = cfg['hConTapa'] != false;

      final planoPrincipalBytes = await _renderizarWidgetPlano(
        Modelador3DTarima(
          largoIn: largo,
          anchoIn: ancho,
          altoIn: alto,
          tipoProducto: tipo,
          tablasSup: intVal(cfg, 'tablasSup', def: 7),
          supAlLargo: cfg['supAlLargo'] == true,
          gSupIn: numVal(cfg, 'gSupIn', def: 0.75),
          aSupIn: numVal(cfg, 'aSupIn', def: 3.5),
          conTablasPunta: cfg['conTablasPunta'] == true,
          aSupPuntaIn: numVal(cfg, 'aSupPuntaIn', def: 5.5),
          tablasInf: intVal(cfg, 'tablasInf', def: 3),
          infAlLargo: cfg['infAlLargo'] == true,
          gInfIn: numVal(cfg, 'gInfIn', def: 0.75),
          aInfIn: numVal(cfg, 'aInfIn', def: 3.5),
          taconesLargo: intVal(cfg, 'taconesLargo', def: 3),
          taconesAncho: intVal(cfg, 'taconesAncho', def: 3),
          barroteAlLargo: cfg['barroteAlLargo'] != false,
          gTacIn: numVal(cfg, 'gTacIn', def: 3.5),
          aTacIn: numVal(cfg, 'aTacIn', def: 3.5),
          hTacIn: numVal(cfg, 'hTacIn', def: 4.0),
          dosTiposTacon: cfg['dosTiposTacon'] == true,
          gTac2In: numVal(cfg, 'gTac2In', def: 4.0),
          aTac2In: numVal(cfg, 'aTac2In', def: 5.5),
          tablasEnlaceSup: intVal(cfg, 'tablasEnlaceSup', def: 3),
          tablasEnlaceInf: intVal(cfg, 'tablasEnlaceInf', def: 0),
          enlaceAlLargo: cfg['enlaceAlLargo'] != false,
          gAmarreIn: numVal(cfg, 'gAmarreIn', def: 0.75),
          aAmarreIn: numVal(cfg, 'aAmarreIn', def: 3.5),
          conSaques: tipo.toUpperCase().contains('SAQUE'),
          voladoAlaIn: numVal(cfg, 'voladoAlaIn', def: 0.0),
          hMedidaInterior: hMedInt,
          hBasePolines: hBasePol,
          hBaseTablas: hBaseTab,
          hBasePatinesInf: hBasePat,
          hLatPostes: hLatPost,
          hLatTravesanos: hLatTrav,
          hLatDiagTipo: hLatDiag,
          hCabPostes: hCabPost,
          hCabTravesanos: hCabTrav,
          hCabDiagTipo: hCabDiag,
          hTapaTablas: hTapaTab,
          hTapaBarrotes: hTapaBar,
          hConTapa: hConTap,
          modoLaminaPdf: true,
          accPostesEsquina: tieneAccesorios,
          accAlturaPosteIn: accPosteH,
          accLarguerosSup: accMarcoTecho,
          accGrapas: accGrapas,
          itemsDespiece: items,
        ),
        width: 780,
        height: 330,
      );

      final Map<String, Uint8List> planosSubensambles = {};
      final tipoUp = tipo.toUpperCase();
      final List<String> subsACapturar = [];
      if (tipoUp == 'HUACAL' || tipoUp == 'CAJA' || tipoUp == 'ESPECIAL') {
        subsACapturar.addAll(['BASE_PALET', 'LATERALES', 'CABECERAS']);
        if (hConTap) subsACapturar.add('TAPA');
      } else if (tieneAccesorios) {
        subsACapturar.addAll(['BASE_PALET', 'ACCESORIOS']);
      }

      for (final sub in subsACapturar) {
        final bytesSub = await _renderizarWidgetPlano(
          Modelador3DTarima(
            largoIn: largo,
            anchoIn: ancho,
            altoIn: alto,
            tipoProducto: tipo,
            conSaques: tipoUp.contains('SAQUE'),
            hMedidaInterior: hMedInt,
            hBasePolines: hBasePol,
            hBaseTablas: hBaseTab,
            hBasePatinesInf: hBasePat,
            hLatPostes: hLatPost,
            hLatTravesanos: hLatTrav,
            hLatDiagTipo: hLatDiag,
            hCabPostes: hCabPost,
            hCabTravesanos: hCabTrav,
            hCabDiagTipo: hCabDiag,
            hTapaTablas: hTapaTab,
            hTapaBarrotes: hTapaBar,
            hConTapa: hConTap,
            subensambleActivo: sub,
            accPostesEsquina: tieneAccesorios,
            accAlturaPosteIn: accPosteH,
            accLarguerosSup: accMarcoTecho,
            accGrapas: accGrapas,
            itemsDespiece: items,
          ),
          width: 420,
          height: 230,
        );
        if (bytesSub != null) {
          planosSubensambles[sub] = bytesSub;
        }
      }

      final cotMapa = Map<String, dynamic>.from(cotizacion);
      cotMapa['es_interna'] = esInterna;
      cotMapa['planos_subensambles'] = planosSubensambles;

      await GeneradorPdf.imprimirCotizacion(
        cotMapa,
        items,
        compartir,
        planoPrincipalBytes,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al generar PDF: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _accionEnCurso = false);
    }
  }


  Future<void> _convertirAOrdenDeTrabajo(Map<String, dynamic> c) async {
    final clienteNombre = txt(c, 'cliente_nombre', def: txt(c, 'cliente'));
    final cantDef = numVal(c, 'cantidad_lote', def: 50).toStringAsFixed(0);
    final cantCtrl = TextEditingController(text: cantDef);

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Generar Orden de Fabricación'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Cotización #${txt(c, 'folio')} ($clienteNombre)\nProducto: ${txt(c, 'nombre_proyecto')}',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: cantCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Cantidad de piezas a fabricar',
                border: OutlineInputBorder(),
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
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.verdeBosque,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Crear Orden'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;

    try {
      final folio = await _generarFolioOrdenAscendente();
      final cant = double.tryParse(cantCtrl.text) ?? 1.0;

      await _guardarSeguro('ordenes_fabricacion', {
        'folio': folio,
        'cliente': clienteNombre,
        'producto': txt(c, 'nombre_proyecto'),
        'tipo_producto': txt(c, 'tipo_producto', def: 'TARIMA'),
        'largo_in': numVal(c, 'largo_in'),
        'ancho_in': numVal(c, 'ancho_in'),
        'alto_in': numVal(c, 'alto_in'),
        'cantidad': cant > 0 ? cant : 1.0,
        'precio_unitario': numVal(
          c,
          'precio_sin_iva',
          def: numVal(c, 'precio_elegido'),
        ),
        'estatus': 'EN PROCESO',
        'fecha': DateFormat('yyyy-MM-dd').format(DateTime.now()),
        'notas':
            'Cliente: $clienteNombre | Desde Cotización #${txt(c, 'folio')}',
      });
      await NubeSync.sincronizarAhora();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Orden $folio creada correctamente'),
            backgroundColor: AppTheme.verdeBosque,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al crear orden: $e')),
        );
      }
    }
  }

  Future<void> _eliminarCotizacion(int id) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar Cotización'),
        content: const Text('¿Seguro que deseas eliminar esta cotización?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child:
                const Text('Eliminar', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final db = await DBHelper.database;
    await db.delete('cotizacion_items',
        where: 'cotizacion_id = ?', whereArgs: [id]);
    await db.delete('cotizaciones', where: 'id = ?', whereArgs: [id]);
    await NubeSync.sincronizarAhora();
    await _cargarCotizaciones();
  }

  int? _buscarIdPorPrefijo(
      List<Map<String, dynamic>> lista, List<String> prefijos) {
    if (lista.isEmpty) return null;
    for (final p in prefijos) {
      for (final m in lista) {
        if (txt(m, 'codigo').toUpperCase().startsWith(p)) {
          return intVal(m, 'id');
        }
      }
    }
    return intVal(lista.first, 'id');
  }
  Future<void> _abrirFormularioCotizacion({
    Map<String, dynamic>? cotizacionEditar,
  }) async {
    await _asegurarColumnasCotizaciones();
    final db = await DBHelper.database;
    final materiasPrimas =
        await db.query('materia_prima', orderBy: 'codigo ASC');
    final clientes = await db.query('clientes', orderBy: 'nombre ASC');

    if (!mounted) return;

    final esEdicion = cotizacionEditar != null;
    final cfg = _leerConfigDiseno(cotizacionEditar);
    bool usarCm = cfg['usarCm'] == true;
    final folioSugerido = esEdicion
        ? txt(cotizacionEditar, 'folio')
        : await _generarFolioCotizacionDiario();

    final folioCtrl = TextEditingController(text: folioSugerido);
    final clienteCtrl = TextEditingController(
      text: esEdicion
          ? txt(cotizacionEditar, 'cliente_nombre',
              def: txt(cotizacionEditar, 'cliente'))
          : '',
    );
    final proyectoCtrl = TextEditingController(
      text: esEdicion ? txt(cotizacionEditar, 'nombre_proyecto') : '',
    );
    final cantidadLoteCtrl = TextEditingController(
      text: esEdicion
          ? numVal(cotizacionEditar, 'cantidad_lote', def: 1).toStringAsFixed(0)
          : '50',
    );

    final largoIniIn =
        esEdicion ? numVal(cotizacionEditar, 'largo_in', def: 48) : 48.0;
    final anchoIniIn =
        esEdicion ? numVal(cotizacionEditar, 'ancho_in', def: 40) : 40.0;
    final altoIniIn =
        esEdicion ? numVal(cotizacionEditar, 'alto_in', def: 5.5) : 5.5;

    final largoCtrl =
        TextEditingController(text: _formatearUnidad(largoIniIn, usarCm));
    final anchoCtrl =
        TextEditingController(text: _formatearUnidad(anchoIniIn, usarCm));
    final altoCtrl =
        TextEditingController(text: _formatearUnidad(altoIniIn, usarCm));

    String tipoProducto = esEdicion
        ? txt(cotizacionEditar, 'tipo_producto', def: 'TARIMA')
        : 'TARIMA';

    int? mpSupId = cfg['mpSupId'] != null
        ? intVal(cfg, 'mpSupId')
        : _buscarIdPorPrefijo(materiasPrimas, ['TA']);
    int? mpTacId = cfg['mpTacId'] != null
        ? intVal(cfg, 'mpTacId')
        : _buscarIdPorPrefijo(materiasPrimas, ['PO', 'BA']);
    int? mpAmarreId = cfg['mpAmarreId'] != null
        ? intVal(cfg, 'mpAmarreId')
        : _buscarIdPorPrefijo(materiasPrimas, ['TA']);
    int? mpInfId = cfg['mpInfId'] != null
        ? intVal(cfg, 'mpInfId')
        : _buscarIdPorPrefijo(materiasPrimas, ['TA']);
    int? mpFijacionId = cfg['mpFijacionId'] != null
        ? intVal(cfg, 'mpFijacionId')
        : _buscarIdPorPrefijo(materiasPrimas, ['CLA', 'GRA']);

    final cantClavosCtrl = TextEditingController(
      text: cfg['cantClavos'] != null
          ? numVal(cfg, 'cantClavos').toStringAsFixed(0)
          : '',
    );

    int tablasSup = intVal(cfg, 'tablasSup', def: 7);
    bool supAlLargo = cfg['supAlLargo'] == true;
    final gSupCtrl = TextEditingController(
        text: _formatearUnidad(numVal(cfg, 'gSupIn', def: 0.75), usarCm));
    final aSupCtrl = TextEditingController(
        text: _formatearUnidad(numVal(cfg, 'aSupIn', def: 3.5), usarCm));
    final lCorteSupCtrl = TextEditingController(
        text: _formatearUnidad(
            numVal(cfg, 'lCorteSupIn',
                def: supAlLargo ? largoIniIn : anchoIniIn),
            usarCm));
    bool conTablasPunta = cfg['conTablasPunta'] == true;
    final aSupPuntaCtrl = TextEditingController(
        text: _formatearUnidad(numVal(cfg, 'aSupPuntaIn', def: 5.5), usarCm));

    int tablasInf = intVal(cfg, 'tablasInf', def: 3);
    bool infAlLargo = cfg['infAlLargo'] == true;
    final gInfCtrl = TextEditingController(
        text: _formatearUnidad(numVal(cfg, 'gInfIn', def: 0.75), usarCm));
    final aInfCtrl = TextEditingController(
        text: _formatearUnidad(numVal(cfg, 'aInfIn', def: 3.5), usarCm));
    final lCorteInfCtrl = TextEditingController(
        text: _formatearUnidad(
            numVal(cfg, 'lCorteInfIn',
                def: infAlLargo ? largoIniIn : anchoIniIn),
            usarCm));

    int taconesLargo = intVal(cfg, 'taconesLargo', def: 3);
    int taconesAncho = intVal(cfg, 'taconesAncho', def: 3);
    bool barroteAlLargo = cfg['barroteAlLargo'] != false;
    final gTacCtrl = TextEditingController(
        text: _formatearUnidad(
            numVal(cfg, 'gTacIn',
                def: tipoProducto.toUpperCase().contains('TACON') ? 3.5 : 1.75),
            usarCm));
    final aTacCtrl = TextEditingController(
        text: _formatearUnidad(numVal(cfg, 'aTacIn', def: 3.5), usarCm));
    final hTacCtrl = TextEditingController(
        text: _formatearUnidad(
            numVal(cfg, 'hTacIn',
                def: tipoProducto.toUpperCase().contains('TACON')
                    ? 4.0
                    : (barroteAlLargo ? largoIniIn : anchoIniIn)),
            usarCm));
    bool dosTiposTacon = cfg['dosTiposTacon'] == true;
    final gTac2Ctrl = TextEditingController(
        text: _formatearUnidad(numVal(cfg, 'gTac2In', def: 4.0), usarCm));
    final aTac2Ctrl = TextEditingController(
        text: _formatearUnidad(numVal(cfg, 'aTac2In', def: 5.5), usarCm));

    int tablasEnlaceSup = intVal(cfg, 'tablasEnlaceSup', def: 3);
    int tablasEnlaceInf = intVal(cfg, 'tablasEnlaceInf', def: 0);
    bool enlaceAlLargo = cfg['enlaceAlLargo'] != false;
    final gAmarreCtrl = TextEditingController(
        text: _formatearUnidad(numVal(cfg, 'gAmarreIn', def: 0.75), usarCm));
    final aAmarreCtrl = TextEditingController(
        text: _formatearUnidad(numVal(cfg, 'aAmarreIn', def: 3.5), usarCm));
    final lCorteAmarreCtrl = TextEditingController(
        text: _formatearUnidad(
            numVal(cfg, 'lCorteAmarreIn',
                def: enlaceAlLargo ? largoIniIn : anchoIniIn),
            usarCm));

    double voladoAlaIn = numVal(cfg, 'voladoAlaIn', def: 0.0);
    bool conDiagonales = true;

    bool accPostesEsquina = cfg['accPostesEsquina'] == true;
    final accAlturaPosteCtrl = TextEditingController(
        text: _formatearUnidad(
            numVal(cfg, 'accAlturaPosteIn', def: 30.0), usarCm));
    bool accLarguerosSup = cfg['accLarguerosSup'] == true;
    bool accGrapas = cfg['accGrapas'] == true;

    bool hMedidaInterior = cfg['hMedidaInterior'] == true;
    int hBasePolines = intVal(cfg, 'hBasePolines', def: 3);
    int hBaseTablas = intVal(cfg, 'hBaseTablas', def: 6);
    bool hBasePatinesInf = cfg['hBasePatinesInf'] == true;
    final gHPolinCtrl = TextEditingController(
        text: _formatearUnidad(numVal(cfg, 'gHPolinIn', def: 3.5), usarCm));
    final aHPolinCtrl = TextEditingController(
        text: _formatearUnidad(numVal(cfg, 'aHPolinIn', def: 3.5), usarCm));

    int hLatPostes = intVal(cfg, 'hLatPostes', def: 3);
    int hLatTravesanos = intVal(cfg, 'hLatTravesanos', def: 3);
    String hLatDiagTipo =
        txt(cfg, 'hLatDiagTipo', def: 'En V (2 por lado)');
    final gHLatCtrl = TextEditingController(
        text: _formatearUnidad(numVal(cfg, 'gHLatIn', def: 0.75), usarCm));
    final aHLatCtrl = TextEditingController(
        text: _formatearUnidad(numVal(cfg, 'aHLatIn', def: 3.5), usarCm));

    int hCabPostes = intVal(cfg, 'hCabPostes', def: 2);
    int hCabTravesanos = intVal(cfg, 'hCabTravesanos', def: 3);
    String hCabDiagTipo =
        txt(cfg, 'hCabDiagTipo', def: '1 Diagonal (/)');

    bool hConTapa = cfg['hConTapa'] != false;
    int hTapaTablas = intVal(cfg, 'hTapaTablas', def: 5);
    int hTapaBarrotes = intVal(cfg, 'hTapaBarrotes', def: 2);
    int? mpHTapaId = cfg['mpHTapaId'] != null
        ? intVal(cfg, 'mpHTapaId')
        : _buscarIdPorPrefijo(materiasPrimas, ['TA']);

    String unidadTransSel =
        IngenieriaTarimas.unidadesTransporte.keys.first;

    final fleteCtrl = TextEditingController(
      text: esEdicion
          ? numVal(cotizacionEditar, 'transporte').toStringAsFixed(2)
          : '0.00',
    );
    final certificadoCtrl = TextEditingController(
      text: esEdicion
          ? numVal(cotizacionEditar, 'certificacion').toStringAsFixed(2)
          : '0.00',
    );
    final margenCtrl = TextEditingController(
      text: esEdicion
          ? numVal(cotizacionEditar, 'utilidad_pct', def: 30).toStringAsFixed(1)
          : '30.0',
    );
    final precioElegidoCtrl = TextEditingController(
      text: esEdicion
          ? numVal(cotizacionEditar, 'precio_sin_iva').toStringAsFixed(2)
          : '',
    );
    final notasCtrl = TextEditingController(
      text: esEdicion ? txt(cotizacionEditar, 'condiciones_pago') : '',
    );

    List<Map<String, dynamic>> itemsMateriales = [];
    if (esEdicion) {
      final cargados = await _obtenerItemsCotizacion(cotizacionEditar);
      itemsMateriales = cargados.map((e) {
        final det = txt(e, 'detalle_corte');
        final subDet = _detectarSubensambleDesdeDetalle(det);
        return {
          'mp_codigo': txt(e, 'mp_codigo'),
          'mp_nombre': txt(e, 'mp_nombre'),
          'unidad': numVal(e, 'pt_total') > 0 ? 'PT' : 'pza',
          'subensamble': subDet,
          'detalle_corte': det,
          'cantidad': numVal(e, 'cantidad'),
          'pie_tablar': numVal(e, 'pt_total'),
          'pt_merma': numVal(e, 'pt_merma'),
          'largo_madre_in': numVal(e, 'largo_madre_in', def: 96),
          'costo_unitario': numVal(e, 'costo_unitario'),
          'subtotal': numVal(e, 'subtotal'),
        };
      }).toList();
    }

    int? mpSeleccionadaId =
        materiasPrimas.isNotEmpty ? intVal(materiasPrimas.first, 'id') : null;
    String subensambleSel = 'BASE_PALET';

    final primeraMp = materiasPrimas.isNotEmpty ? materiasPrimas.first : null;
    final rolPiezaCtrl = TextEditingController();
    final grosorMatCtrl = TextEditingController(
      text: _formatearUnidad(
          (primeraMp != null && numVal(primeraMp, 'grueso_in') > 0)
              ? numVal(primeraMp, 'grueso_in')
              : 0.75,
          usarCm),
    );
    final anchoMatCtrl = TextEditingController(
      text: _formatearUnidad(
          (primeraMp != null && numVal(primeraMp, 'ancho_in') > 0)
              ? numVal(primeraMp, 'ancho_in')
              : 3.5,
          usarCm),
    );
    final largoMatCtrl =
        TextEditingController(text: _formatearUnidad(40.0, usarCm));
    final largoMadreCtrl = TextEditingController(
      text: _formatearUnidad(
          (primeraMp != null && numVal(primeraMp, 'largo_in') > 0)
              ? numVal(primeraMp, 'largo_in')
              : 96.0,
          usarCm),
    );
    final cantMatCtrl = TextEditingController(text: '1');

    Map<String, dynamic>? buscarMpPorId(int? id) {
      if (materiasPrimas.isEmpty) return null;
      if (id != null) {
        for (final m in materiasPrimas) {
          if (intVal(m, 'id') == id) return m;
        }
      }
      return materiasPrimas.first;
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setStateSheet) {
            void cambiarUnidadMedida(bool nuevoUsarCm) {
              if (nuevoUsarCm == usarCm) return;
              final ctrls = [
                largoCtrl,
                anchoCtrl,
                altoCtrl,
                accAlturaPosteCtrl,
                gSupCtrl,
                aSupCtrl,
                lCorteSupCtrl,
                aSupPuntaCtrl,
                gInfCtrl,
                aInfCtrl,
                lCorteInfCtrl,
                gTacCtrl,
                aTacCtrl,
                hTacCtrl,
                gTac2Ctrl,
                aTac2Ctrl,
                gAmarreCtrl,
                aAmarreCtrl,
                lCorteAmarreCtrl,
                gHPolinCtrl,
                aHPolinCtrl,
                gHLatCtrl,
                aHLatCtrl,
                grosorMatCtrl,
                anchoMatCtrl,
                largoMatCtrl,
                largoMadreCtrl,
              ];
              final valoresIn =
                  ctrls.map((c) => _leerEnPulgadas(c.text, usarCm)).toList();

              setStateSheet(() {
                usarCm = nuevoUsarCm;
                for (int i = 0; i < ctrls.length; i++) {
                  ctrls[i].text = _formatearUnidad(valoresIn[i], usarCm);
                }
              });
            }

            final largoIn = _leerEnPulgadas(largoCtrl.text, usarCm);
            final anchoIn = _leerEnPulgadas(anchoCtrl.text, usarCm);
            final altoIn = _leerEnPulgadas(altoCtrl.text, usarCm);
            final accAlturaPosteIn =
                _leerEnPulgadas(accAlturaPosteCtrl.text, usarCm);

            final gSupIn = _leerEnPulgadas(gSupCtrl.text, usarCm);
            final aSupIn = _leerEnPulgadas(aSupCtrl.text, usarCm);
            final lCorteSupIn = _leerEnPulgadas(lCorteSupCtrl.text, usarCm);
            final aSupPuntaIn = _leerEnPulgadas(aSupPuntaCtrl.text, usarCm);

            final gInfIn = _leerEnPulgadas(gInfCtrl.text, usarCm);
            final aInfIn = _leerEnPulgadas(aInfCtrl.text, usarCm);
            final lCorteInfIn = _leerEnPulgadas(lCorteInfCtrl.text, usarCm);

            final gTacIn = _leerEnPulgadas(gTacCtrl.text, usarCm);
            final aTacIn = _leerEnPulgadas(aTacCtrl.text, usarCm);
            final hTacIn = _leerEnPulgadas(hTacCtrl.text, usarCm);
            final gTac2In = _leerEnPulgadas(gTac2Ctrl.text, usarCm);
            final aTac2In = _leerEnPulgadas(aTac2Ctrl.text, usarCm);

            final gAmarreIn = _leerEnPulgadas(gAmarreCtrl.text, usarCm);
            final aAmarreIn = _leerEnPulgadas(aAmarreCtrl.text, usarCm);
            final lCorteAmarreIn =
                _leerEnPulgadas(lCorteAmarreCtrl.text, usarCm);

            final gHPolinIn = _leerEnPulgadas(gHPolinCtrl.text, usarCm);
            final aHPolinIn = _leerEnPulgadas(aHPolinCtrl.text, usarCm);
            final gHLatIn = _leerEnPulgadas(gHLatCtrl.text, usarCm);
            final aHLatIn = _leerEnPulgadas(aHLatCtrl.text, usarCm);

            final cantLote = (double.tryParse(cantidadLoteCtrl.text) ?? 1.0)
                .clamp(1.0, 999999.0);

            double totalPieTablar = 0.0;
            double totalPtMerma = 0.0;
            double costoMateriales = 0.0;
            for (final it in itemsMateriales) {
              totalPieTablar += numVal(it, 'pie_tablar');
              totalPtMerma += numVal(it, 'pt_merma');
              costoMateriales += numVal(it, 'subtotal');
            }

            final resIng = IngenieriaTarimas.calcularResistenciaYPeso(
              tipoProducto: tipoProducto,
              largoIn: largoIn,
              anchoIn: anchoIn,
              altoIn: altoIn,
              tablasSup: tablasSup,
              tablasInf: tablasInf,
              taconesFrontales: taconesAncho,
              filasHaciaAtras: taconesLargo,
              entrelazarSup: tablasEnlaceSup > 0,
              entrelazarInf: tablasEnlaceInf > 0,
              conDiagonales: conDiagonales,
              accPostesEsquina: accPostesEsquina,
              accAlturaPosteIn: accAlturaPosteIn,
              accLarguerosSup: accLarguerosSup,
              piesTablaresCotizados: totalPieTablar,
            );

            final flete = double.tryParse(fleteCtrl.text) ?? 0.0;
            final certificado = double.tryParse(certificadoCtrl.text) ?? 0.0;
            final costoTotal = costoMateriales + flete + certificado;

            final margenPct = double.tryParse(margenCtrl.text) ?? 30.0;
            final factorMargen =
                margenPct >= 99 ? 0.01 : (1.0 - (margenPct / 100.0));
            final precioPropuesto =
                factorMargen > 0 ? costoTotal / factorMargen : costoTotal;

            final precioUnitario =
                (double.tryParse(precioElegidoCtrl.text) ?? 0) > 0
                    ? double.parse(precioElegidoCtrl.text)
                    : precioPropuesto;
            final subtotalLote = precioUnitario * cantLote;
            final totalLoteConIva = subtotalLote * 1.16;

            final mpActual = buscarMpPorId(mpSeleccionadaId);
            final unidadActual =
                mpActual != null ? _obtenerUnidad(mpActual) : 'PT';
            final esMaderaPT = unidadActual == 'PT';
            final costoBaseActual = mpActual != null
                ? _obtenerCostoBaseMaterial(mpActual, esMaderaPT)
                : 0.0;

            final gPreview = _leerEnPulgadas(grosorMatCtrl.text, usarCm);
            final aPreview = _leerEnPulgadas(anchoMatCtrl.text, usarCm);
            final lPreview = _leerEnPulgadas(largoMatCtrl.text, usarCm);
            final lMadrePreview = _leerEnPulgadas(largoMadreCtrl.text, usarCm);
            final cPreview = CalculosMadera.parsearFraccion(cantMatCtrl.text);

            final calcCortePreview = esMaderaPT
                ? IngenieriaTarimas.calcularCorteDesdeMadre(
                    grosorIn: gPreview,
                    anchoIn: aPreview,
                    largoCorteIn: lPreview,
                    cantidadPiezas: cPreview,
                    largoMadreIn: lMadrePreview > 0 ? lMadrePreview : 96.0,
                  )
                : <String, dynamic>{};

            final ptTotalPreview = esMaderaPT
                ? (calcCortePreview['pt_total_con_merma'] as double)
                : 0.0;
            final ptMermaPreview =
                esMaderaPT ? (calcCortePreview['pt_merma'] as double) : 0.0;
            final cortesPorMadrePrev =
                esMaderaPT ? (calcCortePreview['cortes_por_madre'] as int) : 1;
            final madresUsadasPrev = esMaderaPT
                ? (calcCortePreview['piezas_madre_usadas'] as double)
                : cPreview;

            final tipoUp = tipoProducto.toUpperCase();
            final bool esHuacalOCaja =
                tipoUp == 'HUACAL' || tipoUp == 'CAJA' || tipoUp == 'ESPECIAL';
            final bool usaSubensambles = esHuacalOCaja || accPostesEsquina;
            final String tabActiva =
                usaSubensambles ? subensambleSel : 'BASE_PALET';

            final tabsDisponibles = _subensamblesConfig.where((t) {
              final id = t['id'] as String;
              if (esHuacalOCaja) {
                return id != 'ACCESORIOS';
              }
              if (accPostesEsquina) {
                return id == 'BASE_PALET' || id == 'ACCESORIOS' || id == 'TODOS';
              }
              return id == 'BASE_PALET';
            }).toList();

            final List<MapEntry<int, Map<String, dynamic>>> itemsFiltrados =
                itemsMateriales.asMap().entries.where((entry) {
              if (!usaSubensambles || tabActiva == 'TODOS') return true;
              return txt(entry.value, 'subensamble') == tabActiva;
            }).toList();

            double ptSubensamble = 0.0;
            double costoSubensamble = 0.0;
            for (final entry in itemsFiltrados) {
              ptSubensamble += numVal(entry.value, 'pie_tablar');
              costoSubensamble += numVal(entry.value, 'subtotal');
            }

            void agregarMaterialALista() {
              if (mpActual == null) return;
              final cant = CalculosMadera.parsearFraccion(cantMatCtrl.text);
              if (cant <= 0) return;

              final pt = esMaderaPT ? ptTotalPreview : 0.0;
              final merma = esMaderaPT ? ptMermaPreview : 0.0;
              final subtotal = esMaderaPT
                  ? (pt * costoBaseActual)
                  : (cant * costoBaseActual);
              final subParaGuardar = usaSubensambles
                  ? (tabActiva == 'TODOS' ? 'BASE_PALET' : tabActiva)
                  : 'BASE_PALET';
              final prefijoSub = usaSubensambles ? '[$subParaGuardar] ' : '';
              final rolTxt = rolPiezaCtrl.text.trim().isNotEmpty
                  ? '${rolPiezaCtrl.text.trim()}: '
                  : '';
              final lMadreVal = lMadrePreview > 0 ? lMadrePreview : 96.0;
              final detalle = esMaderaPT
                  ? '$prefijoSub$rolTxt${gPreview.toStringAsFixed(2)}" x ${aPreview.toStringAsFixed(2)}" x ${lPreview.toStringAsFixed(1)}" ($cortesPorMadrePrev c/madre ${lMadreVal.toStringAsFixed(0)}")'
                  : '$prefijoSub$rolTxt$unidadActual';

              setStateSheet(() {
                itemsMateriales.add({
                  'mp_codigo': txt(mpActual, 'codigo'),
                  'mp_nombre': txt(mpActual, 'nombre'),
                  'unidad': unidadActual,
                  'subensamble': subParaGuardar,
                  'detalle_corte': detalle,
                  'cantidad': cant,
                  'pie_tablar': pt,
                  'pt_merma': merma,
                  'largo_madre_in': lMadreVal,
                  'costo_unitario': costoBaseActual,
                  'subtotal': subtotal,
                });
                rolPiezaCtrl.clear();
              });
            }

            void explosionarDesdeCapas() {
              if (materiasPrimas.isEmpty) return;
              final L = largoIn > 0 ? largoIn : 48.0;
              final A = anchoIn > 0 ? anchoIn : 40.0;
              final H = altoIn > 0 ? altoIn : 36.0;

              final mpSup = buscarMpPorId(mpSupId)!;
              final mpTac = buscarMpPorId(mpTacId)!;
              final mpAm = buscarMpPorId(mpAmarreId)!;
              final mpInf = buscarMpPorId(mpInfId)!;
              final mpTapa = buscarMpPorId(mpHTapaId)!;
              final mpFij = buscarMpPorId(mpFijacionId)!;

              void addAuto(
                String sub,
                Map<String, dynamic> mp,
                String rol,
                double g,
                double a,
                double lCorte,
                double cant,
              ) {
                if (cant <= 0) return;
                final esMad = _obtenerUnidad(mp) == 'PT';
                final cUnit = _obtenerCostoBaseMaterial(mp, esMad);
                if (!esMad) {
                  itemsMateriales.add({
                    'mp_codigo': txt(mp, 'codigo'),
                    'mp_nombre': txt(mp, 'nombre'),
                    'unidad': _obtenerUnidad(mp),
                    'subensamble': sub,
                    'detalle_corte': '[$sub] $rol',
                    'cantidad': cant,
                    'pie_tablar': 0.0,
                    'pt_merma': 0.0,
                    'largo_madre_in': 0.0,
                    'costo_unitario': cUnit,
                    'subtotal': cant * cUnit,
                  });
                  return;
                }
                final lMadreDb = numVal(mp, 'largo_in') > 0
                    ? numVal(mp, 'largo_in')
                    : 96.0;
                final calc = IngenieriaTarimas.calcularCorteDesdeMadre(
                  grosorIn: g,
                  anchoIn: a,
                  largoCorteIn: lCorte,
                  cantidadPiezas: cant,
                  largoMadreIn: lMadreDb,
                );
                final ptTot = calc['pt_total_con_merma'] as double;
                final ptMer = calc['pt_merma'] as double;
                final cPorMadre = calc['cortes_por_madre'] as int;

                itemsMateriales.add({
                  'mp_codigo': txt(mp, 'codigo'),
                  'mp_nombre': txt(mp, 'nombre'),
                  'unidad': 'PT',
                  'subensamble': sub,
                  'detalle_corte':
                      '[$sub] $rol: ${g.toStringAsFixed(2)}" x ${a.toStringAsFixed(2)}" x ${lCorte.toStringAsFixed(1)}" ($cPorMadre c/madre ${lMadreDb.toStringAsFixed(0)}")',
                  'cantidad': cant,
                  'pie_tablar': ptTot,
                  'pt_merma': ptMer,
                  'largo_madre_in': lMadreDb,
                  'costo_unitario': cUnit,
                  'subtotal': ptTot * cUnit,
                });
              }

              setStateSheet(() {
                itemsMateriales.clear();

                // RAMA A: EXPLOSIÓN INDEPENDIENTE HUACAL / CAJA DE MADERA
                if (esHuacalOCaja) {
                  final esCaja = tipoUp == 'CAJA';
                  final lExt = hMedidaInterior ? (L + 3.5) : L;
                  final aExt = hMedidaInterior ? (A + 3.5) : A;
                  final hExt = hMedidaInterior ? (H + 5.0) : H;

                  final gPol = gHPolinIn > 0 ? gHPolinIn : 3.5;
                  final aPol = aHPolinIn > 0 ? aHPolinIn : 3.5;
                  final gTab = gHLatIn > 0 ? gHLatIn : 0.75;
                  final aTab = aHLatIn > 0 ? aHLatIn : 3.5;
                  final hPosteLibre =
                      (hExt - gPol - gTab - (hConTapa ? gTab : 0.0))
                          .clamp(8.0, 140.0);

                  // 1. Base / Piso de Carga
                  addAuto('BASE_PALET', mpTac, 'Polín arrastre base', gPol,
                      aPol, lExt, hBasePolines.toDouble());
                  final cantPiso = esCaja
                      ? (aExt / aTab).ceil().toDouble()
                      : hBaseTablas.toDouble();
                  addAuto('BASE_PALET', mpInf, 'Tabla piso base', gTab, aTab,
                      aExt, cantPiso);
                  if (hBasePatinesInf) {
                    addAuto('BASE_PALET', mpInf, 'Patín arrastre inferior',
                        gTab, aTab, aExt, 3);
                  }

                  // 2. Costados / Laterales (x2)
                  addAuto('LATERALES', mpTac, 'Poste vertical costado (×2)',
                      2.0, 2.0, hPosteLibre, (hLatPostes * 2).toDouble());
                  final cantTravLat = esCaja
                      ? (hPosteLibre / aTab).ceil() * 2
                      : hLatTravesanos * 2;
                  addAuto('LATERALES', mpSup, 'Larguero costado (×2 lados)',
                      gTab, aTab, lExt, cantTravLat.toDouble());
                  if (!hLatDiagTipo.contains('Sin')) {
                    final numDiagLat = hLatDiagTipo.contains('V') ||
                            hLatDiagTipo.contains('X')
                        ? 4.0
                        : 2.0;
                    final largoDiagLat =
                        ((lExt / (hLatDiagTipo.contains('V') ? 2.0 : 1.0)) *
                                0.7 +
                            hPosteLibre * 0.7);
                    addAuto('LATERALES', mpSup, 'Diagonal refuerzo costado',
                        gTab, aTab, largoDiagLat, numDiagLat);
                  }

                  // 3. Frentes / Cabeceras (x2)
                  final postesInterCab =
                      (hCabPostes - 2).clamp(0, 4) * 2;
                  if (postesInterCab > 0) {
                    addAuto('FRENTES', mpTac, 'Poste central cabecera (×2)',
                        2.0, 2.0, hPosteLibre, postesInterCab.toDouble());
                  }
                  final cantTravCab = esCaja
                      ? (hPosteLibre / aTab).ceil() * 2
                      : hCabTravesanos * 2;
                  addAuto('FRENTES', mpSup, 'Travesaño cabecera (×2 frentes)',
                      gTab, aTab, aExt, cantTravCab.toDouble());
                  if (!hCabDiagTipo.contains('Sin')) {
                    final numDiagCab = hCabDiagTipo.contains('V') ||
                            hCabDiagTipo.contains('X')
                        ? 4.0
                        : 2.0;
                    final largoDiagCab =
                        ((aExt / (hCabDiagTipo.contains('V') ? 2.0 : 1.0)) *
                                0.7 +
                            hPosteLibre * 0.7);
                    addAuto('FRENTES', mpSup, 'Diagonal refuerzo cabecera',
                        gTab, aTab, largoDiagCab, numDiagCab);
                  }

                  // 4. Tapa Superior (x1)
                  if (hConTapa) {
                    if (hTapaBarrotes > 0) {
                      addAuto('TAPA', mpTapa, 'Barrote amarre tapa', gTab,
                          aTab, aExt, hTapaBarrotes.toDouble());
                    }
                    final cantTabTapa = esCaja
                        ? (aExt / aTab).ceil().toDouble()
                        : hTapaTablas.toDouble();
                    addAuto('TAPA', mpTapa, 'Tabla cubierta tapa', gTab, aTab,
                        lExt, cantTabTapa);
                  }

                  // 5. Fijación Huacal / Caja
                  if (_obtenerUnidad(mpFij) != 'PT') {
                    final manualClavos =
                        double.tryParse(cantClavosCtrl.text.trim()) ?? -1;
                    final sugerido =
                        ((cantPiso + cantTravLat + cantTravCab + 12) * 3)
                            .toDouble();
                    final cantClavos =
                        manualClavos >= 0 ? manualClavos : sugerido;
                    if (manualClavos < 0) {
                      cantClavosCtrl.text = sugerido.toStringAsFixed(0);
                    }
                    if (cantClavos > 0) {
                      addAuto('BASE_PALET', mpFij, 'Clavo / Fijación armado',
                          0, 0, 0, cantClavos);
}
}
return;
}
// RAMA B: EXPLOSIÓN TARIMA DE BARROTE O TACÓN (Intacta + 4 niveles cruces)
final esTarimaTacon = tipoUp.contains('TACON');
final lSup =
lCorteSupIn > 0 ? lCorteSupIn : (supAlLargo ? L : A);
final gS = gSupIn > 0 ? gSupIn : 0.75;
final aS = aSupIn > 0 ? aSupIn : 3.5;
if (conTablasPunta && tablasSup >= 2) {
final aPunta = aSupPuntaIn > 0 ? aSupPuntaIn : 5.5;
addAuto('BASE_PALET', mpSup, 'Tabla punta cama superior',
gS, aPunta, lSup, 2);
addAuto('BASE_PALET', mpSup, 'Tabla cama superior', gS, aS,
lSup, (tablasSup - 2).toDouble());
} else {
addAuto('BASE_PALET', mpSup, 'Tabla cama superior', gS, aS,
lSup, tablasSup.toDouble());
}
final gT1 = gTacIn > 0 ? gTacIn : (esTarimaTacon ? 3.5 : 1.75);
final aT1 = aTacIn > 0 ? aTacIn : 3.5;
final hT1 = hTacIn > 0
? hTacIn
: (esTarimaTacon ? 4.0 : (barroteAlLargo ? L : A));
if (esTarimaTacon) {
final totalTac = taconesLargo * taconesAncho;
if (dosTiposTacon && totalTac >= 4) {
final gT2 = gTac2In > 0 ? gTac2In : 4.0;
final aT2 = aTac2In > 0 ? aTac2In : 5.5;
addAuto('BASE_PALET', mpTac, 'Tacón esquinero', gT2, aT2,
hT1, 4);
addAuto('BASE_PALET', mpTac, 'Tacón central', gT1, aT1,
hT1, (totalTac - 4).toDouble());
} else {
addAuto('BASE_PALET', mpTac, 'Tacón bloque', gT1, aT1,
hT1, totalTac.toDouble());
}
final lAm = lCorteAmarreIn > 0
? lCorteAmarreIn
: (enlaceAlLargo ? L : A);
final gAm = gAmarreIn > 0 ? gAmarreIn : 0.75;
final aAm = aAmarreIn > 0 ? aAmarreIn : 3.5;
if (tablasEnlaceSup > 0) {
addAuto('BASE_PALET', mpAm, 'Amarre superior tacones',
gAm, aAm, lAm, tablasEnlaceSup.toDouble());
}
if (tablasInf > 0 && tablasEnlaceInf > 0) {
addAuto('BASE_PALET', mpAm, 'Amarre inferior tacones',
gAm, aAm, lAm, tablasEnlaceInf.toDouble());
}
} else {
final cantBar =
(barroteAlLargo ? taconesAncho : taconesLargo)
.toDouble();
addAuto(
'BASE_PALET',
mpTac,
tipoUp.contains('SAQUE')
? 'Barrote c/saque GMA'
: 'Barrote corrido',
gT1,
aT1,
hT1,
cantBar);
}
if (tablasInf > 0) {
final lInf =
lCorteInfIn > 0 ? lCorteInfIn : (infAlLargo ? L : A);
final gI = gInfIn > 0 ? gInfIn : 0.75;
final aI = aInfIn > 0 ? aInfIn : 3.5;
addAuto('BASE_PALET', mpInf, 'Tabla patín inferior', gI, aI,
lInf, tablasInf.toDouble());
}
if (_obtenerUnidad(mpFij) != 'PT') {
final crucesAmSup = esTarimaTacon
? tablasEnlaceSup *
(enlaceAlLargo ? taconesLargo : taconesAncho)
: 0;
final crucesAmInf = (esTarimaTacon && tablasInf > 0)
? tablasEnlaceInf *
(enlaceAlLargo ? taconesLargo : taconesAncho)
: 0;
final apoyosSup = (esTarimaTacon && tablasEnlaceSup > 0)
? tablasEnlaceSup
: (supAlLargo ? taconesAncho : taconesLargo);
final apoyosInf = (esTarimaTacon && tablasEnlaceInf > 0)
? tablasEnlaceInf
: (infAlLargo ? taconesAncho : taconesLargo);
final crucesTabSup = tablasSup * apoyosSup;
final crucesTabInf = tablasInf * apoyosInf;
final sugeridoClavos = ((crucesAmSup +
crucesAmInf +
crucesTabSup +
crucesTabInf) *
2)
.toDouble();
final manualClavos =
double.tryParse(cantClavosCtrl.text.trim()) ?? -1;
final cantClavos =
manualClavos >= 0 ? manualClavos : sugeridoClavos;
if (manualClavos < 0) {
cantClavosCtrl.text = sugeridoClavos.toStringAsFixed(0);
}
if (cantClavos > 0) {
addAuto('BASE_PALET', mpFij, 'Fijación armado base', 0, 0,
0, cantClavos);
}
}
if (accPostesEsquina) {
final hPoste = accAlturaPosteIn > 0 ? accAlturaPosteIn : 30.0;
addAuto('ACCESORIOS', mpTac, 'Poste esquinero interior caja',
3.5, 3.5, hPoste, 4);
if (accLarguerosSup) {
addAuto('ACCESORIOS', mpSup, 'Larguero techo/lateral caja',
0.75, 3.5, L, 2);
addAuto('ACCESORIOS', mpSup, 'Travesaño techo/frente caja',
0.75, 3.5, A, 2);
}
}
});
}
final sufijoU = usarCm ? 'cm' : 'in';
                        Widget dropdownMpCapa({
              required String label,
              required int? value,
              required void Function(int?) onChanged,
            }) {
              if (materiasPrimas.isEmpty) return const SizedBox.shrink();
              final idsValidos =
                  materiasPrimas.map((m) => intVal(m, 'id')).toSet();
              final valSeguro =
                  (value != null && idsValidos.contains(value))
                      ? value
                      : intVal(materiasPrimas.first, 'id');
              return DropdownButtonFormField<int>(
                value: valSeguro,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: label,
                  isDense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                ),
                items: materiasPrimas.map((m) {
                  final u = _obtenerUnidad(m);
                  final cBase = _obtenerCostoBaseMaterial(m, u == 'PT');
                  return DropdownMenuItem<int>(
                    value: intVal(m, 'id'),
                    child: Text(
                      '${txt(m, 'codigo')} - ${txt(m, 'nombre')} (${_pesos(cBase)}/$u)',
                      style: const TextStyle(fontSize: 12),
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
                onChanged: onChanged,
              );
            }

            return Container(
              height: MediaQuery.of(ctx).size.height * 0.94,
              decoration: const BoxDecoration(
                color: Color(0xFFF4F6F9),
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
                    decoration: const BoxDecoration(
                      color: AppTheme.verdeBosque,
                      borderRadius:
                          BorderRadius.vertical(top: Radius.circular(24)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.calculate, color: Colors.white),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            esEdicion
                                ? 'Editar Cotización #${folioCtrl.text}'
                                : 'Ingeniería y Cotización Técnica',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, color: Colors.white),
                          onPressed: () => Navigator.pop(sheetCtx),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _seccionCard(
                            titulo: '1. Datos del Cliente, Lote y Estructura',
                            icono: Icons.business,
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      flex: 2,
                                      child: TextField(
                                        controller: folioCtrl,
                                        decoration: const InputDecoration(
                                          labelText: 'Folio',
                                          isDense: true,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      flex: 2,
                                      child: TextField(
                                        controller: cantidadLoteCtrl,
                                        keyboardType: TextInputType.number,
                                        decoration: const InputDecoration(
                                          labelText: 'Cant. Cotizada (pzas)',
                                          isDense: true,
                                        ),
                                        onChanged: (v) => setStateSheet(() {}),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                DropdownButtonFormField<String>(
                                  value: tipoProducto,
                                  decoration: const InputDecoration(
                                    labelText: 'Tipo de Estructura',
                                    isDense: true,
                                  ),
                                  items: const [
                                    DropdownMenuItem(
                                      value: 'TARIMA',
                                      child: Text(
                                          'Tarima de Barrote (2 Entradas)'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'TARIMA BARROTE SAQUE',
                                      child: Text(
                                          'Tarima de Barrote c/Saque (4 Vías GMA)'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'TARIMA TACON',
                                      child: Text(
                                          'Tarima de Tacón / Bloque (4 Vías)'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'HUACAL',
                                      child: Text('Huacal / Reja Industrial'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'CAJA',
                                      child: Text('Caja Cerrada / Embalaje'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'ESPECIAL',
                                      child: Text('Diseño Especial'),
                                    ),
                                  ],
                                  onChanged: (v) {
                                    if (v == null) return;
                                    setStateSheet(() {
                                      tipoProducto = v;
                                      final esTac =
                                          v.toUpperCase().contains('TACON');
                                      gTacCtrl.text = _formatearUnidad(
                                          esTac ? 3.5 : 1.75, usarCm);
                                      hTacCtrl.text = _formatearUnidad(
                                          esTac
                                              ? 4.0
                                              : (barroteAlLargo
                                                  ? largoIn
                                                  : anchoIn),
                                          usarCm);
                                      if ((v == 'HUACAL' || v == 'CAJA') &&
                                          altoIn < 12) {
                                        altoCtrl.text =
                                            _formatearUnidad(36.0, usarCm);
                                      }
                                    });
                                  },
                                ),
                                const SizedBox(height: 10),
                                if (clientes.isNotEmpty)
                                  DropdownButtonFormField<String>(
                                    decoration: const InputDecoration(
                                      labelText:
                                          'Cliente Registrado (Opcional)',
                                      isDense: true,
                                    ),
                                    items: clientes
                                        .map(
                                          (cl) => DropdownMenuItem<String>(
                                            value: txt(cl, 'nombre'),
                                            child: Text(txt(cl, 'nombre')),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: (val) {
                                      if (val != null) {
                                        setStateSheet(
                                            () => clienteCtrl.text = val);
                                      }
                                    },
                                  ),
                                if (clientes.isNotEmpty)
                                  const SizedBox(height: 10),
TextField(
controller: clienteCtrl,
decoration: const InputDecoration(
labelText: 'Nombre del Cliente *',
isDense: true,
),
),
const SizedBox(height: 10),
TextField(
controller: proyectoCtrl,
decoration: const InputDecoration(
labelText:
'Nombre del Modelo / Proyecto *',
hintText: 'Ej. Huacal 72x48x40 Reja',
isDense: true,
),
),
],
),
),
const SizedBox(height: 14),
_seccionCard(
titulo: esHuacalOCaja
? '2. Ingeniería de Huacal / Caja por Subensamble'
: '2. Diseño de Tarima por Capas y Explosión',
icono: Icons.view_in_ar,
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Row(
mainAxisAlignment:
MainAxisAlignment.spaceBetween,
children: [
const Text(
'Unidad de captura:',
style: TextStyle(
fontWeight: FontWeight.bold,
fontSize: 12),
),
SegmentedButton(
segments: const [
ButtonSegment(
value: false,
label: Text('Pulgadas (in)')),
ButtonSegment(
value: true,
label: Text('Centímetros (cm)')),
],
selected: {usarCm},
onSelectionChanged: (s) =>
cambiarUnidadMedida(s.first),
),
],
),
if (esHuacalOCaja) ...[
const SizedBox(height: 8),
Row(
mainAxisAlignment:
MainAxisAlignment.spaceBetween,
children: [
const Text(
'Referencia de cotas:',
style: TextStyle(
fontWeight: FontWeight.bold,
fontSize: 12),
),
SegmentedButton(
segments: const [
ButtonSegment(
value: false,
label: Text('Medidas Exteriores')),
ButtonSegment(
value: true,
label: Text('Libres Interiores')),
],
selected: {hMedidaInterior},
onSelectionChanged: (s) =>
setStateSheet(() =>
hMedidaInterior = s.first),
),
],
),
],
const SizedBox(height: 8),
Row(
children: [
Expanded(
child: TextField(
controller: largoCtrl,
decoration: InputDecoration(
labelText: 'Largo ($sufijoU)',
isDense: true,
),
onChanged: (v) {
final lN = _leerEnPulgadas(v, usarCm);
if (lN > 0 && !esHuacalOCaja) {
if (supAlLargo) {
lCorteSupCtrl.text =
_formatearUnidad(lN, usarCm);
}
if (infAlLargo) {
lCorteInfCtrl.text =
_formatearUnidad(lN, usarCm);
}
if (enlaceAlLargo) {
lCorteAmarreCtrl.text =
_formatearUnidad(lN, usarCm);
}
if (!tipoUp.contains('TACON') &&
barroteAlLargo) {
hTacCtrl.text =
_formatearUnidad(lN, usarCm);
}
}
setStateSheet(() {});
},
),
),
const SizedBox(width: 8),
Expanded(
child: TextField(
controller: anchoCtrl,
decoration: InputDecoration(
labelText: 'Ancho ($sufijoU)',
isDense: true,
),
onChanged: (v) {
final aN = _leerEnPulgadas(v, usarCm);
if (aN > 0 && !esHuacalOCaja) {
if (!supAlLargo) {
lCorteSupCtrl.text =
_formatearUnidad(aN, usarCm);
}
if (!infAlLargo) {
lCorteInfCtrl.text =
_formatearUnidad(aN, usarCm);
}
if (!enlaceAlLargo) {
lCorteAmarreCtrl.text =
_formatearUnidad(aN, usarCm);
}
if (!tipoUp.contains('TACON') &&
!barroteAlLargo) {
hTacCtrl.text =
_formatearUnidad(aN, usarCm);
}
}
setStateSheet(() {});
},
),
),
const SizedBox(width: 8),
Expanded(
child: TextField(
controller: altoCtrl,
decoration: InputDecoration(
labelText: 'Alto ($sufijoU)',
isDense: true,
),
onChanged: (v) => setStateSheet(() {}),
),
),
],
),
const SizedBox(height: 10),
// ===============================================
// INTERFAZ EXCLUSIVA 1: HUACAL / CAJA DE MADERA
// ===============================================
if (esHuacalOCaja) ...[
_capaBox(
titulo: 'A. Piso / Base de Carga (Skid)',
child: Column(
children: [
dropdownMpCapa(
label: 'Código Polín / Arrastre Base',
value: mpTacId,
onChanged: (id) =>
setStateSheet(() => mpTacId = id),
),
const SizedBox(height: 6),
Row(
children: [
_contadorMini(
'Polines', hBasePolines, (n) {
setStateSheet(() => hBasePolines =
n.clamp(2, 6));
}),
const SizedBox(width: 6),
Expanded(
child: TextField(
controller: gHPolinCtrl,
decoration: InputDecoration(
labelText:
'Grosor Polín ($sufijoU)',
isDense: true,
),
onChanged: (v) =>
setStateSheet(() {}),
),
),
const SizedBox(width: 6),
Expanded(
child: TextField(
controller: aHPolinCtrl,
decoration: InputDecoration(
labelText:
'Ancho Polín ($sufijoU)',
isDense: true,
),
onChanged: (v) =>
setStateSheet(() {}),
),
),
],
),
const SizedBox(height: 6),
dropdownMpCapa(
label: 'Código Tabla Piso Base',
value: mpInfId,
onChanged: (id) =>
setStateSheet(() => mpInfId = id),
),
const SizedBox(height: 6),
Row(
children: [
if (tipoUp != 'CAJA')
_contadorMini(
'Tablas Piso', hBaseTablas,
(n) {
setStateSheet(() =>
hBaseTablas =
n.clamp(2, 20));
})
else
const Chip(
label: Text(
'Piso Cerrado Automático',
style: TextStyle(
fontSize: 11)),
),
const SizedBox(width: 8),
Expanded(
child: CheckboxListTile(
dense: true,
contentPadding: EdgeInsets.zero,
title: const Text(
'3 Patines Arrastre Inf.',
style:
TextStyle(fontSize: 11.5),
),
value: hBasePatinesInf,
onChanged: (v) => setStateSheet(
() => hBasePatinesInf =
v ?? false),
),
),
],
),
],
),
),
const SizedBox(height: 8),
_capaBox(
titulo:
'B. Costados / Laterales (×2 Piezas)',
child: Column(
children: [
dropdownMpCapa(
label: 'Código Madera / Tablero Paredes',
value: mpSupId,
onChanged: (id) =>
setStateSheet(() => mpSupId = id),
),
const SizedBox(height: 6),
Row(
children: [
_contadorMini(
'Postes/lado', hLatPostes, (n) {
setStateSheet(() => hLatPostes =
n.clamp(2, 6));
}),
const SizedBox(width: 6),
if (tipoUp != 'CAJA')
_contadorMini('Largueros/lado',
hLatTravesanos, (n) {
setStateSheet(() =>
hLatTravesanos =
n.clamp(2, 12));
})
else
const Chip(
label: Text('Pared Cerrada',
style: TextStyle(
fontSize: 11)),
),
],
),
const SizedBox(height: 6),
Row(
children: [
Expanded(
child: TextField(
controller: gHLatCtrl,
decoration: InputDecoration(
labelText:
'Grosor Tabla ($sufijoU)',
isDense: true,
),
onChanged: (v) =>
setStateSheet(() {}),
),
),
const SizedBox(width: 6),
Expanded(
child: TextField(
controller: aHLatCtrl,
decoration: InputDecoration(
labelText:
'Ancho Tabla ($sufijoU)',
isDense: true,
),
onChanged: (v) =>
setStateSheet(() {}),
),
),
],
),
const SizedBox(height: 6),
DropdownButtonFormField(
value: hLatDiagTipo,
decoration: const InputDecoration(
labelText:
'Refuerzo Diagonal en Costados',
isDense: true,
),
items: const [
DropdownMenuItem(
value: 'Sin diagonal',
child: Text('Sin diagonal')),
DropdownMenuItem(
value: '1 Diagonal (/)',
child: Text('1 Diagonal (/)')),
DropdownMenuItem(
value: 'En V (2 por lado)',
child:
Text('En V (2 por lado)')),
DropdownMenuItem(
value: 'En X (2 cruzadas)',
child:
Text('En X (2 cruzadas)')),
],
onChanged: (v) {
if (v != null) {
setStateSheet(
() => hLatDiagTipo = v);
}
},
),
],
),
),
const SizedBox(height: 8),
_capaBox(
titulo:
'C. Frentes / Cabeceras (×2 Piezas)',
child: Column(
children: [
Row(
children: [
_contadorMini('Postes/frente',
hCabPostes, (n) {
setStateSheet(() => hCabPostes =
n.clamp(2, 5));
}),
const SizedBox(width: 6),
if (tipoUp != 'CAJA')
_contadorMini('Travesaños',
hCabTravesanos, (n) {
setStateSheet(() =>
hCabTravesanos =
n.clamp(2, 12));
}),
],
),
const SizedBox(height: 6),
DropdownButtonFormField(
value: hCabDiagTipo,
decoration: const InputDecoration(
labelText:
'Refuerzo Diagonal en Cabeceras',
isDense: true,
),
items: const [
DropdownMenuItem(
value: 'Sin diagonal',
child: Text('Sin diagonal')),
DropdownMenuItem(
value: '1 Diagonal (/)',
child: Text('1 Diagonal (/)')),
DropdownMenuItem(
value: 'En V (2 por lado)',
child:
Text('En V (2 por lado)')),
DropdownMenuItem(
value: 'En X (2 cruzadas)',
child:
Text('En X (2 cruzadas)')),
],
onChanged: (v) {
if (v != null) {
setStateSheet(
() => hCabDiagTipo = v);
}
},
),
],
),
),
const SizedBox(height: 8),
_capaBox(
titulo: 'D. Tapa Superior (×1 Pieza)',
child: Column(
children: [
SwitchListTile(
dense: true,
contentPadding: EdgeInsets.zero,
title: const Text(
'Incluir Tapa Superior',
style: TextStyle(
fontWeight: FontWeight.bold,
fontSize: 12),
),
value: hConTapa,
onChanged: (v) => setStateSheet(
() => hConTapa = v),
),
if (hConTapa) ...[
dropdownMpCapa(
label: 'Código Madera / Tablero Tapa',
value: mpHTapaId,
onChanged: (id) => setStateSheet(
() => mpHTapaId = id),
),
const SizedBox(height: 6),
Row(
children: [
if (tipoUp != 'CAJA')
_contadorMini(
'Tablas Tapa', hTapaTablas,
(n) {
setStateSheet(() =>
hTapaTablas =
n.clamp(2, 16));
}),
const SizedBox(width: 6),
_contadorMini('Barrotes Tapa',
hTapaBarrotes, (n) {
setStateSheet(() =>
hTapaBarrotes =
n.clamp(0, 5));
}),
],
),
],
],
),
),
const SizedBox(height: 8),
_capaBox(
titulo: 'E. Fijación (Clavo / Grapa)',
child: Row(
children: [
Expanded(
flex: 3,
child: dropdownMpCapa(
label: 'Código Clavo / Fijación',
value: mpFijacionId,
onChanged: (id) => setStateSheet(
() => mpFijacionId = id),
),
),
const SizedBox(width: 8),
Expanded(
flex: 2,
child: TextField(
controller: cantClavosCtrl,
keyboardType: TextInputType.number,
decoration: const InputDecoration(
labelText: 'Cant. Clavos',
hintText: 'Auto',
isDense: true,
),
onChanged: (v) =>
setStateSheet(() {}),
),
),
],
),
),
] else ...[
                                    // ===============================================
                                  // INTERFAZ EXCLUSIVA 2: TARIMA BARROTE / TACÓN
                                  // ===============================================
                                  _capaBox(
                                    titulo: 'A. Cama Superior',
                                    child: Column(
                                      children: [
                                        dropdownMpCapa(
                                          label: 'Código Madera Cama Superior',
                                          value: mpSupId,
                                          onChanged: (id) =>
                                              setStateSheet(() => mpSupId = id),
                                        ),
                                        const SizedBox(height: 6),
                                        Row(
                                          children: [
                                            _contadorMini('Tablas', tablasSup,
                                                (n) {
                                              setStateSheet(() =>
                                                  tablasSup = n.clamp(2, 20));
                                            }),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: _selectorSentido(
                                                alLargo: supAlLargo,
                                                onChanged: (v) =>
                                                    setStateSheet(() {
                                                  supAlLargo = v;
                                                  lCorteSupCtrl.text =
                                                      _formatearUnidad(
                                                          v ? largoIn : anchoIn,
                                                          usarCm);
                                                }),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: TextField(
                                                controller: gSupCtrl,
                                                decoration: InputDecoration(
                                                  labelText: 'Grosor ($sufijoU)',
                                                  isDense: true,
                                                ),
                                                onChanged: (v) =>
                                                    setStateSheet(() {}),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: TextField(
                                                controller: aSupCtrl,
                                                decoration: InputDecoration(
                                                  labelText: 'Ancho ($sufijoU)',
                                                  isDense: true,
                                                ),
                                                onChanged: (v) =>
                                                    setStateSheet(() {}),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: TextField(
                                                controller: lCorteSupCtrl,
                                                decoration: InputDecoration(
                                                  labelText:
                                                      'Largo Corte ($sufijoU)',
                                                  isDense: true,
                                                ),
                                                onChanged: (v) =>
                                                    setStateSheet(() {}),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Row(
                                          children: [
                                            FilterChip(
                                              selected: conTablasPunta,
                                              label: const Text('2 Punta Anchas',
                                                  style:
                                                      TextStyle(fontSize: 11)),
                                              onSelected: (v) => setStateSheet(
                                                  () => conTablasPunta = v),
                                            ),
                                            if (conTablasPunta) ...[
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: TextField(
                                                  controller: aSupPuntaCtrl,
                                                  decoration: InputDecoration(
                                                    labelText:
                                                        'Ancho 2 Punta ($sufijoU)',
                                                    isDense: true,
                                                  ),
                                                  onChanged: (v) =>
                                                      setStateSheet(() {}),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  _capaBox(
                                    titulo: tipoUp.contains('TACON')
                                        ? 'B. Tacones / Bloques (Soporte)'
                                        : 'B. Barrotes / Largueros',
                                    child: Column(
                                      children: [
                                        dropdownMpCapa(
                                          label: tipoUp.contains('TACON')
                                              ? 'Código Polín / Tacón'
                                              : 'Código Barrote / Larguero',
                                          value: mpTacId,
                                          onChanged: (id) =>
                                              setStateSheet(() => mpTacId = id),
                                        ),
                                        const SizedBox(height: 6),
                                        if (tipoUp.contains('TACON')) ...[
                                          Row(
                                            children: [
                                              _contadorMini(
                                                  'Al Largo', taconesLargo,
                                                  (n) {
                                                setStateSheet(() =>
                                                    taconesLargo =
                                                        n.clamp(2, 6));
                                              }),
                                              const SizedBox(width: 8),
                                              _contadorMini(
                                                  'Al Ancho', taconesAncho,
                                                  (n) {
                                                setStateSheet(() =>
                                                    taconesAncho =
                                                        n.clamp(2, 5));
                                              }),
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: TextField(
                                                  controller: gTacCtrl,
                                                  decoration: InputDecoration(
                                                    labelText:
                                                        'Largo Tac. ($sufijoU)',
                                                    isDense: true,
                                                  ),
                                                  onChanged: (v) =>
                                                      setStateSheet(() {}),
),
),
const SizedBox(width: 6),
Expanded(
child: TextField(
controller: aTacCtrl,
decoration: InputDecoration(
labelText:
'Ancho Tac. ($sufijoU)',
isDense: true,
),
onChanged: (v) =>
setStateSheet(() {}),
),
),
const SizedBox(width: 6),
Expanded(
child: TextField(
controller: hTacCtrl,
decoration: InputDecoration(
labelText:
'Corte / Alto ($sufijoU)',
isDense: true,
),
onChanged: (v) =>
setStateSheet(() {}),
),
),
],
),
CheckboxListTile(
dense: true,
contentPadding: EdgeInsets.zero,
title: const Text(
'2 Tipos de Tacón (4 Esquineros + Centrales)',
style: TextStyle(fontSize: 11.5),
),
value: dosTiposTacon,
onChanged: (v) => setStateSheet(
() =>
dosTiposTacon = v ?? false),
),
if (dosTiposTacon)
Row(
children: [
Expanded(
child: TextField(
controller: gTac2Ctrl,
decoration: InputDecoration(
labelText:
'Largo Tac. Esquinero ($sufijoU)',
isDense: true,
),
onChanged: (v) =>
setStateSheet(() {}),
),
),
const SizedBox(width: 6),
Expanded(
child: TextField(
controller: aTac2Ctrl,
decoration: InputDecoration(
labelText:
'Ancho Tac. Esquinero ($sufijoU)',
isDense: true,
),
onChanged: (v) =>
setStateSheet(() {}),
),
),
],
),
] else ...[
Row(
children: [
_contadorMini(
'Barrotes',
barroteAlLargo
? taconesAncho
: taconesLargo, (n) {
setStateSheet(() {
final v = n.clamp(2, 6);
if (barroteAlLargo) {
taconesAncho = v;
} else {
taconesLargo = v;
}
});
}),
const SizedBox(width: 8),
Expanded(
child: _selectorSentido(
alLargo: barroteAlLargo,
onChanged: (v) =>
setStateSheet(() {
barroteAlLargo = v;
hTacCtrl.text =
_formatearUnidad(
v
? largoIn
: anchoIn,
usarCm);
}),
),
),
],
),
const SizedBox(height: 6),
Row(
children: [
Expanded(
child: TextField(
controller: gTacCtrl,
decoration: InputDecoration(
labelText:
'Grosor ($sufijoU)',
isDense: true,
),
onChanged: (v) =>
setStateSheet(() {}),
),
),
const SizedBox(width: 6),
Expanded(
child: TextField(
controller: aTacCtrl,
decoration: InputDecoration(
labelText:
'Alto/Peralte ($sufijoU)',
isDense: true,
),
onChanged: (v) =>
setStateSheet(() {}),
),
),
const SizedBox(width: 6),
Expanded(
child: TextField(
controller: hTacCtrl,
decoration: InputDecoration(
labelText:
'Largo Corte ($sufijoU)',
isDense: true,
),
onChanged: (v) =>
setStateSheet(() {}),
),
),
],
),
],
],
),
),
const SizedBox(height: 8),
if (tipoUp.contains('TACON')) ...[
_capaBox(
titulo:
'C. Entrelazado / Amarres de Tacón',
child: Column(
children: [
dropdownMpCapa(
label: 'Código Madera Amarres',
value: mpAmarreId,
onChanged: (id) => setStateSheet(
() => mpAmarreId = id),
),
const SizedBox(height: 6),
Row(
children: [
_contadorMini('Sup.',
tablasEnlaceSup, (n) {
setStateSheet(() =>
tablasEnlaceSup =
n.clamp(0, 6));
}),
const SizedBox(width: 6),
_contadorMini('Inf.',
tablasEnlaceInf, (n) {
setStateSheet(() =>
tablasEnlaceInf =
n.clamp(0, 6));
}),
const SizedBox(width: 6),
Expanded(
child: _selectorSentido(
alLargo: enlaceAlLargo,
onChanged: (v) =>
setStateSheet(() {
enlaceAlLargo = v;
lCorteAmarreCtrl.text =
_formatearUnidad(
v
? largoIn
: anchoIn,
usarCm);
}),
),
),
],
),
const SizedBox(height: 6),
Row(
children: [
Expanded(
child: TextField(
controller: gAmarreCtrl,
decoration: InputDecoration(
labelText:
'Grosor ($sufijoU)',
isDense: true,
),
onChanged: (v) =>
setStateSheet(() {}),
),
),
const SizedBox(width: 6),
Expanded(
child: TextField(
controller: aAmarreCtrl,
decoration: InputDecoration(
labelText:
'Ancho ($sufijoU)',
isDense: true,
),
onChanged: (v) =>
setStateSheet(() {}),
),
),
const SizedBox(width: 6),
Expanded(
child: TextField(
controller: lCorteAmarreCtrl,
decoration: InputDecoration(
labelText:
'Largo Corte ($sufijoU)',
isDense: true,
),
onChanged: (v) =>
setStateSheet(() {}),
),
),
],
),
],
),
),
const SizedBox(height: 8),
],
_capaBox(
titulo: 'D. Cama Inferior / Patines',
child: Column(
children: [
dropdownMpCapa(
label: 'Código Madera Patines Inf.',
value: mpInfId,
onChanged: (id) =>
setStateSheet(() => mpInfId = id),
),
const SizedBox(height: 6),
Row(
children: [
_contadorMini('Tablas Inf.',
tablasInf, (n) {
setStateSheet(() =>
tablasInf = n.clamp(0, 8));
}),
const SizedBox(width: 8),
Expanded(
child: _selectorSentido(
alLargo: infAlLargo,
onChanged: (v) =>
setStateSheet(() {
infAlLargo = v;
lCorteInfCtrl.text =
_formatearUnidad(
v ? largoIn : anchoIn,
usarCm);
}),
),
),
],
),
if (tablasInf > 0) ...[
const SizedBox(height: 6),
Row(
children: [
Expanded(
child: TextField(
controller: gInfCtrl,
decoration: InputDecoration(
labelText:
'Grosor ($sufijoU)',
isDense: true,
),
onChanged: (v) =>
setStateSheet(() {}),
),
),
const SizedBox(width: 6),
Expanded(
child: TextField(
controller: aInfCtrl,
decoration: InputDecoration(
labelText:
'Ancho ($sufijoU)',
isDense: true,
),
onChanged: (v) =>
setStateSheet(() {}),
),
),
const SizedBox(width: 6),
Expanded(
child: TextField(
controller: lCorteInfCtrl,
decoration: InputDecoration(
labelText:
'Largo Corte ($sufijoU)',
isDense: true,
),
onChanged: (v) =>
setStateSheet(() {}),
),
),
],
),
],
],
),
),
const SizedBox(height: 8),
_capaBox(
titulo: 'E. Fijación, Ala y Refuerzos',
child: Column(
children: [
Row(
children: [
Expanded(
flex: 3,
child: dropdownMpCapa(
label:
'Código Clavo / Fijación',
value: mpFijacionId,
onChanged: (id) =>
setStateSheet(() =>
mpFijacionId = id),
),
),
const SizedBox(width: 8),
Expanded(
flex: 2,
child: TextField(
controller: cantClavosCtrl,
keyboardType:
TextInputType.number,
decoration:
const InputDecoration(
labelText: 'Cant. Clavos',
hintText: 'Auto',
isDense: true,
),
onChanged: (v) =>
setStateSheet(() {}),
),
),
],
),
const SizedBox(height: 6),
Row(
children: [
_contadorMini('Ala / Volado (in)',
voladoAlaIn.round(), (n) {
setStateSheet(() => voladoAlaIn =
n.clamp(0, 4).toDouble());
}),
],
),
SwitchListTile(
dense: true,
contentPadding: EdgeInsets.zero,
title: const Text(
'Accesorios Caja Cartón (4 Postes Esquineros)',
style: TextStyle(
fontWeight: FontWeight.bold,
fontSize: 12),
),
value: accPostesEsquina,
onChanged: (val) {
setStateSheet(() {
accPostesEsquina = val;
if (val) {
accLarguerosSup = true;
accGrapas = true;
}
});
},
),
if (accPostesEsquina)
Row(
children: [
SizedBox(
width: 130,
child: TextField(
controller:
accAlturaPosteCtrl,
decoration: InputDecoration(
labelText:
'Alto Poste ($sufijoU)',
isDense: true,
),
onChanged: (v) =>
setStateSheet(() {}),
),
),
const SizedBox(width: 8),
Expanded(
child: CheckboxListTile(
dense: true,
contentPadding:
EdgeInsets.zero,
title: const Text(
'Marco Techo/Laterales',
style: TextStyle(
fontSize: 11.5),
),
value: accLarguerosSup,
onChanged: (v) =>
setStateSheet(() =>
accLarguerosSup =
v ?? false),
),
),
],
),
],
),
),
],
const SizedBox(height: 10),
SizedBox(
width: double.infinity,
height: 42,
child: ElevatedButton.icon(
style: ElevatedButton.styleFrom(
backgroundColor: AppTheme.maderaAmbar,
foregroundColor: Colors.white,
),
onPressed: explosionarDesdeCapas,
icon: const Icon(Icons.bolt),
label: const Text(
'Explosionar / Actualizar Costos desde Diseño',
style: TextStyle(
fontWeight: FontWeight.bold),
),
),
),
const SizedBox(height: 8),
Container(
padding: const EdgeInsets.all(8),
decoration: BoxDecoration(
color: Colors.blueGrey.shade50,
borderRadius: BorderRadius.circular(8),
),
child: Text(
'Resistencia Est.: Dinámica ${(resIng['carga_dinamica_kg'] as double).toStringAsFixed(0)} kg | Estática ${(resIng['carga_estatica_kg'] as double).toStringAsFixed(0)} kg | Peso aprox: ${(resIng['peso_kg'] as double).toStringAsFixed(1)} kg',
style: const TextStyle(
fontSize: 11.5,
fontWeight: FontWeight.bold,
color: Color(0xFF1B4332),
),
),
),
const SizedBox(height: 10),
Container(
height: 250,
width: double.infinity,
decoration: BoxDecoration(
color: Colors.white,
borderRadius: BorderRadius.circular(12),
border: Border.all(
color: Colors.grey.shade300),
),
child: ClipRRect(
borderRadius: BorderRadius.circular(12),
child: Modelador3DTarima(
largoIn: largoIn > 0 ? largoIn : 48,
anchoIn: anchoIn > 0 ? anchoIn : 40,
altoIn: altoIn > 0
? altoIn
: (esHuacalOCaja ? 36 : 5.5),
tipoProducto: tipoProducto,
tablasSup: tablasSup,
supAlLargo: supAlLargo,
gSupIn: gSupIn > 0 ? gSupIn : 0.75,
aSupIn: aSupIn > 0 ? aSupIn : 3.5,
conTablasPunta: conTablasPunta,
aSupPuntaIn:
aSupPuntaIn > 0 ? aSupPuntaIn : 5.5,
tablasInf: tablasInf,
infAlLargo: infAlLargo,
gInfIn: gInfIn > 0 ? gInfIn : 0.75,
aInfIn: aInfIn > 0 ? aInfIn : 3.5,
taconesLargo: taconesLargo,
taconesAncho: taconesAncho,
barroteAlLargo: barroteAlLargo,
gTacIn: gTacIn > 0 ? gTacIn : 3.5,
aTacIn: aTacIn > 0 ? aTacIn : 3.5,
hTacIn: hTacIn > 0 ? hTacIn : 4.0,
dosTiposTacon: dosTiposTacon,
gTac2In: gTac2In > 0 ? gTac2In : 4.0,
aTac2In: aTac2In > 0 ? aTac2In : 5.5,
tablasEnlaceSup: tablasEnlaceSup,
tablasEnlaceInf: tablasEnlaceInf,
enlaceAlLargo: enlaceAlLargo,
gAmarreIn:
gAmarreIn > 0 ? gAmarreIn : 0.75,
aAmarreIn:
aAmarreIn > 0 ? aAmarreIn : 3.5,
conSaques: tipoUp.contains('SAQUE'),
voladoAlaIn: voladoAlaIn,
hMedidaInterior: hMedidaInterior,
hBasePolines: hBasePolines,
hBaseTablas: hBaseTablas,
hBasePatinesInf: hBasePatinesInf,
hLatPostes: hLatPostes,
hLatTravesanos: hLatTravesanos,
hLatDiagTipo: hLatDiagTipo,
hCabPostes: hCabPostes,
hCabTravesanos: hCabTravesanos,
hCabDiagTipo: hCabDiagTipo,
hTapaTablas: hTapaTablas,
hTapaBarrotes: hTapaBarrotes,
hConTapa: hConTapa,
accPostesEsquina: accPostesEsquina,
accAlturaPosteIn: accAlturaPosteIn > 0
? accAlturaPosteIn
: 30,
accLarguerosSup: accLarguerosSup,
accGrapas: accGrapas,
itemsDespiece: itemsMateriales,
),
),
),
],
),
),
const SizedBox(height: 14),
                              _seccionCard(
                            titulo: '3. Explosión de Materiales y Costos',
                            icono: Icons.receipt_long,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (usaSubensambles) ...[
                                  SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      children: tabsDisponibles.map((tab) {
                                        final idTab = tab['id'] as String;
                                        final seleccionada =
                                            subensambleSel == idTab;
                                        final cantEnTab = idTab == 'TODOS'
                                            ? itemsMateriales.length
                                            : itemsMateriales
                                                .where((it) =>
                                                    txt(it, 'subensamble') ==
                                                    idTab)
                                                .length;

                                        return Padding(
                                          padding:
                                              const EdgeInsets.only(right: 6),
                                          child: ChoiceChip(
                                            selected: seleccionada,
                                            selectedColor: AppTheme.verdeBosque,
                                            backgroundColor:
                                                Colors.grey.shade100,
                                            avatar: Icon(
                                              tab['icono'] as IconData,
                                              size: 16,
                                              color: seleccionada
                                                  ? Colors.white
                                                  : AppTheme.verdeBosque,
                                            ),
                                            label: Text(
                                              '${tab['label']} ($cantEnTab)',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                                color: seleccionada
                                                    ? Colors.white
                                                    : Colors.black87,
                                              ),
                                            ),
                                            onSelected: (sel) {
                                              setStateSheet(() {
                                                subensambleSel = idTab;
                                              });
                                            },
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                ],
                                if (itemsFiltrados.isEmpty)
                                  const Center(
                                    child: Padding(
                                      padding: EdgeInsets.all(12),
                                      child: Text(
                                        'Presiona "Explosionar / Actualizar Costos desde Diseño" en la sección superior.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(color: Colors.grey),
                                      ),
                                    ),
                                  )
                                else
                                  ...itemsFiltrados.map((entry) {
                                    final idx = entry.key;
                                    final it = entry.value;
                                    final mermaIt = numVal(it, 'pt_merma');
                                    return Card(
                                      margin: const EdgeInsets.only(bottom: 6),
                                      child: ListTile(
                                        dense: true,
                                        title: Text(
                                          '${numVal(it, 'cantidad')}x ${txt(it, 'mp_nombre')} [${txt(it, 'mp_codigo')}]',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.bold),
                                        ),
                                        subtitle: Text(
                                          '${txt(it, 'detalle_corte')} • ${numVal(it, 'pie_tablar').toStringAsFixed(2)} PT${mermaIt > 0 ? ' (incl. ${mermaIt.toStringAsFixed(2)} PT merma)' : ''}',
                                        ),
                                        trailing: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              _pesos(numVal(it, 'subtotal')),
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                color: AppTheme.verdeBosque,
                                              ),
                                            ),
                                            IconButton(
                                              icon: const Icon(
                                                Icons.delete_outline,
                                                color: Colors.red,
                                                size: 20,
                                              ),
                                              onPressed: () {
                                                setStateSheet(() {
                                                  itemsMateriales.removeAt(idx);
                                                });
                                              },
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  }),
                                ExpansionTile(
                                  tilePadding: EdgeInsets.zero,
                                  title: const Text(
                                    '+ Agregar pieza / insumo extra manual',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.verdeBosque,
                                    ),
                                  ),
                                  children: [
                                    if (materiasPrimas.isNotEmpty)
                                      DropdownButtonFormField<int>(
                                        value: mpSeleccionadaId,
                                        isExpanded: true,
                                        decoration: const InputDecoration(
                                          labelText: 'Materia Prima Extra',
                                          isDense: true,
                                        ),
                                        items: materiasPrimas.map((m) {
                                          final u = _obtenerUnidad(m);
                                          final cBase =
                                              _obtenerCostoBaseMaterial(
                                                  m, u == 'PT');
                                          return DropdownMenuItem<int>(
                                            value: intVal(m, 'id'),
                                            child: Text(
                                              '${txt(m, 'codigo')} - ${txt(m, 'nombre')} (${_pesos(cBase)}/$u)',
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          );
                                        }).toList(),
                                        onChanged: (id) => setStateSheet(
                                            () => mpSeleccionadaId = id),
                                      ),
                                    const SizedBox(height: 6),
                                    TextField(
                                      controller: rolPiezaCtrl,
                                      decoration: const InputDecoration(
                                        labelText: 'Descripción de pieza extra',
                                        isDense: true,
                                      ),
                                    ),
                                    if (esMaderaPT) ...[
                                      const SizedBox(height: 6),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: TextField(
controller: grosorMatCtrl,
decoration: InputDecoration(
labelText: 'Grosor ($sufijoU)',
isDense: true,
),
onChanged: (v) =>
setStateSheet(() {}),
),
),
const SizedBox(width: 6),
Expanded(
child: TextField(
controller: anchoMatCtrl,
decoration: InputDecoration(
labelText: 'Ancho ($sufijoU)',
isDense: true,
),
onChanged: (v) =>
setStateSheet(() {}),
),
),
const SizedBox(width: 6),
Expanded(
child: TextField(
controller: largoMatCtrl,
decoration: InputDecoration(
labelText: 'Corte ($sufijoU)',
isDense: true,
),
onChanged: (v) =>
setStateSheet(() {}),
),
),
],
),
],
const SizedBox(height: 6),
Row(
children: [
SizedBox(
width: 95,
child: TextField(
controller: cantMatCtrl,
decoration: const InputDecoration(
labelText: 'Cant.',
isDense: true,
),
onChanged: (v) =>
setStateSheet(() {}),
),
),
const SizedBox(width: 8),
Expanded(
child: Text(
esMaderaPT
? '${ptTotalPreview.toStringAsFixed(2)} PT (Merma: ${ptMermaPreview.toStringAsFixed(2)} PT)'
: 'Unit: ${_pesos(costoBaseActual)}/$unidadActual',
style:
const TextStyle(fontSize: 11.5),
),
),
ElevatedButton.icon(
onPressed: agregarMaterialALista,
icon: const Icon(Icons.add, size: 17),
label: const Text('Agregar'),
),
],
),
],
),
const SizedBox(height: 8),
Container(
padding: const EdgeInsets.all(10),
decoration: BoxDecoration(
color: AppTheme.verdeMentaSuave
.withOpacity(0.5),
borderRadius: BorderRadius.circular(8),
),
child: Row(
mainAxisAlignment:
MainAxisAlignment.spaceBetween,
children: [
Expanded(
child: Text(
'Madera Total: ${totalPieTablar.toStringAsFixed(2)} PT (Merma: ${totalPtMerma.toStringAsFixed(2)} PT)',
style: const TextStyle(
fontWeight: FontWeight.bold,
fontSize: 12),
),
),
Text(
_pesos(costoMateriales),
style: const TextStyle(
fontWeight: FontWeight.bold,
color: AppTheme.verdeBosque,
),
),
],
),
),
],
),
),
const SizedBox(height: 14),
_seccionCard(
titulo: '4. Transporte y Certificado (Opcional)',
icono: Icons.local_shipping,
child: Column(
children: [
Row(
children: [
Expanded(
child: TextField(
controller: fleteCtrl,
keyboardType: TextInputType.number,
decoration: const InputDecoration(
labelText: 'Flete x Pieza ($)',
isDense: true,
),
onChanged: (v) => setStateSheet(() {}),
),
),
const SizedBox(width: 10),
Expanded(
child: TextField(
controller: certificadoCtrl,
keyboardType: TextInputType.number,
decoration: const InputDecoration(
labelText:
'Certificado NIMF-15 / HT ($)',
isDense: true,
),
onChanged: (v) => setStateSheet(() {}),
),
),
],
),
const SizedBox(height: 8),
Row(
children: [
Expanded(
flex: 3,
child: DropdownButtonFormField(
value: unidadTransSel,
isExpanded: true,
decoration: const InputDecoration(
labelText: 'Cubicaje Transporte',
isDense: true,
),
items: IngenieriaTarimas
.unidadesTransporte.keys
.map((u) =>
DropdownMenuItem(
value: u,
child: Text(u,
overflow: TextOverflow
.ellipsis),
))
.toList(),
onChanged: (v) {
if (v != null) {
setStateSheet(
() => unidadTransSel = v);
}
},
),
),
const SizedBox(width: 8),
OutlinedButton(
onPressed: () {
final cub = IngenieriaTarimas
.calcularCubicaje(
tipoUnidad: unidadTransSel,
largoPiezaIn: largoIn,
anchoPiezaIn: anchoIn,
altoPiezaIn: altoIn,
);
setStateSheet(() {
fleteCtrl.text =
(cub['flete_por_pieza'] as double)
.toStringAsFixed(2);
});
ScaffoldMessenger.of(ctx).showSnackBar(
SnackBar(
content: Text(
'Caben ${cub['capacidad_total']} pzas en $unidadTransSel (${_pesos(cub['flete_por_pieza'] as double)}/pza)',
),
),
);
},
child: const Text('Calcular Flete'),
),
],
),
],
),
),
const SizedBox(height: 14),
_seccionCard(
titulo: '5. Margen Deseado y Total Formal',
icono: Icons.price_check,
child: Column(
children: [
Container(
padding: const EdgeInsets.all(10),
decoration: BoxDecoration(
color: AppTheme.maderaCrema,
borderRadius: BorderRadius.circular(8),
),
child: Row(
mainAxisAlignment:
MainAxisAlignment.spaceBetween,
children: [
const Text(
'Costo Materia Prima + Extras (x pza):',
style: TextStyle(
fontWeight: FontWeight.bold,
fontSize: 12.5),
),
Text(
_pesos(costoTotal),
style: const TextStyle(
fontSize: 16,
fontWeight: FontWeight.bold,
color: AppTheme.maderaAmbar,
),
),
],
),
),
const SizedBox(height: 10),
Row(
children: [
Expanded(
child: TextField(
controller: margenCtrl,
keyboardType: TextInputType.number,
decoration: const InputDecoration(
labelText: 'Margen Deseado (%)',
isDense: true,
),
onChanged: (v) => setStateSheet(() {}),
),
),
const SizedBox(width: 10),
Expanded(
child: TextField(
controller: precioElegidoCtrl,
keyboardType: TextInputType.number,
decoration: InputDecoration(
labelText: 'Precio Unit. Formal ($)',
hintText: precioPropuesto
.toStringAsFixed(2),
isDense: true,
),
onChanged: (v) => setStateSheet(() {}),
),
),
],
),
const SizedBox(height: 12),
Container(
width: double.infinity,
padding: const EdgeInsets.all(10),
decoration: BoxDecoration(
color: Colors.green.shade50,
borderRadius: BorderRadius.circular(8),
border: Border.all(
color: Colors.green.shade300),
),
child: Column(
crossAxisAlignment: CrossAxisAlignment.end,
children: [
Text(
'Precio Unitario s/IVA: ${_pesos(precioUnitario)}',
style: const TextStyle(
fontWeight: FontWeight.bold,
fontSize: 13),
),
Text(
'Subtotal (${cantLote.toStringAsFixed(0)} pzas): ${_pesos(subtotalLote)}',
style: const TextStyle(fontSize: 12.5),
),
Text(
'TOTAL COTIZACIÓN C/IVA: ${_pesos(totalLoteConIva)} MXN',
style: const TextStyle(
fontWeight: FontWeight.bold,
fontSize: 14.5,
color: AppTheme.verdeBosque,
),
),
],
),
),
const SizedBox(height: 10),
TextField(
controller: notasCtrl,
maxLines: 2,
decoration: const InputDecoration(
labelText: 'Condiciones de Pago / Notas',
isDense: true,
),
),
],
),
),
const SizedBox(height: 20),
],
),
),
),
Container(
padding: const EdgeInsets.all(14),
color: Colors.white,
child: SizedBox(
width: double.infinity,
height: 48,
child: ElevatedButton.icon(
style: ElevatedButton.styleFrom(
backgroundColor: AppTheme.verdeBosque,
foregroundColor: Colors.white,
),
icon: const Icon(Icons.save),
label: Text(esEdicion
? 'Actualizar Cotización'
: 'Guardar Cotización'),
onPressed: () async {
if (clienteCtrl.text.trim().isEmpty ||
proyectoCtrl.text.trim().isEmpty) {
ScaffoldMessenger.of(ctx).showSnackBar(
const SnackBar(
content: Text(
'Ingresa el cliente y nombre del proyecto.'),
),
);
return;
}
try {
await _asegurarColumnasCotizaciones();
final imp = CalculosMadera.calcularImpuestos(
subtotalLote);
final configJson = jsonEncode({
'usarCm': usarCm,
'mpSupId': mpSupId,
'mpTacId': mpTacId,
'mpAmarreId': mpAmarreId,
'mpInfId': mpInfId,
'mpHTapaId': mpHTapaId,
'mpFijacionId': mpFijacionId,
'cantClavos':
double.tryParse(cantClavosCtrl.text.trim()),
'tablasSup': tablasSup,
'supAlLargo': supAlLargo,
'gSupIn': gSupIn,
'aSupIn': aSupIn,
'lCorteSupIn': lCorteSupIn,
'conTablasPunta': conTablasPunta,
'aSupPuntaIn': aSupPuntaIn,
'tablasInf': tablasInf,
'infAlLargo': infAlLargo,
'gInfIn': gInfIn,
'aInfIn': aInfIn,
'lCorteInfIn': lCorteInfIn,
'taconesLargo': taconesLargo,
'taconesAncho': taconesAncho,
'barroteAlLargo': barroteAlLargo,
'gTacIn': gTacIn,
'aTacIn': aTacIn,
'hTacIn': hTacIn,
'dosTiposTacon': dosTiposTacon,
'gTac2In': gTac2In,
'aTac2In': aTac2In,
'tablasEnlaceSup': tablasEnlaceSup,
'tablasEnlaceInf': tablasEnlaceInf,
'enlaceAlLargo': enlaceAlLargo,
'gAmarreIn': gAmarreIn,
'aAmarreIn': aAmarreIn,
'lCorteAmarreIn': lCorteAmarreIn,
'voladoAlaIn': voladoAlaIn,
'accPostesEsquina': accPostesEsquina,
'accAlturaPosteIn': accAlturaPosteIn,
'accLarguerosSup': accLarguerosSup,
'accGrapas': accGrapas,
'hMedidaInterior': hMedidaInterior,
'hBasePolines': hBasePolines,
'hBaseTablas': hBaseTablas,
'hBasePatinesInf': hBasePatinesInf,
'gHPolinIn': gHPolinIn,
'aHPolinIn': aHPolinIn,
'hLatPostes': hLatPostes,
'hLatTravesanos': hLatTravesanos,
'hLatDiagTipo': hLatDiagTipo,
'gHLatIn': gHLatIn,
'aHLatIn': aHLatIn,
'hCabPostes': hCabPostes,
'hCabTravesanos': hCabTravesanos,
'hCabDiagTipo': hCabDiagTipo,
'hConTapa': hConTapa,
'hTapaTablas': hTapaTablas,
'hTapaBarrotes': hTapaBarrotes,
});
final data = {
'folio': folioCtrl.text.trim(),
'fecha': DateFormat('yyyy-MM-dd')
.format(DateTime.now()),
'cliente_nombre': clienteCtrl.text.trim(),
'nombre_proyecto': proyectoCtrl.text.trim(),
'tipo_producto': tipoProducto,
'cantidad_lote': cantLote,
'largo_in': largoIn > 0 ? largoIn : 48.0,
'ancho_in': anchoIn > 0 ? anchoIn : 40.0,
'alto_in': altoIn > 0
? altoIn
: (esHuacalOCaja ? 36.0 : 5.5),
'total_pt': totalPieTablar,
'costo_materiales': costoMateriales,
'mano_obra': 0.0,
'transporte': flete,
'certificacion': certificado,
'utilidad_pct': margenPct,
'precio_propuesto': precioPropuesto,
'precio_sin_iva': precioUnitario,
'precio_100_499': precioUnitario * 0.96,
'precio_500_mas': precioUnitario * 0.92,
'iva': imp['iva'],
'total_con_iva': imp['total'],
'condiciones_pago': notasCtrl.text.trim().isEmpty
? '50% anticipo al confirmar pedido y 50% contra entrega.'
: notasCtrl.text.trim(),
'config_diseno': configJson,
};
int cotId;
if (esEdicion) {
cotId = await _guardarSeguro(
'cotizaciones',
data,
idActualizar: intVal(cotizacionEditar, 'id'),
);
await db.delete('cotizacion_items',
where: 'cotizacion_id = ?',
whereArgs: [cotId]);
} else {
cotId =
await _guardarSeguro('cotizaciones', data);
}
for (final it in itemsMateriales) {
await _guardarSeguro('cotizacion_items', {
'cotizacion_id': cotId,
'mp_codigo': txt(it, 'mp_codigo'),
'mp_nombre': txt(it, 'mp_nombre'),
'detalle_corte': txt(it, 'detalle_corte'),
'cantidad': numVal(it, 'cantidad'),
'pt_total': numVal(it, 'pie_tablar'),
'pt_merma': numVal(it, 'pt_merma'),
'largo_madre_in': numVal(it, 'largo_madre_in'),
'costo_unitario': numVal(it, 'costo_unitario'),
'subtotal': numVal(it, 'subtotal'),
});
}
try {
await NubeSync.sincronizarAhora();
} catch (_) {}
if (sheetCtx.mounted) Navigator.pop(sheetCtx);
await _cargarCotizaciones();
if (mounted) {
ScaffoldMessenger.of(context).showSnackBar(
const SnackBar(
content: Text(
'Cotización guardada correctamente'),
backgroundColor: AppTheme.verdeBosque,
),
);
}
} catch (e) {
if (ctx.mounted) {
ScaffoldMessenger.of(ctx).showSnackBar(
SnackBar(
content: Text('Error al guardar: $e'),
backgroundColor: Colors.red,
),
);
}
}
},
),
),
),
],
),
);
},
);
},
);
}
Widget _capaBox({required String titulo, required Widget child}) {
return Container(
padding: const EdgeInsets.all(10),
decoration: BoxDecoration(
color: const Color(0xFFF8FAFC),
borderRadius: BorderRadius.circular(10),
border: Border.all(color: Colors.grey.shade300),
),
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Text(
titulo,
style: const TextStyle(
fontWeight: FontWeight.bold,
fontSize: 12.5,
color: AppTheme.verdeBosque,
),
),
const SizedBox(height: 6),
child,
],
),
);
}
Widget _selectorSentido({
required bool alLargo,
required void Function(bool) onChanged,
}) {
return SegmentedButton(
segments: const [
ButtonSegment(
value: true,
label: Text('Al Largo', style: TextStyle(fontSize: 11))),
ButtonSegment(
value: false,
label: Text('Al Ancho', style: TextStyle(fontSize: 11))),
],
selected: {alLargo},
onSelectionChanged: (s) => onChanged(s.first),
);
}
Widget _contadorMini(
String titulo, int valor, void Function(int) alCambiar) {
return Container(
padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
decoration: BoxDecoration(
color: Colors.white,
borderRadius: BorderRadius.circular(8),
border: Border.all(color: Colors.grey.shade300),
),
child: Row(
mainAxisSize: MainAxisSize.min,
children: [
Text('$titulo: ',
style:
const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
InkWell(
onTap: () => alCambiar(valor - 1),
child: const Padding(
padding: EdgeInsets.symmetric(horizontal: 4),
child: Icon(Icons.remove_circle_outline, size: 17),
),
),
Text('$valor',
style:
const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
InkWell(
onTap: () => alCambiar(valor + 1),
child: const Padding(
padding: EdgeInsets.symmetric(horizontal: 4),
child: Icon(Icons.add_circle_outline, size: 17),
),
),
],
),
);
}
Widget _seccionCard({
required String titulo,
required IconData icono,
required Widget child,
}) {
return Container(
padding: const EdgeInsets.all(14),
decoration: BoxDecoration(
color: Colors.white,
borderRadius: BorderRadius.circular(14),
border: Border.all(color: Colors.grey.shade200),
),
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Row(
children: [
Icon(icono, size: 19, color: AppTheme.verdeBosque),
const SizedBox(width: 8),
Expanded(
child: Text(
titulo,
style: const TextStyle(
fontWeight: FontWeight.bold,
fontSize: 15,
color: AppTheme.verdeBosque,
),
),
),
],
),
const Divider(height: 18),
child,
],
),
);
}
@override
Widget build(BuildContext context) {
return Scaffold(
appBar: AppBar(
title: const Text('Cotizador e Ingeniería'),
actions: [
IconButton(
icon: const Icon(Icons.refresh), onPressed: _cargarCotizaciones),
],
),
floatingActionButton: FloatingActionButton.extended(
onPressed: () => _abrirFormularioCotizacion(),
icon: const Icon(Icons.add),
label: const Text('Nueva Cotización'),
),
body: _cargando
? const Center(child: CircularProgressIndicator())
: _cotizaciones.isEmpty
? const Center(child: Text('Aún no hay cotizaciones registradas'))
: ListView.builder(
padding: const EdgeInsets.fromLTRB(12, 12, 12, 84),
itemCount: _cotizaciones.length,
itemBuilder: (ctx, i) {
final c = _cotizaciones[i];
final pUnit = numVal(c, 'precio_sin_iva');
final cantLote = numVal(c, 'cantidad_lote', def: 1);
final totConIva = numVal(c, 'total_con_iva',
def: (pUnit * cantLote) * 1.16);
final cliente = txt(c, 'cliente_nombre',
def: txt(c, 'cliente'));
return Card(
margin: const EdgeInsets.only(bottom: 12),
child: Padding(
padding: const EdgeInsets.all(14),
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Row(
children: [
Expanded(
child: Text(
'Folio #${txt(c, 'folio')} • ${txt(c, 'fecha')}',
style: const TextStyle(
fontSize: 12, color: Colors.grey),
),
),
IconButton(
icon: const Icon(Icons.edit, size: 20),
onPressed: () => _abrirFormularioCotizacion(
cotizacionEditar: c),
),
IconButton(
icon: const Icon(Icons.delete_outline,
size: 20, color: Colors.red),
onPressed: () =>
_eliminarCotizacion(intVal(c, 'id')),
),
],
),
Text(cliente,
style: const TextStyle(
fontSize: 16, fontWeight: FontWeight.bold)),
Text(
'${txt(c, 'nombre_proyecto')} (${numVal(c, 'largo_in')}" x ${numVal(c, 'ancho_in')}" x ${numVal(c, 'alto_in')}") • ${cantLote.toStringAsFixed(0)} pzas',
style: TextStyle(color: Colors.grey.shade700),
),
const Divider(height: 18),
Text(
'Precio Unitario: ${_pesos(pUnit)} s/IVA  |  Total c/IVA: ${_pesos(totConIva)}',
style: const TextStyle(
fontSize: 14,
fontWeight: FontWeight.bold,
color: Colors.green)),
const SizedBox(height: 10),
Wrap(
spacing: 8,
runSpacing: 6,
children: [
OutlinedButton.icon(
icon: const Icon(Icons.picture_as_pdf,
size: 17),
label: const Text('PDF Cliente'),
onPressed: () => _capturarYExportarPdf(c),
),
OutlinedButton.icon(
icon: const Icon(Icons.analytics_outlined,
size: 17),
label: const Text('Hoja Costos'),
onPressed: () => _capturarYExportarPdf(c,
esInterna: true),
),
OutlinedButton.icon(
icon: const Icon(Icons.share, size: 17),
label: const Text('Compartir'),
onPressed: () => _capturarYExportarPdf(c,
compartir: true),
),
ElevatedButton.icon(
icon: const Icon(Icons.precision_manufacturing,
size: 17),
label: const Text('A Producción'),
onPressed: () => _convertirAOrdenDeTrabajo(c),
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
