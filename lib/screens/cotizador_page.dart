import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../db/db_helper.dart';
import '../utils/calculos_madera.dart';
import '../utils/generador_pdf.dart';
import '../utils/whatsapp_helper.dart';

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
    setState(() {
      _cotizaciones = data;
      _cargando = false;
    });
  }
  Future<void> _aprobarYCrearModelo(Map<String, dynamic> cot) async {
    final rawTipo = txt(cot, 'tipo_producto');
    if (!rawTipo.startsWith('{')) return;

    final decoded = jsonDecode(rawTipo) as Map<String, dynamic>;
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

    _cargarCotizaciones();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              '¡Aprobada! Modelo agregado a producción como $nuevoCodigo'),
          backgroundColor: const Color(0xFF1B5E20),
        ),
      );

      await WhatsAppHelper.enviarReporte(
        context,
        '✅ *COTIZACIÓN APROBADA PARA PRODUCCIÓN*\n'
        'Cotización: *#${txt(cot, 'folio')}*\n'
        'Cliente: ${txt(cot, 'cliente_nombre')}\n'
        'Nuevo Modelo: *$nuevoCodigo* (${txt(cot, 'nombre_proyecto')})\n'
        'Precio Venta Unit. s/IVA: \$${numVal(cot, 'precio_sin_iva').toStringAsFixed(2)}',
      );
    }
  }
  Future<void> _abrirFormularioCotizacion(
      {Map<String, dynamic>? cotExistente}) async {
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
    Map<String, dynamic> datosInternos = {};
    if (esEdicion && txt(cotExistente, 'tipo_producto').startsWith('{')) {
      datosInternos =
          jsonDecode(txt(cotExistente, 'tipo_producto')) as Map<String, dynamic>;
    }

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
        text: esEdicion ? numVal(cotExistente, 'largo_in').toString() : '');
    final anchoGralCtrl = TextEditingController(
        text: esEdicion ? numVal(cotExistente, 'ancho_in').toString() : '');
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
    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateSheet) {
          double costoMaterialesConIva = 0;
          for (final it in materialesCot) {
            costoMaterialesConIva += numVal(it, 'subtotal');
          }
          // Desglosa el IVA que ya incluyen los precios de materia prima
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
            cUnitPreview = CalculosMadera.calcularCostoMadera(
              piesTablares: ptPreview,
              costoPorPieTablar: numVal(mpActual, 'costo_pie_tablar'),
            );
          }
          final subPreview =
              cUnitPreview * (cantPiezas > 0 ? cantPiezas : 0);

          final gastoTransp = double.tryParse(transporteCtrl.text) ?? 0.0;
          final gastoCert = double.tryParse(certificacionCtrl.text) ?? 0.0;
          final costoBaseTotal = costoMateriales + gastoTransp + gastoCert;

          final utilidadPct = double.tryParse(utilidadPctCtrl.text) ?? 0.0;
          final precioSistemaSinIva =
              costoBaseTotal * (1 + (utilidadPct / 100.0));

          if (!precioManualActivo) {
            precioFinalCtrl.text = precioSistemaSinIva.toStringAsFixed(2);
          }

          final precioElegidoSinIva =
              double.tryParse(precioFinalCtrl.text) ?? precioSistemaSinIva;
          final montoUtilidadReal = precioElegidoSinIva - costoBaseTotal;
          final pctUtilidadReal = costoBaseTotal > 0
              ? (montoUtilidadReal / costoBaseTotal) * 100
              : 0.0;
          final imp = CalculosMadera.calcularImpuestos(precioElegidoSinIva);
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
                  Text(
                    esEdicion
                        ? 'Editar Cotización #${txt(cotExistente, 'folio')}'
                        : 'Cotización de Producto Desde Cero',
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  TextField(
                    controller: clienteCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Empresa / Cliente'),
                  ),
                  TextField(
                    controller: dirigidoACtrl,
                    decoration: const InputDecoration(
                      labelText: 'Dirigido a (Nombre / Puesto)',
                      helperText: 'Ej. Ing. Juan Pérez - Gerente de Compras',
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: tipoProducto,
                          isExpanded: true,
                          decoration:
                              const InputDecoration(labelText: 'Tipo Producto'),
                          items: nombresTipos.map((t) {
                            return DropdownMenuItem<String>(
                                value: t, child: Text(t));
                          }).toList(),
                          onChanged: (v) =>
                              setStateSheet(() => tipoProducto = v!),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: proyectoCtrl,
                          decoration: const InputDecoration(
                              labelText: 'Modelo / Nombre Proyecto'),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: largoGralCtrl,
                          decoration:
                              const InputDecoration(labelText: 'Largo Gral"'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: anchoGralCtrl,
                          decoration:
                              const InputDecoration(labelText: 'Ancho Gral"'),
                        ),
                      ),
                    ],
                  ),
                  TextField(
                    controller: condicionesPagoCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Condiciones / Plazo de Pago',
                      helperText:
                          'Ej. Crédito 15 días, Crédito 30 días, Contado...',
                    ),
                  ),
                  const Divider(height: 18, thickness: 1.5),
                  const Text('1. MATERIALES Y CONSUMOS INTERNOS (Precios c/IVA)',
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1B5E20))),
                  DropdownButtonFormField<int>(
                    value: mpId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                        labelText: 'Seleccionar Materia Prima'),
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
                          decoration:
                              const InputDecoration(labelText: 'Cantidad'),
                          onChanged: (_) => setStateSheet(() {}),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_circle,
                            color: Color(0xFF1B5E20), size: 36),
                        tooltip: 'Agregar material',
                        onPressed: () {
                          if (cantPiezas <= 0) return;
                          final detalle = esMaderaActual && largoCorteIn > 0
                              ? 'Corte ${largoCorteCtrl.text.trim()}" (${ptPreview.toStringAsFixed(3)} PT c/u)'
                              : '\$${cUnitPreview.toStringAsFixed(4)} c/u';

                          setStateSheet(() {
                            materialesCot.add({
                              'materia_prima_id': mpActual['id'],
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
                    'Consumo actual (c/IVA): \$${cUnitPreview.toStringAsFixed(4)} c/u × ${cantPiezas.toStringAsFixed(2)} = \$${subPreview.toStringAsFixed(2)}',
                    style: const TextStyle(fontSize: 12, color: Colors.brown),
                  ),
                  const SizedBox(height: 6),
                  ...materialesCot.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final it = entry.value;
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                          '${numVal(it, 'cantidad')}x ${txt(it, 'mp_codigo')} ${txt(it, 'mp_nombre')}'),
                      subtitle: Text(txt(it, 'detalle_corte')),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                              '\$${numVal(it, 'subtotal').toStringAsFixed(2)}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold)),
                          IconButton(
                            icon: const Icon(Icons.delete,
                                color: Colors.red, size: 18),
                            onPressed: () =>
                                setStateSheet(() => materialesCot.removeAt(idx)),
                          ),
                        ],
                      ),
                    );
                  }),
                  const Divider(height: 18, thickness: 1.5),
                  const Text('2. GASTOS ADICIONALES Y PRECIO DE VENTA',
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1B5E20))),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: transporteCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: const InputDecoration(
                              labelText: 'Transportación (\$)'),
                          onChanged: (_) => setStateSheet(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: certificacionCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: const InputDecoration(
                              labelText: 'Certificación (\$)'),
                          onChanged: (_) => setStateSheet(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: utilidadPctCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration:
                              const InputDecoration(labelText: '% Utilidad'),
                          onChanged: (_) => setStateSheet(() {
                            precioManualActivo = false;
                          }),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: precioFinalCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText: precioManualActivo
                                ? 'Precio Venta Manual (sin IVA) (\$)'
                                : 'Precio Venta Sistema (sin IVA) (\$)',
                            border: const OutlineInputBorder(),
                          ),
                          onChanged: (_) => setStateSheet(() {
                            precioManualActivo = true;
                          }),
                        ),
                      ),
                      if (precioManualActivo) ...[
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: () => setStateSheet(() {
                            precioManualActivo = false;
                            precioFinalCtrl.text =
                                precioSistemaSinIva.toStringAsFixed(2);
                          }),
                          child: Text(
                            'Usar Sistema\n(\$${precioSistemaSinIva.toStringAsFixed(2)})',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                      ],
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
                        Text(
                            'Materiales (s/IVA): \$${costoMateriales.toStringAsFixed(2)} (c/IVA: \$${costoMaterialesConIva.toStringAsFixed(2)})'),
                        Text(
                            'Gastos Adicionales: \$${(gastoTransp + gastoCert).toStringAsFixed(2)} | Costo Base s/IVA: \$${costoBaseTotal.toStringAsFixed(2)}'),
                        Text(
                            'Precio Sugerido Sistema (s/IVA): \$${precioSistemaSinIva.toStringAsFixed(2)}'),
                        Text(
                          'Utilidad Real: +\$${montoUtilidadReal.toStringAsFixed(2)} (${pctUtilidadReal.toStringAsFixed(1)}%)',
                          style: TextStyle(
                            color: montoUtilidadReal >= 0
                                ? Colors.blue
                                : Colors.red,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const Divider(),
                        Text(
                            'PRECIO VENTA FINAL (sin IVA): \$${imp['subtotal']!.toStringAsFixed(2)}',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 15)),
                        Text(
                            'IVA Venta (16%): \$${imp['iva']!.toStringAsFixed(2)}'),
                        Text(
                            'TOTAL CON IVA: \$${imp['total']!.toStringAsFixed(2)}',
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
                              final nombreProy =
                                  proyectoCtrl.text.trim().isEmpty
                                      ? tipoProducto
                                      : proyectoCtrl.text.trim();

                              final paqueteDatos = jsonEncode({
                                'tipo': tipoProducto,
                                'dirigido_a': dirigidoACtrl.text.trim(),
                                'condiciones_pago':
                                    condicionesPagoCtrl.text.trim(),
                                'transporte': gastoTransp,
                                'certificacion': gastoCert,
                                'utilidad_pct': utilidadPct,
                                'precio_manual': precioManualActivo,
                                'aprobada': datosInternos['aprobada'] ?? false,
                                'modelo_codigo':
                                    datosInternos['modelo_codigo'] ?? '',
                                'items': materialesCot,
                              });

                              final datosGuardar = {
                                'cliente_nombre': clienteCtrl.text.trim(),
                                'modelo_id': 0,
                                'nombre_proyecto': nombreProy,
                                'tipo_producto': paqueteDatos,
                                'largo_in': CalculosMadera.parsearFraccion(
                                    largoGralCtrl.text),
                                'ancho_in': CalculosMadera.parsearFraccion(
                                    anchoGralCtrl.text),
                                'precio_sin_iva': imp['subtotal'],
                                'iva': imp['iva'],
                                'total_con_iva': imp['total'],
                              };

                              String folioMostrar;
                              if (esEdicion) {
                                folioMostrar = txt(cotExistente, 'folio');
                                await db.update(
                                  'cotizaciones',
                                  datosGuardar,
                                  where: 'id = ?',
                                  whereArgs: [cotExistente['id']],
                                );
                              } else {
                                folioMostrar =
                                    await DBHelper.generarFolioDiario(
                                        'cotizaciones');
                                final fecha = DateFormat('yyyy-MM-dd')
                                    .format(DateTime.now());
                                await db.insert('cotizaciones', {
                                  ...datosGuardar,
                                  'folio': folioMostrar,
                                  'fecha': fecha,
                                });
                              }

                              if (ctx.mounted) Navigator.pop(ctx);
                              _cargarCotizaciones();

                              if (mounted) {
                                await WhatsAppHelper.enviarReporte(
                                  context,
                                  '📋 *COTIZACIÓN ${esEdicion ? 'ACTUALIZADA' : 'GENERADA'}*\n'
                                  'Folio: *#$folioMostrar*\n'
                                  'Cliente: ${clienteCtrl.text.trim()}\n'
                                  '${dirigidoACtrl.text.trim().isNotEmpty ? 'Atención: ${dirigidoACtrl.text.trim()}\n' : ''}'
                                  'Modelo: $nombreProy ($tipoProducto)\n'
                                  'Costo Base s/IVA: \$${costoBaseTotal.toStringAsFixed(2)}\n'
                                  'Precio Unit. s/IVA: *\$${imp['subtotal']!.toStringAsFixed(2)}*\n'
                                  'Total c/IVA: *\$${imp['total']!.toStringAsFixed(2)}*',
                                );
                              }
                            },
                      child: Text(esEdicion
                          ? 'Actualizar Cotización'
                          : 'Guardar Cotización'),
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
    Map<String, dynamic> copiaCot = Map<String, dynamic>.from(cot);

    if (rawTipo.startsWith('{')) {
      final decoded = jsonDecode(rawTipo) as Map<String, dynamic>;
      copiaCot['tipo_producto'] = decoded['tipo'] ?? '';
      copiaCot['dirigido_a'] = decoded['dirigido_a'] ?? '';
      copiaCot['condiciones_pago'] = decoded['condiciones_pago'] ?? '';
    }

    await GeneradorPdf.imprimirCotizacion(copiaCot);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cotizador Técnico')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _abrirFormularioCotizacion(),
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
                    String dirigidoMostrar = '';
                    bool yaAprobada = false;
                    String codigoAsignado = '';

                    if (tipoMostrar.startsWith('{')) {
                      final dec =
                          jsonDecode(tipoMostrar) as Map<String, dynamic>;
                      tipoMostrar = dec['tipo']?.toString() ?? 'Cotización';
                      dirigidoMostrar = dec['dirigido_a']?.toString() ?? '';
                      yaAprobada = dec['aprobada'] == true;
                      codigoAsignado = dec['modelo_codigo']?.toString() ?? '';
                    }

                    final pSinIvaTxt =
                        numVal(c, 'precio_sin_iva').toStringAsFixed(2);
                    final totalIvaTxt =
                        numVal(c, 'total_con_iva').toStringAsFixed(2);

                    return Card(
                      margin: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      child: ListTile(
                        title: Text(
                            'Cot. #${txt(c, 'folio')} - ${txt(c, 'cliente_nombre')}',
                            style:
                                const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(
                          '${dirigidoMostrar.isNotEmpty ? 'Atención: $dirigidoMostrar\n' : ''}'
                          '${txt(c, 'nombre_proyecto')} ($tipoMostrar) | ${numVal(c, 'largo_in')}" x ${numVal(c, 'ancho_in')}"\nPrecio Unit. s/IVA: \$$pSinIvaTxt | Total c/IVA: \$$totalIvaTxt'
                          '${yaAprobada ? '\n✔ Aprobada -> Modelo $codigoAsignado' : ''}',
                        ),
                        onTap: () =>
                            _abrirFormularioCotizacion(cotExistente: c),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!yaAprobada)
                              IconButton(
                                icon: const Icon(
                                    Icons.playlist_add_check_circle,
                                    color: Color(0xFF1B5E20)),
                                tooltip: 'Aprobar y Pasar a Modelos',
                                onPressed: () => _aprobarYCrearModelo(c),
                              ),
                            IconButton(
                              icon: const Icon(Icons.picture_as_pdf,
                                  color: Colors.red),
                              tooltip: 'PDF para Cliente',
                              onPressed: () => _verPdfCotizacion(c),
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
