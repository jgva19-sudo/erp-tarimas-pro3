import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../db/db_helper.dart';

class EtiquetasQrPdf {
  static Future<void> imprimirEtiquetaLote({
    required Map<String, dynamic> orden,
    int piezasPorEstiba = 20,
    bool conTratamientoHt = true,
  }) async {
    final cfg = await DBHelper.obtenerConfig();
    final empresa = txt(cfg, 'nombre_negocio',
        def: 'SOLUCIONES INTEGRALES E INNOVACIONES');

    final folio = txt(orden, 'folio');
    final codMod = txt(orden, 'mod_codigo');
    final nomMod = txt(orden, 'mod_nombre');
    final fecha = txt(orden, 'fecha');
    final totalPzas = numVal(orden, 'cantidad').toStringAsFixed(0);
    final notas = txt(orden, 'notas');

    final datosQr =
        'LOTE:$folio|MOD:$codMod|DESC:$nomMod|QTY:$totalPzas|ESTIBA:$piezasPorEstiba|FECHA:$fecha|HT:${conTratamientoHt ? 'MX-HT' : 'N/A'}';

    final pdf = pw.Document();
    final verde = PdfColor.fromHex('#1B5E20');

    pdf.addPage(
      pw.Page(
        pageFormat: const PdfPageFormat(
          4 * PdfPageFormat.inch,
          6 * PdfPageFormat.inch,
          marginAll: 12,
        ),
        build: (context) {
          return pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: verde, width: 2),
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  empresa.toUpperCase(),
                  style: pw.TextStyle(
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                      color: verde),
                ),
                pw.Divider(color: verde, thickness: 1.5),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('LOTE DE PRODUCCIÓN',
                            style: const pw.TextStyle(fontSize: 8)),
                        pw.Text(folio,
                            style: pw.TextStyle(
                                fontSize: 18, fontWeight: pw.FontWeight.bold)),
                        pw.SizedBox(height: 4),
                        pw.Text('FECHA: $fecha',
                            style: const pw.TextStyle(fontSize: 9)),
                      ],
                    ),
                    pw.BarcodeWidget(
                      barcode: pw.Barcode.qrCode(),
                      data: datosQr,
                      width: 78,
                      height: 78,
                    ),
                  ],
                ),
                pw.Divider(),
                pw.Text('MODELO / CÓDIGO:',
                    style: const pw.TextStyle(fontSize: 8)),
                pw.Text('$codMod - $nomMod',
                    style: pw.TextStyle(
                        fontSize: 12, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 8),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Container(
                      padding: const pw.EdgeInsets.all(6),
                      decoration: pw.BoxDecoration(
                        color: PdfColors.grey200,
                        borderRadius: pw.BorderRadius.circular(4),
                      ),
                      child: pw.Column(
                        children: [
                          pw.Text('TOTAL LOTE',
                              style: const pw.TextStyle(fontSize: 7.5)),
                          pw.Text('$totalPzas PZAS',
                              style: pw.TextStyle(
                                  fontSize: 12,
                                  fontWeight: pw.FontWeight.bold)),
                        ],
                      ),
                    ),
                    pw.Container(
                      padding: const pw.EdgeInsets.all(6),
                      decoration: pw.BoxDecoration(
                        color: PdfColors.grey200,
                        borderRadius: pw.BorderRadius.circular(4),
                      ),
                      child: pw.Column(
                        children: [
                          pw.Text('ESTIBA / PAQ.',
                              style: const pw.TextStyle(fontSize: 7.5)),
                          pw.Text('$piezasPorEstiba PZAS',
                              style: pw.TextStyle(
                                  fontSize: 12,
                                  fontWeight: pw.FontWeight.bold)),
                        ],
                      ),
                    ),
                  ],
                ),
                if (conTratamientoHt) ...[
                  pw.SizedBox(height: 10),
                  pw.Container(
                    width: double.infinity,
                    padding: const pw.EdgeInsets.all(6),
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(color: PdfColors.black, width: 1.5),
                    ),
                    child: pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                      children: [
                        pw.Text('IPPC',
                            style: pw.TextStyle(
                                fontSize: 13, fontWeight: pw.FontWeight.bold)),
                        pw.Text('MX - NIMF-15\nTRATAMIENTO TÉRMICO (HT)',
                            textAlign: pw.TextAlign.center,
                            style: pw.TextStyle(
                                fontSize: 8.5,
                                fontWeight: pw.FontWeight.bold)),
                      ],
                    ),
                  ),
                ],
                pw.Spacer(),
                if (notas.isNotEmpty)
                  pw.Text(notas,
                      maxLines: 2,
                      style: const pw.TextStyle(
                          fontSize: 7.5, color: PdfColors.grey700)),
              ],
            ),
          );
        },
      ),
    );

    final bytes = await pdf.save();
    await Printing.layoutPdf(
      name: 'Etiqueta_QR_$folio.pdf',
      onLayout: (_) async => bytes,
    );
  }
}
