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

   String _prefijoNomenclaturaModelo(String tipoProducto) {
    final t = tipoProducto.toUpperCase();
    if (t.contains('TACON') || t.contains('TACÓN')) return 'TT';
    if (t.contains('SAQUE') || t.contains('4')) return 'TB4';
    if (t.contains('BARROTE') || t == 'TARIMA') return 'TB2';
    if (t.contains('HUACAL')) return 'HU';
    if (t.contains('CAJA')) return 'CA';
    return 'ES';
  }


    Future<String> _generarCodigoModeloNomenclatura(String tipoProducto) async {
    final db = await DBHelper.database;
    await db.execute('''
      CREATE TABLE IF NOT EXISTS productos_terminados (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        codigo TEXT,
        nombre TEXT,
        nombre_modelo TEXT,
        tipo TEXT,
        tipo_producto TEXT,
        cliente TEXT,
        largo_in REAL DEFAULT 48,
        ancho_in REAL DEFAULT 40,
        alto_in REAL DEFAULT 5.5,
        pies_tablares REAL DEFAULT 0,
        total_pt REAL DEFAULT 0,
        costo_estimado REAL DEFAULT 0,
        precio_venta REAL DEFAULT 0,
        precio_base REAL DEFAULT 0,
        stock_actual REAL DEFAULT 0,
        config_diseno TEXT,
        notas TEXT
      )
    ''');
    for (final sql in [
      'ALTER TABLE productos_terminados ADD COLUMN nombre TEXT',
      'ALTER TABLE productos_terminados ADD COLUMN nombre_modelo TEXT',
      'ALTER TABLE productos_terminados ADD COLUMN tipo TEXT',
      'ALTER TABLE productos_terminados ADD COLUMN tipo_producto TEXT',
      'ALTER TABLE productos_terminados ADD COLUMN cliente TEXT',
      'ALTER TABLE productos_terminados ADD COLUMN largo_in REAL DEFAULT 48',
      'ALTER TABLE productos_terminados ADD COLUMN ancho_in REAL DEFAULT 40',
      'ALTER TABLE productos_terminados ADD COLUMN alto_in REAL DEFAULT 5.5',
      'ALTER TABLE productos_terminados ADD COLUMN pies_tablares REAL DEFAULT 0',
      'ALTER TABLE productos_terminados ADD COLUMN total_pt REAL DEFAULT 0',
      'ALTER TABLE productos_terminados ADD COLUMN costo_estimado REAL DEFAULT 0',
      'ALTER TABLE productos_terminados ADD COLUMN precio_venta REAL DEFAULT 0',
      'ALTER TABLE productos_terminados ADD COLUMN precio_base REAL DEFAULT 0',
      'ALTER TABLE productos_terminados ADD COLUMN stock_actual REAL DEFAULT 0',
      'ALTER TABLE productos_terminados ADD COLUMN config_diseno TEXT',
      'ALTER TABLE productos_terminados ADD COLUMN notas TEXT',
    ]) {
      try {
        await db.execute(sql);
      } catch (_) {}
    }

    final prefijo = _prefijoNomenclaturaModelo(tipoProducto);
    final res = await db.rawQuery(
      "SELECT codigo FROM productos_terminados WHERE codigo LIKE '$prefijo-%'",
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
    final siguiente = maxNum + 1;
    return '$prefijo-$siguiente';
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
        title: const Text('Alta de Modelo en Catálogo'),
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
      String codigoFinal = codigoCtrl.text.trim().toUpperCase();
      final dup = await db.query('productos_terminados',
          where: 'codigo = ?', whereArgs: [codigoFinal], limit: 1);
      if (dup.isNotEmpty) {
        codigoFinal = await _generarCodigoModeloNomenclatura(tipo);
      }

      final items = await _obtenerItemsCotizacion(c);
      final resumenCortes = items
          .map((it) =>
              '${numVal(it, 'cantidad')}x ${txt(it, 'mp_codigo')} (${txt(it, 'detalle_corte')})')
          .join(' | ');
      final precioFinal =
          double.tryParse(precioCtrl.text) ?? numVal(c, 'precio_sin_iva');

      await _guardarSeguro('productos_terminados', {
        'codigo': codigoFinal,
        'nombre': nombreCtrl.text.trim(),
        'nombre_modelo': nombreCtrl.text.trim(),
        'tipo': tipo,
        'tipo_producto': tipo,
        'cliente': clienteNombre,
        'largo_in': numVal(c, 'largo_in'),
        'ancho_in': numVal(c, 'ancho_in'),
        'alto_in': numVal(c, 'alto_in'),
        'pies_tablares': numVal(c, 'total_pt'),
        'total_pt': numVal(c, 'total_pt'),
        'costo_estimado': numVal(c, 'costo_materiales'),
        'precio_venta': precioFinal,
        'precio_base': precioFinal,
        'stock_actual': 0.0,
        'config_diseno': txt(c, 'config_diseno'),
        'notas':
            'Alta desde Cotización #${txt(c, 'folio')} | Despiece: $resumenCortes',
      });
      try {
        await NubeSync.sincronizarAhora();
      } catch (_) {}
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content:
                Text('Modelo $codigoFinal dado de alta en Productos Terminados'),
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
hTac2In: numVal(cfg, 'hTac2In', def: 4.0),
tablasEnlaceSup: intVal(cfg, 'tablasEnlaceSup', def: 3),
tablasEnlaceInf: intVal(cfg, 'tablasEnlaceInf', def: 0),
enlaceAlLargo: cfg['enlaceAlLargo'] != false,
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
final List subsACapturar = [];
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

  int? _buscarFijacionRecomendada(
      List<Map<String, dynamic>> lista, double grosorTablaIn) {
    final preferidos = grosorTablaIn >= 0.85
        ? ['2"', '2 1/2', '2.5', '2 ', '50mm']
        : ['1 1/4', '1 1/2', '1.25', '1.5', '32mm', '38mm'];
    for (final m in lista) {
      final cod = txt(m, 'codigo').toUpperCase();
      final nom = txt(m, 'nombre').toUpperCase();
      if (cod.startsWith('CLA') ||
          cod.startsWith('PIJ') ||
          cod.startsWith('GRA')) {
        for (final pat in preferidos) {
          if (nom.contains(pat) || cod.contains(pat)) {
            return intVal(m, 'id');
          }
        }
      }
    }
    return _buscarIdPorPrefijo(lista, ['PIJ', 'CLA', 'GRA']);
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
    int? mpInfId = cfg['mpInfId'] != null
        ? intVal(cfg, 'mpInfId')
        : _buscarIdPorPrefijo(materiasPrimas, ['TA']);
    int? mpHTapaId = cfg['mpHTapaId'] != null
        ? intVal(cfg, 'mpHTapaId')
        : _buscarIdPorPrefijo(materiasPrimas, ['TA', 'TR']);
    int? mpHTapaBarId = cfg['mpHTapaBarId'] != null
        ? intVal(cfg, 'mpHTapaBarId')
        : _buscarIdPorPrefijo(materiasPrimas, ['BA', 'TA']);
    int? mpFijacionId = cfg['mpFijacionId'] != null
        ? intVal(cfg, 'mpFijacionId')
        : _buscarIdPorPrefijo(materiasPrimas, ['CLA', 'PIJ', 'GRA']);

    final cantClavosCtrl = TextEditingController(
      text: cfg['cantClavos'] != null
          ? numVal(cfg, 'cantClavos').toStringAsFixed(0)
          : '',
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
    int? mpTac2Id = cfg['mpTac2Id'] != null
        ? intVal(cfg, 'mpTac2Id')
        : _buscarIdPorPrefijo(materiasPrimas, ['PO', 'BA']);
    final hTac2Ctrl = TextEditingController(
        text: _formatearUnidad(numVal(cfg, 'hTac2In', def: 4.0), usarCm));

    int tablasEnlaceSup = intVal(cfg, 'tablasEnlaceSup', def: 3);
    int tablasEnlaceInf = intVal(cfg, 'tablasEnlaceInf', def: 0);
    bool enlaceAlLargo = cfg['enlaceAlLargo'] != false;

    double voladoAlaIn = numVal(cfg, 'voladoAlaIn', def: 0.0);
    bool conDiagonales = true;

    bool accPostesEsquina = cfg['accPostesEsquina'] == true;
    final accAlturaPosteCtrl = TextEditingController(
        text: _formatearUnidad(
            numVal(cfg, 'accAlturaPosteIn', def: 30.0), usarCm));
    bool accLarguerosSup = cfg['accLarguerosSup'] == true;
    bool accGrapas = cfg['accGrapas'] == true;

    // Parámetros completos de Huacal y Caja Cerrada
    bool hMedidaInterior = cfg['hMedidaInterior'] == true;
    String hTipoBase = txt(cfg, 'hTipoBase', def: 'BARROTE');
    String cPisoForro = txt(cfg, 'cPisoForro', def: 'DUELA');
    String cLatForro = txt(cfg, 'cLatForro', def: 'DUELA');
    String cCabForro = txt(cfg, 'cCabForro', def: 'DUELA');
    String cTapaForro = txt(cfg, 'cTapaForro', def: 'DUELA');

    int hLatPostes = intVal(cfg, 'hLatPostes', def: 3);
    int hLatTravesanos = intVal(cfg, 'hLatTravesanos', def: 3);
    String hLatDiagTipo =
        txt(cfg, 'hLatDiagTipo', def: 'En V (2 por lado)');
    String hLatDiagClaro =
        txt(cfg, 'hLatDiagClaro', def: 'Todos los claros');
    int? mpHParedId = cfg['mpHParedId'] != null
        ? intVal(cfg, 'mpHParedId')
        : _buscarIdPorPrefijo(materiasPrimas, ['TA', 'TR']);
    int? mpHPosteId = cfg['mpHPosteId'] != null
        ? intVal(cfg, 'mpHPosteId')
        : _buscarIdPorPrefijo(materiasPrimas, ['BA', 'PO']);
    final lDiagLatCtrl = TextEditingController(
        text: cfg['lDiagLatIn'] != null && numVal(cfg, 'lDiagLatIn') > 0
            ? _formatearUnidad(numVal(cfg, 'lDiagLatIn'), usarCm)
            : '');

    int hCabPostes = intVal(cfg, 'hCabPostes', def: 2);
    int hCabTravesanos = intVal(cfg, 'hCabTravesanos', def: 3);
    String hCabDiagTipo =
        txt(cfg, 'hCabDiagTipo', def: '1 Diagonal (/)');
    int? mpHCabParedId = cfg['mpHCabParedId'] != null
        ? intVal(cfg, 'mpHCabParedId')
        : mpHParedId;
    int? mpHCabPosteId = cfg['mpHCabPosteId'] != null
        ? intVal(cfg, 'mpHCabPosteId')
        : mpHPosteId;
    final lDiagCabCtrl = TextEditingController(
        text: cfg['lDiagCabIn'] != null && numVal(cfg, 'lDiagCabIn') > 0
            ? _formatearUnidad(numVal(cfg, 'lDiagCabIn'), usarCm)
            : '');

    bool hConTapa = cfg['hConTapa'] != false;
    int hTapaTablas = intVal(cfg, 'hTapaTablas', def: 5);
    int hTapaBarrotes = intVal(cfg, 'hTapaBarrotes', def: 2);
    bool hTapaBarAlLargo = cfg['hTapaBarAlLargo'] == true;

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
                lDiagLatCtrl,
                lDiagCabCtrl,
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

            // Medidas tomadas automáticamente del catálogo de Materia Prima
            final mpSupObj = buscarMpPorId(mpSupId);
            final gSupIn = (mpSupObj != null && numVal(mpSupObj, 'grueso_in') > 0)
                ? numVal(mpSupObj, 'grueso_in')
                : 0.75;
            final aSupIn = (mpSupObj != null && numVal(mpSupObj, 'ancho_in') > 0)
                ? numVal(mpSupObj, 'ancho_in')
                : 3.5;

            final mpTacObj = buscarMpPorId(mpTacId);
            final gTacIn = (mpTacObj != null && numVal(mpTacObj, 'grueso_in') > 0)
                ? numVal(mpTacObj, 'grueso_in')
                : 3.5;
            final aTacIn = (mpTacObj != null && numVal(mpTacObj, 'ancho_in') > 0)
                ? numVal(mpTacObj, 'ancho_in')
                : 3.5;

            final mpTac2Obj = buscarMpPorId(mpTac2Id);
            final gTac2In =
                (mpTac2Obj != null && numVal(mpTac2Obj, 'grueso_in') > 0)
                    ? numVal(mpTac2Obj, 'grueso_in')
                    : 4.0;
            final aTac2In =
                (mpTac2Obj != null && numVal(mpTac2Obj, 'ancho_in') > 0)
                    ? numVal(mpTac2Obj, 'ancho_in')
                    : 5.5;

            final mpAmObj = buscarMpPorId(mpAmarreId);
            final gAmarreIn =
                (mpAmObj != null && numVal(mpAmObj, 'grueso_in') > 0)
                    ? numVal(mpAmObj, 'grueso_in')
                    : 0.75;
            final aAmarreIn =
                (mpAmObj != null && numVal(mpAmObj, 'ancho_in') > 0)
                    ? numVal(mpAmObj, 'ancho_in')
                    : 3.5;

            final mpInfObj = buscarMpPorId(mpInfId);
            final gInfIn = (mpInfObj != null && numVal(mpInfObj, 'grueso_in') > 0)
                ? numVal(mpInfObj, 'grueso_in')
                : 0.75;
            final aInfIn = (mpInfObj != null && numVal(mpInfObj, 'ancho_in') > 0)
                ? numVal(mpInfObj, 'ancho_in')
                : 3.5;

            final mpParedObj = buscarMpPorId(mpHParedId);
            final gParedIn =
                (mpParedObj != null && numVal(mpParedObj, 'grueso_in') > 0)
                    ? numVal(mpParedObj, 'grueso_in')
                    : 0.75;

            final cantLote = (double.tryParse(cantidadLoteCtrl.text) ?? 1.0)
                .clamp(1.0, 999999.0);

            double totalPieTablar = 0.0;
            double totalPtMerma = 0.0;
            double costoItemsLista = 0.0;
            bool tieneFleteEnLista = false;
            bool tieneCertEnLista = false;

            for (final it in itemsMateriales) {
              final codIt = txt(it, 'mp_codigo').toUpperCase();
              if (codIt == 'FLETE') tieneFleteEnLista = true;
              if (codIt == 'NIMF-15') tieneCertEnLista = true;
              totalPieTablar += numVal(it, 'pie_tablar');
              totalPtMerma += numVal(it, 'pt_merma');
              costoItemsLista += numVal(it, 'subtotal');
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
            final costoTotal = costoItemsLista +
                (tieneFleteEnLista ? 0.0 : flete) +
                (tieneCertEnLista ? 0.0 : certificado);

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
final mpInf = buscarMpPorId(mpInfId)!;
final mpPared = buscarMpPorId(mpHParedId)!;
final mpPoste = buscarMpPorId(mpHPosteId)!;
final mpCabPared = buscarMpPorId(mpHCabParedId)!;
final mpCabPoste = buscarMpPorId(mpHCabPosteId)!;
final mpTapa = buscarMpPorId(mpHTapaId)!;
final mpTapaBar = buscarMpPorId(mpHTapaBarId)!;
// Selección inteligente de fijación según grosor de madera
final maxGrosorTabla = esHuacalOCaja
? (gSupIn > gParedIn ? gSupIn : gParedIn)
: gSupIn;
final idFijAuto = _buscarFijacionRecomendada(
materiasPrimas, maxGrosorTabla);
mpFijacionId ??= idFijAuto;
final mpFij = buscarMpPorId(mpFijacionId)!;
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
void addTableroHoja(
String sub,
Map<String, dynamic> mp,
String rol,
double largoPieza,
double anchoPieza,
double numCaras,
) {
final cUnit = numVal(mp, 'costo_unitario');
final areaPieza = largoPieza * anchoPieza * numCaras;
const areaHoja4x8 = 96.0 * 48.0;
final hojas = (areaPieza / areaHoja4x8) * 1.08;
final g =
numVal(mp, 'grueso_in') > 0 ? numVal(mp, 'grueso_in') : 0.5;
itemsMateriales.add({
'mp_codigo': txt(mp, 'codigo'),
'mp_nombre': txt(mp, 'nombre'),
'unidad': 'hoja',
'subensamble': sub,
'detalle_corte':
'[$sub] $rol Tablero (${g.toStringAsFixed(2)}" x ${largoPieza.toStringAsFixed(1)}" x ${anchoPieza.toStringAsFixed(1)}")',
'cantidad': double.parse(hojas.toStringAsFixed(2)),
'pie_tablar': 0.0,
'pt_merma': 0.0,
'largo_madre_in': 96.0,
'costo_unitario': cUnit,
'subtotal': hojas * cUnit,
});
}
final baseStr = esHuacalOCaja ? hTipoBase.toUpperCase() : tipoUp;
final baseEsTacon = baseStr.contains('TACON');
final esCaja = tipoUp == 'CAJA';
itemsMateriales.clear();
// 1. BASE PALET (Tarima o Base de Huacal/Caja)
final lSup = supAlLargo ? lBase : aBase;
final double cantSupBase;
if (esCaja && cPisoForro == 'TABLERO') {
addTableroHoja('BASE_PALET', mpSup, 'Cubierta piso base',
lBase, aBase, 1);
cantSupBase = 0;
} else {
cantSupBase = esCaja
? ((supAlLargo ? aBase : lBase) / aSupIn).ceil().toDouble()
: tablasSup.toDouble();
if (!esCaja && conTablasPunta && cantSupBase >= 2) {
final aPunta = aSupPuntaIn > 0 ? aSupPuntaIn : 5.5;
addAuto('BASE_PALET', mpSup, 'Tabla punta cama superior',
lSup, 2,
anchoOverride: aPunta);
addAuto('BASE_PALET', mpSup, 'Tabla cama superior', lSup,
cantSupBase - 2);
} else {
addAuto('BASE_PALET', mpSup, 'Tabla cama superior', lSup,
cantSupBase);
}
}
if (baseEsTacon) {
final totalTac = taconesLargo * taconesAncho;
final corteTac = hTacIn > 0 ? hTacIn : 4.0;
final corteTac2 = hTac2In > 0 ? hTac2In : corteTac;
if (dosTiposTacon && totalTac >= 4) {
addAuto('BASE_PALET', mpTac2, 'Tacón esquinero / orilla',
corteTac2, 4);
addAuto('BASE_PALET', mpTac, 'Tacón central', corteTac,
(totalTac - 4).toDouble());
} else {
addAuto('BASE_PALET', mpTac, 'Tacón bloque', corteTac,
totalTac.toDouble());
}
final lAm = enlaceAlLargo ? lBase : aBase;
if (tablasEnlaceSup > 0) {
addAuto('BASE_PALET', mpAm, 'Amarre superior tacones', lAm,
tablasEnlaceSup.toDouble());
}
if (tablasInf > 0 && tablasEnlaceInf > 0) {
addAuto('BASE_PALET', mpAm, 'Amarre inferior tacones', lAm,
tablasEnlaceInf.toDouble());
}
} else {
final cantBar =
(barroteAlLargo ? taconesAncho : taconesLargo).toDouble();
final lBar = barroteAlLargo ? lBase : aBase;
addAuto(
'BASE_PALET',
mpTac,
baseStr.contains('SAQUE')
? 'Barrote c/saque GMA'
: 'Barrote corrido',
lBar,
cantBar);
}
if (tablasInf > 0) {
final lInf = infAlLargo ? lBase : aBase;
addAuto('BASE_PALET', mpInf, 'Tabla patín inferior', lInf,
tablasInf.toDouble());
}
// 2. CUERPO DE HUACAL / CAJA CERRADA
int piezasParedes = 0;
if (esHuacalOCaja) {
final aPared = numVal(mpPared, 'ancho_in') > 0
? numVal(mpPared, 'ancho_in')
: 3.5;
final aCabPared = numVal(mpCabPared, 'ancho_in') > 0
? numVal(mpCabPared, 'ancho_in')
: 3.5;
final altBaseReal = baseEsTacon ? (hTacIn + 2.25) : 5.0;
final hPosteLibre = (hExt - altBaseReal).clamp(10.0, 140.0);
// Costados / Laterales (x2)
addAuto('LATERALES', mpPoste, 'Poste vertical costado (×2)',
hPosteLibre, (hLatPostes * 2).toDouble());
if (esCaja && cLatForro == 'TABLERO') {
addTableroHoja('LATERALES', mpPared,
'Forro costado (×2 lados)', lBase, hPosteLibre, 2);
if (hLatTravesanos > 0) {
addAuto('LATERALES', mpPoste,
'Cinturón bastidor costado (×2)', lBase,
(hLatTravesanos * 2).toDouble());
}
} else if (esCaja) {
final cantDuelaLat = (hPosteLibre / aPared).ceil() * 2;
addAuto('LATERALES', mpPared,
'Duela cerrada costado (×2 lados)', lBase,
cantDuelaLat.toDouble());
if (hLatTravesanos > 0) {
addAuto('LATERALES', mpPoste,
'Cinturón refuerzo costado (×2)', lBase,
(hLatTravesanos * 2).toDouble());
}
} else {
addAuto('LATERALES', mpPared, 'Larguero costado (×2 lados)',
lBase, (hLatTravesanos * 2).toDouble());
}
if (!hLatDiagTipo.contains('Sin')) {
final numClaros = (hLatPostes - 1).clamp(1, 5);
final clarosActivos = hLatDiagClaro == 'Todos los claros'
? numClaros
: (hLatDiagClaro == 'Solo extremos'
? (numClaros >= 2 ? 2 : 1)
: 1);
final multTipo = (hLatDiagTipo.contains('V') ||
hLatDiagTipo.contains('X'))
? 2.0
: 1.0;
final nDiagL = clarosActivos * multTipo * 2.0;
final anchoClaro = lBase / numClaros;
final lDiagManualLat =
_leerEnPulgadas(lDiagLatCtrl.text, usarCm);
final lDiagL = lDiagManualLat > 0
? lDiagManualLat
: ((anchoClaro /
(hLatDiagTipo.contains('V') ? 2.0 : 1.0)) *
0.75 +
hPosteLibre * 0.75);
addAuto('LATERALES', mpPared,
'Diagonal costado ($hLatDiagClaro)', lDiagL, nDiagL);
}
// Frentes / Cabeceras (x2)
final postesInterCab = (hCabPostes - 2).clamp(0, 4) * 2;
if (postesInterCab > 0) {
addAuto('FRENTES', mpCabPoste, 'Poste central cabecera (×2)',
hPosteLibre, postesInterCab.toDouble());
}
if (esCaja && cCabForro == 'TABLERO') {
addTableroHoja('FRENTES', mpCabPared,
'Forro cabecera (×2 frentes)', aBase, hPosteLibre, 2);
if (hCabTravesanos > 0) {
addAuto('FRENTES', mpCabPoste,
'Cinturón bastidor cabecera (×2)', aBase,
(hCabTravesanos * 2).toDouble());
}
} else if (esCaja) {
final cantDuelaCab = (hPosteLibre / aCabPared).ceil() * 2;
addAuto('FRENTES', mpCabPared,
'Duela cerrada cabecera (×2 frentes)', aBase,
cantDuelaCab.toDouble());
if (hCabTravesanos > 0) {
addAuto('FRENTES', mpCabPoste,
'Cinturón refuerzo cabecera (×2)', aBase,
(hCabTravesanos * 2).toDouble());
}
} else {
addAuto('FRENTES', mpCabPared,
'Travesaño cabecera (×2 frentes)', aBase,
(hCabTravesanos * 2).toDouble());
}
if (!hCabDiagTipo.contains('Sin')) {
final nDiagC = hCabDiagTipo.contains('V') ||
hCabDiagTipo.contains('X')
? 4.0
: 2.0;
final lDiagManualCab =
_leerEnPulgadas(lDiagCabCtrl.text, usarCm);
final lDiagC = lDiagManualCab > 0
? lDiagManualCab
: ((aBase / (hCabDiagTipo.contains('V') ? 2.0 : 1.0)) *
0.75 +
hPosteLibre * 0.75);
addAuto('FRENTES', mpCabPared, 'Diagonal refuerzo cabecera',
lDiagC, nDiagC);
}
// Tapa Superior (x1)
if (hConTapa) {
if (hTapaBarrotes > 0) {
final lBarTapa = hTapaBarAlLargo ? lBase : aBase;
addAuto('TAPA', mpTapaBar, 'Barrote amarre tapa', lBarTapa,
hTapaBarrotes.toDouble());
}
if (esCaja && cTapaForro == 'TABLERO') {
addTableroHoja('TAPA', mpTapa, 'Cubierta tapa superior',
lBase, aBase, 1);
} else {
final aTapa = numVal(mpTapa, 'ancho_in') > 0
? numVal(mpTapa, 'ancho_in')
: 3.5;
final cantTabTapa = esCaja
? (aBase / aTapa).ceil().toDouble()
: hTapaTablas.toDouble();
addAuto('TAPA', mpTapa, 'Tabla cubierta tapa', lBase,
cantTabTapa);
}
}
piezasParedes = (hLatTravesanos + hCabTravesanos + 6) * 2;
} else if (accPostesEsquina) {
final hPoste = accAlturaPosteIn > 0 ? accAlturaPosteIn : 30.0;
addAuto('ACCESORIOS', mpTac, 'Poste esquinero interior caja',
hPoste, 4);
if (accLarguerosSup) {
addAuto('ACCESORIOS', mpSup, 'Larguero techo/lateral caja',
lBase, 2);
addAuto('ACCESORIOS', mpSup, 'Travesaño techo/frente caja',
aBase, 2);
}
}
// 3. FIJACIÓN (Clavos / Pijas según espesor de madera)
if (_obtenerUnidad(mpFij) != 'PT') {
final crucesAmSup = baseEsTacon
? tablasEnlaceSup *
(enlaceAlLargo ? taconesLargo : taconesAncho)
: 0;
final crucesAmInf = (baseEsTacon && tablasInf > 0)
? tablasEnlaceInf *
(enlaceAlLargo ? taconesLargo : taconesAncho)
: 0;
final apoyosSup = (baseEsTacon && tablasEnlaceSup > 0)
? tablasEnlaceSup
: (supAlLargo ? taconesAncho : taconesLargo);
final apoyosInf = (baseEsTacon && tablasEnlaceInf > 0)
? tablasEnlaceInf
: (infAlLargo ? taconesAncho : taconesLargo);
final crucesTabSup = cantSupBase.round() * apoyosSup;
final crucesTabInf = tablasInf * apoyosInf;
final sugeridoClavos = (((crucesAmSup +
crucesAmInf +
crucesTabSup +
crucesTabInf) *
2) +
(piezasParedes * 3))
.toDouble();
final manualClavos =
double.tryParse(cantClavosCtrl.text.trim()) ?? -1;
final cantClavos =
manualClavos >= 0 ? manualClavos : sugeridoClavos;
if (manualClavos < 0) {
cantClavosCtrl.text = sugeridoClavos.toStringAsFixed(0);
}
if (cantClavos > 0) {
final etiquetaFij = maxGrosorTabla >= 0.85
? 'Fijación (Pija/Clavo 2" rec. tabla >= 1")'
: 'Fijación (Pija/Clavo 1 1/4"-1 1/2" rec.)';
addAuto('BASE_PALET', mpFij, etiquetaFij, 0, cantClavos);
}
}
// 4. FLETE Y TRATAMIENTO TÉRMICO HT (Visibles en desglose y PDF)
final fleteAct = double.tryParse(fleteCtrl.text) ?? 0.0;
final certAct = double.tryParse(certificadoCtrl.text) ?? 0.0;
if (fleteAct > 0) {
itemsMateriales.add({
'mp_codigo': 'FLETE',
'mp_nombre': 'Flete y Logística de Entrega (x pza)',
'unidad': 'serv',
'subensamble': 'BASE_PALET',
'detalle_corte': '[BASE_PALET] Servicio de transporte',
'cantidad': 1.0,
'pie_tablar': 0.0,
'pt_merma': 0.0,
'largo_madre_in': 0.0,
'costo_unitario': fleteAct,
'subtotal': fleteAct,
});
}
if (certAct > 0) {
itemsMateriales.add({
'mp_codigo': 'NIMF-15',
'mp_nombre': 'Tratamiento Térmico HT / Certificado NIMF-15',
'unidad': 'serv',
'subensamble': 'BASE_PALET',
'detalle_corte': '[BASE_PALET] Horno HT + Sello IPPC',
'cantidad': 1.0,
'pie_tablar': 0.0,
'pt_merma': 0.0,
'largo_madre_in': 0.0,
'costo_unitario': certAct,
'subtotal': certAct,
});
}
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
                  final gDb = numVal(m, 'grueso_in');
                  final aDb = numVal(m, 'ancho_in');
                  final medTxt = (u == 'PT' && gDb > 0 && aDb > 0)
                      ? ' [${gDb.toStringAsFixed(2)}"×${aDb.toStringAsFixed(1)}"]'
                      : '';
                  return DropdownMenuItem<int>(
                    value: intVal(m, 'id'),
                    child: Text(
                      '${txt(m, 'codigo')} - ${txt(m, 'nombre')}$medTxt (${_pesos(cBase)}/$u)',
                      style: const TextStyle(fontSize: 12),
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
                onChanged: onChanged,
              );
            }

            final String baseActualUp =
                esHuacalOCaja ? hTipoBase.toUpperCase() : tipoUp;
            final bool mostrarBaseTacon = baseActualUp.contains('TACON');
            final bool esCajaActual = tipoUp == 'CAJA';

            List<Widget> construirCapasBasePalet() {
              return [
                _capaBox(
                  titulo: esHuacalOCaja
                      ? 'A1. Piso / Cama Superior de la Base'
                      : 'A. Cama Superior',
                  child: Column(
                    children: [
                      if (esCajaActual) ...[
                        SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(
                                value: 'DUELA',
                                label: Text('Duela / Tabla Cerrada',
                                    style: TextStyle(fontSize: 11))),
                            ButtonSegment(
                                value: 'TABLERO',
                                label: Text('Tablero Triplay / OSB',
                                    style: TextStyle(fontSize: 11))),
                          ],
                          selected: {cPisoForro},
                          onSelectionChanged: (s) =>
                              setStateSheet(() => cPisoForro = s.first),
                        ),
                        const SizedBox(height: 6),
                      ],
                      dropdownMpCapa(
                        label: (esCajaActual && cPisoForro == 'TABLERO')
                            ? 'Código Tablero Triplay / OSB Piso'
                            : 'Código Madera Cama Superior / Piso',
                        value: mpSupId,
                        onChanged: (id) {
                          setStateSheet(() {
                            mpSupId = id;
                            final mpSel = buscarMpPorId(id);
                            final gSel = mpSel != null
                                ? numVal(mpSel, 'grueso_in')
                                : 0.75;
                            mpFijacionId = _buscarFijacionRecomendada(
                                materiasPrimas, gSel);
                          });
                        },
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          if (!esCajaActual)
                            _contadorMini('Tablas', tablasSup, (n) {
                              setStateSheet(
                                  () => tablasSup = n.clamp(2, 20));
                            })
                          else
                            Chip(
                              label: Text(
                                  cPisoForro == 'TABLERO'
                                      ? 'Hoja Triplay / OSB'
                                      : 'Duela Cerrada Auto',
                                  style: const TextStyle(fontSize: 11)),
                            ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _selectorSentido(
                              alLargo: supAlLargo,
                              onChanged: (v) =>
                                  setStateSheet(() => supAlLargo = v),
                            ),
                          ),
                        ],
                      ),
                      if (!esCajaActual) ...[
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            FilterChip(
                              selected: conTablasPunta,
                              label: const Text('2 Punta Anchas',
                                  style: TextStyle(fontSize: 11)),
                              onSelected: (v) =>
                                  setStateSheet(() => conTablasPunta = v),
                            ),
                            if (conTablasPunta) ...[
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: aSupPuntaCtrl,
                                  decoration: InputDecoration(
                                    labelText: 'Ancho 2 Punta ($sufijoU)',
                                    isDense: true,
                                  ),
                                  onChanged: (v) => setStateSheet(() {}),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                _capaBox(
                  titulo: mostrarBaseTacon
                      ? 'B. Tacones / Bloques (Soporte Base)'
                      : 'B. Barrotes / Largueros (Soporte Base)',
                  child: Column(
                    children: [
                      dropdownMpCapa(
                        label: mostrarBaseTacon
                            ? 'Código Polín / Tacón'
                            : 'Código Barrote / Larguero',
                        value: mpTacId,
                        onChanged: (id) => setStateSheet(() => mpTacId = id),
                      ),
                      const SizedBox(height: 6),
                      if (mostrarBaseTacon) ...[
                        Row(
                          children: [
                            _contadorMini('Al Largo', taconesLargo, (n) {
                              setStateSheet(
                                  () => taconesLargo = n.clamp(2, 6));
                            }),
                            const SizedBox(width: 6),
                            _contadorMini('Al Ancho', taconesAncho, (n) {
                              setStateSheet(
                                  () => taconesAncho = n.clamp(2, 5));
                            }),
                            const SizedBox(width: 6),
                            Expanded(
                              child: TextField(
                                controller: hTacCtrl,
                                decoration: InputDecoration(
                                  labelText: 'Corte Tac. ($sufijoU)',
                                  isDense: true,
                                ),
                                onChanged: (v) => setStateSheet(() {}),
                              ),
                            ),
                          ],
                        ),
                        CheckboxListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            '2 Tipos de Tacón (4 Esquineros / Orilla + Centrales)',
                            style: TextStyle(fontSize: 11.5),
                          ),
                          value: dosTiposTacon,
                          onChanged: (v) =>
                              setStateSheet(() => dosTiposTacon = v ?? false),
                        ),
                        if (dosTiposTacon)
                          Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: dropdownMpCapa(
                                  label: 'Código Tacón Orilla/Esq.',
                                  value: mpTac2Id,
                                  onChanged: (id) =>
                                      setStateSheet(() => mpTac2Id = id),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                flex: 2,
                                child: TextField(
                                  controller: hTac2Ctrl,
decoration: InputDecoration(
labelText: 'Corte Orilla ($sufijoU)',
isDense: true,
),
onChanged: (v) => setStateSheet(() {}),
),
),
],
),
] else ...[
Row(
children: [
_contadorMini(
'Barrotes',
barroteAlLargo ? taconesAncho : taconesLargo,
(n) {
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
setStateSheet(() => barroteAlLargo = v),
),
),
],
),
],
],
),
),
const SizedBox(height: 8),
if (mostrarBaseTacon) ...[
_capaBox(
titulo: 'C. Entrelazado / Amarres de Tacón',
child: Column(
children: [
dropdownMpCapa(
label: 'Código Madera Amarres',
value: mpAmarreId,
onChanged: (id) =>
setStateSheet(() => mpAmarreId = id),
),
const SizedBox(height: 6),
Row(
children: [
_contadorMini('Sup.', tablasEnlaceSup, (n) {
setStateSheet(
() => tablasEnlaceSup = n.clamp(0, 6));
}),
const SizedBox(width: 6),
_contadorMini('Inf.', tablasEnlaceInf, (n) {
setStateSheet(
() => tablasEnlaceInf = n.clamp(0, 6));
}),
const SizedBox(width: 6),
Expanded(
child: _selectorSentido(
alLargo: enlaceAlLargo,
onChanged: (v) =>
setStateSheet(() => enlaceAlLargo = v),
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
onChanged: (id) => setStateSheet(() => mpInfId = id),
),
const SizedBox(height: 6),
Row(
children: [
_contadorMini('Tablas Inf.', tablasInf, (n) {
setStateSheet(() => tablasInf = n.clamp(0, 8));
}),
const SizedBox(width: 8),
Expanded(
child: _selectorSentido(
alLargo: infAlLargo,
onChanged: (v) =>
setStateSheet(() => infAlLargo = v),
),
),
],
),
],
),
),
];
}
final double maxGrosorActual = esHuacalOCaja
? (gSupIn > gParedIn ? gSupIn : gParedIn)
: gSupIn;
final String recomendacionFijacionTxt = maxGrosorActual >= 0.85
? 'Recomendación técnica: Tabla >= 1" (${maxGrosorActual.toStringAsFixed(2)}") -> Usar Pija / Clavo de 2" a 2 1/2"'
: 'Recomendación técnica: Tabla ${maxGrosorActual.toStringAsFixed(2)}" (< 1") -> Usar Pija / Clavo de 1 1/4" a 1 1/2"';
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
DropdownButtonFormField(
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
DropdownButtonFormField(
decoration: const InputDecoration(
labelText:
'Cliente Registrado (Opcional)',
isDense: true,
),
items: clientes
.map(
(cl) => DropdownMenuItem(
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
onChanged: (v) => setStateSheet(() {}),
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
onChanged: (v) => setStateSheet(() {}),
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
if (esHuacalOCaja) ...[
_capaBox(
titulo:
'A. Tipo de Base Palet del Huacal/Caja',
child: DropdownButtonFormField(
value: hTipoBase,
decoration: const InputDecoration(
labelText: 'Estructura de la Base',
isDense: true,
),
items: const [
DropdownMenuItem(
value: 'BARROTE',
child: Text(
'Base de Barrote (2 Entradas)')),
DropdownMenuItem(
value: 'BARROTE SAQUE',
child: Text(
'Base de Barrote c/Saque (4 Vías)')),
DropdownMenuItem(
value: 'TACON',
child: Text(
'Base de Tacón / Bloque (4 Vías)')),
],
onChanged: (v) {
if (v != null) {
setStateSheet(() => hTipoBase = v);
}
},
),
),
const SizedBox(height: 8),
...construirCapasBasePalet(),
const SizedBox(height: 8),
_capaBox(
titulo:
'E. Costados / Laterales (×2 Piezas)',
child: Column(
children: [
if (esCajaActual) ...[
SegmentedButton(
segments: const [
ButtonSegment(
value: 'DUELA',
label: Text(
'Forro Duela / Tabla',
style: TextStyle(
fontSize: 11))),
ButtonSegment(
value: 'TABLERO',
label: Text(
'Tablero Triplay / OSB',
style: TextStyle(
fontSize: 11))),
],
selected: {cLatForro},
onSelectionChanged: (s) =>
setStateSheet(() =>
cLatForro = s.first),
),
const SizedBox(height: 6),
],
dropdownMpCapa(
label: (esCajaActual &&
cLatForro == 'TABLERO')
? 'Código Tablero Triplay / OSB Costado'
: 'Código Madera Paredes Costado',
value: mpHParedId,
onChanged: (id) {
setStateSheet(() {
mpHParedId = id;
final mpSel = buscarMpPorId(id);
final gSel = mpSel != null
? numVal(mpSel, 'grueso_in')
: 0.75;
mpFijacionId =
_buscarFijacionRecomendada(
materiasPrimas, gSel);
});
},
),
const SizedBox(height: 6),
dropdownMpCapa(
label: 'Código Poste / Bastidor Costado',
value: mpHPosteId,
onChanged: (id) => setStateSheet(
() => mpHPosteId = id),
),
const SizedBox(height: 6),
Row(
children: [
_contadorMini(
'Postes/lado', hLatPostes, (n) {
setStateSheet(() {
hLatPostes = n.clamp(2, 6);
hLatDiagClaro =
'Todos los claros';
});
}),
const SizedBox(width: 6),
_contadorMini(
esCajaActual
? 'Cinturones/lado'
: 'Largueros/lado',
hLatTravesanos, (n) {
setStateSheet(() =>
hLatTravesanos =
n.clamp(0, 12));
}),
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
if (!hLatDiagTipo.contains('Sin')) ...[
const SizedBox(height: 6),
DropdownButtonFormField(
value: hLatDiagClaro,
decoration: const InputDecoration(
labelText:
'Ubicación de Diagonal (Claro)',
isDense: true,
),
items: [
const DropdownMenuItem(
value: 'Todos los claros',
child: Text(
'Todos los claros')),
const DropdownMenuItem(
value: 'Solo extremos',
child: Text(
'Solo claros extremos')),
for (int c = 1;
c <=
(hLatPostes - 1)
.clamp(1, 5);
c++)
DropdownMenuItem(
value: 'Claro $c',
child: Text(
'Solo Claro $c')),
],
onChanged: (v) {
if (v != null) {
setStateSheet(
() => hLatDiagClaro = v);
}
},
),
const SizedBox(height: 6),
TextField(
controller: lDiagLatCtrl,
decoration: InputDecoration(
labelText:
'Largo Corte Diagonal Costado ($sufijoU)',
hintText: 'Auto si se deja vacío',
isDense: true,
),
onChanged: (v) =>
setStateSheet(() {}),
),
],
],
),
),
const SizedBox(height: 8),
_capaBox(
titulo:
'F. Frentes / Cabeceras (×2 Piezas)',
child: Column(
children: [
if (esCajaActual) ...[
SegmentedButton(
segments: const [
ButtonSegment(
value: 'DUELA',
label: Text(
'Forro Duela / Tabla',
style: TextStyle(
fontSize: 11))),
ButtonSegment(
value: 'TABLERO',
label: Text(
'Tablero Triplay / OSB',
style: TextStyle(
fontSize: 11))),
],
selected: {cCabForro},
onSelectionChanged: (s) =>
setStateSheet(() =>
cCabForro = s.first),
),
const SizedBox(height: 6),
],
dropdownMpCapa(
label: (esCajaActual &&
cCabForro == 'TABLERO')
? 'Código Tablero Triplay / OSB Cabecera'
: 'Código Madera Paredes Cabecera',
value: mpHCabParedId,
onChanged: (id) => setStateSheet(
() => mpHCabParedId = id),
),
const SizedBox(height: 6),
dropdownMpCapa(
label: 'Código Poste / Bastidor Cabecera',
value: mpHCabPosteId,
onChanged: (id) => setStateSheet(
() => mpHCabPosteId = id),
),
const SizedBox(height: 6),
Row(
children: [
_contadorMini('Postes/frente',
hCabPostes, (n) {
setStateSheet(() => hCabPostes =
n.clamp(2, 5));
}),
const SizedBox(width: 6),
_contadorMini(
esCajaActual
? 'Cinturones/frente'
: 'Travesaños',
hCabTravesanos, (n) {
setStateSheet(() =>
hCabTravesanos =
n.clamp(0, 12));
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
if (!hCabDiagTipo.contains('Sin')) ...[
const SizedBox(height: 6),
TextField(
controller: lDiagCabCtrl,
decoration: InputDecoration(
labelText:
'Largo Corte Diagonal Cabecera ($sufijoU)',
hintText: 'Auto si se deja vacío',
isDense: true,
),
onChanged: (v) =>
setStateSheet(() {}),
),
],
],
),
),
const SizedBox(height: 8),
_capaBox(
titulo: 'G. Tapa Superior (×1 Pieza)',
child: Column(
crossAxisAlignment:
CrossAxisAlignment.start,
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
if (esCajaActual) ...[
SegmentedButton(
segments: const [
ButtonSegment(
value: 'DUELA',
label: Text(
'Cubierta Duela / Tabla',
style: TextStyle(
fontSize: 11))),
ButtonSegment(
value: 'TABLERO',
label: Text(
'Tablero Triplay / OSB',
style: TextStyle(
fontSize: 11))),
],
selected: {cTapaForro},
onSelectionChanged: (s) =>
setStateSheet(() =>
cTapaForro = s.first),
),
const SizedBox(height: 6),
],
dropdownMpCapa(
label: (esCajaActual &&
cTapaForro == 'TABLERO')
? 'Código Tablero Triplay / OSB Tapa'
: 'Código Madera Tablas Tapa',
value: mpHTapaId,
onChanged: (id) => setStateSheet(
() => mpHTapaId = id),
),
const SizedBox(height: 6),
Row(
children: [
if (!esCajaActual)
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
n.clamp(0, 6));
}),
],
),
if (hTapaBarrotes > 0) ...[
const SizedBox(height: 6),
dropdownMpCapa(
label:
'Código Madera Barrote Tapa',
value: mpHTapaBarId,
onChanged: (id) => setStateSheet(
() => mpHTapaBarId = id),
),
const SizedBox(height: 6),
_selectorSentido(
alLargo: hTapaBarAlLargo,
onChanged: (v) => setStateSheet(
() => hTapaBarAlLargo = v),
),
],
],
],
),
),
const SizedBox(height: 8),
_capaBox(
titulo:
'H. Fijación Inteligente (Clavo / Pija)',
child: Column(
crossAxisAlignment:
CrossAxisAlignment.start,
children: [
Container(
padding: const EdgeInsets.symmetric(
horizontal: 8, vertical: 5),
margin:
const EdgeInsets.only(bottom: 6),
decoration: BoxDecoration(
color: Colors.amber.shade50,
borderRadius:
BorderRadius.circular(6),
border: Border.all(
color: Colors.amber.shade300),
),
child: Text(
recomendacionFijacionTxt,
style: const TextStyle(
fontSize: 11,
fontWeight: FontWeight.bold,
color: Color(0xFF78350F)),
),
),
Row(
children: [
Expanded(
flex: 3,
child: dropdownMpCapa(
label: 'Código Pija / Clavo',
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
labelText: 'Cant. Pijas/Clav.',
hintText: 'Auto',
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
] else ...[
...construirCapasBasePalet(),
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
                                    onPressed: () {
                                      setStateSheet(() {
                                        ejecutarExplosionLista();
                                      });
                                    },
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
                                      gSupIn: gSupIn,
                                      aSupIn: aSupIn,
                                      conTablasPunta: conTablasPunta,
                                      aSupPuntaIn:
                                          aSupPuntaIn > 0 ? aSupPuntaIn : 5.5,
                                      tablasInf: tablasInf,
                                      infAlLargo: infAlLargo,
                                      gInfIn: gInfIn,
                                      aInfIn: aInfIn,
                                      taconesLargo: taconesLargo,
                                      taconesAncho: taconesAncho,
                                      barroteAlLargo: barroteAlLargo,
                                      gTacIn: gTacIn,
                                      aTacIn: aTacIn,
                                      hTacIn: hTacIn > 0 ? hTacIn : 4.0,
                                      dosTiposTacon: dosTiposTacon,
                                      gTac2In: gTac2In,
                                      aTac2In: aTac2In,
                                      hTac2In: hTac2In > 0 ? hTac2In : 4.0,
                                      tablasEnlaceSup: tablasEnlaceSup,
                                      tablasEnlaceInf: tablasEnlaceInf,
                                      enlaceAlLargo: enlaceAlLargo,
                                      gAmarreIn: gAmarreIn,
                                      aAmarreIn: aAmarreIn,
                                      conSaques: tipoUp.contains('SAQUE'),
                                      voladoAlaIn: voladoAlaIn,
                                      hMedidaInterior: hMedidaInterior,
                                      hTipoBase: hTipoBase,
                                      hLatPostes: hLatPostes,
                                      hLatTravesanos: hLatTravesanos,
                                      hLatDiagTipo: hLatDiagTipo,
                                      hLatDiagClaro: hLatDiagClaro,
                                      hCabPostes: hCabPostes,
                                      hCabTravesanos: hCabTravesanos,
                                      hCabDiagTipo: hCabDiagTipo,
                                      hTapaTablas: hTapaTablas,
                                      hTapaBarrotes: hTapaBarrotes,
                                      hTapaBarAlLargo: hTapaBarAlLargo,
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
'${txt(it, 'detalle_corte')}${numVal(it, 'pie_tablar') > 0 ? ' • ${numVal(it, 'pie_tablar').toStringAsFixed(2)} PT' : ''}${mermaIt > 0 ? ' (incl. ${mermaIt.toStringAsFixed(2)} PT merma)' : ''}',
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
DropdownButtonFormField(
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
return DropdownMenuItem(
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
_pesos(costoTotal),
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
onChanged: (v) {
setStateSheet(() {
if (itemsMateriales.isNotEmpty) {
ejecutarExplosionLista();
}
});
},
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
onChanged: (v) {
setStateSheet(() {
if (itemsMateriales.isNotEmpty) {
ejecutarExplosionLista();
}
});
},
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
if (itemsMateriales.isNotEmpty) {
ejecutarExplosionLista();
}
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
ejecutarExplosionLista();
double ptFinal = 0.0;
double costoTotFinal = 0.0;
for (final it in itemsMateriales) {
ptFinal += numVal(it, 'pie_tablar');
costoTotFinal += numVal(it, 'subtotal');
}
final pPropFinal = factorMargen > 0
? costoTotFinal / factorMargen
: costoTotFinal;
final pUnitFinal =
(double.tryParse(precioElegidoCtrl.text) ?? 0) >
0
? double.parse(precioElegidoCtrl.text)
: pPropFinal;
final subLoteFinal = pUnitFinal * cantLote;
await _asegurarColumnasCotizaciones();
final imp = CalculosMadera.calcularImpuestos(
subLoteFinal);
final configJson = jsonEncode({
'usarCm': usarCm,
'mpSupId': mpSupId,
'mpTacId': mpTacId,
'mpTac2Id': mpTac2Id,
'mpAmarreId': mpAmarreId,
'mpInfId': mpInfId,
'mpHParedId': mpHParedId,
'mpHPosteId': mpHPosteId,
'mpHCabParedId': mpHCabParedId,
'mpHCabPosteId': mpHCabPosteId,
'mpHTapaId': mpHTapaId,
'mpHTapaBarId': mpHTapaBarId,
'mpFijacionId': mpFijacionId,
'cantClavos':
double.tryParse(cantClavosCtrl.text.trim()),
'tablasSup': tablasSup,
'supAlLargo': supAlLargo,
'gSupIn': gSupIn,
'aSupIn': aSupIn,
'conTablasPunta': conTablasPunta,
'aSupPuntaIn': aSupPuntaIn,
'tablasInf': tablasInf,
'infAlLargo': infAlLargo,
'gInfIn': gInfIn,
'aInfIn': aInfIn,
'taconesLargo': taconesLargo,
'taconesAncho': taconesAncho,
'barroteAlLargo': barroteAlLargo,
'gTacIn': gTacIn,
'aTacIn': aTacIn,
'hTacIn': hTacIn,
'dosTiposTacon': dosTiposTacon,
'gTac2In': gTac2In,
'aTac2In': aTac2In,
'hTac2In': hTac2In,
'tablasEnlaceSup': tablasEnlaceSup,
'tablasEnlaceInf': tablasEnlaceInf,
'enlaceAlLargo': enlaceAlLargo,
'gAmarreIn': gAmarreIn,
'aAmarreIn': aAmarreIn,
'voladoAlaIn': voladoAlaIn,
'accPostesEsquina': accPostesEsquina,
'accAlturaPosteIn': accAlturaPosteIn,
'accLarguerosSup': accLarguerosSup,
'accGrapas': accGrapas,
'hMedidaInterior': hMedidaInterior,
'hTipoBase': hTipoBase,
'cPisoForro': cPisoForro,
'cLatForro': cLatForro,
'cCabForro': cCabForro,
'cTapaForro': cTapaForro,
'hLatPostes': hLatPostes,
'hLatTravesanos': hLatTravesanos,
'hLatDiagTipo': hLatDiagTipo,
'hLatDiagClaro': hLatDiagClaro,
'lDiagLatIn':
_leerEnPulgadas(lDiagLatCtrl.text, usarCm),
'hCabPostes': hCabPostes,
'hCabTravesanos': hCabTravesanos,
'hCabDiagTipo': hCabDiagTipo,
'lDiagCabIn':
_leerEnPulgadas(lDiagCabCtrl.text, usarCm),
'hConTapa': hConTapa,
'hTapaTablas': hTapaTablas,
'hTapaBarrotes': hTapaBarrotes,
'hTapaBarAlLargo': hTapaBarAlLargo,
});
                              String folioFinal = folioCtrl.text.trim();
                            if (!esEdicion) {
                              final existeFolio = await db.query(
                                'cotizaciones',
                                where: 'folio = ?',
                                whereArgs: [folioFinal],
                                limit: 1,
                              );
                              if (existeFolio.isNotEmpty) {
                                folioFinal =
                                    await _generarFolioCotizacionDiario();
                              }
                            }
final data = {
'folio': folioFinal,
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
'total_pt': ptFinal,
'costo_materiales': costoTotFinal,
'mano_obra': 0.0,
'transporte': flete,
'certificacion': certificado,
'utilidad_pct': margenPct,
'precio_propuesto': pPropFinal,
'precio_sin_iva': pUnitFinal,
'precio_100_499': pUnitFinal * 0.96,
'precio_500_mas': pUnitFinal * 0.92,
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
'Cotización guardada y actualizada'),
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
Text(
cliente,
style: const TextStyle(
fontSize: 16,
fontWeight: FontWeight.bold,
),
),
Text(
'${txt(c, 'nombre_proyecto')} (${numVal(c, 'largo_in')} x ${numVal(c, 'ancho_in')} x ${numVal(c, 'alto_in')} in) • ${cantLote.toStringAsFixed(0)} pzas',
style: TextStyle(color: Colors.grey.shade700),
),
const Divider(height: 18),
Text(
'Precio Unitario: ${_pesos(pUnit)} s/IVA - Total c/IVA: ${_pesos(totConIva)}',
style: const TextStyle(
fontSize: 14,
fontWeight: FontWeight.bold,
color: Colors.green,
),
),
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
icon: const Icon(Icons.inventory_2, size: 17),
label: const Text('Alta Modelo'),
onPressed: () =>
_darDeAltaModeloDesdeCotizacion(c),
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
