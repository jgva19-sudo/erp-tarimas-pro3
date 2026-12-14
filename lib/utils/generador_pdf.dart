import 'dart:typed_data';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'ingenieria_tarimas.dart';

class GeneradorPdf {
  static double _n(Map<String, dynamic> m, String k, {double def = 0.0}) =>
      double.tryParse(m[k]?.toString() ?? '') ?? def;

  static String _t(Map<String, dynamic> m, String k, {String def = ''}) =>
      (m[k]?.toString() ?? '').trim().isNotEmpty
          ? m[k].toString().trim()
          : def;

  static String _mxn(num v) =>
      NumberFormat.currency(locale: 'es_MX', symbol: '\$').format(v);

  // Logo Vectorial 1: SOLUCIONES INTEGRALES (Sección Madera - Sin "Y CONSTRUCCIÓN")
  static pw.Widget _logoSolucionesVectorial() {
    final azulRey = PdfColor.fromHex('#003399');
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: pw.BoxDecoration(
        color: azulRey,
        borderRadius: pw.BorderRadius.circular(4),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.SizedBox(
            width: 34,
            height: 34,
            child: pw.CustomPaint(
              size: const PdfPoint(34, 34),
              painter: (canvas, size) {
                canvas
                  ..setStrokeColor(PdfColors.white)
                  ..setLineWidth(1.9);
                for (int i = 0; i < 6; i++) {
                  final r = 8.0 + i * 3.8;
                  canvas.drawEllipse(22 - i * 0.8, 17, r * 0.72, r);
                  canvas.strokePath();
                }
                canvas
                  ..setFillColor(azulRey)
                  ..drawRect(18, 0, 18, 34)
                  ..fillPath();
              },
            ),
          ),
          pw.SizedBox(width: 6),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              mainAxisSize: pw.MainAxisSize.min,
              children: [
                pw.Text(
                  'SOLUCIONES INTEGRALES E INNOVACIONES DISEÑO',
                  style: pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 6.4,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  'C R E A T I V I D A D   E N   T U S   M A N O S',
                  style: pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 6.8,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Logo Vectorial 2: VF EMPAQUES (Sección Cartón y Embalajes)
  static pw.Widget _logoVfVectorial() {
    final negroLogo = PdfColor.fromHex('#18181B');
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      mainAxisSize: pw.MainAxisSize.min,
      children: [
        pw.SizedBox(
          width: 44,
          height: 32,
          child: pw.CustomPaint(
            size: const PdfPoint(44, 32),
            painter: (canvas, size) {
              canvas
                ..setStrokeColor(negroLogo)
                ..setLineWidth(4.5)
                ..setLineCap(PdfLineCap.round)
                ..setLineJoin(PdfLineJoin.round);
              canvas
                ..moveTo(6, 30)
                ..lineTo(15, 11)
                ..lineTo(24, 30)
                ..strokePath();
              canvas
                ..moveTo(21, 5)
                ..lineTo(21, 23)
                ..lineTo(35, 23)
                ..moveTo(21, 15)
                ..lineTo(32, 15)
                ..strokePath();
            },
          ),
        ),
        pw.Text(
          'EMPAQUES',
          style: pw.TextStyle(
            color: negroLogo,
            fontSize: 8.5,
            fontWeight: pw.FontWeight.bold,
            letterSpacing: 0.8,
          ),
        ),
      ],
    );
  }

  static pw.Widget _construirMembreteCotizacion({
    required String tituloDoc,
    required String folio,
    required String fecha,
    required bool esInterna,
  }) {
    final azulCorporativo = PdfColor.fromHex('#003399');
    final verdeBosque = PdfColor.fromHex('#1B4332');
    final colorAcento =
        esInterna ? PdfColor.fromHex('#92400E') : azulCorporativo;

    return pw.Container(
      padding: const pw.EdgeInsets.only(bottom: 10),
      decoration: pw.BoxDecoration(
        border: pw.Border(
          bottom: pw.BorderSide(color: colorAcento, width: 2.0),
        ),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Expanded(
            flex: 6,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                _logoSolucionesVectorial(),
                pw.SizedBox(height: 3),
                pw.Text(
                  'División Madera • Tarimas, Huacales y Embalajes Industriales',
                  style: pw.TextStyle(
                    fontSize: 7.5,
                    color: verdeBosque,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(width: 12),
          pw.Expanded(
            flex: 3,
            child: pw.Container(
              padding:
                  const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#F8FAFC'),
                borderRadius: pw.BorderRadius.circular(6),
                border: pw.Border.all(color: PdfColors.grey300),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    tituloDoc,
                    textAlign: pw.TextAlign.right,
                    style: pw.TextStyle(
                      fontSize: 9.8,
                      fontWeight: pw.FontWeight.bold,
                      color: colorAcento,
                    ),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    'Folio: #$folio',
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.black,
                    ),
                  ),
                  pw.Text(
                    'Fecha: $fecha',
                    style: const pw.TextStyle(
                      fontSize: 8.0,
                      color: PdfColors.grey700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _tarjetaMetrica({
    required String titulo,
    required String valor,
    required String subtitulo,
    required PdfColor bordeColor,
  }) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        decoration: pw.BoxDecoration(
          color: PdfColors.white,
          borderRadius: pw.BorderRadius.circular(6),
          border: pw.Border.all(color: bordeColor, width: 1.0),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              titulo.toUpperCase(),
              style: const pw.TextStyle(
                fontSize: 6.8,
                color: PdfColors.grey700,
              ),
            ),
            pw.SizedBox(height: 2),
            pw.Text(
              valor,
              style: pw.TextStyle(
                fontSize: 9.2,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.black,
              ),
            ),
            if (subtitulo.isNotEmpty) ...[
              pw.SizedBox(height: 1),
              pw.Text(
                subtitulo,
                style: const pw.TextStyle(
                  fontSize: 6.8,
                  color: PdfColors.grey600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
  static Future<void> imprimirCotizacion(
    Map<String, dynamic> cotizacion,
    List<Map<String, dynamic>> items,
    bool compartir,
    Uint8List? planoBytes,
  ) async {
    final pdf = pw.Document();
    final esInterna = cotizacion['es_interna'] == true;

    final folio = _t(cotizacion, 'folio', def: 'S/N');
    final fecha = _t(cotizacion, 'fecha',
        def: DateFormat('yyyy-MM-dd').format(DateTime.now()));
    final cliente = _t(cotizacion, 'cliente_nombre',
        def: _t(cotizacion, 'cliente', def: 'Cliente General'));
    final proyecto =
        _t(cotizacion, 'nombre_proyecto', def: 'Embalaje Industrial');
    final tipo = _t(cotizacion, 'tipo_producto', def: 'TARIMA');

    final largoIn = _n(cotizacion, 'largo_in', def: 48);
    final anchoIn = _n(cotizacion, 'ancho_in', def: 40);
    final altoIn = _n(cotizacion, 'alto_in', def: 5.5);
    final largoCm = (largoIn * 2.54).toStringAsFixed(1);
    final anchoCm = (anchoIn * 2.54).toStringAsFixed(1);
    final altoCm = (altoIn * 2.54).toStringAsFixed(1);

    final cantLote = _n(cotizacion, 'cantidad_lote', def: 1);
    final precioUnit = _n(cotizacion, 'precio_sin_iva');
    final subtotal = precioUnit * cantLote;
    final iva = _n(cotizacion, 'iva', def: subtotal * 0.16);
    final totalConIva = _n(cotizacion, 'total_con_iva', def: subtotal + iva);
    final totalPt = _n(cotizacion, 'total_pt');
    final costoMat = _n(cotizacion, 'costo_materiales');
    final margenPct = _n(cotizacion, 'utilidad_pct', def: 30);

    final condiciones = _t(cotizacion, 'condiciones_pago',
        def: '50% anticipo al confirmar pedido y 50% contra entrega.');

    final ing = IngenieriaTarimas.calcularResistenciaYPeso(
      tipoProducto: tipo,
      largoIn: largoIn,
      anchoIn: anchoIn,
      altoIn: altoIn,
      tablasSup: 7,
      tablasInf: 3,
      taconesFrontales: 3,
      filasHaciaAtras: 3,
      entrelazarSup: false,
      entrelazarInf: false,
      conDiagonales: true,
      piesTablaresCotizados: totalPt,
    );
    final cargaDin = (ing['carga_dinamica_kg'] as double).toStringAsFixed(0);
    final cargaEst = (ing['carga_estatica_kg'] as double).toStringAsFixed(0);
    final pesoEst = (ing['peso_kg'] as double).toStringAsFixed(1);

    final azulCorp = PdfColor.fromHex('#003399');
    final verdeCorp = PdfColor.fromHex('#1B4332');
    final colorHeaderTabla =
        esInterna ? PdfColor.fromHex('#78350F') : azulCorp;

    final planoImg = planoBytes != null ? pw.MemoryImage(planoBytes) : null;
    final rawSubs = cotizacion['planos_subensambles'];
    final Map<String, Uint8List> mapasSub = {};
    if (rawSubs is Map) {
      rawSubs.forEach((k, v) {
        if (v is Uint8List) mapasSub[k.toString()] = v;
      });
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.fromLTRB(28, 24, 28, 28),
        header: (ctx) => _construirMembreteCotizacion(
          tituloDoc: esInterna
              ? 'HOJA DE COSTOS E INGENIERÍA'
              : 'COTIZACIÓN COMERCIAL',
          folio: folio,
          fecha: fecha,
          esInterna: esInterna,
        ),
        footer: (ctx) => pw.Container(
          padding: const pw.EdgeInsets.only(top: 6),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              top: pw.BorderSide(color: PdfColors.grey300, width: 0.7),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Soluciones Integrales e Innovaciones Diseño  |  Precios expresados en Moneda Nacional (MXN)',
                style:
                    const pw.TextStyle(fontSize: 7, color: PdfColors.grey600),
              ),
              pw.Text(
                'Página ${ctx.pageNumber} de ${ctx.pagesCount}',
                style:
                    const pw.TextStyle(fontSize: 7, color: PdfColors.grey600),
              ),
            ],
          ),
        ),
        build: (ctx) => [
          pw.SizedBox(height: 10),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#F8FAFC'),
              borderRadius: pw.BorderRadius.circular(6),
              border: pw.Border.all(color: PdfColors.grey300),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Expanded(
                  flex: 3,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'ATENCIÓN A / CLIENTE:',
                        style: const pw.TextStyle(
                            fontSize: 7.2, color: PdfColors.grey700),
                      ),
                      pw.Text(
                        cliente,
                        style: pw.TextStyle(
                            fontSize: 11, fontWeight: pw.FontWeight.bold),
                      ),
                      pw.SizedBox(height: 3),
                      pw.Text(
                        'Modelo / Proyecto: $proyecto',
                        style: const pw.TextStyle(fontSize: 9),
                      ),
                    ],
                  ),
                ),
                pw.Expanded(
                  flex: 2,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                        'Vigencia de Cotización: 15 días',
                        style: pw.TextStyle(
                            fontSize: 8.2,
                            fontWeight: pw.FontWeight.bold,
                            color: azulCorp),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        'Lote Cotizado: ${cantLote.toStringAsFixed(0)} piezas',
                        style: const pw.TextStyle(fontSize: 8.5),
                      ),
                      pw.Text(
                        'División: Madera Industrial',
                        style: const pw.TextStyle(
                            fontSize: 8, color: PdfColors.grey700),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 8),
          pw.Row(
            children: [
              _tarjetaMetrica(
                titulo: 'Estructura',
                valor: tipo,
                subtitulo: 'Diseño Industrial a Medida',
                bordeColor: azulCorp,
              ),
              pw.SizedBox(width: 6),
              _tarjetaMetrica(
                titulo: 'Dimensiones (L × A × H)',
                valor:
                    '${largoIn.toStringAsFixed(1)}" × ${anchoIn.toStringAsFixed(1)}" × ${altoIn.toStringAsFixed(1)}"',
                subtitulo: '$largoCm × $anchoCm × $altoCm cm',
                bordeColor: verdeCorp,
              ),
              pw.SizedBox(width: 6),
              _tarjetaMetrica(
                titulo: 'Capacidad de Carga',
                valor: 'Din: $cargaDin kg',
                subtitulo: 'Estática: $cargaEst kg',
                bordeColor: azulCorp,
              ),
              pw.SizedBox(width: 6),
              _tarjetaMetrica(
                titulo: 'Peso Aprox. / Pieza',
                valor: '$pesoEst kg',
                subtitulo: esInterna
                    ? 'Madera: ${totalPt.toStringAsFixed(2)} PT'
                    : 'Madera de Pino / Industrial',
                bordeColor: verdeCorp,
              ),
            ],
          ),
          pw.SizedBox(height: 10),
          if (planoImg != null) ...[
            pw.Container(
              width: double.infinity,
              height: 215,
              padding: const pw.EdgeInsets.all(4),
              decoration: pw.BoxDecoration(
                color: PdfColors.white,
                borderRadius: pw.BorderRadius.circular(6),
                border: pw.Border.all(color: PdfColors.grey400, width: 0.9),
              ),
              child: pw.Image(planoImg, fit: pw.BoxFit.contain),
            ),
            pw.SizedBox(height: 10),
          ],
          if (!esInterna) ...[
            pw.TableHelper.fromTextArray(
              headerDecoration: pw.BoxDecoration(color: colorHeaderTabla),
              headerStyle: pw.TextStyle(
                color: PdfColors.white,
                fontWeight: pw.FontWeight.bold,
                fontSize: 8.5,
              ),
              cellStyle: const pw.TextStyle(fontSize: 8.5),
              cellPadding:
                  const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 7),
              border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.6),
              columnWidths: {
                0: const pw.FlexColumnWidth(1.0),
                1: const pw.FlexColumnWidth(4.5),
                2: const pw.FlexColumnWidth(1.6),
                3: const pw.FlexColumnWidth(1.8),
              },
              headers: [
                'Cant.',
                'Descripción Técnica del Producto',
                'Precio Unit.',
                'Subtotal s/IVA',
              ],
              data: [
                [
                  '${cantLote.toStringAsFixed(0)} pzas',
                  '$proyecto ($tipo)\nMedidas: ${largoIn.toStringAsFixed(1)}" × ${anchoIn.toStringAsFixed(1)}" × ${altoIn.toStringAsFixed(1)}" ($largoCm × $anchoCm × $altoCm cm)\nCapacidad Dinámica: $cargaDin kg | Estática: $cargaEst kg',
                  _mxn(precioUnit),
                  _mxn(subtotal),
                ],
              ],
            ),
          ] else ...[
            pw.Text(
'DESGLOSE INTERNO DE MATERIALES, CORTES Y SERVICIOS (POR PIEZA)',
style: pw.TextStyle(
fontSize: 9,
fontWeight: pw.FontWeight.bold,
color: colorHeaderTabla,
),
),
pw.SizedBox(height: 4),
pw.TableHelper.fromTextArray(
headerDecoration: pw.BoxDecoration(color: colorHeaderTabla),
headerStyle: pw.TextStyle(
color: PdfColors.white,
fontWeight: pw.FontWeight.bold,
fontSize: 7.5,
),
cellStyle: const pw.TextStyle(fontSize: 7.4),
cellPadding:
const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
columnWidths: {
0: const pw.FlexColumnWidth(1.1),
1: const pw.FlexColumnWidth(2.2),
2: const pw.FlexColumnWidth(3.3),
3: const pw.FlexColumnWidth(0.9),
4: const pw.FlexColumnWidth(1.0),
5: const pw.FlexColumnWidth(1.1),
6: const pw.FlexColumnWidth(1.2),
},
headers: [
'Código',
'Material',
'Especificación de Corte',
'Cant.',
'PT Tot.',
'C. Unit',
'Subtotal',
],
data: listaItems.map((it) {
final pt = _n(it, 'pt_total', def: _n(it, 'pie_tablar'));
return [
_t(it, 'mp_codigo'),
_t(it, 'mp_nombre'),
_t(it, 'detalle_corte'),
_n(it, 'cantidad').toStringAsFixed(
_n(it, 'cantidad') % 1 == 0 ? 0 : 2),
pt > 0 ? pt.toStringAsFixed(2) : '-',
_mxn(_n(it, 'costo_unitario')),
_mxn(_n(it, 'subtotal')),
];
}).toList(),
),
],
pw.SizedBox(height: 10),
pw.Row(
crossAxisAlignment: pw.CrossAxisAlignment.start,
children: [
pw.Expanded(
flex: 3,
child: pw.Container(
padding: const pw.EdgeInsets.all(8),
decoration: pw.BoxDecoration(
color: PdfColor.fromHex('#F8FAFC'),
borderRadius: pw.BorderRadius.circular(6),
border: pw.Border.all(color: PdfColors.grey300),
),
child: pw.Column(
crossAxisAlignment: pw.CrossAxisAlignment.start,
children: [
pw.Text(
'CONDICIONES COMERCIALES Y NOTAS:',
style: pw.TextStyle(
fontSize: 7.8,
fontWeight: pw.FontWeight.bold,
color: azulCorp,
),
),
pw.SizedBox(height: 3),
pw.Text(
condiciones,
style: const pw.TextStyle(fontSize: 8),
),
pw.SizedBox(height: 4),
pw.Text(
'• Tiempo de entrega sujeto a confirmación de orden de compra.\n• Precios en MXN más I.V.A. (16%).',
style: const pw.TextStyle(
fontSize: 7.2, color: PdfColors.grey700),
),
],
),
),
),
pw.SizedBox(width: 12),
pw.Expanded(
flex: 2,
child: pw.Container(
padding: const pw.EdgeInsets.all(8),
decoration: pw.BoxDecoration(
color: PdfColor.fromHex('#F0FDF4'),
borderRadius: pw.BorderRadius.circular(6),
border: pw.Border.all(color: verdeCorp, width: 0.9),
),
child: pw.Column(
crossAxisAlignment: pw.CrossAxisAlignment.end,
children: [
if (esInterna) ...[
pw.Text(
'Costo Total / Pieza: ${_mxn(costoMat)}',
style: pw.TextStyle(
fontSize: 8.2,
fontWeight: pw.FontWeight.bold,
color: PdfColor.fromHex('#92400E')),
),
pw.Text(
'Margen Aplicado: ${margenPct.toStringAsFixed(1)}% (${_mxn(precioUnit - costoMat)}/pza)',
style: const pw.TextStyle(fontSize: 7.8),
),
pw.Divider(height: 8),
],
pw.Text(
'Precio Unitario s/IVA: ${_mxn(precioUnit)}',
style: pw.TextStyle(
fontSize: 8.5, fontWeight: pw.FontWeight.bold),
),
pw.SizedBox(height: 2),
pw.Text(
'Subtotal (${cantLote.toStringAsFixed(0)} pzas): ${_mxn(subtotal)}',
style: const pw.TextStyle(fontSize: 8.5),
),
pw.Text(
'I.V.A. (16%): ${_mxn(iva)}',
style: const pw.TextStyle(fontSize: 8.5),
),
pw.Divider(height: 8),
pw.Text(
'TOTAL: ${_mxn(totalConIva)} MXN',
style: pw.TextStyle(
fontSize: 10.5,
fontWeight: pw.FontWeight.bold,
color: verdeCorp,
),
),
],
),
),
),
],
),
if (!esInterna) ...[
pw.SizedBox(height: 22),
pw.Row(
mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
children: [
pw.Column(
children: [
pw.Container(
width: 170,
decoration: const pw.BoxDecoration(
border: pw.Border(
top: pw.BorderSide(
color: PdfColors.grey600, width: 0.8)))),
pw.SizedBox(height: 3),
pw.Text('Elaboró: Soluciones Integrales',
style: const pw.TextStyle(
fontSize: 7.5, color: PdfColors.grey700)),
],
),
pw.Column(
children: [
pw.Container(
width: 170,
decoration: const pw.BoxDecoration(
border: pw.Border(
top: pw.BorderSide(
color: PdfColors.grey600, width: 0.8)))),
pw.SizedBox(height: 3),
pw.Text('Firma de Autorización del Cliente',
style: const pw.TextStyle(
fontSize: 7.5, color: PdfColors.grey700)),
],
),
],
),
],
],
),
);
if (esInterna && mapasSub.isNotEmpty) {
final List<pw.Widget> listaWidgetsSub = [];
mapasSub.forEach((nombreSub, bytes) {
listaWidgetsSub.add(
pw.Container(
width: 265,
height: 155,
padding: const pw.EdgeInsets.all(4),
decoration: pw.BoxDecoration(
border: pw.Border.all(color: PdfColors.grey400),
borderRadius: pw.BorderRadius.circular(6),
),
child: pw.Image(pw.MemoryImage(bytes), fit: pw.BoxFit.contain),
),
);
});
pdf.addPage(
pw.Page(
pageFormat: PdfPageFormat.letter,
margin: const pw.EdgeInsets.all(28),
build: (ctx) => pw.Column(
crossAxisAlignment: pw.CrossAxisAlignment.start,
children: [
_construirMembreteCotizacion(
tituloDoc: 'LÁMINAS DE SUBENSAMBLE TALLER',
folio: folio,
fecha: fecha,
esInterna: true,
),
pw.SizedBox(height: 12),
pw.Wrap(
spacing: 12,
runSpacing: 12,
children: listaWidgetsSub,
),
],
),
),
);
}
final bytesPdf = await pdf.save();
final folioLimpio = folio.replaceAll('.', '');
if (compartir) {
await Printing.sharePdf(
bytes: bytesPdf,
filename: 'Cotizacion$folioLimpio.pdf',
);
} else {
await Printing.layoutPdf(
onLayout: (format) async => bytesPdf,
name: 'Cotizacion_$folioLimpio',
);
}
}
    static pw.Widget _construirMembreteNotaEmbalaje({
    required String membreteTipo,
    required String folio,
    required String fecha,
  }) {
    final azulCorp = PdfColor.fromHex('#003399');
    final m = membreteTipo.toUpperCase();
    final esSoloVf = m.contains('VF') && !m.contains('AMBOS');
    final esAmbos = m.contains('AMBOS') || m.contains('DUAL');

    return pw.Container(
      padding: const pw.EdgeInsets.only(bottom: 10),
      decoration: pw.BoxDecoration(
        border: pw.Border(
          bottom: pw.BorderSide(
            color: esSoloVf ? PdfColors.black : azulCorp,
            width: 2.0,
          ),
        ),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          if (esSoloVf)
            pw.Expanded(
              flex: 5,
              child: pw.Row(
                children: [
                  _logoVfVectorial(),
                  pw.SizedBox(width: 10),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'VF EMPAQUES',
                        style: pw.TextStyle(
                            fontSize: 13, fontWeight: pw.FontWeight.bold),
                      ),
                      pw.Text(
                        'División Cartón Corrugado y Embalajes',
                        style: const pw.TextStyle(
                            fontSize: 8, color: PdfColors.grey700),
                      ),
                    ],
                  ),
                ],
              ),
            )
          else if (esAmbos) ...[
            pw.Expanded(flex: 4, child: _logoSolucionesVectorial()),
            pw.SizedBox(width: 8),
            pw.Expanded(flex: 2, child: _logoVfVectorial()),
          ] else
            pw.Expanded(
              flex: 5,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  _logoSolucionesVectorial(),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    'División Madera • Tarimas, Huacales y Embalajes',
                    style: pw.TextStyle(
                      fontSize: 7.5,
                      color: PdfColor.fromHex('#1B4332'),
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          pw.SizedBox(width: 10),
          pw.Expanded(
            flex: 3,
            child: pw.Container(
              padding:
                  const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#F8FAFC'),
                borderRadius: pw.BorderRadius.circular(6),
                border: pw.Border.all(color: PdfColors.grey300),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'NOTA DE EMBALAJE',
                    style: pw.TextStyle(
                      fontSize: 9.5,
                      fontWeight: pw.FontWeight.bold,
                      color: esSoloVf ? PdfColors.black : azulCorp,
                    ),
                  ),
                  pw.Text(
                    'Folio: #$folio',
                    style: pw.TextStyle(
                        fontSize: 9.5, fontWeight: pw.FontWeight.bold),
                  ),
                  pw.Text(
                    'Fecha: $fecha',
                    style: const pw.TextStyle(
                        fontSize: 7.8, color: PdfColors.grey700),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static Future<void> imprimirNotaEmbalaje({
    Map<String, dynamic> nota = const {},
    List<Map<String, dynamic>> items = const [],
    List<Map<String, dynamic>> partidas = const [],
    Map<String, dynamic>? clienteEmisor,
    String? rutaCertificadoPdf,
    String? nombreCertificado,
    bool compartirDirecto = false,
    String? membrete,
    }) async {
    final listaItems = partidas.isNotEmpty ? partidas : items;
    final pdf = pw.Document();
    final folio = _t(nota, 'folio', def: 'EMB-001');
    final fecha = _t(nota, 'fecha',
        def: DateFormat('yyyy-MM-dd').format(DateTime.now()));
    final cliente = _t(nota, 'cliente_nombre',
        def: _t(nota, 'cliente', def: 'Cliente General'));
    final proyecto = _t(nota, 'proyecto', def: _t(nota, 'notas'));
    final emisorNombre = clienteEmisor != null
        ? _t(clienteEmisor, 'nombre', def: _t(clienteEmisor, 'razon_social'))
        : '';
    final membreteFinal = membrete ??
        (emisorNombre.isNotEmpty
            ? emisorNombre
            : _t(nota, 'membrete', def: 'SOLUCIONES'));

         double total = 0;
    for (final it in (partidas.isNotEmpty ? partidas : items)) {
      total += _n(it, 'subtotal');
    }

    if (total <= 0) total = _n(nota, 'total');

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(28),
        header: (ctx) => _construirMembreteNotaEmbalaje(
          membreteTipo: membreteFinal,
          folio: folio,
          fecha: fecha,
        ),
        build: (ctx) => [
          pw.SizedBox(height: 10),
          pw.Container(
            padding: const pw.EdgeInsets.all(8),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#F8FAFC'),
              border: pw.Border.all(color: PdfColors.grey300),
              borderRadius: pw.BorderRadius.circular(5),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('Cliente: $cliente',
                    style: pw.TextStyle(
                        fontSize: 10, fontWeight: pw.FontWeight.bold)),
                if (proyecto.isNotEmpty)
                  pw.Text('Referencia / Proyecto: $proyecto',
                      style: const pw.TextStyle(fontSize: 8.5)),
                if ((rutaCertificadoPdf ?? '').isNotEmpty)
                  pw.Text('Certificado NIMF-15 adjunto: $rutaCertificadoPdf',
                      style: pw.TextStyle(
                          fontSize: 8,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColor.fromHex('#1B4332'))),
              ],
            ),
          ),
          pw.SizedBox(height: 10),
          pw.TableHelper.fromTextArray(
            headerDecoration:
                pw.BoxDecoration(color: PdfColor.fromHex('#1B4332')),
            headerStyle: pw.TextStyle(
                color: PdfColors.white,
                fontWeight: pw.FontWeight.bold,
                fontSize: 8.5),
            cellStyle: const pw.TextStyle(fontSize: 8.2),
            border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
            headers: ['Cant.', 'Concepto / Embalaje', 'P. Unitario', 'Subtotal'],
                     data: (partidas.isNotEmpty ? partidas : items)
                .map((it) => [
                      _n(it, 'cantidad', def: 1).toStringAsFixed(0),
                      _t(it, 'descripcion',
                          def: _t(it, 'concepto', def: _t(it, 'nombre'))),
                      _mxn(_n(it, 'precio_unitario')),
                      _mxn(_n(it, 'subtotal')),
                    ])
                .toList(),
          ),
          pw.SizedBox(height: 10),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              'TOTAL NOTA: ${_mxn(total)} MXN',
              style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColor.fromHex('#1B4332')),
            ),
          ),
        ],
      ),
    );

    final bytes = await pdf.save();
    if (compartirDirecto) {
      await Printing.sharePdf(
          bytes: bytes, filename: 'Nota_Embalaje_$folio.pdf');
    } else {
      await Printing.layoutPdf(
          onLayout: (format) async => bytes, name: 'Nota_Embalaje_$folio');
    }
  }
  static Future<void> imprimirOrdenFabricacion(
    Map<String, dynamic> orden,
    List<Map<String, dynamic>> items, {
    bool compartir = false,
    bool compartirDirecto = false,
    Uint8List? planoBytes,
  }) async {
    final pdf = pw.Document();
    final folio = _t(orden, 'folio', def: 'OF-00001');
    final fecha = _t(orden, 'fecha',
        def: DateFormat('yyyy-MM-dd').format(DateTime.now()));
    final cliente = _t(orden, 'cliente', def: 'Producción Interna');
    final producto = _t(orden, 'producto', def: _t(orden, 'nombre'));
    final cant = _n(orden, 'cantidad', def: 1);
    final planoImg = planoBytes != null ? pw.MemoryImage(planoBytes) : null;

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(28),
        header: (ctx) => _construirMembreteCotizacion(
          tituloDoc: 'ORDEN DE FABRICACIÓN',
          folio: folio,
          fecha: fecha,
          esInterna: true,
        ),
        build: (ctx) => [
          pw.SizedBox(height: 10),
          pw.Text('Cliente: $cliente  |  Modelo: $producto',
              style:
                  pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
          pw.Text(
              'Medidas: ${_n(orden, 'largo_in')}" × ${_n(orden, 'ancho_in')}" × ${_n(orden, 'alto_in')}"  |  Cantidad a Fabricar: ${cant.toStringAsFixed(0)} piezas',
              style: const pw.TextStyle(fontSize: 9)),
          pw.SizedBox(height: 8),
          if (planoImg != null) ...[
            pw.Container(
              height: 180,
              width: double.infinity,
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey400),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Image(planoImg, fit: pw.BoxFit.contain),
            ),
            pw.SizedBox(height: 8),
          ],
          if (items.isNotEmpty)
            pw.TableHelper.fromTextArray(
              headerDecoration:
                  pw.BoxDecoration(color: PdfColor.fromHex('#1B4332')),
              headerStyle: pw.TextStyle(
                  color: PdfColors.white,
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 8),
              cellStyle: const pw.TextStyle(fontSize: 8),
              border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
              headers: ['Código', 'Material', 'Detalle de Corte', 'Cantidad'],
              data: items
                  .map((it) => [
                        _t(it, 'mp_codigo'),
                        _t(it, 'mp_nombre'),
                        _t(it, 'detalle_corte'),
                        _n(it, 'cantidad').toStringAsFixed(0),
                      ])
                  .toList(),
            ),
        ],
      ),
    );

    final bytes = await pdf.save();
    if (compartir || compartirDirecto) {
      await Printing.sharePdf(bytes: bytes, filename: 'Orden_$folio.pdf');
    } else {
      await Printing.layoutPdf(
          onLayout: (format) async => bytes, name: 'Orden_$folio');
    }
  }

  static Future<void> imprimirOrdenCompra(
    Map<String, dynamic> compra,
    List<Map<String, dynamic>> items, {
    bool compartir = false,
    bool compartirDirecto = false,
  }) async {
    final pdf = pw.Document();
    final folio = _t(compra, 'folio', def: 'OC-001');
    final fecha = _t(compra, 'fecha',
        def: DateFormat('yyyy-MM-dd').format(DateTime.now()));
    final proveedor = _t(compra, 'proveedor', def: 'Proveedor');

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(28),
        header: (ctx) => _construirMembreteCotizacion(
          tituloDoc: 'ORDEN DE COMPRA',
          folio: folio,
          fecha: fecha,
          esInterna: false,
        ),
        build: (ctx) => [
          pw.SizedBox(height: 10),
          pw.Text('Proveedor: $proveedor',
              style:
                  pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 8),
          pw.TableHelper.fromTextArray(
            headerDecoration:
                pw.BoxDecoration(color: PdfColor.fromHex('#003399')),
            headerStyle: pw.TextStyle(
                color: PdfColors.white,
                fontWeight: pw.FontWeight.bold,
                fontSize: 8),
            cellStyle: const pw.TextStyle(fontSize: 8),
            border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
            headers: ['Código', 'Descripción', 'Cant.', 'Costo Unit.', 'Total'],
            data: items
                .map((it) => [
                      _t(it, 'mp_codigo'),
                      _t(it, 'mp_nombre'),
                      _n(it, 'cantidad').toStringAsFixed(2),
                      _mxn(_n(it, 'costo_unitario')),
                      _mxn(_n(it, 'subtotal')),
                    ])
                .toList(),
          ),
          pw.SizedBox(height: 10),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              'TOTAL COMPRA: ${_mxn(_n(compra, 'total'))} MXN',
              style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    final bytes = await pdf.save();
    if (compartir || compartirDirecto) {
      await Printing.sharePdf(bytes: bytes, filename: 'Compra_$folio.pdf');
    } else {
      await Printing.layoutPdf(
          onLayout: (format) async => bytes, name: 'Compra_$folio');
    }
  }

  static Future<void> imprimirNotaVenta(
    Map<String, dynamic> venta,
    List<Map<String, dynamic>> items, {
    bool compartir = false,
    bool compartirDirecto = false,
}) async {
final pdf = pw.Document();
final folio = _t(venta, 'folio', def: 'NV-001');
final fecha = _t(venta, 'fecha',
def: DateFormat('yyyy-MM-dd').format(DateTime.now()));
final cliente = _t(venta, 'cliente_nombre',
def: _t(venta, 'cliente', def: 'Cliente General'));
pdf.addPage(
pw.MultiPage(
pageFormat: PdfPageFormat.letter,
margin: const pw.EdgeInsets.all(28),
header: (ctx) => _construirMembreteCotizacion(
tituloDoc: 'NOTA DE VENTA / REMISIÓN',
folio: folio,
fecha: fecha,
esInterna: false,
),
build: (ctx) => [
pw.SizedBox(height: 10),
pw.Text('Cliente: $cliente',
style:
pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold)),
pw.SizedBox(height: 8),
pw.TableHelper.fromTextArray(
headerDecoration:
pw.BoxDecoration(color: PdfColor.fromHex('#003399')),
headerStyle: pw.TextStyle(
color: PdfColors.white,
fontWeight: pw.FontWeight.bold,
fontSize: 8),
cellStyle: const pw.TextStyle(fontSize: 8),
border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
headers: ['Cant.', 'Producto', 'Precio Unit.', 'Subtotal'],
data: items
.map((it) => [
_n(it, 'cantidad', def: 1).toStringAsFixed(0),
_t(it, 'producto', def: _t(it, 'nombre')),
_mxn(_n(it, 'precio_unitario')),
_mxn(_n(it, 'subtotal')),
])
.toList(),
),
pw.SizedBox(height: 10),
pw.Align(
alignment: pw.Alignment.centerRight,
child: pw.Text(
'TOTAL VENTA: ${_mxn(_n(venta, 'total'))} MXN',
style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
),
),
],
),
);
final bytes = await pdf.save();
if (compartir || compartirDirecto) {
await Printing.sharePdf(bytes: bytes, filename: 'Venta_$folio.pdf');
} else {
await Printing.layoutPdf(
onLayout: (format) async => bytes, name: 'Venta_$folio');
}
}
}
