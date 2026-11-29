import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../db/db_helper.dart';
import '../utils/calculos_madera.dart';
import '../utils/generador_pdf.dart';

class CotizadorPage extends StatefulWidget {
  const CotizadorPage({super.key});

  @override
  State<CotizadorPage> createState() => _CotizadorPageState();
}

class _CotizadorPageState extends State<CotizadorPage> {
  List<Map<String, dynamic>> _cotizaciones = [];
  bool _cargando = true;

  static const List<String> _tiposProducto = [
    'Tarima Tacón',
    'Tarima Barrote Liso',
    'Tarima Barrote Resaque',
    'Huacal',
    'Tarima Reciclada',
    'Embalaje Especial',
  ];

  @override
  void initState() {
    super.initState();
    _cargarCotizaciones();
  }

  Future<void> _cargarCotizaciones() async {
    final db = await DBHelper.database;
    final data = await db.query('cotizaciones', orderBy: 'id DESC');
    setState(() {
      _cotizaciones = data;
      _cargando = false;
    });
  }

  Future<void> _nuevaCotizacionDesdeCero() async {
    final db = await DBHelper.database;
    final materias = await db.query('materia_prima', orderBy: 'codigo ASC');

    if (materias.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Primero registra materia prima en Almacén.')),
      );
      return;
    }

    final clienteCtrl = TextEditingController();
    final proyectoCtrl = TextEditingController();
    String tipoProducto = _tiposProducto.first;
    final largoGralCtrl = TextEditingController();
    final anchoGralCtrl = TextEditingController();

    int mpId = materias.first['id'] as int;
    final largoCorteCtrl = TextEditingController();
    final cantCtrl = TextEditingController(text: '1');
    List<Map<String, dynamic>> materialesCot = [];

    final transporteCtrl = TextEditingController(text: '0');
    final certificacionCtrl = TextEditingController(text: '0');
    final utilidadPctCtrl = TextEditingController(text: '30');

    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateSheet) {
          // 1. Suma de materiales capturados
          double costoMateriales = 0;
          for (final it in materialesCot) {
            costoMateriales += numVal(it, 'subtotal');
          }

          // 2. Vista previa del material que se está agregando
          final mpActual = materias.firstWhere((e) => e['id'] == mpId);
          final esMaderaActual = txt(mpActual, 'categoria') == 'Madera';
          final largoCorteIn = CalculosMadera.parsearFraccion(largoCorteCtrl.text);
          final cantPiezas = CalculosMadera.parsearFraccion(cantCtrl.text);

          double cUnitPreview = numVal(mpActual, 'costo_unitario');
          double ptPreview = numVal(mpActual, 'pies_tablares_unidad');

          if (esMaderaActual && largoCorteIn > 0) {
            ptPreview = CalculosMadera.calcularPiesTablares(
              gruesoIn: numVal(mpActual, 'grueso_in'),
              anchoIn: numVal(mpActual, 'ancho_in'),
              largoIn: largoCorteIn,
            );
            cUnitPreview = CalculosMadera.calcularCostoMadera(
              piesTablares: ptPreview,
              costoPorPieTablar: numVal(mpActual, 'costo_pie_tablar'),
            );
          }
          final subPreview = cUnitPreview * (cantPiezas > 0 ? cantPiezas : 0);

          // 3. Gastos adicionales + Utilidad + Precio de Venta
          final gastoTransp = double.tryParse(transporteCtrl.text) ?? 0.0;
          final gastoCert = double.tryParse(certificacionCtrl.text) ?? 0.0;
          final costoBaseTotal = costoMateriales + gastoTransp + gastoCert;

          final utilidadPct = double.tryParse(utilidadPctCtrl.text) ?? 0.0;
          final montoUtilidad = costoBaseTotal * (utilidadPct / 100.0);
          final precioVentaSinIva = costoBaseTotal + montoUtilidad;
          final imp = CalculosMadera.calcularImpuestos(precioVentaSinIva);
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
                  const Text('Cotización de Producto Desde Cero',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  TextField(
                    controller: clienteCtrl,
                    decoration: const InputDecoration(labelText: 'Cliente / Prospecto'),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: tipoProducto,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Tipo Producto'),
                          items: _tiposProducto.map((t) {
                            return DropdownMenuItem<String>(value: t, child: Text(t));
                          }).toList(),
                          onChanged: (v) => setStateSheet(() => tipoProducto = v!),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: proyectoCtrl,
                          decoration: const InputDecoration(labelText: 'Nombre Proyecto'),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: largoGralCtrl,
                          decoration: const InputDecoration(labelText: 'Largo Gral"'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: anchoGralCtrl,
                          decoration: const InputDecoration(labelText: 'Ancho Gral"'),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 18, thickness: 1.5),
                  const Text('1. MATERIALES NECESARIOS Y CONSUMOS',
                      style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1B5E20))),
                  DropdownButtonFormField<int>(
                    value: mpId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Seleccionar Materia Prima'),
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
                              labelText: 'Largo corte" (Ej. 5 o 48)',
                              helperText: 'Vacío = pieza entera',
                            ),
                            onChanged: (_) => setStateSheet(() {}),
                          ),
                        ),
                      if (esMaderaActual) const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: cantCtrl,
                          decoration: const InputDecoration(labelText: 'Cantidad'),
                          onChanged: (_) => setStateSheet(() {}),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_circle, color: Color(0xFF1B5E20), size: 36),
                        tooltip: 'Agregar material',
                        onPressed: () {
                          if (cantPiezas <= 0) return;
                          final detalle = esMaderaActual && largoCorteIn > 0
                              ? 'Corte ${largoCorteCtrl.text.trim()}" (${ptPreview.toStringAsFixed(3)} PT c/u)'
                              : '\$${cUnitPreview.toStringAsFixed(4)} c/u';

                          setStateSheet(() {
                            materialesCot.add({
                              'mp_codigo': txt(mpActual, 'codigo'),
                              'mp_nombre': txt(mpActual, 'nombre'),
                              'descripcion_pieza': txt(mpActual, 'nombre'),
                              'detalle_corte': detalle,
                              'cantidad': cantPiezas,
                              'subtotal': subPreview,
                            });
                            largoCorteCtrl.clear();
                          });
                        },
                      ),
                    ],
                  ),
                  Text(
                    'Consumo actual: \$${cUnitPreview.toStringAsFixed(4)} c/u × ${cantPiezas.toStringAsFixed(2)} = \$${subPreview.toStringAsFixed(2)}',
                    style: const TextStyle(fontSize: 12, color: Colors.brown),
                  ),
                  const SizedBox(height: 6),
                  ...materialesCot.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final it = entry.value;
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text('${numVal(it, 'cantidad')}x ${txt(it, 'mp_codigo')} ${txt(it, 'mp_nombre')}'),
                      subtitle: Text(txt(it, 'detalle_corte')),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('\$${numVal(it, 'subtotal').toStringAsFixed(2)}',
                              style: const TextStyle(fontWeight: FontWeight.bold)),
                          IconButton(
                            icon: const Icon(Icons.delete, color: Colors.red, size: 18),
                            onPressed: () => setStateSheet(() => materialesCot.removeAt(idx)),
                          ),
                        ],
                      ),
                    );
                  }),
                  const Divider(height: 18, thickness: 1.5),
                  const Text('2. GASTOS ADICIONALES Y UTILIDAD',
                      style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1B5E20))),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: transporteCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'Transportación (\$)'),
                          onChanged: (_) => setStateSheet(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: certificacionCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'Certificación (\$)'),
                          onChanged: (_) => setStateSheet(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: utilidadPctCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: '% Utilidad'),
                          onChanged: (_) => setStateSheet(() {}),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    color: Colors.green.shade50,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Consumo Materiales: \$${costoMateriales.toStringAsFixed(2)}'),
                        Text('Transportación: \$${gastoTransp.toStringAsFixed(2)} | Certificación: \$${gastoCert.toStringAsFixed(2)}'),
                        Text('Costo Total Base: \$${costoBaseTotal.toStringAsFixed(2)}'),
                        Text('Utilidad (${utilidadPct.toStringAsFixed(1)}%): +\$${montoUtilidad.toStringAsFixed(2)}',
                            style: const TextStyle(color: Colors.blue, fontWeight: FontWeight.bold)),
                        const Divider(),
                        Text('PRECIO VENTA (sin IVA): \$${imp['subtotal']!.toStringAsFixed(2)}',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                        Text('IVA (16%): \$${imp['iva']!.toStringAsFixed(2)}'),
                        Text('TOTAL CON IVA: \$${imp['total']!.toStringAsFixed(2)}',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                color: Color(0xFF1B5E20))),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: materialesCot.isEmpty
                          ? null
                          : () async {
                              if (clienteCtrl.text.trim().isEmpty) return;
                              final folio = await DBHelper.generarFolioDiario('cotizaciones');
                              final fecha = DateFormat('yyyy-MM-dd').format(DateTime.now());

                              // Guardamos el desglose completo en JSON dentro de tipo_producto para no perder compatibilidad con la BD
                              final paqueteDatos = jsonEncode({
                                'tipo': tipoProducto,
                                'transporte': gastoTransp,
                                'certificacion': gastoCert,
                                'utilidad_pct': utilidadPct,
                                'items': materialesCot,
                              });

                              await db.insert('cotizaciones', {
                                'folio': folio,
                                'cliente_nombre': clienteCtrl.text.trim(),
                                'modelo_id': 0,
                                'nombre_proyecto': proyectoCtrl.text.trim().isEmpty
                                    ? tipoProducto
                                    : proyectoCtrl.text.trim(),
                                'tipo_producto': paqueteDatos,
                                'largo_in': CalculosMadera.parsearFraccion(largoGralCtrl.text),
                                'ancho_in': CalculosMadera.parsearFraccion(anchoGralCtrl.text),
                                'fecha': fecha,
                                'precio_sin_iva': imp['subtotal'],
                                'iva': imp['iva'],
                                'total_con_iva': imp['total'],
                              });

                              if (ctx.mounted) Navigator.pop(ctx);
                              _cargarCotizaciones();
                            },
                      child: const Text('Guardar Cotización'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _verPdfCotizacion(Map<String, dynamic> cot) async {
    final rawTipo = txt(cot, 'tipo_producto');
    List<Map<String, dynamic>> items = [];
    Map<String, dynamic> copiaCot = Map<String, dynamic>.from(cot);

    if (rawTipo.startsWith('{')) {
      final decoded = jsonDecode(rawTipo) as Map<String, dynamic>;
      copiaCot['tipo_producto'] = decoded['tipo'] ?? '';
      copiaCot['transporte'] = decoded['transporte'] ?? 0.0;
      copiaCot['certificacion'] = decoded['certificacion'] ?? 0.0;
      final lista = decoded['items'] as List<dynamic>? ?? [];
      items = lista.map((e) => Map<String, dynamic>.from(e)).toList();
    } else {
      final db = await DBHelper.database;
      items = await db.rawQuery('''
        SELECT mi.*, mp.codigo as mp_codigo, mp.nombre as mp_nombre
        FROM modelo_items mi
        LEFT JOIN materia_prima mp ON mi.materia_prima_id = mp.id
        WHERE mi.modelo_id = ?
      ''', [cot['modelo_id']]);
    }

    await GeneradorPdf.imprimirCotizacion(copiaCot, items);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cotizador Desde Cero')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _nuevaCotizacionDesdeCero,
        icon: const Icon(Icons.add),
        label: const Text('Cotización Nueva'),
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _cotizaciones.isEmpty
              ? const Center(child: Text('No hay cotizaciones registradas.'))
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 80),
                  itemCount: _cotizaciones.length,
                  itemBuilder: (ctx, i) {
                    final c = _cotizaciones[i];
                    String tipoMostrar = txt(c, 'tipo_producto');
                    if (tipoMostrar.startsWith('{')) {
                      final dec = jsonDecode(tipoMostrar) as Map<String, dynamic>;
                      tipoMostrar = dec['tipo']?.toString() ?? 'Cotización';
                    }
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: ListTile(
                        title: Text('Cot. #${txt(c, 'folio')} - ${txt(c, 'cliente_nombre')}',
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(
                          '${txt(c, 'nombre_proyecto')} ($tipoMostrar) | ${numVal(c, 'largo_in')}" x ${numVal(c, 'ancho_in')}"\nPrecio Venta s/IVA: \$${numVal(c, 'precio_sin_iva').toStringAsFixed(2)} | Total c/IVA: \$${numVal(c, 'total_con_iva').toStringAsFixed(2)}',
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.picture_as_pdf, color: Colors.red),
                          tooltip: 'Generar PDF',
                          onPressed: () => _verPdfCotizacion(c),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
