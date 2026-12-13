import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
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

  static Future<pw.MemoryImage?> _cargarLogoSeguro(String assetPath) async {
    try {
      final data = await rootBundle.load(assetPath);
      return pw.MemoryImage(data.buffer.asUint8List());
    } catch (_) {
      return null;
    }
  }

  static pw.Widget _construirMembreteDual({
    required pw.MemoryImage? logoSoluciones,
    required pw.MemoryImage? logoVf,
    required String tituloDoc,
    required String folio,
    required String fecha,
    required bool esInterna,
  }) {
    final azulCorporativo = PdfColor.fromHex('#003399');
    final verdeBosque = PdfColor.fromHex('#1B4332');
    final colorAcento = esInterna ? PdfColor.fromHex('#92400E') : azulCorporativo;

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
          // IZQUIERDA: SOLUCIONES INTEGRALES (Sección Madera)
          pw.Expanded(
            flex: 4,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                if (logoSoluciones != null)
                  pw.Container(
                    height: 44,
                    child: pw.Image(logoSoluciones, fit: pw.BoxFit.contain),
                  )
                else
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                        horizontal: 8, vertical: 6),
                    decoration: pw.BoxDecoration(
                      color: azulCorporativo,
                      borderRadius: pw.BorderRadius.circular(4),
                    ),
                    child: pw.Text(
                      'SOLUCIONES INTEGRALES\nE INNOVACIONES DISEÑO Y CONSTRUCCIÓN',
                      style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 8.5,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
                pw.SizedBox(height: 3),
                pw.Text(
                  'División Madera • Tarimas, Huacales y Embalajes Industriales',
                  style: pw.TextStyle(
                    fontSize: 7.2,
                    color: verdeBosque,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(width: 8),

          // CENTRO: TÍTULO DEL DOCUMENTO Y FOLIO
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
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  pw.Text(
                    tituloDoc,
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                      color: colorAcento,
                    ),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    'Folio: #$folio',
                    style: pw.TextStyle(
                      fontSize: 9.5,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.black,
                    ),
                  ),
                  pw.Text(
                    'Fecha: $fecha',
                    style: const pw.TextStyle(
                      fontSize: 7.8,
                      color: PdfColors.grey700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          pw.SizedBox(width: 8),

          // DERECHA: VF EMPAQUES (Sección Cartón y Embalajes)
          pw.Expanded(
            flex: 3,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                if (logoVf != null)
                  pw.Container(
                    height: 44,
                    child: pw.Image(logoVf, fit: pw.BoxFit.contain),
                  )
                else
                  pw.Text(
                    'VF EMPAQUES',
                    style: pw.TextStyle(
                      fontSize: 13,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.black,
                    ),
                  ),
                pw.SizedBox(height: 3),
                pw.Text(
                  'División Cartón y Embalajes',
                  textAlign: pw.TextAlign.right,
                  style: const pw.TextStyle(
                    fontSize: 7.2,
                    color: PdfColors.grey700,
                  ),
                ),
              ],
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
    final logoSoluciones =
        await _cargarLogoSeguro('assets/logos/logo_soluciones_integrales.png');
    final logoVf =
        await _cargarLogoSeguro('assets/logos/logo_vf_empaques.png');

    final folio = _t(cotizacion, 'folio', def: 'S/N');
    final fecha = _t(cotizacion, 'fecha',
        def: DateFormat('yyyy-MM-dd').format(DateTime.now()));
    final cliente = _t(cotizacion, 'cliente_nombre',
        def: _t(cotizacion, 'cliente', def: 'Cliente General'));
    final proyecto = _t(cotizacion, 'nombre_proyecto', def: 'Embalaje Industrial');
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
      piesTablaresCotizados: totalPt,
    );
    final cargaDin = (ing['carga_dinamica_kg'] as double).toStringAsFixed(0);
    final cargaEst = (ing['carga_estatica_kg'] as double).toStringAsFixed(0);
    final pesoEst = (ing['peso_kg'] as double).toStringAsFixed(1);

    final azulCorp = PdfColor.fromHex('#003399');
    final verdeCorp = PdfColor.fromHex('#1B4332');
    final colorHeaderTabla = esInterna ? PdfColor.fromHex('#78350F') : azulCorp;

    final planoImg = planoBytes != null ? pw.MemoryImage(planoBytes) : null;
    final rawSubs = cotizacion['planos_subensambles'];
    final Map<String, Uint8List> mapasSub = {};
    if (rawSubs is Map) {
      rawSubs.forEach((k, v) {
        if (v is Uint8List) mapasSub[k.toString()] = v;
      });
    }

    // =========================================================================
    // HOJA 1: COTIZACIÓN EJECUTIVA CLIENTE / HOJA INTERNA DE COSTOS
    // =========================================================================
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.fromLTRB(28, 24, 28, 28),
        header: (ctx) => _construirMembreteDual(
          logoSoluciones: logoSoluciones,
          logoVf: logoVf,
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
                'Soluciones Integrales e Innovaciones • VF Empaques  |  Precios expresados en Moneda Nacional (MXN)',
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

          // 1. DATOS DEL CLIENTE Y PROYECTO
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
                        'División: ${tipo.toUpperCase().contains('CARTON') ? 'Cartón y Embalajes' : 'Madera Industrial'}',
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

          // 2. FICHA TÉCNICA DESTACADA (4 TARJETAS LIMPIAS)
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

          // 3. PLANO TÉCNICO 3D Y VISTAS ORTOGONALES ACOTADAS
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
// 4. TABLA COMERCIAL (CLIENTE) O EXPLOSIÓN DE COSTOS (INTERNA)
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
data: items.map((it) {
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
// 5. TOTALES Y CONDICIONES COMERCIALES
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
pw.Text('Elaboró: Soluciones Integrales / VF Empaques',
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
// =========================================================================
// HOJA 2 (SOLO EN HOJA INTERNA): LÁMINAS DE TALLER POR SUBENSAMBLE
// =========================================================================
if (esInterna && mapasSub.isNotEmpty) {
final listaWidgetsSub = <pw.Widget>[];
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
_construirMembreteDual(
logoSoluciones: logoSoluciones,
logoVf: logoVf,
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
if (compartir) {
await Printing.sharePdf(
bytes: bytesPdf,
filename: 'Cotizacion_${folio.replaceAll('.', '')}.pdf',
);
} else {
await Printing.layoutPdf(
onLayout: (format) async => bytesPdf,
name: 'Cotizacion${folio.replaceAll('.', '_')}',
);
}
}
}
