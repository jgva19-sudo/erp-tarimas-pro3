import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../db/db_helper.dart';

class GeneradorPdf {
  /// 1. PDF de Cotización con despiece técnico
  static Future<void> imprimirCotizacion(
    Map<String, dynamic> cot,
    List<Map<String, dynamic>> items,
  ) async {
    final empresa = await DBHelper.obtenerNombreNegocio();
    final pdf = pw.Document();

    final filas = items.map((it) {
      return <String>[
        txt(it, 'mp_codigo', def: '-'),
        txt(it, 'mp_nombre', def: txt(it, 'descripcion_pieza')),
        txt(it, 'detalle_corte'),
        numVal(it, 'cantidad').toStringAsFixed(3),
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
              pw.Text('COTIZACIÓN #${txt(cot, 'folio')}',
                  style: pw.TextStyle(
                      fontSize: 14, fontWeight: pw.FontWeight.bold)),
            ],
          ),
          pw.Divider(),
          pw.Text('Cliente / Prospecto: ${txt(cot, 'cliente_nombre')}'),
          pw.Text(
              'Proyecto: ${txt(cot, 'nombre_proyecto')} (${txt(cot, 'tipo_producto')})'),
          pw.Text(
              'Dimensiones: ${numVal(cot, 'largo_in')}" x ${numVal(cot, 'ancho_in')}" | Fecha: ${txt(cot, 'fecha')}'),
          pw.SizedBox(height: 12),
          pw.Text('DESPIECE TÉCNICO DE MATERIALES',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: ['Código', 'Material', 'Detalle Corte', 'Cant.', 'Importe'],
            data: filas,
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            cellAlignment: pw.Alignment.centerLeft,
          ),
          pw.SizedBox(height: 14),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                    'Precio Unitario (sin IVA): \$${numVal(cot, 'precio_sin_iva').toStringAsFixed(2)}'),
                pw.Text(
                    'IVA (16%): \$${numVal(cot, 'iva').toStringAsFixed(2)}'),
                pw.Divider(),
                pw.Text(
                  'TOTAL UNITARIO CON IVA: \$${numVal(cot, 'total_con_iva').toStringAsFixed(2)}',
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
