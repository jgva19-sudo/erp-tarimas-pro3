import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../db/db_helper.dart';

class GeneradorPdf {
  /// 1. PDF Ejecutivo de Cotización para Cliente (Llamativo, Orientativo y Confidencial)
  static Future<void> imprimirCotizacion(
    Map<String, dynamic> cot, [
    List<Map<String, dynamic>> items = const [],
  ]) async {
    final cfg = await DBHelper.obtenerConfig();
    final empresa = txt(cfg, 'nombre_negocio', def: 'SOLUCIONES INTEGRALES E INNOVACIONES');
    final direccion = txt(cfg, 'direccion', def: 'Cortazar, Guanajuato');
    final rfcEmpresa = txt(cfg, 'rfc');
    final pdf = pw.Document();

    final colorPrimario = PdfColor.fromHex('#1B5E20');
    final colorSecundario = PdfColor.fromHex('#E8F5E9');
    final colorBorde = PdfColor.fromHex('#C8E6C9');
    final colorTextoGris = PdfColor.fromHex('#424242');

    final precioSinIva = numVal(cot, 'precio_sin_iva');
    final iva = numVal(cot, 'iva');
    final totalConIva = numVal(cot, 'total_con_iva');

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          // ENCABEZADO EJECUTIVO
          pw.Container(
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
                      pw.SizedBox(height: 4),
                      pw.Text(
                        'Fabricación de Tarimas, Huacales y Embalaje Industrial',
                        style: pw.TextStyle(
                          color: PdfColor.fromHex('#C8E6C9'),
                          fontSize: 10,
                        ),
                      ),
                      pw.Text(
                        rfcEmpresa.isNotEmpty ? '$direccion | RFC: $rfcEmpresa' : direccion,
                        style: const pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 9,
                        ),
                      ),
                    ],
                  ),
                ),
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
                        'PROPUESTA COMERCIAL',
                        style: pw.TextStyle(
                          color: colorPrimario,
                          fontSize: 8,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.Text(
                        'COTIZACIÓN #${txt(cot, 'folio')}',
                        style: pw.TextStyle(
                          color: PdfColors.black,
                          fontSize: 13,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.Text(
                        'Fecha: ${txt(cot, 'fecha')}',
                        style: pw.TextStyle(color: colorTextoGris, fontSize: 9),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          pw.SizedBox(height: 16),

          // TARJETA DE CLIENTE Y VIGENCIA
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
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'ATENCIÓN A CLIENTE / PROSPECTO:',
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
                  ],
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
          // TABLA PRINCIPAL DE MODELO Y PRECIO UNITARIO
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

          // RESUMEN FINANCIERO DESTACADO
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // BLOQUE ORIENTATIVO DE VALOR AGREGADO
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
              // CUADRO DE TOTALES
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

          pw.SizedBox(height: 18),

          // CONDICIONES COMERCIALES ORIENTATIVAS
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
                  'CONDICIONES COMERCIALES',
                  style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                    color: colorPrimario,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text('1. Tiempo de entrega: A convenir según volumen de orden de compra.',
                    style: const pw.TextStyle(fontSize: 8.5)),
                pw.Text('2. Condiciones de pago: 50% anticipo al confirmar pedido y 50% contra entrega.',
                    style: const pw.TextStyle(fontSize: 8.5)),
                pw.Text('3. Para iniciar fabricación favor de enviar Orden de Compra o firmar de conformidad.',
                    style: const pw.TextStyle(fontSize: 8.5)),
              ],
            ),
          ),

          pw.SizedBox(height: 28),

          // FIRMAS DE AUTORIZACIÓN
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
                  pw.Text(txt(cot, 'cliente_nombre'), style: const pw.TextStyle(fontSize: 8)),
                ],
              ),
            ],
          ),
        ],
      ),
    );

    await Printing.layoutPdf(onLayout: (format) async => pdf.save());
  }
  /// 2. PDF de Orden de Compra de Materia Prima
  static Future<void> imprimirOrdenCompra(
    Map<String, dynamic> compra,
    List<Map<String, dynamic>> items,
  ) async {
    final empresa = await DBHelper.obtenerNombreNegocio();
    final pdf = pw.Document();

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
              pw.Text('ORDEN DE COMPRA #${txt(compra, 'folio')}',
                  style: pw.TextStyle(
                      fontSize: 14, fontWeight: pw.FontWeight.bold)),
            ],
          ),
          pw.Divider(),
          pw.Text('Proveedor: ${txt(compra, 'proveedor_nombre')}'),
          pw.Text(
              'Fecha: ${txt(compra, 'fecha')} | Estatus: ${txt(compra, 'estatus')}'),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headers: [
              'Código',
              'Materia Prima',
              'Cant.',
              'Costo PT',
              'C. Unit.',
              'Subtotal'
            ],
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
                    'Subtotal: \$${numVal(compra, 'subtotal').toStringAsFixed(2)}'),
                pw.Text(
                    'IVA (16%): \$${numVal(compra, 'iva').toStringAsFixed(2)}'),
                pw.Divider(),
                pw.Text(
                  'TOTAL: \$${numVal(compra, 'total').toStringAsFixed(2)}',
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
