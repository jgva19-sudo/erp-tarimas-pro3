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
  double _calcularPieTablar({
    required double grosorIn,
    required double anchoIn,
    required double largoIn,
    required int cantidad,
  }) {
    return ((grosorIn * anchoIn * largoIn) / 144.0) * cantidad;
  }

  String _obtenerUnidad(Map<String, dynamic> mp) {
    final u = (mp['unidad']?.toString() ?? '').trim();
    if (u.isNotEmpty) return u;
    final cod = (mp['codigo']?.toString() ?? '').toUpperCase();
    if (cod.startsWith('TA') || cod.startsWith('PO') || cod.startsWith('BA')) {
      return 'PT';
    }
    return 'pza';
  }

  Future<Map<String, String>> _obtenerEmpresa() async {
    try {
      final db = await DBHelper.database;
      final emp = await db.query('empresa', limit: 1);
      if (emp.isNotEmpty) {
        final e = emp.first;
        return {
          'nombre': e['nombre']?.toString() ?? 'TARIMAS Y EMBALAJES',
          'rfc': e['rfc']?.toString() ?? '',
          'telefono': e['telefono']?.toString() ?? '',
          'direccion': e['direccion']?.toString() ?? '',
          'correo': e['correo']?.toString() ?? '',
          'logo_base64': e['logo_base64']?.toString() ?? '',
        };
      }
    } catch (_) {}
    return {
      'nombre': 'TARIMAS Y EMBALAJES',
      'rfc': '',
      'telefono': '',
      'direccion': '',
      'correo': '',
      'logo_base64': '',
    };
  }

  Future<void> _capturarYExportarPdf(
    Map<String, dynamic> cotizacion, {
    bool compartir = false,
  }) async {
    if (_accionEnCurso) return;
    setState(() => _accionEnCurso = true);
    try {
      final empresa = await _obtenerEmpresa();
      final planoKey = GlobalKey();
      final largo = numVal(cotizacion, 'largo_in', def: 48);
      final ancho = numVal(cotizacion, 'ancho_in', def: 40);
      final alto = numVal(cotizacion, 'alto_in', def: 6);
      final tipo = txt(cotizacion, 'tipo_producto', def: 'TARIMA');

      Uint8List? planoBytes;
      if (mounted) {
        final overlay = Overlay.of(context);
        final entry = OverlayEntry(
          builder: (_) => Positioned(
            left: -2000,
            top: -2000,
            child: Material(
              color: Colors.white,
              child: RepaintBoundary(
                key: planoKey,
                child: SizedBox(
                  width: 680,
                  height: 360,
                  child: Modelador3DTarima(
                    largoIn: largo,
                    anchoIn: ancho,
                    altoIn: alto,
                    tipoProducto: tipo,
                    modoPlanoTecnico: true,
                  ),
                ),
              ),
            ),
          ),
        );
        overlay.insert(entry);
        await Future.delayed(const Duration(milliseconds: 120));
        try {
          final boundary =
              planoKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
          if (boundary != null) {
            final image = await boundary.toImage(pixelRatio: 2.0);
            final byteData =
                await image.toByteData(format: ui.ImageByteFormat.png);
            planoBytes = byteData?.buffer.asUint8List();
          }
        } catch (_) {}
        entry.remove();
      }

      if (compartir) {
        await GeneradorPdf.compartirCotizacion(
          cotizacion: cotizacion,
          empresa: empresa,
          planoBytes: planoBytes,
        );
      } else {
        await GeneradorPdf.imprimirOVerCotizacion(
          cotizacion: cotizacion,
          empresa: empresa,
          planoBytes: planoBytes,
        );
      }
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
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Generar Orden de Producción'),
        content: Text(
          '¿Deseas crear una Orden de Producción a partir de la cotización #${txt(c, 'folio')} (${txt(c, 'cliente')})?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Crear Orden'),
          ),
        ],
      ),
    );
    if (confirmar != true) return;

    try {
      final db = await DBHelper.database;
      final folio =
          'OP-${DateFormat('yyMMddHHmm').format(DateTime.now())}';
      await db.insert('ordenes_trabajo', {
        'folio': folio,
        'cliente': txt(c, 'cliente'),
        'producto': txt(c, 'nombre_proyecto'),
        'tipo_producto': txt(c, 'tipo_producto', def: 'TARIMA'),
        'largo_in': numVal(c, 'largo_in'),
        'ancho_in': numVal(c, 'ancho_in'),
        'alto_in': numVal(c, 'alto_in'),
        'cantidad': 1,
        'precio_unitario': numVal(c, 'precio_elegido'),
        'materiales_json': txt(c, 'materiales_json', def: '[]'),
        'estatus': 'PENDIENTE',
        'fecha': DateFormat('yyyy-MM-dd').format(DateTime.now()),
        'notas': 'Generada desde Cotización #${txt(c, 'folio')}',
      });
      await NubeSync.sincronizarTodo();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Orden $folio creada correctamente')),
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
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final db = await DBHelper.database;
    await db.delete('cotizaciones', where: 'id = ?', whereArgs: [id]);
    await _cargarCotizaciones();
  }

  Future<void> _abrirFormularioCotizacion({
    Map<String, dynamic>? cotizacionEditar,
  }) async {
    final db = await DBHelper.database;
    final materiasPrimas =
        await db.query('materia_prima', orderBy: 'nombre ASC');
    final clientes = await db.query('clientes', orderBy: 'nombre ASC');

    if (!mounted) return;

    final esEdicion = cotizacionEditar != null;
    final folioCtrl = TextEditingController(
      text: esEdicion
          ? txt(cotizacionEditar, 'folio')
          : 'COT-${DateFormat('yyMMddHHmm').format(DateTime.now())}',
    );
    final clienteCtrl = TextEditingController(
      text: esEdicion ? txt(cotizacionEditar, 'cliente') : '',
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
          ? numVal(cotizacionEditar, 'flete').toStringAsFixed(2)
          : '0.00',
    );
    final certificadoCtrl = TextEditingController(
      text: esEdicion
          ? numVal(cotizacionEditar, 'certificado_ht').toStringAsFixed(2)
          : '0.00',
    );
    final otrosGastosCtrl = TextEditingController(
      text: esEdicion
          ? numVal(cotizacionEditar, 'otros_gastos').toStringAsFixed(2)
          : '0.00',
    );
    final margenCtrl = TextEditingController(
      text: esEdicion
          ? numVal(cotizacionEditar, 'margen_pct', def: 30).toStringAsFixed(1)
          : '30.0',
    );
    final precioElegidoCtrl = TextEditingController(
      text: esEdicion
          ? numVal(cotizacionEditar, 'precio_elegido').toStringAsFixed(2)
          : '',
    );
    final notasCtrl = TextEditingController(
      text: esEdicion ? txt(cotizacionEditar, 'notas') : '',
    );

    List<Map<String, dynamic>> itemsMateriales = [];
    if (esEdicion) {
      try {
        final raw = txt(cotizacionEditar, 'materiales_json', def: '[]');
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          itemsMateriales =
              decoded.map((e) => Map<String, dynamic>.from(e)).toList();
        }
      } catch (_) {}
    }

    int? mpSeleccionadaId =
        materiasPrimas.isNotEmpty ? intVal(materiasPrimas.first, 'id') : null;
    String subensambleSel = 'BASE_PALET';
    final grosorMatCtrl = TextEditingController(text: '3/4');
    final anchoMatCtrl = TextEditingController(text: '3 1/2');
    final largoMatCtrl = TextEditingController(text: '40');
    final cantMatCtrl = TextEditingController(text: '1');
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setStateSheet) {
            final largoIn = parsearFraccion(largoCtrl.text);
            final anchoIn = parsearFraccion(anchoCtrl.text);
            final altoIn = parsearFraccion(altoCtrl.text);

            double totalPieTablar = 0.0;
            double costoMateriales = 0.0;
            for (final it in itemsMateriales) {
              totalPieTablar += numVal(it, 'pie_tablar');
              costoMateriales += numVal(it, 'subtotal');
            }

            final manoObra = double.tryParse(manoObraCtrl.text) ?? 0.0;
            final flete = double.tryParse(fleteCtrl.text) ?? 0.0;
            final certificado = double.tryParse(certificadoCtrl.text) ?? 0.0;
            final otros = double.tryParse(otrosGastosCtrl.text) ?? 0.0;
            final costoTotal =
                costoMateriales + manoObra + flete + certificado + otros;

            final margenPct = double.tryParse(margenCtrl.text) ?? 30.0;
            final factorMargen =
                margenPct >= 99 ? 0.01 : (1.0 - (margenPct / 100.0));
            final precioPropuesto =
                factorMargen > 0 ? costoTotal / factorMargen : costoTotal;

            final precio1 = double.tryParse(precioElegidoCtrl.text) != null &&
                    (double.tryParse(precioElegidoCtrl.text) ?? 0) > 0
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

            final gPreview = parsearFraccion(grosorMatCtrl.text);
            final aPreview = parsearFraccion(anchoMatCtrl.text);
            final lPreview = parsearFraccion(largoMatCtrl.text);
            final cPreview = int.tryParse(cantMatCtrl.text) ?? 1;
            final ptPreview = esMaderaPT
                ? _calcularPieTablar(
                    grosorIn: gPreview,
                    anchoIn: aPreview,
                    largoIn: lPreview,
                    cantidad: cPreview,
                  )
                : 0.0;

            void agregarMaterialALista() {
              if (mpActual == null) return;
              final cant = int.tryParse(cantMatCtrl.text) ?? 0;
              if (cant <= 0) return;

              final costoUnit = numVal(mpActual, 'costo_unitario');
              final pt = esMaderaPT ? ptPreview : 0.0;
              final subtotal = esMaderaPT ? (pt * costoUnit) : (cant * costoUnit);

              setStateSheet(() {
                itemsMateriales.add({
                  'mp_id': intVal(mpActual!, 'id'),
                  'mp_codigo': txt(mpActual!, 'codigo'),
                  'mp_nombre': txt(mpActual!, 'nombre'),
                  'unidad': unidadActual,
                  'subensamble':
                      tipoProducto == 'HUACAL' ? subensambleSel : 'GENERAL',
                  'grosor_in': gPreview,
                  'ancho_in': aPreview,
                  'largo_in': lPreview,
                  'cantidad': cant,
                  'pie_tablar': pt,
                  'costo_unitario': costoUnit,
                  'subtotal': subtotal,
                });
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
                      color: AppTheme.primaryDark,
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
                                : 'Nueva Cotización desde Cero',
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
                                          border: OutlineInputBorder(),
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
                                          border: OutlineInputBorder(),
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
                                              altoCtrl.text = '36';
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
                                          'Seleccionar Cliente Registrado (Opcional)',
                                      border: OutlineInputBorder(),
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
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                TextField(
                                  controller: proyectoCtrl,
                                  decoration: const InputDecoration(
                                    labelText:
                                        'Nombre del Modelo / Proyecto *',
                                    hintText: 'Ej. Tarima 48x40 / Huacal Moto',
                                    border: OutlineInputBorder(),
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
                                        keyboardType: TextInputType.text,
                                        decoration: const InputDecoration(
                                          labelText: 'Largo (in)',
                                          border: OutlineInputBorder(),
                                          isDense: true,
                                        ),
                                        onChanged: (_) => setStateSheet(() {}),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: TextField(
                                        controller: anchoCtrl,
                                        keyboardType: TextInputType.text,
                                        decoration: const InputDecoration(
                                          labelText: 'Ancho (in)',
                                          border: OutlineInputBorder(),
                                          isDense: true,
                                        ),
                                        onChanged: (_) => setStateSheet(() {}),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: TextField(
                                        controller: altoCtrl,
                                        keyboardType: TextInputType.text,
                                        decoration: const InputDecoration(
                                          labelText: 'Alto (in)',
                                          border: OutlineInputBorder(),
                                          isDense: true,
                                        ),
                                        onChanged: (_) => setStateSheet(() {}),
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
                            titulo: tipoProducto == 'HUACAL'
                                ? '3. Despiece por Subensamble (Huacal)'
                                : '3. Materias Primas y Cortes',
                            icono: Icons.carpenter,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (tipoProducto == 'HUACAL') ...[
                                  DropdownButtonFormField<String>(
                                    value: subensambleSel,
                                    decoration: const InputDecoration(
                                      labelText: 'Subensamble del Huacal',
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                    items: const [
                                      DropdownMenuItem(
                                        value: 'BASE_PALET',
                                        child: Text('1. Base tipo Palet'),
                                      ),
                                      DropdownMenuItem(
                                        value: 'COSTADOS',
                                        child: Text('2. Costados / Laterales'),
                                      ),
                                      DropdownMenuItem(
                                        value: 'FRENTES',
                                        child: Text('3. Frentes / Cabeceras'),
                                      ),
                                      DropdownMenuItem(
                                        value: 'TAPA_SUPERIOR',
                                        child: Text('4. Tapa Superior'),
                                      ),
                                    ],
                                    onChanged: (v) {
                                      if (v != null) {
                                        setStateSheet(
                                            () => subensambleSel = v);
                                      }
                                    },
                                  ),
                                  const SizedBox(height: 10),
                                ],
                                if (materiasPrimas.isEmpty)
                                  const Text(
                                    'No hay materias primas registradas en inventario.',
                                    style: TextStyle(color: Colors.red),
                                  )
                                else
                                  DropdownButtonFormField<int>(
                                    value: mpSeleccionadaId,
                                    isExpanded: true,
                                    decoration: const InputDecoration(
                                      labelText: 'Materia Prima',
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                    items: materiasPrimas.map((m) {
                                      return DropdownMenuItem<int>(
                                        value: intVal(m, 'id'),
                                        child: Text(
                                          '${txt(m, 'codigo')} - ${txt(m, 'nombre')} (\$${numVal(m, 'costo_unitario').toStringAsFixed(2)}/${_obtenerUnidad(m)})',
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      );
                                    }).toList(),
                                    onChanged: (id) => setStateSheet(
                                        () => mpSeleccionadaId = id),
                                  ),
                                const SizedBox(height: 10),
                                if (esMaderaPT) ...[
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextField(
                                          controller: grosorMatCtrl,
                                          decoration: const InputDecoration(
                                            labelText: 'Grosor (in)',
                                            hintText: '3/4',
                                            border: OutlineInputBorder(),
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
                                            border: OutlineInputBorder(),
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
border: OutlineInputBorder(),
isDense: true,
),
onChanged: (_) =>
setStateSheet(() {}),
),
),
],
),
const SizedBox(height: 8),
],
                                                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.08),
                          blurRadius: 8,
                          offset: const Offset(0, -2),
                        ),
                      ],
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        icon: const Icon(Icons.save),
                        label: Text(
                          esEdicion
                              ? 'Actualizar Cotización'
                              : 'Guardar Cotización',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryDark,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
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

                          final data = {
                            'folio': folioCtrl.text.trim(),
                            'fecha': DateFormat('yyyy-MM-dd')
                                .format(DateTime.now()),
                            'cliente': clienteCtrl.text.trim(),
                            'nombre_proyecto': proyectoCtrl.text.trim(),
                            'tipo_producto': tipoProducto,
                            'largo_in': largoIn > 0 ? largoIn : 48.0,
                            'ancho_in': anchoIn > 0 ? anchoIn : 40.0,
                            'alto_in': altoIn > 0 ? altoIn : 6.0,
                            'total_pie_tablar': totalPieTablar,
                            'costo_materiales': costoMateriales,
                            'mano_obra': manoObra,
                            'flete': flete,
                            'certificado_ht': certificado,
                            'otros_gastos': otros,
                            'costo_total': costoTotal,
                            'margen_pct': margenPct,
                            'precio_propuesto': precioPropuesto,
                            'precio_elegido': precio1,
                            'precio_100': precio100,
                            'precio_500': precio500,
                            'materiales_json': jsonEncode(itemsMateriales),
                            'notas': notasCtrl.text.trim(),
                          };

                          if (esEdicion) {
                            await db.update(
                              'cotizaciones',
                              data,
                              where: 'id = ?',
                              whereArgs: [intVal(cotizacionEditar, 'id')],
                            );
                          } else {
                            await db.insert('cotizaciones', data);
                          }

                          await NubeSync.sincronizarTodo();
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
              Icon(icono, size: 19, color: AppTheme.primaryDark),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  titulo,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: AppTheme.primaryDark,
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
          border: Border.all(color: color.withOpacity(0.4)),
        ),
        child: Column(
          children: [
            Text(
              rango,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '\$${precio.toStringAsFixed(2)}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cotizador Técnico'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualizar',
            onPressed: _cargarCotizaciones,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _abrirFormularioCotizacion(),
        backgroundColor: AppTheme.primaryDark,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Nueva Cotización'),
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _cotizaciones.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.request_quote_outlined,
                          size: 64, color: Colors.grey.shade400),
                      const SizedBox(height: 12),
                      const Text(
                        'Aún no hay cotizaciones registradas',
                        style: TextStyle(fontSize: 16, color: Colors.grey),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Toca "Nueva Cotización" para calcular desde cero',
                        style: TextStyle(fontSize: 13, color: Colors.grey),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 84),
                  itemCount: _cotizaciones.length,
                  itemBuilder: (ctx, i) {
                    final c = _cotizaciones[i];
                    final p1 = numVal(c, 'precio_elegido');
                    final p100 = numVal(c, 'precio_100');
                    final p500 = numVal(c, 'precio_500');
                    final pt = numVal(c, 'total_pie_tablar');
                    final tipo = txt(c, 'tipo_producto', def: 'TARIMA');

                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.primaryDark.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    tipo,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.primaryDark,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Folio #${txt(c, 'folio')} • ${txt(c, 'fecha')}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.edit,
                                      size: 20, color: Colors.blueGrey),
                                  tooltip: 'Editar',
                                  onPressed: () => _abrirFormularioCotizacion(
                                      cotizacionEditar: c),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline,
                                      size: 20, color: Colors.red),
                                  tooltip: 'Eliminar',
                                  onPressed: () =>
                                      _eliminarCotizacion(intVal(c, 'id')),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              txt(c, 'cliente'),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              '${txt(c, 'nombre_proyecto')} (${numVal(c, 'largo_in')}" x ${numVal(c, 'ancho_in')}" x ${numVal(c, 'alto_in')}") • ${pt.toStringAsFixed(2)} PT',
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.grey.shade700,
                              ),
                            ),
                            const Divider(height: 18),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '1-99 pzas: \$${p1.toStringAsFixed(2)}',
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.green,
                                      ),
                                    ),
                                    Text(
                                      '100-499: \$${p100.toStringAsFixed(2)} • 500+: \$${p500.toStringAsFixed(2)} (s/IVA)',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Colors.blueGrey,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                OutlinedButton.icon(
                                  icon: const Icon(Icons.picture_as_pdf,
                                      size: 17),
                                  label: const Text('Ver PDF'),
                                  onPressed: () => _capturarYExportarPdf(c),
                                ),
                                OutlinedButton.icon(
                                  icon: const Icon(Icons.share, size: 17),
                                  label: const Text('Compartir'),
                                  onPressed: () => _capturarYExportarPdf(
                                    c,
                                    compartir: true,
                                  ),
                                ),
                                ElevatedButton.icon(
                                  icon: const Icon(Icons.precision_manufacturing,
                                      size: 17),
                                  label: const Text('A Producción'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppTheme.primaryDark,
                                    foregroundColor: Colors.white,
                                  ),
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
