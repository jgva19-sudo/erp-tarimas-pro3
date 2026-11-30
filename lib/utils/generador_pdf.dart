import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../db/db_helper.dart';

class GeneradorPdf {
  static pw.Widget _encabezadoEjecutivo({
    required String empresa,
    required String rfc,
    required String direccion,
    required String subtituloEmpresa,
    required String etiquetaDoc,
    required String tituloFolio,
    required String fecha,
    required PdfColor colorPrimario,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(16),
      decoration: pw.BoxDecoration(
        color: colorPrimario,
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  empresa.toUpperCase(),
                  style: pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 15,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  subtituloEmpresa,
                  style: pw.TextStyle(
                    color: PdfColor.fromHex('#C8E6C9'),
                    fontSize: 9.5,
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  'RFC: $rfc',
                  style: pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(
                  direccion,
                  style: const pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 8.5,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(width: 10),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: pw.BoxDecoration(
              color: PdfColors.white,
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                  etiquetaDoc,
                  style: pw.TextStyle(
                    color: colorPrimario,
                    fontSize: 8,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(
                  tituloFolio,
                  style: pw.TextStyle(
                    color: PdfColors.black,
                    fontSize: 13,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(
                  'Fecha: $fecha',
                  style: pw.TextStyle(
                    color: PdfColor.fromHex('#424242'),
                    fontSize: 9,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
  /// 1. PDF Ejecutivo de Cotización para Cliente
  static Future<void> imprimirCotizacion(
    Map<String, dynamic> cot, [
    List<Map<String, dynamic>> items = const [],
  ]) async {
    final cfg = await DBHelper.obtenerConfig();
    final empresa = txt(cfg, 'nombre_negocio', def: 'SOLUCIONES INTEGRALES E INNOVACIONES');
    final rfcEmpresa = txt(cfg, 'rfc', def: 'VAAG8208193D5');
    final direccion = txt(cfg, 'direccion',
        def: 'Fray Martín de Porres 330, Colonia Padre Nieves, Cortazar, Gto.');
    final pdf = pw.Document();

    final colorPrimario = PdfColor.fromHex('#1B5E20');
    final colorSecundario = PdfColor.fromHex('#E8F5E9');
    final colorBorde = PdfColor.fromHex('#C8E6C9');
    final colorTextoGris = PdfColor.fromHex('#424242');

    final precioSinIva = numVal(cot, 'precio_sin_iva');
    final iva = numVal(cot, 'iva');
    final totalConIva = numVal(cot, 'total_con_iva');
    final dirigidoA = txt(cot, 'dirigido_a');
    final condicionesPago = txt(cot, 'condiciones_pago',
        def: '50% anticipo al confirmar pedido y 50% contra entrega.');

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          _encabezadoEjecutivo(
            empresa: empresa,
            rfc: rfcEmpresa,
            direccion: direccion,
            subtituloEmpresa: 'Fabricación de Tarimas, Huacales y Embalaje Industrial',
            etiquetaDoc: 'PROPUESTA COMERCIAL',
            tituloFolio: 'COTIZACIÓN #${txt(cot, 'folio')}',
            fecha: txt(cot, 'fecha'),
            colorPrimario: colorPrimario,
          ),
          pw.SizedBox(height: 16),
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              color: PdfColors.grey100,
              border: pw.Border(
                left: pw.BorderSide(color: colorPrimario, width: 4),
              ),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'EMPRESA / CLIENTE:',
                        style: pw.TextStyle(
                          fontSize: 8,
                          fontWeight: pw.FontWeight.bold,
                          color: colorTextoGris,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        txt(cot, 'cliente_nombre').toUpperCase(),
                        style: pw.TextStyle(
                          fontSize: 13,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.black,
                        ),
                      ),
                      if (dirigidoA.isNotEmpty) ...[
                        pw.SizedBox(height: 4),
                        pw.Text(
                          'DIRIGIDO A: $dirigidoA',
                          style: pw.TextStyle(
                            fontSize: 10,
                            fontWeight: pw.FontWeight.bold,
                            color: colorPrimario,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'VIGENCIA DE COTIZACIÓN',
                      style: pw.TextStyle(
                        fontSize: 8,
                        fontWeight: pw.FontWeight.bold,
                        color: colorTextoGris,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      '15 días naturales',
                      style: pw.TextStyle(
                        fontSize: 10,
                        fontWeight: pw.FontWeight.bold,
                        color: colorPrimario,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),
          pw.Text(
            'Por medio de la presente ponemos a su amable consideración nuestra propuesta económica para el suministro del siguiente producto diseñado a la medida de su operación:',
            style: pw.TextStyle(fontSize: 10, color: colorTextoGris),
          ),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headers: [
              'MODELO / ESPECIFICACIÓN',
              'TIPO DE EMBALAJE',
              'DIMENSIONES',
              'P. UNITARIO',
              'IVA (16%)',
              'TOTAL C/IVA',
            ],
            data: [
              [
                txt(cot, 'nombre_proyecto'),
                txt(cot, 'tipo_producto'),
                '${numVal(cot, 'largo_in')}" x ${numVal(cot, 'ancho_in')}"',
                '\$${precioSinIva.toStringAsFixed(2)}',
                '\$${iva.toStringAsFixed(2)}',
                '\$${totalConIva.toStringAsFixed(2)}',
              ],
            ],
            headerStyle: pw.TextStyle(
              color: PdfColors.white,
              fontWeight: pw.FontWeight.bold,
              fontSize: 9,
            ),
            headerDecoration: pw.BoxDecoration(color: colorPrimario),
            cellStyle: const pw.TextStyle(fontSize: 10),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            border: pw.TableBorder.all(color: colorBorde, width: 0.8),
            cellAlignments: {
              0: pw.Alignment.centerLeft,
              1: pw.Alignment.centerLeft,
              2: pw.Alignment.center,
              3: pw.Alignment.centerRight,
              4: pw.Alignment.centerRight,
              5: pw.Alignment.centerRight,
            },
          ),
          pw.SizedBox(height: 16),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                flex: 3,
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: colorBorde),
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'ESPECIFICACIONES Y GARANTÍA DE CALIDAD',
                        style: pw.TextStyle(
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                          color: colorPrimario,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        '• Madera seleccionada y habilitada bajo tolerancias dimensionales estándar.',
                        style: const pw.TextStyle(fontSize: 8.5),
                      ),
                      pw.Text(
                        '• Ensamble reforzado para resistencia óptima en carga estática y dinámica.',
                        style: const pw.TextStyle(fontSize: 8.5),
                      ),
                      pw.Text(
                        '• Disponible con tratamiento térmico certificado NIMF-15 para exportación.',
                        style: const pw.TextStyle(fontSize: 8.5),
                      ),
                    ],
                  ),
                ),
              ),
              pw.SizedBox(width: 12),
              pw.Expanded(
                flex: 2,
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    color: colorSecundario,
                    border: pw.Border.all(color: colorPrimario, width: 1.2),
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text('Precio Unitario:', style: const pw.TextStyle(fontSize: 9.5)),
                          pw.Text('\$${precioSinIva.toStringAsFixed(2)}',
                              style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.5)),
                        ],
                      ),
                      pw.SizedBox(height: 3),
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text('IVA (16%):', style: const pw.TextStyle(fontSize: 9.5)),
                          pw.Text('\$${iva.toStringAsFixed(2)}',
                              style: const pw.TextStyle(fontSize: 9.5)),
                        ],
                      ),
                      pw.Divider(color: colorPrimario),
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text('TOTAL C/IVA:',
                              style: pw.TextStyle(
                                  fontWeight: pw.FontWeight.bold,
                                  fontSize: 10.5,
                                  color: colorPrimario)),
                          pw.Text('\$${totalConIva.toStringAsFixed(2)}',
                              style: pw.TextStyle(
                                  fontWeight: pw.FontWeight.bold,
                                  fontSize: 12,
                                  color: colorPrimario)),
                        ],
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text('Precios en Moneda Nacional (MXN)',
                          style: pw.TextStyle(fontSize: 7.5, color: colorTextoGris)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: PdfColors.grey50,
              borderRadius: pw.BorderRadius.circular(6),
              border: pw.Border.all(color: PdfColors.grey300),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'CONDICIONES COMERCIALES Y PLAZO DE PAGO',
                  style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                    color: colorPrimario,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text('1. Condiciones y plazo de pago: $condicionesPago',
                    style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                pw.Text('2. Tiempo de entrega: A convenir según volumen de orden de compra.',
                    style: const pw.TextStyle(fontSize: 8.5)),
                pw.Text('3. Para iniciar fabricación favor de enviar Orden de Compra o firmar de conformidad.',
                    style: const pw.TextStyle(fontSize: 8.5)),
              ],
            ),
          ),
          pw.SizedBox(height: 26),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
            children: [
              pw.Column(
                children: [
                  pw.Container(width: 160, height: 1, color: PdfColors.grey700),
                  pw.SizedBox(height: 4),
                  pw.Text('Atentamente', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9)),
                  pw.Text(empresa, style: const pw.TextStyle(fontSize: 8)),
                ],
              ),
              pw.Column(
                children: [
                  pw.Container(width: 160, height: 1, color: PdfColors.grey700),
                  pw.SizedBox(height: 4),
                  pw.Text('Aceptación y Firma del Cliente',
                      style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9)),
                  pw.Text(dirigidoA.isNotEmpty ? dirigidoA : txt(cot, 'cliente_nombre'),
                      style: const pw.TextStyle(fontSize: 8)),
                ],
              ),
            ],
          ),
        ],
      ),
    );

    await Printing.layoutPdf(onLayout: (format) async => pdf.save());
  }
  /// 2. PDF Ejecutivo de Orden de Compra de Materia Prima
  static Future<void> imprimirOrdenCompra(
    Map<String, dynamic> compra,
    List<Map<String, dynamic>> items,
  ) async {
    final cfg = await DBHelper.obtenerConfig();
    final empresa = txt(cfg, 'nombre_negocio', def: 'SOLUCIONES INTEGRALES E INNOVACIONES');
    final rfcEmpresa = txt(cfg, 'rfc', def: 'VAAG8208193D5');
    final direccion = txt(cfg, 'direccion',
        def: 'Fray Martín de Porres 330, Colonia Padre Nieves, Cortazar, Gto.');
    final pdf = pw.Document();

    final colorPrimario = PdfColor.fromHex('#1B5E20');
    final colorSecundario = PdfColor.fromHex('#E8F5E9');
    final colorBorde = PdfColor.fromHex('#C8E6C9');
    final colorTextoGris = PdfColor.fromHex('#424242');

    final filas = items.map((it) {
      return <String>[
        txt(it, 'mp_codigo', def: '-'),
        txt(it, 'mp_nombre'),
        numVal(it, 'cantidad').toStringAsFixed(2),
        '\$${numVal(it, 'costo_pie_tablar').toStringAsFixed(2)}',
        '\$${numVal(it, 'costo_unitario').toStringAsFixed(2)}',
        '\$${numVal(it, 'subtotal').toStringAsFixed(2)}',
      ];
    }).toList();

    final subtotal = numVal(compra, 'subtotal');
    final iva = numVal(compra, 'iva');
    final total = numVal(compra, 'total');
    final dirigidoA = txt(compra, 'dirigido_a');

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          _encabezadoEjecutivo(
            empresa: empresa,
            rfc: rfcEmpresa,
            direccion: direccion,
            subtituloEmpresa: 'Departamento de Compras y Abastecimiento de Materia Prima',
            etiquetaDoc: 'DOCUMENTO DE COMPRA',
            tituloFolio: 'ORDEN #${txt(compra, 'folio')}',
            fecha: txt(compra, 'fecha'),
            colorPrimario: colorPrimario,
          ),
          pw.SizedBox(height: 16),
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              color: PdfColors.grey100,
              border: pw.Border(
                left: pw.BorderSide(color: colorPrimario, width: 4),
              ),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'PROVEEDOR ASIGNADO:',
                        style: pw.TextStyle(
                          fontSize: 8,
                          fontWeight: pw.FontWeight.bold,
                          color: colorTextoGris,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        txt(compra, 'proveedor_nombre').toUpperCase(),
                        style: pw.TextStyle(
                          fontSize: 13,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.black,
                        ),
                      ),
                      if (dirigidoA.isNotEmpty) ...[
                        pw.SizedBox(height: 4),
                        pw.Text(
                          'DIRIGIDO A: $dirigidoA',
                          style: pw.TextStyle(
                            fontSize: 10,
                            fontWeight: pw.FontWeight.bold,
                            color: colorPrimario,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'ESTATUS DE ORDEN',
                      style: pw.TextStyle(
                        fontSize: 8,
                        fontWeight: pw.FontWeight.bold,
                        color: colorTextoGris,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      txt(compra, 'estatus'),
                      style: pw.TextStyle(
                        fontSize: 10,
                        fontWeight: pw.FontWeight.bold,
                        color: colorPrimario,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),
          pw.Text(
            'Favor de surtir la siguiente materia prima conforme a las especificaciones, escuadrías y costos acordados:',
            style: pw.TextStyle(fontSize: 10, color: colorTextoGris),
          ),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headers: [
              'CÓDIGO',
              'MATERIA PRIMA',
              'CANTIDAD',
              'COSTO PT/CAJA',
              'COSTO UNIT.',
              'IMPORTE',
            ],
            data: filas,
            headerStyle: pw.TextStyle(
              color: PdfColors.white,
              fontWeight: pw.FontWeight.bold,
              fontSize: 9,
            ),
            headerDecoration: pw.BoxDecoration(color: colorPrimario),
            cellStyle: const pw.TextStyle(fontSize: 9.5),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            border: pw.TableBorder.all(color: colorBorde, width: 0.8),
            cellAlignments: {
              0: pw.Alignment.centerLeft,
              1: pw.Alignment.centerLeft,
              2: pw.Alignment.centerRight,
              3: pw.Alignment.centerRight,
              4: pw.Alignment.centerRight,
              5: pw.Alignment.centerRight,
            },
          ),
          pw.SizedBox(height: 16),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                flex: 3,
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: colorBorde),
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'INSTRUCCIONES DE RECEPCIÓN Y FACTURACIÓN',
                        style: pw.TextStyle(
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                          color: colorPrimario,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        '• Entregar en: $direccion',
                        style: const pw.TextStyle(fontSize: 8.5),
                      ),
                      pw.Text(
                        '• Facturar a RFC: $rfcEmpresa indicando el folio #${txt(compra, 'folio')}.',
                        style: const pw.TextStyle(fontSize: 8.5),
                      ),
                      pw.Text(
                        '• Toda mercancía queda sujeta a revisión de medidas y calidad en patio.',
                        style: const pw.TextStyle(fontSize: 8.5),
                      ),
                    ],
                  ),
                ),
              ),
              pw.SizedBox(width: 12),
              pw.Expanded(
                flex: 2,
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(10),
                  decoration: pw.BoxDecoration(
                    color: colorSecundario,
                    border: pw.Border.all(color: colorPrimario, width: 1.2),
                    borderRadius: pw.BorderRadius.circular(6),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text('Subtotal:', style: const pw.TextStyle(fontSize: 9.5)),
                          pw.Text('\$${subtotal.toStringAsFixed(2)}',
                              style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9.5)),
                        ],
                      ),
                      pw.SizedBox(height: 3),
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text('IVA (16%):', style: const pw.TextStyle(fontSize: 9.5)),
                          pw.Text('\$${iva.toStringAsFixed(2)}',
                              style: const pw.TextStyle(fontSize: 9.5)),
                        ],
                      ),
                      pw.Divider(color: colorPrimario),
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text('TOTAL ORDEN:',
                              style: pw.TextStyle(
                                  fontWeight: pw.FontWeight.bold,
                                  fontSize: 10.5,
                                  color: colorPrimario)),
                          pw.Text('\$${total.toStringAsFixed(2)}',
                              style: pw.TextStyle(
                                  fontWeight: pw.FontWeight.bold,
                                  fontSize: 12,
                                  color: colorPrimario)),
                        ],
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text('Importes en Moneda Nacional (MXN)',
                          style: pw.TextStyle(fontSize: 7.5, color: colorTextoGris)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 28),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
            children: [
              pw.Column(
                children: [
                  pw.Container(width: 160, height: 1, color: PdfColors.grey700),
                  pw.SizedBox(height: 4),
                  pw.Text('Autoriza Compra', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9)),
                  pw.Text(empresa, style: const pw.TextStyle(fontSize: 8)),
                ],
              ),
              pw.Column(
                children: [
                  pw.Container(width: 160, height: 1, color: PdfColors.grey700),
                  pw.SizedBox(height: 4),
                  pw.Text('Recibe / Acuse Proveedor',
                      style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9)),
                  pw.Text(dirigidoA.isNotEmpty ? dirigidoA : txt(compra, 'proveedor_nombre'),
                      style: const pw.TextStyle(fontSize: 8)),
                ],
              ),
            ],
          ),
        ],
      ),
    );

    await Printing.layoutPdf(onLayout: (format) async => pdf.save());
  }
  /// 3. PDF de Nota de Venta
  static Future<void> imprimirVenta(
    Map<String, dynamic> venta,
    List<Map<String, dynamic>> items,
  ) async {
    final empresa = await DBHelper.obtenerNombreNegocio();
    final pdf = pw.Document();

    final filas = items.map((it) {
      return <String>[
        txt(it, 'descripcion'),
        numVal(it, 'cantidad').toStringAsFixed(2),
        '\$${numVal(it, 'precio_unitario').toStringAsFixed(2)}',
        '\$${numVal(it, 'subtotal').toStringAsFixed(2)}',
      ];
    }).toList();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        build: (context) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(empresa,
                  style: pw.TextStyle(
                      fontSize: 16, fontWeight: pw.FontWeight.bold)),
              pw.Text('NOTA DE VENTA #${txt(venta, 'folio')}',
                  style: pw.TextStyle(
                      fontSize: 14, fontWeight: pw.FontWeight.bold)),
            ],
          ),
          pw.Divider(),
          pw.Text('Cliente: ${txt(venta, 'cliente_nombre')}'),
          pw.Text(
              'RFC: ${txt(venta, 'cliente_rfc')} | CP: ${txt(venta, 'cliente_cp')}'),
          pw.Text('Entrega: ${txt(venta, 'direccion_entrega')}'),
          pw.Text(
              'Fecha: ${txt(venta, 'fecha')} | Estatus: ${txt(venta, 'estatus')}'),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headers: ['Producto / Modelo', 'Cant.', 'P. Unitario', 'Importe'],
            data: filas,
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 14),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                    'Subtotal: \$${numVal(venta, 'subtotal').toStringAsFixed(2)}'),
                pw.Text(
                    'IVA (16%): \$${numVal(venta, 'iva').toStringAsFixed(2)}'),
                pw.Divider(),
                pw.Text(
                  'TOTAL A PAGAR: \$${numVal(venta, 'total').toStringAsFixed(2)}',
                  style: pw.TextStyle(
                      fontSize: 13, fontWeight: pw.FontWeight.bold),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    await Printing.layoutPdf(onLayout: (format) async => pdf.save());
  }
}
