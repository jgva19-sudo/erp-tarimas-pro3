import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
    if (aCm) return (pulg * 2.54).toStringAsFixed(1);
    return pulg.toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '');
  }

  double _caraAltaPolin(Map<String, dynamic>? mp) {
    if (mp == null) return 4.0;
    final g = numVal(mp, 'grueso_in');
    final a = numVal(mp, 'ancho_in');
    final maxLado = a > g ? a : g;
    return maxLado > 0 ? maxLado : 4.0;
  }

  double _caraAngostaPolin(Map<String, dynamic>? mp) {
    if (mp == null) return 3.5;
    final g = numVal(mp, 'grueso_in');
    final a = numVal(mp, 'ancho_in');
    if (g <= 0 && a <= 0) return 3.5;
    if (g <= 0) return a;
    if (a <= 0) return g;
    return a < g ? a : g;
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
        cotizacion_folio TEXT,
        mp_codigo TEXT,
        mp_nombre TEXT,
        detalle_corte TEXT,
        cantidad REAL DEFAULT 1,
        pt_total REAL DEFAULT 0,
        pt_merma REAL DEFAULT 0,
        largo_madre_in REAL DEFAULT 96,
        costo_unitario REAL DEFAULT 0,
        subtotal REAL DEFAULT 0,
        es_auto INTEGER DEFAULT 1
      )
    ''');
    for (final sql in [
      'ALTER TABLE cotizaciones ADD COLUMN cantidad_lote REAL DEFAULT 1',
      'ALTER TABLE cotizaciones ADD COLUMN mano_obra REAL DEFAULT 0',
      'ALTER TABLE cotizaciones ADD COLUMN costo_materiales REAL DEFAULT 0',
      'ALTER TABLE cotizaciones ADD COLUMN total_pt REAL DEFAULT 0',
      'ALTER TABLE cotizaciones ADD COLUMN config_diseno TEXT',
      'ALTER TABLE cotizacion_items ADD COLUMN cotizacion_folio TEXT',
      'ALTER TABLE cotizacion_items ADD COLUMN pt_merma REAL DEFAULT 0',
      'ALTER TABLE cotizacion_items ADD COLUMN largo_madre_in REAL DEFAULT 96',
      'ALTER TABLE cotizacion_items ADD COLUMN es_auto INTEGER DEFAULT 1',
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
    if (cat == 'madera' || cat == 'tablero') return 'PT';
    final cod = (mp['codigo']?.toString() ?? '').toUpperCase();
    if (cod.startsWith('TA') ||
        cod.startsWith('PO') ||
        cod.startsWith('BA') ||
        cod.startsWith('TR')) {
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
    final folio = txt(cot, 'folio');
    try {
      var rows = await db.query('cotizacion_items',
          where: 'cotizacion_id = ?', whereArgs: [cotId]);
      if (rows.isEmpty && folio.isNotEmpty) {
        rows = await db.query('cotizacion_items',
            where: 'cotizacion_folio = ?', whereArgs: [folio]);
      }
      if (rows.isNotEmpty) {
        return rows.map((e) => Map<String, dynamic>.from(e)).toList();
      }
    } catch (_) {}
    return [];
  }

  String _prefijoNomenclaturaModelo(String tipoProducto) {
    final t = tipoProducto.toUpperCase();
    if (t.contains('TACON') || t.contains('TACÓN')) return 'TT';
    if (t.contains('SAQUE') || t.contains('4')) return 'TBR';
    if (t.contains('BARROTE') || t == 'TARIMA') return 'TBL';
    if (t.contains('HUACAL')) return 'THUA';
    if (t.contains('CAJA')) return 'CA';
    return 'ES';
  }

  Future<String> _generarCodigoModeloNomenclatura(String tipoProducto) async {
    final db = await DBHelper.database;
    final prefijo = _prefijoNomenclaturaModelo(tipoProducto);
    final res = await db.rawQuery(
      "SELECT codigo FROM modelos WHERE codigo LIKE '$prefijo-%'",
    );
    int maxNum = 1000000;
    for (final row in res) {
      final cod = txt(row, 'codigo').trim();
      final partes = cod.split('-');
      if (partes.length == 2) {
        final actual = int.tryParse(partes.last.trim()) ?? 0;
        if (actual > maxNum) maxNum = actual;
      }
    }
return '$prefijo-${maxNum + 1}';
}
    Future<void> _darDeAltaModeloDesdeCotizacion(Map<String, dynamic> c) async {
    final tipo = txt(c, 'tipo_producto', def: 'TARIMA');
    final clienteNombre = txt(c, 'cliente_nombre', def: txt(c, 'cliente'));
    final codigoSugerido = await _generarCodigoModeloNomenclatura(tipo);
    if (!mounted) return;
    final codigoCtrl = TextEditingController(text: codigoSugerido);
    final nombreCtrl = TextEditingController(
      text: txt(c, 'nombre_proyecto',
          def: '$tipo ${numVal(c, 'largo_in')}x${numVal(c, 'ancho_in')}'),
    );
    final precioCtrl = TextEditingController(
      text: numVal(c, 'precio_sin_iva').toStringAsFixed(2),
    );
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Alta de Modelo en Catálogo Oficial'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Tipo: $tipo | Cliente: $clienteNombre\nMedidas: ${numVal(c, 'largo_in')}" × ${numVal(c, 'ancho_in')}" × ${numVal(c, 'alto_in')}"',
                style: const TextStyle(fontSize: 12.5, color: Colors.black87),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: codigoCtrl,
                decoration: const InputDecoration(
                  labelText: 'Código Nomenclatura (Ej. TT-1000001)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: nombreCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nombre Oficial del Modelo',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: precioCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Precio Unitario s/IVA (\$)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.verdeBosque,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.check),
            label: const Text('Registrar Modelo'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;
    try {
      final db = await DBHelper.database;
      for (final sql in [
        'ALTER TABLE modelos ADD COLUMN alto_in REAL DEFAULT 0',
        'ALTER TABLE modelos ADD COLUMN stock_terminado REAL DEFAULT 0',
      ]) {
        try {
          await db.execute(sql);
        } catch (_) {}
      }
      String codigoFinal = codigoCtrl.text.trim().toUpperCase();
      final dup = await db.query('modelos',
          where: 'codigo = ?', whereArgs: [codigoFinal], limit: 1);
      if (dup.isNotEmpty) {
        codigoFinal = await _generarCodigoModeloNomenclatura(tipo);
      }
      final items = await _obtenerItemsCotizacion(c);
      final precioFinal =
          double.tryParse(precioCtrl.text) ?? numVal(c, 'precio_sin_iva');
      final modeloId = await _guardarSeguro('modelos', {
        'codigo': codigoFinal,
        'nombre': nombreCtrl.text.trim().isEmpty
            ? codigoFinal
            : nombreCtrl.text.trim(),
        'tipo': tipo,
        'largo_in': numVal(c, 'largo_in'),
        'ancho_in': numVal(c, 'ancho_in'),
        'alto_in': numVal(c, 'alto_in'),
        'costo_total': numVal(c, 'costo_materiales'),
        'precio_sugerido': precioFinal,
        'stock_terminado': 0.0,
      });
      final materias = await db.query('materia_prima');
      for (final it in items) {
        final codMp = txt(it, 'mp_codigo').toUpperCase();
        if (codMp == 'FLETE' || codMp == 'NIMF-15') continue;
        final mpMatch = materias
            .where((m) => txt(m, 'codigo').toUpperCase() == codMp)
            .toList();
        final mpId = mpMatch.isNotEmpty ? intVal(mpMatch.first, 'id') : 0;
        await _guardarSeguro('modelo_items', {
          'modelo_id': modeloId,
          'materia_prima_id': mpId,
          'descripcion_pieza':
              '${txt(it, 'mp_codigo')} - ${txt(it, 'mp_nombre')}',
          'cantidad': numVal(it, 'cantidad'),
          'detalle_corte': txt(it, 'detalle_corte'),
          'subtotal': numVal(it, 'subtotal'),
        });
      }
      await NubeSync.sincronizarAhora();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'Modelo $codigoFinal dado de alta en Catálogo Oficial de Modelos.'),
            backgroundColor: AppTheme.verdeBosque,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al dar de alta modelo: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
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
    await Future.delayed(const Duration(milliseconds: 160));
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
    Map<String, dynamic> cotizacionInput, {
    bool compartir = false,
    bool esInterna = false,
  }) async {
    if (_accionEnCurso) return;
    setState(() => _accionEnCurso = true);
    try {
      final db = await DBHelper.database;
      final cotId = intVal(cotizacionInput, 'id');
      Map<String, dynamic> cotizacion = cotizacionInput;
      if (cotId > 0) {
        final frescas = await db.query('cotizaciones',
            where: 'id = ?', whereArgs: [cotId], limit: 1);
        if (frescas.isNotEmpty) {
          cotizacion = Map<String, dynamic>.from(frescas.first);
        }
      }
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
      final fleteGuardado = numVal(cotizacion, 'transporte');
      final certGuardado = numVal(cotizacion, 'certificacion');
      if (fleteGuardado > 0 &&
          !items.any((it) => txt(it, 'mp_codigo').toUpperCase() == 'FLETE')) {
        items.add({
          'mp_codigo': 'FLETE',
          'mp_nombre': 'Flete y Logística de Entrega (x pza)',
          'detalle_corte': '[BASE_PALET] Servicio de transporte',
          'cantidad': 1.0,
          'pt_total': 0.0,
          'costo_unitario': fleteGuardado,
          'subtotal': fleteGuardado,
        });
      }
      if (certGuardado > 0 &&
          !items.any((it) => txt(it, 'mp_codigo').toUpperCase() == 'NIMF-15')) {
        items.add({
          'mp_codigo': 'NIMF-15',
          'mp_nombre': 'Tratamiento Térmico HT / Certificado NIMF-15',
          'detalle_corte': '[BASE_PALET] Horno HT + Sello IPPC',
          'cantidad': 1.0,
          'pt_total': 0.0,
          'costo_unitario': certGuardado,
          'subtotal': certGuardado,
        });
      }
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
final hTipoBase = txt(cfg, 'hTipoBase', def: 'BARROTE');
final hLatPost = intVal(cfg, 'hLatPostes', def: 3);
final hLatTrav = intVal(cfg, 'hLatTravesanos', def: 3);
final hLatDiag = txt(cfg, 'hLatDiagTipo', def: 'En V (2 por lado)');
final hLatDiagCl = txt(cfg, 'hLatDiagClaro', def: 'Todos los claros');
final hCabPost = intVal(cfg, 'hCabPostes', def: 2);
final hCabTrav = intVal(cfg, 'hCabTravesanos', def: 3);
final hCabDiag = txt(cfg, 'hCabDiagTipo', def: '1 Diagonal (/)');
final hTapaTab = intVal(cfg, 'hTapaTablas', def: 5);
final hTapaBar = intVal(cfg, 'hTapaBarrotes', def: 2);
final hTapaBarLargo = cfg['hTapaBarAlLargo'] == true;
final hConTap = cfg['hConTapa'] != false;
final corteTac1 = numVal(cfg, 'hTacIn', def: 4.0);
final corteTac2 = numVal(cfg, 'hTac2In', def: 8.0);
final altoPol1 = numVal(cfg, 'altoPolin1In', def: 4.0);
final altoPol2 = numVal(cfg, 'altoPolin2In', def: altoPol1);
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
gTacIn: corteTac1,
aTacIn: numVal(cfg, 'aTacIn', def: 3.5),
hTacIn: altoPol1,
dosTiposTacon: cfg['dosTiposTacon'] == true,
taconesLargosEnLaterales: cfg['taconesLargosEnLaterales'] != false,
gTac2In: corteTac2,
aTac2In: numVal(cfg, 'aTac2In', def: 3.5),
hTac2In: altoPol2,
tablasEnlaceSup: intVal(cfg, 'tablasEnlaceSup', def: 3),
tablasEnlaceInf: intVal(cfg, 'tablasEnlaceInf', def: 0),
enlaceAlLargo: cfg['enlaceAlLargo'] != false,
enlaceInfAlLargo: cfg['enlaceInfAlLargo'] != false,
gAmarreIn: numVal(cfg, 'gAmarreIn', def: 0.75),
aAmarreIn: numVal(cfg, 'aAmarreIn', def: 3.5),
conSaques: tipo.toUpperCase().contains('SAQUE'),
voladoAlaIn: numVal(cfg, 'voladoAlaIn', def: 0.0),
hMedidaInterior: hMedInt,
hTipoBase: hTipoBase,
hLatPostes: hLatPost,
hLatTravesanos: hLatTrav,
hLatDiagTipo: hLatDiag,
hLatDiagClaro: hLatDiagCl,
hCabPostes: hCabPost,
hCabTravesanos: hCabTrav,
hCabDiagTipo: hCabDiag,
hTapaTablas: hTapaTab,
hTapaBarrotes: hTapaBar,
hTapaBarAlLargo: hTapaBarLargo,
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
final subsACapturar = [];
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
hTipoBase: hTipoBase,
hLatPostes: hLatPost,
hLatTravesanos: hLatTrav,
hLatDiagTipo: hLatDiag,
hLatDiagClaro: hLatDiagCl,
hCabPostes: hCabPost,
hCabTravesanos: hCabTrav,
hCabDiagTipo: hCabDiag,
hTapaTablas: hTapaTab,
hTapaBarrotes: hTapaBar,
hTapaBarAlLargo: hTapaBarLargo,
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
Future _eliminarCotizacion(int id, String folio) async {
final ok = await showDialog(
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
where: 'cotizacion_id = ? OR cotizacion_folio = ?',
whereArgs: [id, folio]);
await db.delete('cotizaciones', where: 'id = ?', whereArgs: [id]);
await NubeSync.sincronizarAhora();
await _cargarCotizaciones();
}
int? _buscarIdPorPrefijo(
List<Map<String, dynamic>> lista, List prefijos) {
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
int? _buscarFijacionRecomendada(
List<Map<String, dynamic>> lista, double grosorTablaIn) {
final preferidos = grosorTablaIn >= 0.85
? ['2"', '2 1/2', '2.5', '2 ', '50mm']
: ['1 1/4', '1 1/2', '1.25', '1.5', '32mm', '38mm'];
for (final m in lista) {
final cod = txt(m, 'codigo').toUpperCase();
final nom = txt(m, 'nombre').toUpperCase();
if (cod.startsWith('CLA') ||
cod.startsWith('PI') ||
cod.startsWith('GRA')) {
for (final pat in preferidos) {
if (nom.contains(pat) || cod.contains(pat)) {
return intVal(m, 'id');
}
}
}
}
return _buscarIdPorPrefijo(lista, ['PI', 'CLA', 'GRA']);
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
boxShadow: [
BoxShadow(
color: Colors.black.withOpacity(0.03),
blurRadius: 6,
offset: const Offset(0, 2),
),
],
),
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Row(
children: [
Icon(icono, color: AppTheme.verdeBosque, size: 19),
const SizedBox(width: 8),
Expanded(
child: Text(
titulo,
style: const TextStyle(
fontWeight: FontWeight.bold,
fontSize: 13.5,
color: AppTheme.verdeBosque,
),
),
),
],
),
const Divider(height: 16),
child,
],
),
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
fontSize: 12,
fontWeight: FontWeight.bold,
color: Color(0xFF1E293B),
),
),
const SizedBox(height: 6),
child,
],
),
);
}
Widget _contadorMini(
String label, int valor, void Function(int) onChanged) {
return Container(
padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
decoration: BoxDecoration(
color: Colors.white,
borderRadius: BorderRadius.circular(8),
border: Border.all(color: Colors.grey.shade300),
),
child: Row(
mainAxisSize: MainAxisSize.min,
children: [
Text('$label: ',
style:
const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
InkWell(
onTap: () => onChanged(valor - 1),
child: const Padding(
padding: EdgeInsets.all(3),
child: Icon(Icons.remove_circle_outline,
size: 17, color: Colors.red),
),
),
Padding(
padding: const EdgeInsets.symmetric(horizontal: 4),
child: Text('$valor',
style: const TextStyle(
fontSize: 12, fontWeight: FontWeight.bold)),
),
InkWell(
onTap: () => onChanged(valor + 1),
child: const Padding(
padding: EdgeInsets.all(3),
child: Icon(Icons.add_circle_outline,
size: 17, color: AppTheme.verdeBosque),
),
),
],
),
);
}
Widget _selectorSentido({
required bool alLargo,
required void Function(bool) onChanged,
}) {
return SegmentedButton(
style: const ButtonStyle(
visualDensity: VisualDensity.compact,
tapTargetSize: MaterialTapTargetSize.shrinkWrap,
),
segments: const [
ButtonSegment(
value: false,
label: Text('Al Ancho', style: TextStyle(fontSize: 10.5))),
ButtonSegment(
value: true,
label: Text('Al Largo', style: TextStyle(fontSize: 10.5))),
],
selected: {alLargo},
onSelectionChanged: (s) => onChanged(s.first),
);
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

    Map<String, dynamic>? buscarMpPorId(int? id) {
      if (materiasPrimas.isEmpty) return null;
      if (id != null) {
        for (final m in materiasPrimas) {
          if (intVal(m, 'id') == id) return m;
        }
      }
      return materiasPrimas.first;
    }

    int? mpSupId = cfg['mpSupId'] != null
        ? intVal(cfg, 'mpSupId')
        : _buscarIdPorPrefijo(materiasPrimas, ['TA']);
    int? mpTacId = cfg['mpTacId'] != null
        ? intVal(cfg, 'mpTacId')
        : _buscarIdPorPrefijo(materiasPrimas, ['PO', 'BA']);
    int? mpAmarreId = cfg['mpAmarreId'] != null
        ? intVal(cfg, 'mpAmarreId')
        : _buscarIdPorPrefijo(materiasPrimas, ['TA']);
    int? mpAmarreInfId = cfg['mpAmarreInfId'] != null
        ? intVal(cfg, 'mpAmarreInfId')
        : mpAmarreId;
    int? mpInfId = cfg['mpInfId'] != null
        ? intVal(cfg, 'mpInfId')
        : _buscarIdPorPrefijo(materiasPrimas, ['TA']);
    int? mpPosteAccId = cfg['mpPosteAccId'] != null
        ? intVal(cfg, 'mpPosteAccId')
        : _buscarIdPorPrefijo(materiasPrimas, ['BA', 'PO']);
    int? mpMarcoAccId = cfg['mpMarcoAccId'] != null
        ? intVal(cfg, 'mpMarcoAccId')
        : _buscarIdPorPrefijo(materiasPrimas, ['BA', 'TA']);
    int? mpHTapaId = cfg['mpHTapaId'] != null
        ? intVal(cfg, 'mpHTapaId')
        : _buscarIdPorPrefijo(materiasPrimas, ['TA', 'TR']);
    int? mpHTapaBarId = cfg['mpHTapaBarId'] != null
        ? intVal(cfg, 'mpHTapaBarId')
        : _buscarIdPorPrefijo(materiasPrimas, ['BA', 'TA']);
    int? mpFijacionId = cfg['mpFijacionId'] != null
        ? intVal(cfg, 'mpFijacionId')
        : _buscarIdPorPrefijo(materiasPrimas, ['CLA', 'PI', 'GRA']);

    final cantClavosCtrl = TextEditingController(
      text: cfg['cantClavos'] != null
          ? numVal(cfg, 'cantClavos').toStringAsFixed(0)
          : '48',
    );

    int tablasSup = intVal(cfg, 'tablasSup', def: 7);
    bool supAlLargo = cfg['supAlLargo'] == true;
    bool conTablasPunta = cfg['conTablasPunta'] == true;
    final aSupPuntaCtrl = TextEditingController(
        text: _formatearUnidad(numVal(cfg, 'aSupPuntaIn', def: 5.5), usarCm));

    int tablasInf = intVal(cfg, 'tablasInf', def: 3);
    bool infAlLargo = cfg['infAlLargo'] == true;

    int taconesLargo = intVal(cfg, 'taconesLargo', def: 3);
    int taconesAncho = intVal(cfg, 'taconesAncho', def: 3);
    bool barroteAlLargo = cfg['barroteAlLargo'] != false;
    final hTacCtrl = TextEditingController(
        text: _formatearUnidad(numVal(cfg, 'hTacIn', def: 4.0), usarCm));
    bool dosTiposTacon = cfg['dosTiposTacon'] == true;
    bool taconesLargosEnLaterales = cfg['taconesLargosEnLaterales'] != false;
    int? mpTac2Id = cfg['mpTac2Id'] != null
        ? intVal(cfg, 'mpTac2Id')
        : _buscarIdPorPrefijo(materiasPrimas, ['PO', 'BA']);
    final hTac2Ctrl = TextEditingController(
        text: _formatearUnidad(numVal(cfg, 'hTac2In', def: 8.0), usarCm));

    int tablasEnlaceSup = intVal(cfg, 'tablasEnlaceSup', def: 3);
    bool enlaceAlLargo = cfg['enlaceAlLargo'] != false;
    int tablasEnlaceInf = intVal(cfg, 'tablasEnlaceInf', def: 0);
    bool enlaceInfAlLargo = cfg['enlaceInfAlLargo'] != false;
    double voladoAlaIn = numVal(cfg, 'voladoAlaIn', def: 0.0);

    bool accPostesEsquina = cfg['accPostesEsquina'] == true;
    final accAlturaPosteCtrl = TextEditingController(
        text: _formatearUnidad(
            numVal(cfg, 'accAlturaPosteIn', def: 30.0), usarCm));
    bool accLarguerosSup = cfg['accLarguerosSup'] == true;
    int accCantLargueros = intVal(cfg, 'accCantLargueros', def: 2);
    int accCantTravesanos = intVal(cfg, 'accCantTravesanos', def: 2);
    bool accGrapas = cfg['accGrapas'] == true;

    bool hMedidaInterior = cfg['hMedidaInterior'] == true;
    String hTipoBase = txt(cfg, 'hTipoBase', def: 'BARROTE');

    int hLatPostes = intVal(cfg, 'hLatPostes', def: 3);
    int hLatTravesanos = intVal(cfg, 'hLatTravesanos', def: 3);
    int? mpHParedId = cfg['mpHParedId'] != null
        ? intVal(cfg, 'mpHParedId')
        : _buscarIdPorPrefijo(materiasPrimas, ['TA', 'TR']);
    int? mpHPosteId = cfg['mpHPosteId'] != null
        ? intVal(cfg, 'mpHPosteId')
        : _buscarIdPorPrefijo(materiasPrimas, ['BA', 'PO']);

    int hCabPostes = intVal(cfg, 'hCabPostes', def: 2);
    int hCabTravesanos = intVal(cfg, 'hCabTravesanos', def: 3);
    int? mpHCabParedId = cfg['mpHCabParedId'] != null
        ? intVal(cfg, 'mpHCabParedId')
        : mpHParedId;
    int? mpHCabPosteId = cfg['mpHCabPosteId'] != null
        ? intVal(cfg, 'mpHCabPosteId')
        : mpHPosteId;

    bool hConTapa = cfg['hConTapa'] != false;
    int hTapaTablas = intVal(cfg, 'hTapaTablas', def: 5);
    int hTapaBarrotes = intVal(cfg, 'hTapaBarrotes', def: 2);
    bool hTapaBarAlLargo = cfg['hTapaBarAlLargo'] == true;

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
      itemsMateriales = cargados
          .where((e) {
            final cod = txt(e, 'mp_codigo').toUpperCase();
            return cod != 'FLETE' && cod != 'NIMF-15';
          })
          .map((e) {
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
              'es_auto': (e['es_auto'] ?? 1) == 1,
            };
          })
          .toList();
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
aSupPuntaCtrl,
hTacCtrl,
hTac2Ctrl,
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
final aSupPuntaIn = _leerEnPulgadas(aSupPuntaCtrl.text, usarCm);
final hTacIn = _leerEnPulgadas(hTacCtrl.text, usarCm);
final hTac2In = _leerEnPulgadas(hTac2Ctrl.text, usarCm);
final mpSupObj = buscarMpPorId(mpSupId);
final gSupIn = (mpSupObj != null && numVal(mpSupObj, 'grueso_in') > 0)
? numVal(mpSupObj, 'grueso_in')
: 0.75;
final aSupIn = (mpSupObj != null && numVal(mpSupObj, 'ancho_in') > 0)
? numVal(mpSupObj, 'ancho_in')
: 3.5;
final mpTacObj = buscarMpPorId(mpTacId);
final altoPolin1In = _caraAltaPolin(mpTacObj);
final anchoPolin1In = _caraAngostaPolin(mpTacObj);
final mpTac2Obj = buscarMpPorId(mpTac2Id);
final altoPolin2In = _caraAltaPolin(mpTac2Obj);
final anchoPolin2In = _caraAngostaPolin(mpTac2Obj);
final mpParedObj = buscarMpPorId(mpHParedId);
final gParedIn =
(mpParedObj != null && numVal(mpParedObj, 'grueso_in') > 0)
? numVal(mpParedObj, 'grueso_in')
: 0.75;
final cantLote = (double.tryParse(cantidadLoteCtrl.text) ?? 1.0)
.clamp(1.0, 999999.0);
double totalPieTablar = 0.0;
double totalPtMerma = 0.0;
double costoMaterialesLista = 0.0;
for (final it in itemsMateriales) {
totalPieTablar += numVal(it, 'pie_tablar');
totalPtMerma += numVal(it, 'pt_merma');
costoMaterialesLista += numVal(it, 'subtotal');
}
final flete = double.tryParse(fleteCtrl.text) ?? 0.0;
final certificado = double.tryParse(certificadoCtrl.text) ?? 0.0;
final costoTotal = costoMaterialesLista + flete + certificado;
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
final tipoUp = tipoProducto.toUpperCase();
final bool esHuacalOCaja =
tipoUp == 'HUACAL' || tipoUp == 'CAJA' || tipoUp == 'ESPECIAL';
final bool usaSubensambles = esHuacalOCaja || accPostesEsquina;
final String tabActiva =
usaSubensambles ? subensambleSel : 'BASE_PALET';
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
'es_auto': false,
});
rolPiezaCtrl.clear();
});
}
void ejecutarExplosionLista() {
if (materiasPrimas.isEmpty) return;
final L = largoIn > 0 ? largoIn : 48.0;
final A = anchoIn > 0 ? anchoIn : 40.0;
final H = altoIn > 0 ? altoIn : 36.0;
final lBase =
(esHuacalOCaja && hMedidaInterior) ? (L + 3.5) : L;
final aBase =
(esHuacalOCaja && hMedidaInterior) ? (A + 3.5) : A;
final hExt =
(esHuacalOCaja && hMedidaInterior) ? (H + 5.0) : H;
final mpSup = buscarMpPorId(mpSupId)!;
final mpTac = buscarMpPorId(mpTacId)!;
final mpTac2 = buscarMpPorId(mpTac2Id)!;
final mpAm = buscarMpPorId(mpAmarreId)!;
final mpAmInf = buscarMpPorId(mpAmarreInfId)!;
final mpInf = buscarMpPorId(mpInfId)!;
final mpPosteAcc = buscarMpPorId(mpPosteAccId)!;
final mpMarcoAcc = buscarMpPorId(mpMarcoAccId)!;
final mpPared = buscarMpPorId(mpHParedId)!;
final mpPoste = buscarMpPorId(mpHPosteId)!;
final mpCabPared = buscarMpPorId(mpHCabParedId)!;
final mpCabPoste = buscarMpPorId(mpHCabPosteId)!;
final mpTapa = buscarMpPorId(mpHTapaId)!;
final mpTapaBar = buscarMpPorId(mpHTapaBarId)!;
final maxGrosorTabla = esHuacalOCaja
? (gSupIn > gParedIn ? gSupIn : gParedIn)
: gSupIn;
final idFijAuto = _buscarFijacionRecomendada(
materiasPrimas, maxGrosorTabla);
mpFijacionId ??= idFijAuto;
final mpFij = buscarMpPorId(mpFijacionId)!;
final manualesConservados = itemsMateriales
.where((it) => it['es_auto'] == false)
.toList();
final List<Map<String, dynamic>> generados = [];
void addAuto(
String sub,
Map<String, dynamic> mp,
String rol,
double lCorte,
double cant, {
double? anchoOverride,
}) {
if (cant <= 0) return;
final esMad = _obtenerUnidad(mp) == 'PT';
final cUnit = _obtenerCostoBaseMaterial(mp, esMad);
if (!esMad) {
generados.add({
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
'es_auto': true,
});
return;
}
final g =
numVal(mp, 'grueso_in') > 0 ? numVal(mp, 'grueso_in') : 0.75;
final a = anchoOverride ??
(numVal(mp, 'ancho_in') > 0 ? numVal(mp, 'ancho_in') : 3.5);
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
generados.add({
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
'es_auto': true,
});
}
final baseStr = esHuacalOCaja ? hTipoBase.toUpperCase() : tipoUp;
final baseEsTacon = baseStr.contains('TACON');
final esCaja = tipoUp == 'CAJA';
// 1. CAMA SUPERIOR / PISO
final lSup = supAlLargo ? lBase : aBase;
final double cantSupBase = esCaja
? ((supAlLargo ? aBase : lBase) / aSupIn).ceil().toDouble()
: tablasSup.toDouble();
if (!esCaja && conTablasPunta && cantSupBase >= 2) {
final aPunta = aSupPuntaIn > 0 ? aSupPuntaIn : 5.5;
addAuto('BASE_PALET', mpSup, 'Tabla punta cama superior', lSup,
2, anchoOverride: aPunta);
addAuto('BASE_PALET', mpSup, 'Tabla cama superior', lSup,
cantSupBase - 2);
} else {
addAuto(
'BASE_PALET', mpSup, 'Tabla cama superior', lSup, cantSupBase);
}
// 2. AMARRE SUPERIOR + TACONES (PARADOS SOBRE SU LADO ALTO, CORTE HORIZONTAL) + AMARRE INFERIOR
if (baseEsTacon) {
final lAmSup = enlaceAlLargo ? lBase : aBase;
if (tablasEnlaceSup > 0) {
addAuto(
'BASE_PALET',
mpAm,
'Amarre superior (${enlaceAlLargo ? 'Al Largo' : 'Al Ancho'})',
lAmSup,
tablasEnlaceSup.toDouble(),
);
}
final totalTac = taconesLargo * taconesAncho;
final largoCorteTac1 = hTacIn > 0 ? hTacIn : 4.0;
final largoCorteTac2 =
hTac2In > 0 ? hTac2In : largoCorteTac1;
if (dosTiposTacon) {
final cantTacLargos =
(taconesLargosEnLaterales ? taconesLargo : taconesAncho) *
2;
final cantTacRestantes =
(totalTac - cantTacLargos).clamp(0, totalTac);
final ubiTxt = taconesLargosEnLaterales
? 'laterales (Al Largo)'
: 'puntas (Al Ancho)';
if (cantTacLargos > 0) {
addAuto(
'BASE_PALET',
mpTac2,
'Tacón largo en $ubiTxt',
largoCorteTac2,
cantTacLargos.toDouble(),
);
}
if (cantTacRestantes > 0) {
addAuto(
'BASE_PALET',
mpTac,
'Tacón central / interior',
largoCorteTac1,
cantTacRestantes.toDouble(),
);
}
} else {
addAuto('BASE_PALET', mpTac, 'Tacón bloque', largoCorteTac1,
totalTac.toDouble());
}
final lAmInf = enlaceInfAlLargo ? lBase : aBase;
if (tablasEnlaceInf > 0) {
addAuto(
'BASE_PALET',
mpAmInf,
'Amarre inferior (${enlaceInfAlLargo ? 'Al Largo' : 'Al Ancho'})',
lAmInf,
tablasEnlaceInf.toDouble(),
);
}
} else {
final cantBar =
(barroteAlLargo ? taconesAncho : taconesLargo).toDouble();
final lBar = barroteAlLargo ? lBase : aBase;
addAuto(
'BASE_PALET',
mpTac,
baseStr.contains('SAQUE')
? 'Barrote c/saque GMA (${barroteAlLargo ? 'Al Largo' : 'Al Ancho'})'
: 'Barrote corrido (${barroteAlLargo ? 'Al Largo' : 'Al Ancho'})',
lBar,
cantBar,
);
}
// 3. CAMA INFERIOR
if (tablasInf > 0) {
final lInf = infAlLargo ? lBase : aBase;
addAuto(
'BASE_PALET',
mpInf,
'Tabla patín inferior (${infAlLargo ? 'Al Largo' : 'Al Ancho'})',
lInf,
tablasInf.toDouble(),
);
}
// 4. PAREDES HUACAL / CAJA O REFUERZOS DE CAJA
if (esHuacalOCaja) {
final altBaseReal = baseEsTacon ? (altoPolin1In + 2.25) : 5.0;
final hPosteLibre = (hExt - altBaseReal).clamp(10.0, 140.0);
addAuto('LATERALES', mpPoste, 'Poste vertical costado (×2)',
hPosteLibre, (hLatPostes * 2).toDouble());
addAuto('LATERALES', mpPared, 'Larguero costado (×2 lados)',
lBase, (hLatTravesanos * 2).toDouble());
final postesInterCab = (hCabPostes - 2).clamp(0, 4) * 2;
if (postesInterCab > 0) {
addAuto('FRENTES', mpCabPoste, 'Poste central cabecera (×2)',
hPosteLibre, postesInterCab.toDouble());
}
addAuto('FRENTES', mpCabPared, 'Travesaño cabecera (×2 frentes)',
aBase, (hCabTravesanos * 2).toDouble());
if (hConTapa) {
if (hTapaBarrotes > 0) {
final lBarTapa = hTapaBarAlLargo ? lBase : aBase;
addAuto('TAPA', mpTapaBar, 'Barrote amarre tapa', lBarTapa,
hTapaBarrotes.toDouble());
}
addAuto('TAPA', mpTapa, 'Tabla cubierta tapa', lBase,
hTapaTablas.toDouble());
}
} else if (accPostesEsquina) {
final hPoste = accAlturaPosteIn > 0 ? accAlturaPosteIn : 30.0;
addAuto('ACCESORIOS', mpPosteAcc,
'Poste esquinero interior caja', hPoste, 4);
if (accLarguerosSup) {
if (accCantLargueros > 0) {
addAuto(
'ACCESORIOS',
mpMarcoAcc,
'Larguero marco techo (Al Largo)',
lBase,
accCantLargueros.toDouble(),
);
}
if (accCantTravesanos > 0) {
addAuto(
'ACCESORIOS',
mpMarcoAcc,
'Travesaño marco techo (Al Ancho)',
aBase,
accCantTravesanos.toDouble(),
);
}
}
}
if (_obtenerUnidad(mpFij) != 'PT') {
final cantClavos =
double.tryParse(cantClavosCtrl.text.trim()) ?? 48.0;
if (cantClavos > 0) {
addAuto('BASE_PALET', mpFij, 'Fijación (Clavo / Pija)', 0,
cantClavos);
}
}
itemsMateriales
..clear()
..addAll(generados)
..addAll(manualesConservados);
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
final valSeguro = (value != null && idsValidos.contains(value))
? value
: intVal(materiasPrimas.first, 'id');
return DropdownButtonFormField(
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
return DropdownMenuItem(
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
final itemsFiltrados = (!usaSubensambles || tabActiva == 'TODOS')
? itemsMateriales
: itemsMateriales
.where((it) => it['subensamble'] == tabActiva)
.toList();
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
seccionCard(
titulo: '1. Datos del Cliente, Lote y Estructura',
icono: Icons.business,
child: Column(
children: [
Row(
children: [
Expanded(
child: TextField(
controller: folioCtrl,
decoration: const InputDecoration(
labelText: 'Folio', isDense: true),
),
),
const SizedBox(width: 8),
Expanded(
child: TextField(
controller: cantidadLoteCtrl,
keyboardType: TextInputType.number,
decoration: const InputDecoration(
labelText: 'Cant. Lote (pzas)',
isDense: true),
onChanged: () => setStateSheet(() {}),
),
),
],
),
const SizedBox(height: 10),
DropdownButtonFormField(
value: tipoProducto,
decoration: const InputDecoration(
labelText: 'Tipo de Estructura',
isDense: true),
items: const [
DropdownMenuItem(
value: 'TARIMA',
child: Text(
'Tarima de Barrote (2 Entradas)')),
DropdownMenuItem(
value: 'TARIMA BARROTE SAQUE',
child: Text(
'Tarima de Barrote c/Saque (4 Vías)')),
DropdownMenuItem(
value: 'TARIMA TACON',
child: Text(
'Tarima de Tacón / Bloque (4 Vías)')),
DropdownMenuItem(
value: 'HUACAL',
child:
Text('Huacal / Reja Industrial')),
DropdownMenuItem(
value: 'CAJA',
child:
Text('Caja Cerrada / Embalaje')),
DropdownMenuItem(
value: 'ESPECIAL',
child: Text('Diseño Especial')),
],
onChanged: (v) {
if (v != null) {
setStateSheet(() {
tipoProducto = v;
if ((v == 'HUACAL' || v == 'CAJA') &&
altoIn < 12) {
altoCtrl.text =
_formatearUnidad(36.0, usarCm);
}
});
}
},
),
const SizedBox(height: 10),
if (clientes.isNotEmpty)
DropdownButtonFormField(
decoration: const InputDecoration(
labelText:
'Cliente Registrado (Opcional)',
isDense: true),
items: clientes
.map((cl) => DropdownMenuItem(
value: txt(cl, 'nombre'),
child: Text(txt(cl, 'nombre'))))
.toList(),
onChanged: (val) {
if (val != null) {
setStateSheet(
() => clienteCtrl.text = val);
}
},
),
const SizedBox(height: 10),
TextField(
controller: clienteCtrl,
decoration: const InputDecoration(
labelText: 'Nombre del Cliente *',
isDense: true),
),
const SizedBox(height: 10),
TextField(
controller: proyectoCtrl,
decoration: const InputDecoration(
labelText:
'Nombre del Modelo / Proyecto *',
isDense: true),
),
],
),
),
const SizedBox(height: 14),
_seccionCard(
titulo: '2. Medidas, Visor 3D y Despiece',
icono: Icons.view_in_ar,
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Row(
mainAxisAlignment:
MainAxisAlignment.spaceBetween,
children: [
const Text('Unidad:',
style: TextStyle(
fontWeight: FontWeight.bold,
fontSize: 12)),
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
const SizedBox(height: 10),
Row(
children: [
Expanded(
child: TextField(
controller: largoCtrl,
decoration: InputDecoration(
labelText: 'Largo ($sufijoU)',
isDense: true),
onChanged: () => setStateSheet(() {}),
),
),
const SizedBox(width: 8),
Expanded(
child: TextField(
controller: anchoCtrl,
decoration: InputDecoration(
labelText: 'Ancho ($sufijoU)',
isDense: true),
onChanged: () => setStateSheet(() {}),
),
),
const SizedBox(width: 8),
Expanded(
child: TextField(
controller: altoCtrl,
decoration: InputDecoration(
labelText: 'Alto ($sufijoU)',
isDense: true),
onChanged: (_) => setStateSheet(() {}),
),
),
],
),
const SizedBox(height: 10),
SizedBox(
height: 205,
child: ClipRRect(
borderRadius: BorderRadius.circular(10),
child: Modelador3DTarima(
largoIn: largoIn,
anchoIn: anchoIn,
altoIn: altoIn,
tipoProducto: tipoProducto,
tablasSup: tablasSup,
supAlLargo: supAlLargo,
conTablasPunta: conTablasPunta,
aSupPuntaIn: aSupPuntaIn,
tablasInf: tablasInf,
infAlLargo: infAlLargo,
taconesLargo: taconesLargo,
taconesAncho: taconesAncho,
barroteAlLargo: barroteAlLargo,
gTacIn: hTacIn > 0 ? hTacIn : 4.0,
aTacIn: anchoPolin1In,
hTacIn: altoPolin1In,
dosTiposTacon: dosTiposTacon,
taconesLargosEnLaterales:
taconesLargosEnLaterales,
gTac2In: hTac2In > 0 ? hTac2In : 8.0,
aTac2In: anchoPolin2In,
hTac2In: altoPolin2In,
tablasEnlaceSup: tablasEnlaceSup,
tablasEnlaceInf: tablasEnlaceInf,
enlaceAlLargo: enlaceAlLargo,
enlaceInfAlLargo: enlaceInfAlLargo,
conSaques: tipoUp.contains('SAQUE'),
voladoAlaIn: voladoAlaIn,
accPostesEsquina: accPostesEsquina,
accAlturaPosteIn: accAlturaPosteIn,
accLarguerosSup: accLarguerosSup,
accGrapas: accGrapas,
hMedidaInterior: hMedidaInterior,
hTipoBase: hTipoBase,
hLatPostes: hLatPostes,
hLatTravesanos: hLatTravesanos,
hCabPostes: hCabPostes,
hCabTravesanos: hCabTravesanos,
hTapaTablas: hTapaTablas,
hTapaBarrotes: hTapaBarrotes,
hTapaBarAlLargo: hTapaBarAlLargo,
hConTapa: hConTapa,
itemsDespiece: itemsMateriales,
),
),
),
const SizedBox(height: 10),
_capaBox(
titulo: 'Ingeniería de Piezas y Estructura',
child: Column(
crossAxisAlignment:
CrossAxisAlignment.start,
children: [
// 1. CAMA SUPERIOR / PISO
dropdownMpCapa(
label: '1. Madera Cama Superior / Piso',
value: mpSupId,
onChanged: (id) =>
setStateSheet(() => mpSupId = id),
),
const SizedBox(height: 6),
Wrap(
spacing: 8,
runSpacing: 6,
crossAxisAlignment:
WrapCrossAlignment.center,
children: [
_contadorMini(
'Tablas Sup.',
tablasSup,
(n) => setStateSheet(() =>
tablasSup = n.clamp(2, 20))),
_selectorSentido(
alLargo: supAlLargo,
onChanged: (v) => setStateSheet(
() => supAlLargo = v),
),
],
),
const Divider(height: 14),
// 2. AMARRE SUPERIOR DE TACONES
if (tipoUp.contains('TACON') ||
(esHuacalOCaja &&
hTipoBase
.toUpperCase()
.contains('TACON'))) ...[
dropdownMpCapa(
label:
'2. Madera Amarre Superior Tacón',
value: mpAmarreId,
onChanged: (id) => setStateSheet(
() => mpAmarreId = id),
),
const SizedBox(height: 6),
Wrap(
spacing: 8,
runSpacing: 6,
crossAxisAlignment:
WrapCrossAlignment.center,
children: [
_contadorMini(
'Amarre Sup.',
tablasEnlaceSup,
(n) => setStateSheet(() =>
tablasEnlaceSup =
n.clamp(0, 8))),
_selectorSentido(
alLargo: enlaceAlLargo,
onChanged: (v) => setStateSheet(
() => enlaceAlLargo = v),
),
],
),
const Divider(height: 14),
],
// 3. TACONES / POLINES / BARROTES
dropdownMpCapa(
label: (tipoUp.contains('TACON') ||
(esHuacalOCaja &&
hTipoBase
.toUpperCase()
.contains('TACON')))
? '3. Madera Tacón (Alto polín: ${_formatearUnidad(altoPolin1In, usarCm)} $sufijoU)'
: '2. Madera Polín / Barrote',
value: mpTacId,
onChanged: (id) =>
setStateSheet(() => mpTacId = id),
),
const SizedBox(height: 6),
if (tipoUp.contains('TACON') ||
(esHuacalOCaja &&
hTipoBase
.toUpperCase()
.contains('TACON'))) ...[
Wrap(
spacing: 8,
runSpacing: 6,
crossAxisAlignment:
WrapCrossAlignment.center,
children: [
contadorMini(
'Tacones Largo',
taconesLargo,
(n) => setStateSheet(() =>
taconesLargo =
n.clamp(2, 6))),
contadorMini(
'Tacones Ancho',
taconesAncho,
(n) => setStateSheet(() =>
taconesAncho =
n.clamp(2, 5))),
],
),
const SizedBox(height: 6),
TextField(
controller: hTacCtrl,
decoration: InputDecoration(
labelText:
'Largo Corte Tacón (sujeta tablas) ($sufijoU)',
isDense: true,
),
onChanged: () =>
setStateSheet(() {}),
),
SwitchListTile(
dense: true,
contentPadding: EdgeInsets.zero,
title: const Text(
'Tacones laterales / orillas más largos',
style: TextStyle(fontSize: 12),
),
value: dosTiposTacon,
onChanged: (v) => setStateSheet(
() => dosTiposTacon = v),
),
if (dosTiposTacon) ...[
dropdownMpCapa(
label: 'Madera Tacón Lateral / Orilla',
value: mpTac2Id,
onChanged: (id) => setStateSheet(
() => mpTac2Id = id),
),
const SizedBox(height: 6),
Row(
children: [
Expanded(
child: TextField(
controller: hTac2Ctrl,
decoration: InputDecoration(
labelText:
'Largo Corte Tacón 2 ($sufijoU)',
isDense: true,
),
onChanged: () =>
setStateSheet(() {}),
),
),
const SizedBox(width: 8),
_selectorSentido(
alLargo:
taconesLargosEnLaterales,
onChanged: (v) => setStateSheet(
() =>
taconesLargosEnLaterales =
v),
),
],
),
],
const Divider(height: 14),
// 4. AMARRE INFERIOR DE TACONES
dropdownMpCapa(
label:
'4. Madera Amarre Inferior Tacón',
value: mpAmarreInfId,
onChanged: (id) => setStateSheet(
() => mpAmarreInfId = id),
),
const SizedBox(height: 6),
Wrap(
spacing: 8,
runSpacing: 6,
crossAxisAlignment:
WrapCrossAlignment.center,
children: [
_contadorMini(
'Amarre Inf.',
tablasEnlaceInf,
(n) => setStateSheet(() =>
tablasEnlaceInf =
n.clamp(0, 8))),
_selectorSentido(
alLargo: enlaceInfAlLargo,
onChanged: (v) => setStateSheet(
() => enlaceInfAlLargo = v),
),
],
),
] else ...[
Wrap(
spacing: 8,
runSpacing: 6,
crossAxisAlignment:
WrapCrossAlignment.center,
children: [
_contadorMini(
'Barrotes',
barroteAlLargo
? taconesAncho
: taconesLargo,
(n) => setStateSheet(() {
if (barroteAlLargo) {
taconesAncho = n.clamp(2, 6);
} else {
taconesLargo = n.clamp(2, 6);
}
}),
),
_selectorSentido(
alLargo: barroteAlLargo,
onChanged: (v) => setStateSheet(
() => barroteAlLargo = v),
),
],
),
],
const Divider(height: 14),
// 5. CAMA / PATÍN INFERIOR
dropdownMpCapa(
label: 'Madera Cama / Patín Inferior',
value: mpInfId,
onChanged: (id) =>
setStateSheet(() => mpInfId = id),
),
const SizedBox(height: 6),
Wrap(
spacing: 8,
runSpacing: 6,
crossAxisAlignment:
WrapCrossAlignment.center,
children: [
_contadorMini(
'Tablas Inf.',
tablasInf,
(n) => setStateSheet(() =>
tablasInf = n.clamp(0, 12))),
_selectorSentido(
alLargo: infAlLargo,
onChanged: (v) => setStateSheet(
() => infAlLargo = v),
),
],
),
// 6. REFUERZOS CAJA / HUACAL
if (esHuacalOCaja) ...[
const Divider(),
SwitchListTile(
dense: true,
contentPadding: EdgeInsets.zero,
title: const Text(
'Medidas capturadas son INTERIORES'),
value: hMedidaInterior,
onChanged: (v) => setStateSheet(
() => hMedidaInterior = v),
),
Row(
children: [
_contadorMini(
'Postes Lat.',
hLatPostes,
(n) => setStateSheet(() =>
hLatPostes =
n.clamp(2, 6))),
const SizedBox(width: 8),
contadorMini(
'Largueros Lat.',
hLatTravesanos,
(n) => setStateSheet(() =>
hLatTravesanos =
n.clamp(2, 10))),
],
),
SwitchListTile(
dense: true,
contentPadding: EdgeInsets.zero,
title: const Text(
'Incluir Tapa Superior'),
value: hConTapa,
onChanged: (v) =>
setStateSheet(() => hConTapa = v),
),
] else ...[
const Divider(),
SwitchListTile(
dense: true,
contentPadding: EdgeInsets.zero,
title: const Text(
'Refuerzos Caja (4 Postes Esquineros)'),
value: accPostesEsquina,
onChanged: (v) => setStateSheet(
() => accPostesEsquina = v),
),
if (accPostesEsquina) ...[
dropdownMpCapa(
label:
'Madera Postes Esquineros (4)',
value: mpPosteAccId,
onChanged: (id) => setStateSheet(
() => mpPosteAccId = id),
),
const SizedBox(height: 6),
TextField(
controller: accAlturaPosteCtrl,
decoration: InputDecoration(
labelText:
'Alto Poste Esquinero ($sufijoU)',
isDense: true),
onChanged: () =>
setStateSheet(() {}),
),
CheckboxListTile(
dense: true,
contentPadding: EdgeInsets.zero,
title: const Text(
'Incluir Marco de Techo Superior',
style: TextStyle(fontSize: 12)),
value: accLarguerosSup,
onChanged: (v) => setStateSheet(
() => accLarguerosSup =
v ?? false),
),
if (accLarguerosSup) ...[
dropdownMpCapa(
label:
'Madera Marco Techo (Largo y Ancho)',
value: mpMarcoAccId,
onChanged: (id) => setStateSheet(
() => mpMarcoAccId = id),
),
const SizedBox(height: 6),
Wrap(
spacing: 8,
runSpacing: 6,
children: [
_contadorMini(
'Al Largo',
accCantLargueros,
(n) => setStateSheet(() =>
accCantLargueros =
n.clamp(0, 6))),
_contadorMini(
'Al Ancho',
accCantTravesanos,
(n) => setStateSheet(() =>
accCantTravesanos =
n.clamp(0, 6))),
],
),
],
],
],
const SizedBox(height: 8),
Row(
children: [
Expanded(
flex: 3,
child: dropdownMpCapa(
label: 'Fijación (Clavo/Pija)',
value: mpFijacionId,
onChanged: (id) => setStateSheet(
() => mpFijacionId = id),
),
),
const SizedBox(width: 8),
Expanded(
child: TextField(
controller: cantClavosCtrl,
keyboardType:
TextInputType.number,
decoration: const InputDecoration(
labelText: 'Cant.',
isDense: true),
),
),
],
),
const SizedBox(height: 10),
SizedBox(
width: double.infinity,
child: ElevatedButton.icon(
style: ElevatedButton.styleFrom(
backgroundColor:
AppTheme.verdeBosque,
foregroundColor: Colors.white,
),
onPressed: () => setStateSheet(
ejecutarExplosionLista),
icon: const Icon(Icons.auto_fix_high),
label: const Text(
'Calcular Despiece Automático'),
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
titulo:
'3. Lista de Materia Prima (${itemsMateriales.length})',
icono: Icons.list_alt,
child: Column(
children: [
if (usaSubensambles) ...[
SingleChildScrollView(
scrollDirection: Axis.horizontal,
child: Row(
children: subensamblesConfig.map((s) {
final sel =
subensambleSel == s['id'];
return Padding(
padding:
const EdgeInsets.only(right: 6),
child: ChoiceChip(
label: Text(s['label'] as String,
style: const TextStyle(
fontSize: 11)),
selected: sel,
onSelected: () => setStateSheet(
() => subensambleSel =
s['id'] as String),
),
);
}).toList(),
),
),
const SizedBox(height: 8),
],
dropdownMpCapa(
label: 'Agregar Material Manual',
value: mpSeleccionadaId,
onChanged: (id) => setStateSheet(
() => mpSeleccionadaId = id),
),
const SizedBox(height: 8),
Row(
children: [
Expanded(
child: TextField(
controller: grosorMatCtrl,
decoration: InputDecoration(
labelText: 'Grosor ($sufijoU)',
isDense: true),
onChanged: () => setStateSheet(() {}),
),
),
const SizedBox(width: 6),
Expanded(
child: TextField(
controller: anchoMatCtrl,
decoration: InputDecoration(
labelText: 'Ancho ($sufijoU)',
isDense: true),
onChanged: () => setStateSheet(() {}),
),
),
const SizedBox(width: 6),
Expanded(
child: TextField(
controller: largoMatCtrl,
decoration: InputDecoration(
labelText: 'Largo ($sufijoU)',
isDense: true),
onChanged: () => setStateSheet(() {}),
),
),
const SizedBox(width: 6),
Expanded(
child: TextField(
controller: cantMatCtrl,
decoration: const InputDecoration(
labelText: 'Cant.', isDense: true),
onChanged: () => setStateSheet(() {}),
),
),
],
),
const SizedBox(height: 8),
SizedBox(
width: double.infinity,
child: OutlinedButton.icon(
onPressed: agregarMaterialALista,
icon: const Icon(Icons.add),
label: const Text('Añadir Pieza a Lista'),
),
),
const SizedBox(height: 8),
...itemsFiltrados.map((it) {
final idxReal = itemsMateriales.indexOf(it);
return ListTile(
dense: true,
contentPadding: EdgeInsets.zero,
title: Text('${txt(it, 'mp_codigo')} - ${txt(it, 'mp_nombre')}',
style: const TextStyle(
fontWeight: FontWeight.bold,
fontSize: 12),
),
subtitle: Text('${txt(it, 'detalle_corte')} | Cant: ${numVal(it, 'cantidad')} | PT: ${numVal(it, 'pie_tablar').toStringAsFixed(2)} | ${_pesos(numVal(it, 'subtotal'))}',
style: const TextStyle(fontSize: 11),
),
trailing: IconButton(
icon: const Icon(Icons.delete_outline,
color: Colors.red, size: 18),
onPressed: () => setStateSheet(() =>
itemsMateriales.removeAt(idxReal)),
),
);
}),
],
),
),
const SizedBox(height: 14),
seccionCard(
titulo: '4. Transporte, Certificación y Margen',
icono: Icons.monetization_on,
child: Column(
children: [
Row(
children: [
Expanded(
child: TextField(
controller: fleteCtrl,
keyboardType: TextInputType.number,
decoration: const InputDecoration(
labelText: 'Transporte / pza ($)',
isDense: true),
onChanged: () => setStateSheet(() {}),
),
),
const SizedBox(width: 8),
Expanded(
child: TextField(
controller: certificadoCtrl,
keyboardType: TextInputType.number,
decoration: const InputDecoration(
labelText:
'Certificación HT / pza ($)',
isDense: true),
onChanged: () => setStateSheet(() {}),
),
),
],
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
isDense: true),
onChanged: (_) => setStateSheet(() {}),
),
),
const SizedBox(width: 8),
Expanded(
child: TextField(
controller: precioElegidoCtrl,
keyboardType: TextInputType.number,
decoration: InputDecoration(
labelText:
'Precio Final (${pesos(precioPropuesto)})',
isDense: true),
onChanged: () => setStateSheet(() {}),
),
),
],
),
const SizedBox(height: 10),
TextField(
controller: notasCtrl,
decoration: const InputDecoration(
labelText: 'Condiciones de Pago / Notas',
isDense: true),
),
const SizedBox(height: 12),
Container(
padding: const EdgeInsets.all(10),
decoration: BoxDecoration(
color: AppTheme.verdeMentaSuave,
borderRadius: BorderRadius.circular(10),
),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Text(
                                        'PT Totales: ${totalPieTablar.toStringAsFixed(2)} PT (Merma: ${totalPtMerma.toStringAsFixed(2)} PT)',
                                      ),
                                      Text(
                                        'Costo Total / Pieza: ${_pesos(costoTotal)}',
                                      ),
                                      Text(
                                        'Precio Venta Unitario s/IVA: ${_pesos(precioUnitario)}',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14,
                                            color: AppTheme.verdeBosque),
                                      ),
                                      Text(
                                        'Total Lote (${cantLote.toStringAsFixed(0)} pzas c/IVA): ${_pesos(totalLoteConIva)}',
                                      ),
                                    ],
                                  ),
 ),
],
),
),
],
),
),
),
Padding(
padding: const EdgeInsets.all(14),
child: SizedBox(
width: double.infinity,
height: 48,
child: ElevatedButton.icon(
style: ElevatedButton.styleFrom(
backgroundColor: AppTheme.verdeBosque,
foregroundColor: Colors.white,
),
onPressed: () async {
final folioVal = folioCtrl.text.trim();
final clienteVal = clienteCtrl.text.trim().isEmpty
? 'Cliente General'
: clienteCtrl.text.trim();
final proyectoVal = proyectoCtrl.text.trim().isEmpty
? '$tipoProducto largoIn.toStringAsFixed(0)x{anchoIn.toStringAsFixed(0)}'
: proyectoCtrl.text.trim();
final configJson = jsonEncode({
'usarCm': usarCm,
'mpSupId': mpSupId,
'mpTacId': mpTacId,
'mpTac2Id': mpTac2Id,
'mpAmarreId': mpAmarreId,
'mpAmarreInfId': mpAmarreInfId,
'mpInfId': mpInfId,
'mpPosteAccId': mpPosteAccId,
'mpMarcoAccId': mpMarcoAccId,
'mpFijacionId': mpFijacionId,
'cantClavos':
double.tryParse(cantClavosCtrl.text) ?? 48.0,
'tablasSup': tablasSup,
'supAlLargo': supAlLargo,
'tablasInf': tablasInf,
'infAlLargo': infAlLargo,
'taconesLargo': taconesLargo,
'taconesAncho': taconesAncho,
'barroteAlLargo': barroteAlLargo,
'hTacIn': hTacIn,
'altoPolin1In': altoPolin1In,
'dosTiposTacon': dosTiposTacon,
'taconesLargosEnLaterales':
taconesLargosEnLaterales,
'hTac2In': hTac2In,
'altoPolin2In': altoPolin2In,
'tablasEnlaceSup': tablasEnlaceSup,
'enlaceAlLargo': enlaceAlLargo,
'tablasEnlaceInf': tablasEnlaceInf,
'enlaceInfAlLargo': enlaceInfAlLargo,
'accPostesEsquina': accPostesEsquina,
'accAlturaPosteIn': accAlturaPosteIn,
'accLarguerosSup': accLarguerosSup,
'accCantLargueros': accCantLargueros,
'accCantTravesanos': accCantTravesanos,
'hMedidaInterior': hMedidaInterior,
'hTipoBase': hTipoBase,
'hLatPostes': hLatPostes,
'hLatTravesanos': hLatTravesanos,
'hConTapa': hConTapa,
});
final datosCot = {
'folio': folioVal,
'fecha':
DateFormat('yyyy-MM-dd').format(DateTime.now()),
'cliente_nombre': clienteVal,
'nombre_proyecto': proyectoVal,
'tipo_producto': tipoProducto,
'cantidad_lote': cantLote,
'largo_in': largoIn,
'ancho_in': anchoIn,
'alto_in': altoIn,
'total_pt': totalPieTablar,
'costo_materiales': costoTotal,
'transporte': flete,
'certificacion': certificado,
'utilidad_pct': margenPct,
'precio_propuesto': precioPropuesto,
'precio_sin_iva': precioUnitario,
'iva': subtotalLote * 0.16,
'total_con_iva': totalLoteConIva,
'condiciones_pago': notasCtrl.text.trim(),
'config_diseno': configJson,
};
final idGuardado = await _guardarSeguro(
'cotizaciones',
datosCot,
idActualizar: esEdicion
? intVal(cotizacionEditar, 'id')
: null,
);
await db.delete('cotizacion_items',
where:
'cotizacion_id = ? OR cotizacion_folio = ?',
whereArgs: [idGuardado, folioVal]);
for (final it in itemsMateriales) {
await _guardarSeguro('cotizacion_items', {
'cotizacion_id': idGuardado,
'cotizacion_folio': folioVal,
'mp_codigo': txt(it, 'mp_codigo'),
'mp_nombre': txt(it, 'mp_nombre'),
'detalle_corte': txt(it, 'detalle_corte'),
'cantidad': numVal(it, 'cantidad'),
'pt_total': numVal(it, 'pie_tablar'),
'pt_merma': numVal(it, 'pt_merma'),
'largo_madre_in':
numVal(it, 'largo_madre_in', def: 96),
'costo_unitario': numVal(it, 'costo_unitario'),
'subtotal': numVal(it, 'subtotal'),
'es_auto': (it['es_auto'] == true) ? 1 : 0,
});
}
try {
await NubeSync.sincronizarAhora();
} catch (_) {}
if (sheetCtx.mounted) Navigator.pop(sheetCtx);
await _cargarCotizaciones();
},
icon: const Icon(Icons.save),
label: const Text('Guardar Cotización y Sincronizar'),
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
@override
Widget build(BuildContext context) {
return Scaffold(
appBar: AppBar(
title: const Text('Cotizador Técnico y 3D'),
actions: [
IconButton(
icon: const Icon(Icons.sync),
tooltip: 'Sincronizar Nube',
onPressed: () async {
await NubeSync.sincronizarAhora(context: context);
await _cargarCotizaciones();
},
),
],
),
floatingActionButton: FloatingActionButton.extended(
backgroundColor: AppTheme.verdeBosque,
foregroundColor: Colors.white,
onPressed: () => _abrirFormularioCotizacion(),
icon: const Icon(Icons.add),
label: const Text('Nueva Cotización'),
),
body: _cargando
? const Center(child: CircularProgressIndicator())
: _cotizaciones.isEmpty
? const Center(
child: Text(
'Aún no hay cotizaciones registradas.\nPresiona "+ Nueva Cotización" para comenzar.',
textAlign: TextAlign.center,
),
)
: ListView.builder(
padding: const EdgeInsets.fromLTRB(12, 12, 12, 84),
itemCount: _cotizaciones.length,
itemBuilder: (ctx, i) {
final c = _cotizaciones[i];
final folio = txt(c, 'folio');
final cliente = txt(c, 'cliente_nombre',
def: txt(c, 'cliente', def: 'Cliente General'));
final proyecto = txt(c, 'nombre_proyecto');
final tipo = txt(c, 'tipo_producto', def: 'TARIMA');
final precio = numVal(c, 'precio_sin_iva');
final totalIva = numVal(c, 'total_con_iva');
return Card(
margin: const EdgeInsets.only(bottom: 10),
child: Padding(
padding: const EdgeInsets.all(12),
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Row(
children: [
Expanded(
child: Text(
'#folio • cliente',
style: const TextStyle(
fontWeight: FontWeight.bold,
fontSize: 15,
color: AppTheme.verdeBosque,
),
),
),
Text(
txt(c, 'fecha'),
style: const TextStyle(
fontSize: 12, color: Colors.grey),
),
],
),
const SizedBox(height: 4),
Text('proyecto (tipo)',
style: const TextStyle(
fontWeight: FontWeight.w600)),
Text(
'Medidas: ${numVal(c, 'largo_in')}" × ${numVal(c, 'ancho_in')}" × ${numVal(c, 'alto_in')}"  |  Unitario: ${_pesos(precio)}  |  Total c/IVA: ${_pesos(totalIva)}',
style: const TextStyle(fontSize: 12.5),
),
const Divider(height: 16),
Wrap(
spacing: 6,
runSpacing: 6,
children: [
OutlinedButton.icon(
onPressed: () => _abrirFormularioCotizacion(
cotizacionEditar: c),
icon: const Icon(Icons.edit, size: 16),
label: const Text('Editar',
style: TextStyle(fontSize: 12)),
),
OutlinedButton.icon(
onPressed: () =>
_capturarYExportarPdf(c, esInterna: false),
icon: const Icon(Icons.picture_as_pdf,
size: 16),
label: const Text('PDF Cliente',
style: TextStyle(fontSize: 12)),
),
OutlinedButton.icon(
onPressed: () =>
_capturarYExportarPdf(c, esInterna: true),
icon:
const Icon(Icons.engineering, size: 16),
label: const Text('Hoja Taller',
style: TextStyle(fontSize: 12)),
),
ElevatedButton.icon(
style: ElevatedButton.styleFrom(
backgroundColor: AppTheme.verdeBosque,
foregroundColor: Colors.white,
),
onPressed: () =>
_darDeAltaModeloDesdeCotizacion(c),
icon:
const Icon(Icons.check_circle, size: 16),
label: const Text('Alta Modelo',
style: TextStyle(fontSize: 12)),
),
IconButton(
icon: const Icon(Icons.delete_outline,
color: Colors.red),
onPressed: () => _eliminarCotizacion(
intVal(c, 'id'), folio),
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
