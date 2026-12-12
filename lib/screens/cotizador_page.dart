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
    {'id': 'BASE_PALET', 'label': 'Base Tarima', 'icono': Icons.pallet},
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
        condiciones_pago TEXT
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
            final res = await db.query('cotizaciones', orderBy: 'fecha DESC, folio DESC, id DESC');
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
    if (upper.startsWith('[BASE_PALET]')) return 'BASE_PALET';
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

      final largo = numVal(cotizacion, 'largo_in', def: 48);
      final ancho = numVal(cotizacion, 'ancho_in', def: 40);
      final alto = numVal(cotizacion, 'alto_in', def: 6);
      final tipo = txt(cotizacion, 'tipo_producto', def: 'TARIMA');

      final tieneAccesorios = items.any((it) =>
          _detectarSubensambleDesdeDetalle(txt(it, 'detalle_corte')) ==
          'ACCESORIOS');

           final planoPrincipalBytes = await _renderizarWidgetPlano(
        Modelador3DTarima(
          largoIn: largo,
          anchoIn: ancho,
          altoIn: alto,
          tipoProducto: tipo,
          conSaques: tipo.toUpperCase().contains('SAQUE'),
          modoLaminaPdf: true,
          accPostesEsquina: tieneAccesorios,
          accLarguerosSup: tieneAccesorios,
          accGrapas: tieneAccesorios,
          itemsDespiece: items,
        ),
        width: 780,
        height: 330,
      );


      final Map<String, Uint8List> planosSubensambles = {};
      final tipoUp = tipo.toUpperCase();
      final List<String> subsACapturar = [];
      if (tipoUp == 'HUACAL' || tipoUp == 'CAJA' || tipoUp == 'ESPECIAL') {
        subsACapturar
            .addAll(['BASE_PALET', 'LATERALES', 'CABECERAS', 'TAPA']);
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
            subensambleActivo: sub,
            accPostesEsquina: tieneAccesorios,
            accLarguerosSup: tieneAccesorios,
            accGrapas: tieneAccesorios,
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
    bool usarCm = false;

    final folioCtrl = TextEditingController(
      text: esEdicion
          ? txt(cotizacionEditar, 'folio')
          : 'COT-${DateFormat('yyMMddHHmm').format(DateTime.now())}',
    );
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
    final largoCtrl = TextEditingController(
      text: esEdicion ? numVal(cotizacionEditar, 'largo_in').toString() : '48',
    );
    final anchoCtrl = TextEditingController(
      text: esEdicion ? numVal(cotizacionEditar, 'ancho_in').toString() : '40',
    );
    final altoCtrl = TextEditingController(
      text: esEdicion ? numVal(cotizacionEditar, 'alto_in').toString() : '5.5',
    );

    String tipoProducto = esEdicion
        ? txt(cotizacionEditar, 'tipo_producto', def: 'TARIMA')
        : 'TARIMA';

    int tablasSup = 6;
    int tablasInf = 3;
    int taconesFrontales = 3;
    int filasHaciaAtras = 3;
    bool entrelazarSup = true;
    bool entrelazarInf = true;
    bool conDiagonales = true;

    bool accPostesEsquina = false;
    final accAlturaPosteCtrl = TextEditingController(text: '30');
    bool accLarguerosSup = false;
    bool accGrapas = false;

    String unidadTransSel =
        IngenieriaTarimas.unidadesTransporte.keys.first;

    final manoObraCtrl = TextEditingController(
      text: esEdicion
          ? numVal(cotizacionEditar, 'mano_obra').toStringAsFixed(2)
          : '25.00',
    );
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
        if (subDet == 'ACCESORIOS') {
          accPostesEsquina = true;
          accLarguerosSup = true;
          accGrapas = true;
        }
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
      text: (primeraMp != null && numVal(primeraMp, 'grueso_in') > 0)
          ? numVal(primeraMp, 'grueso_in').toString()
          : '3/4',
    );
    final anchoMatCtrl = TextEditingController(
      text: (primeraMp != null && numVal(primeraMp, 'ancho_in') > 0)
          ? numVal(primeraMp, 'ancho_in').toString()
          : '3 1/2',
    );
    final largoMatCtrl = TextEditingController(text: '40');
    final largoMadreCtrl = TextEditingController(
      text: (primeraMp != null && numVal(primeraMp, 'largo_in') > 0)
          ? numVal(primeraMp, 'largo_in').toString()
          : '96',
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
              final lIn = _leerEnPulgadas(largoCtrl.text, usarCm);
              final aIn = _leerEnPulgadas(anchoCtrl.text, usarCm);
              final hIn = _leerEnPulgadas(altoCtrl.text, usarCm);
              final pIn = _leerEnPulgadas(accAlturaPosteCtrl.text, usarCm);
              final gM = _leerEnPulgadas(grosorMatCtrl.text, usarCm);
              final aM = _leerEnPulgadas(anchoMatCtrl.text, usarCm);
              final lM = _leerEnPulgadas(largoMatCtrl.text, usarCm);
              final lMad = _leerEnPulgadas(largoMadreCtrl.text, usarCm);

              setStateSheet(() {
                usarCm = nuevoUsarCm;
                largoCtrl.text = _formatearUnidad(lIn, usarCm);
                anchoCtrl.text = _formatearUnidad(aIn, usarCm);
                altoCtrl.text = _formatearUnidad(hIn, usarCm);
                accAlturaPosteCtrl.text = _formatearUnidad(pIn, usarCm);
                grosorMatCtrl.text = _formatearUnidad(gM, usarCm);
                anchoMatCtrl.text = _formatearUnidad(aM, usarCm);
                largoMatCtrl.text = _formatearUnidad(lM, usarCm);
                largoMadreCtrl.text = _formatearUnidad(lMad, usarCm);
              });
            }

            final largoIn = _leerEnPulgadas(largoCtrl.text, usarCm);
            final anchoIn = _leerEnPulgadas(anchoCtrl.text, usarCm);
            final altoIn = _leerEnPulgadas(altoCtrl.text, usarCm);
            final accAlturaPosteIn =
                _leerEnPulgadas(accAlturaPosteCtrl.text, usarCm);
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
              taconesFrontales: taconesFrontales,
              filasHaciaAtras: filasHaciaAtras,
              entrelazarSup: entrelazarSup,
              entrelazarInf: entrelazarInf,
              conDiagonales: conDiagonales,
              accPostesEsquina: accPostesEsquina,
              accAlturaPosteIn: accAlturaPosteIn,
              accLarguerosSup: accLarguerosSup,
              piesTablaresCotizados: totalPieTablar,
            );

            final manoObra = double.tryParse(manoObraCtrl.text) ?? 0.0;
            final flete = double.tryParse(fleteCtrl.text) ?? 0.0;
            final certificado = double.tryParse(certificadoCtrl.text) ?? 0.0;
            final costoTotal =
                costoMateriales + manoObra + flete + certificado;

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

            Map<String, dynamic>? mpActual;
            if (mpSeleccionadaId != null) {
              for (final m in materiasPrimas) {
                if (intVal(m, 'id') == mpSeleccionadaId) {
                  mpActual = m;
                  break;
                }
              }
            }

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
              if (esHuacalOCaja) return true;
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
                  'mp_codigo': txt(mpActual!, 'codigo'),
                  'mp_nombre': txt(mpActual!, 'nombre'),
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
            void sugerirDespieceSubensamble() {
              if (materiasPrimas.isEmpty) return;
              final L = largoIn > 0 ? largoIn : 48.0;
              final A = anchoIn > 0 ? anchoIn : 40.0;
              final H = altoIn > 0 ? altoIn : 36.0;

              Map<String, dynamic> buscarMp(List<String> prefijos) {
                for (final p in prefijos) {
                  for (final m in materiasPrimas) {
                    if (txt(m, 'codigo').toUpperCase().startsWith(p)) return m;
                  }
                }
                return materiasPrimas.first;
              }

              final mpPolin = buscarMp(['PO', 'BA']);
              final mpBarrote = buscarMp(['BA', 'PO']);
              final mpTabla = buscarMp(['TA']);
              final mpClavo = buscarMp(['CLA', 'GRA']);

              final cPtPolin = _obtenerCostoBaseMaterial(mpPolin, true);
              final cPtBarrote = _obtenerCostoBaseMaterial(mpBarrote, true);
              final cPtTabla = _obtenerCostoBaseMaterial(mpTabla, true);

              void addAuto(
                String sub,
                Map<String, dynamic> mp,
                double cPt,
                String rol,
                double g,
                double a,
                double lCorte,
                double cant,
              ) {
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
                  'costo_unitario': cPt,
                  'subtotal': ptTot * cPt,
                });
              }

              final target = tabActiva == 'TODOS' ? 'BASE_PALET' : tabActiva;
              final esTarimaTacon = tipoUp.contains('TACON');

              setStateSheet(() {
                itemsMateriales
                    .removeWhere((it) => txt(it, 'subensamble') == target);

                if (target == 'BASE_PALET') {
                  if (esTarimaTacon) {
                    final totalTacones =
                        (taconesFrontales * filasHaciaAtras).toDouble();
                    addAuto('BASE_PALET', mpPolin, cPtPolin,
                        'Tacón bloque (trozo polín)', 3.5, 3.5, 4.0, totalTacones);
                    if (entrelazarSup) {
                      addAuto('BASE_PALET', mpTabla, cPtTabla,
                          'Amarre superior tacones', 0.75, 3.5, L,
                          taconesFrontales.toDouble());
                    }
                    if (entrelazarInf && tablasInf > 0) {
                      addAuto('BASE_PALET', mpTabla, cPtTabla,
                          'Amarre inferior tacones', 0.75, 3.5, L,
                          taconesFrontales.toDouble());
                    }
                  } else {
                    addAuto('BASE_PALET', mpBarrote, cPtBarrote,
                        'Barrote / Larguero corrido', 1.75, 3.5, L,
                        taconesFrontales.toDouble());
                  }
                  addAuto('BASE_PALET', mpTabla, cPtTabla, 'Tabla cama superior',
                      0.75, 3.5, A, tablasSup.toDouble());
                  if (tablasInf > 0) {
                    addAuto('BASE_PALET', mpTabla, cPtTabla,
                        'Tabla patín inferior', 0.75, 3.5, A,
                        tablasInf.toDouble());
                  }
                  if (_obtenerUnidad(mpClavo) != 'PT') {
                    final cantClavos =
                        ((tablasSup + tablasInf) * taconesFrontales * 2)
                            .toDouble();
                    final cClavo = _obtenerCostoBaseMaterial(mpClavo, false);
                    itemsMateriales.add({
                      'mp_codigo': txt(mpClavo, 'codigo'),
                      'mp_nombre': txt(mpClavo, 'nombre'),
                      'unidad': _obtenerUnidad(mpClavo),
                      'subensamble': 'BASE_PALET',
                      'detalle_corte': '[BASE_PALET] Fijación armado base',
                      'cantidad': cantClavos,
                      'pie_tablar': 0.0,
                      'pt_merma': 0.0,
                      'largo_madre_in': 0.0,
                      'costo_unitario': cClavo,
                      'subtotal': cantClavos * cClavo,
                    });
                  }
                } else if (target == 'ACCESORIOS') {
                  final hPoste = accAlturaPosteIn > 0 ? accAlturaPosteIn : 30.0;
                  addAuto('ACCESORIOS', mpPolin, cPtPolin,
                      'Poste esquinero interior caja', 3.5, 3.5, hPoste, 4);
                  if (accLarguerosSup) {
                    addAuto('ACCESORIOS', mpTabla, cPtTabla,
                        'Larguero techo/lateral caja', 0.75, 3.5, L, 2);
                    addAuto('ACCESORIOS', mpTabla, cPtTabla,
                        'Travesaño techo/frente caja', 0.75, 3.5, A, 2);
                  }
                } else if (target == 'LATERALES') {
                  addAuto('LATERALES', mpTabla, cPtTabla,
                      'Larguero horiz. (2 lados)', 0.75, 3.5, L, 6);
                  addAuto('LATERALES', mpTabla, cPtTabla,
                      'Poste vertical (2 lados)', 0.75, 3.5, H, 8);
                  addAuto('LATERALES', mpTabla, cPtTabla,
                      'Diagonal refuerzo (2 lados)', 0.75, 3.5, (H * 1.15), 4);
                } else if (target == 'FRENTES') {
                  addAuto('FRENTES', mpTabla, cPtTabla,
                      'Travesaño horiz. (2 frentes)', 0.75, 3.5, A, 6);
                  addAuto('FRENTES', mpTabla, cPtTabla,
                      'Poste vertical (2 frentes)', 0.75, 3.5, H, 6);
                } else if (target == 'TAPA') {
                  addAuto('TAPA', mpTabla, cPtTabla, 'Larguero tapa', 0.75, 3.5,
                      L, 4);
                  addAuto('TAPA', mpTabla, cPtTabla, 'Travesaño tapa', 0.75,
                      3.5, A, 4);
                }
              });
            }

            final sufijoU = usarCm ? 'cm' : 'in';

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
                                      child: Text('Tarima de Barrote / Larguero'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'TARIMA TACON',
                                      child: Text('Tarima de Tacón / Bloque (4 vías)'),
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
                                    hintText: 'Ej. Tarima 48x40 c/Refuerzo Caja',
                                    isDense: true,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          _seccionCard(
                            titulo: '2. Ingeniería Estructural, Amarres y 3D',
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
                                    SegmentedButton<bool>(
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
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    _contadorMini('Tablas Sup.', tablasSup, (n) {
                                      setStateSheet(
                                          () => tablasSup = n.clamp(2, 14));
                                    }),
                                    _contadorMini('Tablas Inf.', tablasInf, (n) {
                                      setStateSheet(
                                          () => tablasInf = n.clamp(0, 8));
                                    }),
                                    _contadorMini(
                                        tipoUp.contains('TACON')
                                            ? 'Tacones Frente'
                                            : 'Barrotes',
                                        taconesFrontales, (n) {
                                      setStateSheet(() =>
                                          taconesFrontales = n.clamp(2, 5));
                                    }),
                                    if (tipoUp.contains('TACON')) ...[
                                      _contadorMini('Filas Fondo',
                                          filasHaciaAtras, (n) {
                                        setStateSheet(() =>
                                            filasHaciaAtras = n.clamp(2, 5));
                                      }),
                                      FilterChip(
                                        selected: entrelazarSup,
                                        label: const Text('Amarre Sup. Tacón',
                                            style: TextStyle(fontSize: 11.5)),
                                        onSelected: (v) => setStateSheet(
                                            () => entrelazarSup = v),
                                      ),
                                      FilterChip(
                                        selected: entrelazarInf,
                                        label: const Text('Amarre Inf. Tacón',
                                            style: TextStyle(fontSize: 11.5)),
                                        onSelected: (v) => setStateSheet(
                                            () => entrelazarInf = v),
                                      ),
                                    ],
                                  ],
                                ),
                                if (!esHuacalOCaja) ...[
                                  const Divider(height: 16),
                                  SwitchListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    title: const Text(
                                      'Accesorios para Caja de Cartón (4 Postes Esquineros)',
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12.5),
                                    ),
                                    subtitle: const Text(
                                      'Refuerza esquinas interiores para estiba pesada',
                                      style: TextStyle(fontSize: 11),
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
                                  if (accPostesEsquina) ...[
                                    Row(
                                      children: [
                                        SizedBox(
                                          width: 130,
                                          child: TextField(
                                            controller: accAlturaPosteCtrl,
                                            decoration: InputDecoration(
                                              labelText: 'Alto Poste ($sufijoU)',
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
                                            contentPadding: EdgeInsets.zero,
                                            title: const Text(
                                              'Marco Techo/Laterales',
                                              style: TextStyle(fontSize: 11.5),
                                            ),
                                            value: accLarguerosSup,
                                            onChanged: (v) => setStateSheet(
                                                () => accLarguerosSup =
                                                    v ?? false),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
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
height: 210,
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
altoIn: altoIn > 0 ? altoIn : 5.5,
tipoProducto: tipoProducto,
tablasSup: tablasSup,
tablasInf: tablasInf,
taconesFrontales: taconesFrontales,
filasHaciaAtras: filasHaciaAtras,
entrelazarSup: entrelazarSup,
entrelazarInf: entrelazarInf,
accPostesEsquina: accPostesEsquina,
accAlturaPosteIn: accAlturaPosteIn > 0
? accAlturaPosteIn
: 30,
accLarguerosSup: accLarguerosSup,
accGrapas: accGrapas,
),
),
),
],
),
),
const SizedBox(height: 14),
                                                    _seccionCard(
                            titulo: usaSubensambles
                                ? '3. Despiece por Subensamble y Cortes'
                                : '3. Despiece de Tarima (Cortes y Merma)',
                            icono: Icons.carpenter,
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
                                  const SizedBox(height: 6),
                                ],
                                if (tabActiva != 'TODOS')
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: TextButton.icon(
                                      onPressed: sugerirDespieceSubensamble,
                                      icon: const Icon(Icons.auto_fix_high,
                                          size: 16),
                                      label: Text(
                                        'Autogenerar cortes ($tabActiva)',
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ),
                                  ),
                                if (materiasPrimas.isEmpty)
                                  const Text(
                                    'No hay materias primas registradas.',
                                    style: TextStyle(color: Colors.red),
                                  )
                                else
                                  DropdownButtonFormField<int>(
                                    value: mpSeleccionadaId,
                                    isExpanded: true,
                                    decoration: const InputDecoration(
                                      labelText: 'Materia Prima (Almacén)',
                                      isDense: true,
                                    ),
                                    items: materiasPrimas.map((m) {
                                      final u = _obtenerUnidad(m);
                                      final cBase = _obtenerCostoBaseMaterial(
                                          m, u == 'PT');
                                      final lDb = numVal(m, 'largo_in');
                                      final infoLargo = (u == 'PT' && lDb > 0)
                                          ? ' • Madre ${lDb.toStringAsFixed(0)}"'
                                          : '';
                                      return DropdownMenuItem<int>(
                                        value: intVal(m, 'id'),
                                        child: Text(
                                          '${txt(m, 'codigo')} - ${txt(m, 'nombre')} (${_pesos(cBase)}/$u$infoLargo)',
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      );
                                    }).toList(),
                                    onChanged: (id) {
                                      if (id == null) return;
                                      final sel = materiasPrimas.firstWhere(
                                        (e) => intVal(e, 'id') == id,
                                      );
                                      setStateSheet(() {
                                        mpSeleccionadaId = id;
                                        if (_obtenerUnidad(sel) == 'PT') {
                                          final g = numVal(sel, 'grueso_in');
                                          final a = numVal(sel, 'ancho_in');
                                          final lDb = numVal(sel, 'largo_in');
                                          if (g > 0) {
                                            grosorMatCtrl.text =
                                                _formatearUnidad(g, usarCm);
                                          }
                                          if (a > 0) {
                                            anchoMatCtrl.text =
                                                _formatearUnidad(a, usarCm);
                                          }
                                          if (lDb > 0) {
                                            largoMadreCtrl.text =
                                                _formatearUnidad(lDb, usarCm);
                                          }
                                        }
                                      });
                                    },
                                  ),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: rolPiezaCtrl,
                                  decoration: const InputDecoration(
                                    labelText:
                                        'Nombre / Función de Pieza (Opcional)',
                                    hintText:
                                        'Ej. Tacón, Amarre Tacón, Poste Caja',
                                    isDense: true,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                if (esMaderaPT) ...[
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
const SizedBox(width: 6),
Expanded(
child: TextField(
controller: largoMadreCtrl,
decoration: InputDecoration(
labelText: 'Madre ($sufijoU)',
isDense: true,
),
onChanged: (v) =>
setStateSheet(() {}),
),
),
],
),
const SizedBox(height: 8),
],
                                                                Row(
                                  children: [
                                    SizedBox(
                                      width: 95,
                                      child: TextField(
                                        controller: cantMatCtrl,
                                        decoration: const InputDecoration(
                                          labelText: 'Cant. Pzas',
                                          isDense: true,
                                        ),
                                        onChanged: (v) => setStateSheet(() {}),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        esMaderaPT
                                            ? '$cortesPorMadrePrev c/madre (${madresUsadasPrev.toStringAsFixed(2)} pzas madre)\nConsumo: ${ptTotalPreview.toStringAsFixed(2)} PT (Merma: ${ptMermaPreview.toStringAsFixed(2)} PT)'
                                            : 'Costo unit: ${_pesos(costoBaseActual)} / $unidadActual',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          color: AppTheme.verdeBosque,
                                          fontSize: 11.5,
                                        ),
                                      ),
                                    ),
                                    ElevatedButton.icon(
                                      onPressed: agregarMaterialALista,
                                      icon: const Icon(Icons.add, size: 18),
                                      label: const Text('Agregar'),
                                    ),
                                  ],
                                ),
                                const Divider(height: 22),
                                if (itemsFiltrados.isEmpty)
                                  Center(
                                    child: Padding(
                                      padding: const EdgeInsets.all(10),
                                      child: Text(
                                        usaSubensambles && tabActiva != 'TODOS'
                                            ? 'Sin piezas capturadas en $tabActiva. Agrega cortes o usa "Autogenerar".'
                                            : 'Agrega maderas, clavos o insumos para calcular el costo.',
                                        textAlign: TextAlign.center,
                                        style:
                                            const TextStyle(color: Colors.grey),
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
                                          '${numVal(it, 'cantidad')}x ${txt(it, 'mp_nombre')}',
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
                                if (usaSubensambles &&
                                    tabActiva != 'TODOS' &&
                                    itemsFiltrados.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: Colors.amber.shade50,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                          color: Colors.amber.shade300),
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          'Subtotal $tabActiva: ${ptSubensamble.toStringAsFixed(2)} PT',
                                          style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600),
                                        ),
                                        Text(
                                          _pesos(costoSubensamble),
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                            color: AppTheme.maderaAmbar,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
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
                            titulo: '4. Mano de Obra, Transporte y Certificado',
                            icono: Icons.local_shipping,
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: manoObraCtrl,
                                        keyboardType: TextInputType.number,
                                        decoration: const InputDecoration(
                                          labelText: 'Mano de Obra (\$)',
                                          isDense: true,
                                        ),
                                        onChanged: (v) => setStateSheet(() {}),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: TextField(
                                        controller: fleteCtrl,
                                        keyboardType: TextInputType.number,
                                        decoration: const InputDecoration(
                                          labelText: 'Flete x Pieza (\$)',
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
                                      child: DropdownButtonFormField<String>(
                                        value: unidadTransSel,
                                        isExpanded: true,
                                        decoration: const InputDecoration(
                                          labelText: 'Cubicaje Transporte',
                                          isDense: true,
                                        ),
                                        items: IngenieriaTarimas
                                            .unidadesTransporte.keys
                                            .map((u) =>
                                                DropdownMenuItem<String>(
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
                                const SizedBox(height: 10),
                                TextField(
                                  controller: certificadoCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Certificado NIMF-15 / HT (\$)',
                                    isDense: true,
                                  ),
                                  onChanged: (v) => setStateSheet(() {}),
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
                                        'Costo Base Producción (x pza):',
                                        style: TextStyle(
                                            fontWeight: FontWeight.bold),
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
                                          labelText: 'Precio Unit. Formal (\$)',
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
                              'alto_in': altoIn > 0 ? altoIn : 5.5,
                              'total_pt': totalPieTablar,
                              'costo_materiales': costoMateriales,
                              'mano_obra': manoObra,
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

  Widget _contadorMini(
      String titulo, int valor, void Function(int) alCambiar) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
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
