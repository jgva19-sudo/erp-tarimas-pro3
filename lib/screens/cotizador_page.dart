import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../db/db_helper.dart';
import '../theme/app_theme.dart';
import '../utils/calculos_madera.dart';
import '../utils/generador_pdf.dart';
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
    {'id': 'BASE_PALET', 'label': 'Base Palet', 'icono': Icons.pallet},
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

  Future<void> _asegurarColumnasCotizaciones() async {
    final db = await DBHelper.database;
    for (final sql in [
      'ALTER TABLE cotizaciones ADD COLUMN mano_obra REAL DEFAULT 0',
      'ALTER TABLE cotizaciones ADD COLUMN costo_materiales REAL DEFAULT 0',
      'ALTER TABLE cotizaciones ADD COLUMN total_pt REAL DEFAULT 0',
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
        const orden = ['BASE_PALET', 'LATERALES', 'FRENTES', 'TAPA'];
        final subA = _detectarSubensambleDesdeDetalle(txt(a, 'detalle_corte'));
        final subB = _detectarSubensambleDesdeDetalle(txt(b, 'detalle_corte'));
        return orden.indexOf(subA).compareTo(orden.indexOf(subB));
      });

      final largo = numVal(cotizacion, 'largo_in', def: 48);
      final ancho = numVal(cotizacion, 'ancho_in', def: 40);
      final alto = numVal(cotizacion, 'alto_in', def: 6);
      final tipo = txt(cotizacion, 'tipo_producto', def: 'TARIMA');

      final planoPrincipalBytes = await _renderizarWidgetPlano(
        Modelador3DTarima(
          largoIn: largo,
          anchoIn: ancho,
          altoIn: alto,
          tipoProducto: tipo,
          modoLaminaPdf: true,
        ),
        width: 780,
        height: 330,
      );

      final Map<String, Uint8List> planosSubensambles = {};
      final tipoUp = tipo.toUpperCase();
      if (tipoUp == 'HUACAL' || tipoUp == 'ESPECIAL') {
        for (final sub in ['BASE_PALET', 'LATERALES', 'CABECERAS', 'TAPA']) {
          final bytesSub = await _renderizarWidgetPlano(
            Modelador3DTarima(
              largoIn: largo,
              anchoIn: ancho,
              altoIn: alto,
              tipoProducto: tipo,
              subensambleActivo: sub,
            ),
            width: 420,
            height: 230,
          );
          if (bytesSub != null) {
            planosSubensambles[sub] = bytesSub;
          }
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
    final cantCtrl = TextEditingController(text: '50');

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
    final largoCtrl = TextEditingController(
      text: esEdicion ? numVal(cotizacionEditar, 'largo_in').toString() : '48',
    );
    final anchoCtrl = TextEditingController(
      text: esEdicion ? numVal(cotizacionEditar, 'ancho_in').toString() : '40',
    );
    final altoCtrl = TextEditingController(
      text: esEdicion ? numVal(cotizacionEditar, 'alto_in').toString() : '6',
    );

    String tipoProducto = esEdicion
        ? txt(cotizacionEditar, 'tipo_producto', def: 'TARIMA')
        : 'TARIMA';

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
        return {
          'mp_codigo': txt(e, 'mp_codigo'),
          'mp_nombre': txt(e, 'mp_nombre'),
          'unidad': numVal(e, 'pt_total') > 0 ? 'PT' : 'pza',
          'subensamble': _detectarSubensambleDesdeDetalle(det),
          'detalle_corte': det,
          'cantidad': numVal(e, 'cantidad'),
          'pie_tablar': numVal(e, 'pt_total'),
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
    final cantMatCtrl = TextEditingController(text: '1');
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setStateSheet) {
            final largoIn = CalculosMadera.parsearFraccion(largoCtrl.text);
            final anchoIn = CalculosMadera.parsearFraccion(anchoCtrl.text);
            final altoIn = CalculosMadera.parsearFraccion(altoCtrl.text);

            double totalPieTablar = 0.0;
            double costoMateriales = 0.0;
            for (final it in itemsMateriales) {
              totalPieTablar += numVal(it, 'pie_tablar');
              costoMateriales += numVal(it, 'subtotal');
            }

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

            final precio1 = (double.tryParse(precioElegidoCtrl.text) ?? 0) > 0
                ? double.parse(precioElegidoCtrl.text)
                : precioPropuesto;
            final precio100 = precio1 * 0.96;
            final precio500 = precio1 * 0.92;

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

            final gPreview = CalculosMadera.parsearFraccion(grosorMatCtrl.text);
            final aPreview = CalculosMadera.parsearFraccion(anchoMatCtrl.text);
            final lPreview = CalculosMadera.parsearFraccion(largoMatCtrl.text);
            final cPreview = CalculosMadera.parsearFraccion(cantMatCtrl.text);
            final ptPreview = esMaderaPT
                ? CalculosMadera.calcularPiesTablares(
                      gruesoIn: gPreview,
                      anchoIn: aPreview,
                      largoIn: lPreview,
                    ) *
                    cPreview
                : 0.0;

            final bool usaSubensambles =
                tipoProducto == 'HUACAL' || tipoProducto == 'ESPECIAL';
            final String tabActiva =
                usaSubensambles ? subensambleSel : 'BASE_PALET';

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

              final pt = esMaderaPT ? ptPreview : 0.0;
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
              final detalle = esMaderaPT
                  ? '$prefijoSub$rolTxt${grosorMatCtrl.text}" x ${anchoMatCtrl.text}" x ${largoMatCtrl.text}"'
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
                  'costo_unitario': costoBaseActual,
                  'subtotal': subtotal,
                });
                rolPiezaCtrl.clear();
              });
            }
            void sugerirDespieceSubensamble() {
              if (materiasPrimas.isEmpty) return;
              final L = largoIn > 0 ? largoIn : 90.5;
              final A = anchoIn > 0 ? anchoIn : 35.4;
              final H = altoIn > 0 ? altoIn : 54.3;

              Map<String, dynamic> buscarMp(List<String> prefijos) {
                for (final p in prefijos) {
                  for (final m in materiasPrimas) {
                    if (txt(m, 'codigo').toUpperCase().startsWith(p)) return m;
                  }
                }
                return materiasPrimas.first;
              }

              final mpPolin = buscarMp(['PO', 'BA']);
              final mpTabla = buscarMp(['TA']);
              final cPtPolin = _obtenerCostoBaseMaterial(mpPolin, true);
              final cPtTabla = _obtenerCostoBaseMaterial(mpTabla, true);

              void addAuto(
                String sub,
                Map<String, dynamic> mp,
                double cPt,
                String rol,
                double g,
                double a,
                double l,
                double cant,
              ) {
                final pt = CalculosMadera.calcularPiesTablares(
                      gruesoIn: g,
                      anchoIn: a,
                      largoIn: l,
                    ) *
                    cant;
                itemsMateriales.add({
                  'mp_codigo': txt(mp, 'codigo'),
                  'mp_nombre': txt(mp, 'nombre'),
                  'unidad': 'PT',
                  'subensamble': sub,
                  'detalle_corte':
                      '[$sub] $rol: ${g.toStringAsFixed(2)}" x ${a.toStringAsFixed(2)}" x ${l.toStringAsFixed(1)}"',
                  'cantidad': cant,
                  'pie_tablar': pt,
                  'costo_unitario': cPt,
                  'subtotal': pt * cPt,
                });
              }

              final target = tabActiva == 'TODOS' ? 'BASE_PALET' : tabActiva;
              setStateSheet(() {
                itemsMateriales
                    .removeWhere((it) => txt(it, 'subensamble') == target);

                if (target == 'BASE_PALET') {
                  addAuto('BASE_PALET', mpPolin, cPtPolin, 'Polín larguero',
                      3.5, 3.5, L, 3);
                  final numTablasSup = (L / 5.5).ceil().toDouble();
                  addAuto('BASE_PALET', mpTabla, cPtTabla, 'Cama superior',
                      0.75, 3.5, A, numTablasSup);
                  addAuto('BASE_PALET', mpTabla, cPtTabla, 'Patín inferior',
                      0.75, 3.5, A, 3);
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
                                : 'Ingeniería y Cotización desde Cero',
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
                            titulo: '1. Datos del Cliente y Proyecto',
                            icono: Icons.business,
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: folioCtrl,
                                        decoration: const InputDecoration(
                                          labelText: 'Folio',
                                          isDense: true,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      flex: 2,
                                      child: DropdownButtonFormField<String>(
                                        value: tipoProducto,
                                        decoration: const InputDecoration(
                                          labelText: 'Tipo de Estructura',
                                          isDense: true,
                                        ),
                                        items: const [
                                          DropdownMenuItem(
                                            value: 'TARIMA',
                                            child: Text('Tarima Industrial'),
                                          ),
                                          DropdownMenuItem(
                                            value: 'HUACAL',
                                            child: Text('Huacal / Embalaje'),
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
                                            if (v == 'HUACAL' &&
                                                altoCtrl.text == '6') {
                                              altoCtrl.text = '54.3';
                                            }
                                          });
                                        },
                                      ),
                                    ),
                                  ],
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
                                    hintText: 'Ej. Huacal Moto 230x90x138 cm',
                                    isDense: true,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          _seccionCard(
                            titulo: '2. Medidas Generales y Modelo 3D',
                            icono: Icons.view_in_ar,
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: largoCtrl,
                                        decoration: const InputDecoration(
                                          labelText: 'Largo (in)',
                                          isDense: true,
                                        ),
                                       onChanged: (v) => setStateSheet(() {}),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: TextField(
                                        controller: anchoCtrl,
                                        decoration: const InputDecoration(
                                          labelText: 'Ancho (in)',
                                          isDense: true,
                                        ),
                                        onChanged: (v) => setStateSheet(() {}),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: TextField(
                                        controller: altoCtrl,
                                        decoration: const InputDecoration(
                                          labelText: 'Alto (in)',
                                          isDense: true,
                                        ),
                                        onChanged: (v) => setStateSheet(() {}),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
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
                                      altoIn: altoIn > 0 ? altoIn : 6,
                                      tipoProducto: tipoProducto,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          _seccionCard(
                            titulo: usaSubensambles
                                ? '3. Ingeniería de Despiece por Subensamble'
                                : '3. Materias Primas y Cortes (Base Tarima)',
                            icono: Icons.carpenter,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (usaSubensambles) ...[
                                  SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      children: _subensamblesConfig.map((tab) {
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
                                              onSelected: (_) {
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
                                  if (tabActiva != 'TODOS')
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: TextButton.icon(
                                        onPressed: sugerirDespieceSubensamble,
                                        icon: const Icon(Icons.auto_fix_high,
                                            size: 16),
                                        label: Text(
                                          'Autogenerar cortes para $tabActiva',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ),
                                    ),
                                  const SizedBox(height: 4),
                                ],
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
                                      labelText: 'Materia Prima',
                                      isDense: true,
                                    ),
                                    items: materiasPrimas.map((m) {
                                      final u = _obtenerUnidad(m);
                                      final cBase = _obtenerCostoBaseMaterial(
                                          m, u == 'PT');
                                      return DropdownMenuItem<int>(
                                        value: intVal(m, 'id'),
                                        child: Text(
                                          '${txt(m, 'codigo')} - ${txt(m, 'nombre')} (${_pesos(cBase)}/$u)',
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
                                          if (g > 0) {
                                            grosorMatCtrl.text = g.toString();
                                          }
                                          if (a > 0) {
                                            anchoMatCtrl.text = a.toString();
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
                                        'Función / Nombre de Pieza (Opcional)',
                                    hintText:
                                        'Ej. Larguero, Polín, Poste, Diagonal, Tapa',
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
                                          decoration: const InputDecoration(
                                            labelText: 'Grosor (in)',
                                            hintText: '3/4',
                                            isDense: true,
                                          ),
                                          onChanged: (_) =>
                                              setStateSheet(() {}),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: TextField(
                                          controller: anchoMatCtrl,
                                          decoration: const InputDecoration(
                                            labelText: 'Ancho (in)',
                                            hintText: '3 1/2',
                                            isDense: true,
                                          ),
                                          onChanged: (_) =>
                                              setStateSheet(() {}),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: TextField(
                                          controller: largoMatCtrl,
                                          decoration: const InputDecoration(
                                            labelText: 'Largo (in)',
                                            hintText: '40',
isDense: true,
),
onChanged: (v) => setStateSheet(() {}),
),
),
],
),
const SizedBox(height: 8),
],
Row(
children: [
SizedBox(
width: 110,
child: TextField(
controller: cantMatCtrl,
decoration: const InputDecoration(
labelText: 'Piezas / Cant',
isDense: true,
),
onChanged: (v) => setStateSheet(() {}),
),
),
const SizedBox(width: 10),
Expanded(
child: Text(
esMaderaPT
? 'Consumo: ${ptPreview.toStringAsFixed(3)} PT (${_pesos(ptPreview * costoBaseActual)})'
: 'Costo unit: ${_pesos(costoBaseActual)} / $unidadActual',
style: const TextStyle(
fontWeight: FontWeight.w600,
color: AppTheme.verdeBosque,
fontSize: 12.5,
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
                                          '${txt(it, 'detalle_corte')} • ${numVal(it, 'pie_tablar').toStringAsFixed(2)} PT',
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
                                      Text(
                                        'Total General: ${totalPieTablar.toStringAsFixed(2)} PT',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold),
                                      ),
                                      Text(
                                        'Materiales: ${_pesos(costoMateriales)}',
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
                                          labelText: 'Transporte / Flete (\$)',
                                          isDense: true,
                                        ),
                                        onChanged: (v) => setStateSheet(() {}),
                                      ),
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
                            titulo: '5. Margen Deseado y Precios por Volumen',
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
                                        'Costo Total de Producción:',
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
                                          labelText: 'Precio Venta Elegido (\$)',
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
                                Row(
                                  children: [
                                    _precioVolumenChip(
                                        '1-99 pzas', precio1, Colors.green),
                                    const SizedBox(width: 6),
                                    _precioVolumenChip(
                                        '100-499 pzas', precio100, Colors.blue),
                                    const SizedBox(width: 6),
                                    _precioVolumenChip(
                                        '500+ pzas', precio500, Colors.indigo),
                                  ],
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
                          final imp =
                              CalculosMadera.calcularImpuestos(precio1);
                          final data = {
                            'folio': folioCtrl.text.trim(),
                            'fecha': DateFormat('yyyy-MM-dd')
                                .format(DateTime.now()),
                            'cliente_nombre': clienteCtrl.text.trim(),
                            'nombre_proyecto': proyectoCtrl.text.trim(),
                            'tipo_producto': tipoProducto,
                            'largo_in': largoIn > 0 ? largoIn : 48.0,
                            'ancho_in': anchoIn > 0 ? anchoIn : 40.0,
                            'alto_in': altoIn > 0 ? altoIn : 6.0,
                            'total_pt': totalPieTablar,
                            'costo_materiales': costoMateriales,
                            'mano_obra': manoObra,
                            'transporte': flete,
                            'certificacion': certificado,
                            'utilidad_pct': margenPct,
                            'precio_propuesto': precioPropuesto,
                            'precio_sin_iva': precio1,
                            'precio_100_499': precio100,
                            'precio_500_mas': precio500,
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
                                where: 'cotizacion_id = ?', whereArgs: [cotId]);
                          } else {
                            cotId = await _guardarSeguro('cotizaciones', data);
                          }
                          for (final it in itemsMateriales) {
                            await db.insert('cotizacion_items', {
                              'cotizacion_id': cotId,
                              'mp_codigo': txt(it, 'mp_codigo'),
                              'mp_nombre': txt(it, 'mp_nombre'),
                              'detalle_corte': txt(it, 'detalle_corte'),
                              'cantidad': numVal(it, 'cantidad'),
                              'pt_total': numVal(it, 'pie_tablar'),
                              'costo_unitario': numVal(it, 'costo_unitario'),
                              'subtotal': numVal(it, 'subtotal'),
                            });
                          }
                          await NubeSync.sincronizarAhora();
                          if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                          await _cargarCotizaciones();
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

  Widget _precioVolumenChip(String rango, double precio, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          children: [
            Text(rango,
                style: TextStyle(
                    fontSize: 11, fontWeight: FontWeight.w600, color: color)),
            Text(_pesos(precio),
                style: TextStyle(
                    fontSize: 13, fontWeight: FontWeight.bold, color: color)),
          ],
        ),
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
                    final p1 = numVal(c, 'precio_sin_iva');
                    final p100 = numVal(c, 'precio_100_499');
                    final p500 = numVal(c, 'precio_500_mas');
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
                              '${txt(c, 'nombre_proyecto')} (${numVal(c, 'largo_in')}" x ${numVal(c, 'ancho_in')}" x ${numVal(c, 'alto_in')}")',
                              style: TextStyle(color: Colors.grey.shade700),
                            ),
                            const Divider(height: 18),
                            Text('1-99 pzas: ${_pesos(p1)}',
                                style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.green)),
                            Text(
'100-499: ${_pesos(p100)} • 500+: ${_pesos(p500)} (s/IVA)',
style: const TextStyle(
fontSize: 12, color: Colors.blueGrey),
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
