import 'dart:io';
import 'dart:typed_data';
import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sqflite/sqflite.dart';
import '../db/db_helper.dart';

class GeneradorPdf {
  static String _pesos(num val) => '\$${val.toStringAsFixed(2)}';

  static Future<void> _entregarPdf(
    Uint8List bytes,
    String nombreArchivo, {
    required bool compartirDirecto,
  }) async {
    if (compartirDirecto) {
      try {
        final dbDir = await getDatabasesPath();
        final carpetaTemp = Directory(p.join(dbDir, 'pdfs_envio'));
        if (!await carpetaTemp.exists()) {
          await carpetaTemp.create(recursive: true);
        }
        final archivoPdf = File(p.join(carpetaTemp.path, nombreArchivo));
        await archivoPdf.writeAsBytes(bytes, flush: true);

        await Share.shareXFiles(
          [XFile(archivoPdf.path, mimeType: 'application/pdf')],
          subject: nombreArchivo.replaceAll('.pdf', ''),
        );
      } catch (_) {
        await Printing.sharePdf(bytes: bytes, filename: nombreArchivo);
      }
    } else {
      await Printing.layoutPdf(
        name: nombreArchivo,
        onLayout: (format) async => bytes,
      );
    }
  }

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
      padding: const pw.EdgeInsets.all(14),
      decoration: pw.BoxDecoration(
        color: colorPrimario,
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(empresa.toUpperCase(),
                    style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 14.5,
                        fontWeight: pw.FontWeight.bold)),
                pw.Text(subtituloEmpresa,
                    style: pw.TextStyle(
                        color: PdfColor.fromHex('#C8E6C9'), fontSize: 9)),
                pw.Text('RFC: $rfc',
                    style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 8.5,
                        fontWeight: pw.FontWeight.bold)),
                pw.Text(direccion,
                    style: const pw.TextStyle(
                        color: PdfColors.white, fontSize: 8)),
              ],
            ),
          ),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: pw.BoxDecoration(
                color: PdfColors.white,
                borderRadius: pw.BorderRadius.circular(6)),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(etiquetaDoc,
                    style: pw.TextStyle(
                        color: colorPrimario,
                        fontSize: 7.8,
                        fontWeight: pw.FontWeight.bold)),
                pw.Text(tituloFolio,
                    style: pw.TextStyle(
                        color: PdfColors.black,
                        fontSize: 12.5,
                        fontWeight: pw.FontWeight.bold)),
                pw.Text('Fecha: $fecha',
                    style: pw.TextStyle(
                        color: PdfColor.fromHex('#424242'), fontSize: 8.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }
  static Future<void> imprimirCotizacion(
    Map<String, dynamic> cot, [
    List<Map<String, dynamic>> items = const [],
    bool compartirDirecto = false,
    Uint8List? imagen3d,
  ]) async {
    final cfg = await DBHelper.obtenerConfig();
    final db = await DBHelper.database;
    final empresa = txt(cfg, 'nombre_negocio',
        def: 'SOLUCIONES INTEGRALES E INNOVACIONES');
    final rfcEmpresa = txt(cfg, 'rfc', def: 'VAAG8208193D5');
    final direccion = txt(cfg, 'direccion',
        def: 'Fray Martín de Porres 330, Colonia Padre Nieves, Cortazar, Gto.');
    final pdf = pw.Document();
    final esInterna = cot['es_interna'] == true;
    final colorPrimario = esInterna
        ? PdfColor.fromHex('#B45309')
        : PdfColor.fromHex('#1B5E20');
    final colorBorde = esInterna
        ? PdfColor.fromHex('#FDE68A')
        : PdfColor.fromHex('#C8E6C9');

    final Map<String, Uint8List> planosSub =
        (cot['planos_subensambles'] is Map<String, Uint8List>)
            ? (cot['planos_subensambles'] as Map<String, Uint8List>)
            : {};

    final cantLote =
        numVal(cot, 'cantidad_lote', def: 1.0) > 0 ? numVal(cot, 'cantidad_lote', def: 1.0) : 1.0;
    final precioUnitario = numVal(cot, 'precio_sin_iva');
    final subtotalCotizacion = precioUnitario * cantLote;
    final ivaTotal = subtotalCotizacion * 0.16;
    final totalConIva = subtotalCotizacion + ivaTotal;

    final precioPropuesto =
        numVal(cot, 'precio_propuesto', def: precioUnitario);
    final transporte = numVal(cot, 'transporte');
    final certificacion = numVal(cot, 'certificacion');
    final manoObra = numVal(cot, 'mano_obra');
    final utilidadPct = numVal(cot, 'utilidad_pct', def: 30.0);
    final dirigidoA = txt(cot, 'dirigido_a');
    final condicionesPago = txt(cot, 'condiciones_pago',
        def: '50% anticipo al confirmar pedido y 50% contra entrega.');

    final largoIn = numVal(cot, 'largo_in');
    final anchoIn = numVal(cot, 'ancho_in');
    final altoIn = numVal(cot, 'alto_in');
    final medidasTxt = altoIn > 0
        ? '${largoIn.toStringAsFixed(1)}" x ${anchoIn.toStringAsFixed(1)}" x ${altoIn.toStringAsFixed(1)}"\n(${(largoIn * 2.54).toStringAsFixed(1)} x ${(anchoIn * 2.54).toStringAsFixed(1)} x ${(altoIn * 2.54).toStringAsFixed(1)} cm)'
        : '${largoIn.toStringAsFixed(1)}" x ${anchoIn.toStringAsFixed(1)}"\n(${(largoIn * 2.54).toStringAsFixed(1)} x ${(anchoIn * 2.54).toStringAsFixed(1)} cm)';

    double costoMateriales = 0.0;
    double ptTotales = 0.0;
    double ptMermaTotal = 0.0;
    for (final it in items) {
      costoMateriales += numVal(it, 'subtotal');
      ptTotales += numVal(it, 'pt_total');
      ptMermaTotal += numVal(it, 'pt_merma');
    }
    final costoBaseTotal =
        costoMateriales + manoObra + transporte + certificacion;
    final utilidadNeta = precioUnitario - costoBaseTotal;
    final margenRealPct =
        costoBaseTotal > 0 ? (utilidadNeta / costoBaseTotal) * 100 : 0.0;
    final diferenciaPrecio = precioUnitario - precioPropuesto;

    // Calcular explosión de necesidades de almacén para el lote cotizado
    final List<List<String>> filasNecesidades = [];
    if (esInterna) {
      final materiasDb = await db.query('materia_prima');
      final Map<String, Map<String, dynamic>> stockPorCodigo = {
        for (final m in materiasDb) txt(m, 'codigo').toUpperCase(): m
      };
      final Map<String, Map<String, dynamic>> acumulado = {};

      for (final it in items) {
        final cod = txt(it, 'mp_codigo').toUpperCase();
        final nom = txt(it, 'mp_nombre');
        final cantPzas = numVal(it, 'cantidad');
        final ptItem = numVal(it, 'pt_total');
        final mpInfo = stockPorCodigo[cod];
        final ptPorMadre =
            mpInfo != null ? numVal(mpInfo, 'pies_tablares_unidad') : 0.0;
        final esMadera = mpInfo != null &&
            txt(mpInfo, 'categoria').toLowerCase() == 'madera';

        final consumoPorUnidad =
            (esMadera && ptPorMadre > 0 && ptItem > 0)
                ? (ptItem / ptPorMadre)
                : cantPzas;
        final consumoLote = consumoPorUnidad * cantLote;

        if (!acumulado.containsKey(cod)) {
          acumulado[cod] = {
            'codigo': cod,
            'nombre': nom,
            'unidad': mpInfo != null ? txt(mpInfo, 'unidad', def: 'pza') : 'pza',
            'req_unit': consumoPorUnidad,
            'req_lote': consumoLote,
            'stock': mpInfo != null ? numVal(mpInfo, 'stock') : 0.0,
          };
        } else {
          acumulado[cod]!['req_unit'] =
              (acumulado[cod]!['req_unit'] as double) + consumoPorUnidad;
          acumulado[cod]!['req_lote'] =
              (acumulado[cod]!['req_lote'] as double) + consumoLote;
        }
      }

      for (final nec in acumulado.values) {
        final reqLote = nec['req_lote'] as double;
        final stk = nec['stock'] as double;
        final faltante = (reqLote - stk).clamp(0.0, 999999.0);
        filasNecesidades.add([
          nec['codigo'].toString(),
          nec['nombre'].toString(),
          '${(nec['req_unit'] as double).toStringAsFixed(2)} ${nec['unidad']}',
          '${reqLote.toStringAsFixed(2)} ${nec['unidad']}',
          '${stk.toStringAsFixed(2)} ${nec['unidad']}',
          faltante > 0.01
              ? 'PEDIR ${faltante.toStringAsFixed(2)}'
              : 'DISPONIBLE',
        ]);
      }
    }

        final filasDespieceInterno = items.map((it) {
      final cantIt = numVal(it, 'cantidad');
      final ptIt = numVal(it, 'pt_total');
      final cUnitIt = numVal(it, 'costo_unitario');
      final subIt = numVal(it, 'subtotal');
      final detalleLimpio = txt(it, 'detalle_corte', def: '-')
          .replaceAll(RegExp(r'\s*\([^)]*madre[^)]*\)', caseSensitive: false), '')
          .trim();
      return <String>[
        txt(it, 'mp_codigo', def: '-'),
        txt(it, 'mp_nombre'),
        detalleLimpio,
        cantIt.toStringAsFixed(0),
        ptIt > 0 ? ptIt.toStringAsFixed(2) : '-',
        _pesos(cUnitIt),
        _pesos(subIt),
      ];
    }).toList();
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(24),
        build: (context) => [
          _encabezadoEjecutivo(
            empresa: empresa,
            rfc: rfcEmpresa,
            direccion: direccion,
            subtituloEmpresa: esInterna
                ? 'Ingeniería, Despiece de Taller, Necesidades y Costos'
                : 'Fabricación de Tarimas, Huacales y Embalaje Industrial',
            etiquetaDoc:
                esInterna ? 'HOJA INTERNA DE COSTOS' : 'COTIZACIÓN FORMAL',
            tituloFolio: 'COTIZACIÓN #${txt(cot, 'folio')}',
            fecha: txt(cot, 'fecha'),
            colorPrimario: colorPrimario,
          ),
          pw.SizedBox(height: 10),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                        'CLIENTE: ${txt(cot, 'cliente_nombre').toUpperCase()}',
                        style: pw.TextStyle(
                            fontSize: 11, fontWeight: pw.FontWeight.bold)),
                    if (dirigidoA.isNotEmpty)
                      pw.Text('ATENCIÓN: $dirigidoA',
                          style: pw.TextStyle(
                              fontSize: 9,
                              color: colorPrimario,
                              fontWeight: pw.FontWeight.bold)),
                  ],
                ),
              ),
              pw.Text(
                'CANTIDAD COTIZADA: ${cantLote.toStringAsFixed(0)} PZAS',
                style: pw.TextStyle(
                    fontSize: 9.5,
                    fontWeight: pw.FontWeight.bold,
                    color: colorPrimario),
              ),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.TableHelper.fromTextArray(
            headers: esInterna
                ? [
                    'MODELO / PROYECTO',
                    'TIPO',
                    'MEDIDAS',
                    'PT (C/MERMA)',
                    'COSTO BASE',
                    'P. VENTA UNIT.'
                  ]
                : [
                    'DESCRIPCIÓN DEL PRODUCTO',
                    'TIPO',
                    'DIMENSIONES',
                    'CANT.',
                    'P. UNITARIO',
                    'IMPORTE S/IVA'
                  ],
            data: [
              esInterna
                  ? [
                      txt(cot, 'nombre_proyecto'),
                      txt(cot, 'tipo_producto'),
                      medidasTxt,
                      '${ptTotales.toStringAsFixed(2)} PT',
                      _pesos(costoBaseTotal),
                      _pesos(precioUnitario),
                    ]
                  : [
                      txt(cot, 'nombre_proyecto'),
                      txt(cot, 'tipo_producto'),
                      medidasTxt,
                      cantLote.toStringAsFixed(0),
                      _pesos(precioUnitario),
                      _pesos(subtotalCotizacion),
                    ]
            ],
            headerStyle: pw.TextStyle(
                color: PdfColors.white,
                fontWeight: pw.FontWeight.bold,
                fontSize: 8.5),
            cellStyle: const pw.TextStyle(fontSize: 8.5),
            headerDecoration: pw.BoxDecoration(color: colorPrimario),
            border: pw.TableBorder.all(color: colorBorde),
          ),
          if (!esInterna) ...[
            pw.SizedBox(height: 8),
            pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.Container(
                width: 220,
                padding: const pw.EdgeInsets.all(8),
                decoration: pw.BoxDecoration(
                  color: PdfColors.grey100,
                  border: pw.Border.all(color: colorBorde),
                  borderRadius: pw.BorderRadius.circular(6),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                        'Subtotal (${cantLote.toStringAsFixed(0)} pzas): ${_pesos(subtotalCotizacion)}',
                        style: const pw.TextStyle(fontSize: 9)),
                    pw.Text('IVA (16%): ${_pesos(ivaTotal)}',
                        style: const pw.TextStyle(fontSize: 9)),
                    pw.Divider(height: 6, color: colorBorde),
                    pw.Text('TOTAL COTIZACIÓN: ${_pesos(totalConIva)} MXN',
                        style: pw.TextStyle(
                            fontSize: 10.5,
                            fontWeight: pw.FontWeight.bold,
                            color: colorPrimario)),
                  ],
                ),
              ),
            ),
          ],
          if (imagen3d != null) ...[
            pw.SizedBox(height: 10),
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.all(6),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: colorBorde, width: 1.2),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Image(
                    pw.MemoryImage(imagen3d),
                    width: 545,
                    height: esInterna ? 195 : 225,
                    fit: pw.BoxFit.contain,
                  ),
                  if (planosSub.isNotEmpty) ...[
                    pw.SizedBox(height: 6),
                    pw.Text(
                      'DESPIECE GRÁFICO ACOTADO POR SUBENSAMBLE:',
                      style: pw.TextStyle(
                        fontSize: 8.5,
                        fontWeight: pw.FontWeight.bold,
                        color: colorPrimario,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Row(
                      children: [
                        if (planosSub.containsKey('BASE_PALET'))
                          pw.Expanded(
                            child: pw.Container(
                              padding: const pw.EdgeInsets.all(3),
                              decoration: pw.BoxDecoration(
                                  border: pw.Border.all(color: colorBorde)),
                              child: pw.Image(
                                pw.MemoryImage(planosSub['BASE_PALET']!),
                                height: 90,
                                fit: pw.BoxFit.contain,
                              ),
                            ),
                          ),
                        if (planosSub.containsKey('ACCESORIOS')) ...[
                          pw.SizedBox(width: 6),
                          pw.Expanded(
                            child: pw.Container(
                              padding: const pw.EdgeInsets.all(3),
                              decoration: pw.BoxDecoration(
                                  border: pw.Border.all(color: colorBorde)),
                              child: pw.Image(
                                pw.MemoryImage(planosSub['ACCESORIOS']!),
                                height: 90,
                                fit: pw.BoxFit.contain,
                              ),
                            ),
                          ),
                        ],
                        if (planosSub.containsKey('LATERALES')) ...[
                          pw.SizedBox(width: 6),
                          pw.Expanded(
                            child: pw.Container(
                              padding: const pw.EdgeInsets.all(3),
                              decoration: pw.BoxDecoration(
                                  border: pw.Border.all(color: colorBorde)),
                              child: pw.Image(
                                pw.MemoryImage(planosSub['LATERALES']!),
                                height: 90,
                                fit: pw.BoxFit.contain,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (planosSub.containsKey('CABECERAS') ||
                        planosSub.containsKey('TAPA')) ...[
                      pw.SizedBox(height: 4),
                      pw.Row(
                        children: [
                          if (planosSub.containsKey('CABECERAS'))
                            pw.Expanded(
                              child: pw.Container(
                                padding: const pw.EdgeInsets.all(3),
                                decoration: pw.BoxDecoration(
                                    border: pw.Border.all(color: colorBorde)),
                                child: pw.Image(
                                  pw.MemoryImage(planosSub['CABECERAS']!),
                                  height: 90,
                                  fit: pw.BoxFit.contain,
                                ),
                              ),
                            ),
                          if (planosSub.containsKey('TAPA')) ...[
                            pw.SizedBox(width: 6),
                            pw.Expanded(
                              child: pw.Container(
                                padding: const pw.EdgeInsets.all(3),
                                decoration: pw.BoxDecoration(
                                    border: pw.Border.all(color: colorBorde)),
                                child: pw.Image(
                                  pw.MemoryImage(planosSub['TAPA']!),
                                  height: 90,
fit: pw.BoxFit.contain,
),
),
),
],
],
),
],
],
],
),
),
],
                    if (esInterna) ...[
            pw.SizedBox(height: 10),
            pw.Text('1. DESPIECE DETALLADO POR SUBENSAMBLE, CORTES Y MERMA:',
                style: pw.TextStyle(
                    fontSize: 9.5,
                    fontWeight: pw.FontWeight.bold,
                    color: colorPrimario)),
            pw.SizedBox(height: 5),
            pw.TableHelper.fromTextArray(
              headers: [
                'CÓD.',
                'SECCIÓN / MATERIAL',
                'CORTE / PIEZA MADRE / MERMA',
                'CANT',
                'PT TOT',
                'C. UNIT',
                'IMPORTE'
              ],
              data: filasDespieceInterno,
              headerStyle: pw.TextStyle(
                  color: PdfColors.white,
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 7.8),
              cellStyle: const pw.TextStyle(fontSize: 7.8),
              headerDecoration: pw.BoxDecoration(color: colorPrimario),
              border: pw.TableBorder.all(color: colorBorde),
            ),
            if (filasNecesidades.isNotEmpty) ...[
              pw.SizedBox(height: 10),
              pw.Text(
                  '2. EXPLOSIÓN DE NECESIDADES DE ALMACÉN (LOTE DE ${cantLote.toStringAsFixed(0)} PZAS):',
                  style: pw.TextStyle(
                      fontSize: 9.5,
                      fontWeight: pw.FontWeight.bold,
                      color: colorPrimario)),
              pw.SizedBox(height: 4),
              pw.TableHelper.fromTextArray(
                headers: [
                  'CÓD.',
                  'MATERIAL / INSUMO',
                  'REQ. X UNIDAD',
                  'REQ. LOTE',
                  'STOCK ACTUAL',
                  'ESTATUS ALMACÉN'
                ],
                data: filasNecesidades,
                headerStyle: pw.TextStyle(
                    color: PdfColors.white,
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 7.8),
                cellStyle: const pw.TextStyle(fontSize: 7.8),
                headerDecoration: pw.BoxDecoration(color: colorPrimario),
                border: pw.TableBorder.all(color: colorBorde),
              ),
            ],
            pw.SizedBox(height: 8),
            pw.Container(
              padding: const pw.EdgeInsets.all(9),
              decoration: pw.BoxDecoration(
                color: PdfColors.grey100,
                border: pw.Border.all(color: colorBorde),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('3. ANÁLISIS FINANCIERO INTERNO (POR PIEZA S/IVA):',
                      style: pw.TextStyle(
                          fontSize: 9, fontWeight: pw.FontWeight.bold)),
                  pw.SizedBox(height: 3),
                  pw.Text(
                      '• Madera / Materiales: ${_pesos(costoMateriales)} (${ptTotales.toStringAsFixed(2)} PT totales, incl. ${ptMermaTotal.toStringAsFixed(2)} PT merma)   |   Mano Obra: ${_pesos(manoObra)}   |   Flete: ${_pesos(transporte)}   |   HT: ${_pesos(certificacion)}',
                      style: const pw.TextStyle(fontSize: 8)),
                  pw.Text(
                      '• Costo Base Total: ${_pesos(costoBaseTotal)}   |   Margen Objetivo: ${utilidadPct.toStringAsFixed(1)}%',
                      style: const pw.TextStyle(fontSize: 8)),
                  pw.SizedBox(height: 3),
                  pw.Text(
                      '• Precio Propuesto: ${_pesos(precioPropuesto)}   vs.   Precio Elegido: ${_pesos(precioUnitario)} (Dif: ${diferenciaPrecio >= 0 ? '+' : ''}${_pesos(diferenciaPrecio)})',
                      style: pw.TextStyle(
                          fontSize: 8.5,
                          fontWeight: pw.FontWeight.bold,
                          color: colorPrimario)),
                  pw.Text(
                      '• UTILIDAD NETA ESTIMADA: ${_pesos(utilidadNeta)} / pza  |  UTILIDAD LOTE (${cantLote.toStringAsFixed(0)} pzas): ${_pesos(utilidadNeta * cantLote)} (Margen Real: ${margenRealPct.toStringAsFixed(1)}%)',
                      style: pw.TextStyle(
                          fontSize: 8.8,
                          fontWeight: pw.FontWeight.bold,
                          color: utilidadNeta >= 0
                              ? PdfColor.fromHex('#1B5E20')
                              : PdfColors.red800)),
                ],
              ),
            ),
          ],
          if (!esInterna) ...[
            pw.SizedBox(height: 10),
            pw.Text('CONDICIONES COMERCIALES: $condicionesPago',
                style:
                    pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
            pw.Text(
                'Vigencia de cotización: 15 días naturales. Precios expresados en Pesos Mexicanos (MXN).',
                style: const pw.TextStyle(fontSize: 8.5)),
            pw.SizedBox(height: 22),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
              children: [
                pw.Text('Atentamente: $empresa',
                    style: const pw.TextStyle(fontSize: 9)),
                pw.Text(
                    'Acepta: ${dirigidoA.isNotEmpty ? dirigidoA : txt(cot, 'cliente_nombre')}',
                    style: const pw.TextStyle(fontSize: 9)),
              ],
            ),
          ],
        ],
      ),
    );
    final bytes = await pdf.save();
    final prefijoArchivo = esInterna ? 'Cotizacion_Interna_' : 'Cotizacion_';
    await _entregarPdf(bytes, '$prefijoArchivo${txt(cot, 'folio')}.pdf',
        compartirDirecto: compartirDirecto);
  }
  static Future<void> imprimirOrdenCompra(
    Map<String, dynamic> compra,
    List<Map<String, dynamic>> items, {
    bool compartirDirecto = false,
  }) async {
    final cfg = await DBHelper.obtenerConfig();
    final empresa = txt(cfg, 'nombre_negocio',
        def: 'SOLUCIONES INTEGRALES E INNOVACIONES');
    final rfcEmpresa = txt(cfg, 'rfc', def: 'VAAG8208193D5');
    final direccion = txt(cfg, 'direccion',
        def: 'Fray Martín de Porres 330, Colonia Padre Nieves, Cortazar, Gto.');
    final pdf = pw.Document();
    final colorPrimario = PdfColor.fromHex('#1B5E20');
    final colorBorde = PdfColor.fromHex('#C8E6C9');
    final dirigidoA = txt(compra, 'dirigido_a');

    final filas = items
        .map((it) => <String>[
              txt(it, 'mp_codigo', def: '-'),
              txt(it, 'mp_nombre'),
              numVal(it, 'cantidad').toStringAsFixed(2),
              _pesos(numVal(it, 'costo_pie_tablar')),
              _pesos(numVal(it, 'costo_unitario')),
              _pesos(numVal(it, 'subtotal')),
            ])
        .toList();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          _encabezadoEjecutivo(
            empresa: empresa,
            rfc: rfcEmpresa,
            direccion: direccion,
            subtituloEmpresa: 'Compras y Abastecimiento de Materia Prima',
            etiquetaDoc: 'ORDEN DE COMPRA',
            tituloFolio: 'ORDEN #${txt(compra, 'folio')}',
            fecha: txt(compra, 'fecha'),
            colorPrimario: colorPrimario,
          ),
          pw.SizedBox(height: 14),
          pw.Text(
              'PROVEEDOR: ${txt(compra, 'proveedor_nombre').toUpperCase()} | ESTATUS: ${txt(compra, 'estatus')}',
              style:
                  pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
          if (dirigidoA.isNotEmpty)
            pw.Text('DIRIGIDO A: $dirigidoA',
                style: pw.TextStyle(
                    fontSize: 10,
                    color: colorPrimario,
                    fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headers: [
              'CÓDIGO',
              'MATERIA PRIMA',
              'CANT.',
              'COSTO PT',
              'C. UNIT.',
              'IMPORTE'
            ],
            data: filas,
            headerStyle: pw.TextStyle(
                color: PdfColors.white,
                fontWeight: pw.FontWeight.bold,
                fontSize: 9),
            headerDecoration: pw.BoxDecoration(color: colorPrimario),
            border: pw.TableBorder.all(color: colorBorde),
          ),
          pw.SizedBox(height: 14),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                    'Subtotal (s/IVA): ${_pesos(numVal(compra, 'subtotal'))}'),
                pw.Text('IVA Incluido (16%): ${_pesos(numVal(compra, 'iva'))}'),
                pw.Text(
                    'TOTAL ORDEN (c/IVA): ${_pesos(numVal(compra, 'total'))}',
                    style: pw.TextStyle(
                        fontSize: 13,
                        fontWeight: pw.FontWeight.bold,
                        color: colorPrimario)),
              ],
            ),
          ),
        ],
      ),
    );
    final bytes = await pdf.save();
    await _entregarPdf(bytes, 'Orden_Compra_${txt(compra, 'folio')}.pdf',
        compartirDirecto: compartirDirecto);
  }

  static Future<void> imprimirOrdenFabricacion(
    Map<String, dynamic> orden,
    List<Map<String, dynamic>> despiece, {
    Uint8List? planoBytes,
    bool compartirDirecto = false,
  }) async {
    final cfg = await DBHelper.obtenerConfig();
    final empresa = txt(cfg, 'nombre_negocio',
        def: 'SOLUCIONES INTEGRALES E INNOVACIONES');
    final rfcEmpresa = txt(cfg, 'rfc', def: 'VAAG8208193D5');
    final direccion = txt(cfg, 'direccion',
        def: 'Fray Martín de Porres 330, Colonia Padre Nieves, Cortazar, Gto.');
    final pdf = pw.Document();
    final colorPrimario = PdfColor.fromHex('#1B5E20');
    final colorBorde = PdfColor.fromHex('#C8E6C9');
    final cantLote = numVal(orden, 'cantidad');
    final notas = txt(orden, 'notas');

    final filasMat = despiece.map((d) {
      final cantUnit = numVal(d, 'cantidad');
      return <String>[
        txt(d, 'mp_codigo', def: '-'),
        txt(d, 'mp_nombre', def: txt(d, 'descripcion_pieza')),
        txt(d, 'detalle_corte'),
        cantUnit.toStringAsFixed(2),
        (cantUnit * cantLote).toStringAsFixed(2),
      ];
    }).toList();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(24),
        build: (context) => [
          _encabezadoEjecutivo(
            empresa: empresa,
            rfc: rfcEmpresa,
            direccion: direccion,
            subtituloEmpresa: 'Control de Producción y Habilitado en Planta',
            etiquetaDoc: 'ORDEN DE PRODUCCIÓN',
            tituloFolio: txt(orden, 'folio'),
            fecha: txt(orden, 'fecha'),
            colorPrimario: colorPrimario,
          ),
          pw.SizedBox(height: 10),
          pw.Text(
              'MODELO: ${txt(orden, 'mod_codigo')} - ${txt(orden, 'mod_nombre')}',
              style:
                  pw.TextStyle(fontSize: 11.5, fontWeight: pw.FontWeight.bold)),
          pw.Text(
              'CANTIDAD A PRODUCIR: ${cantLote.toStringAsFixed(0)} PIEZAS | ESTATUS: ${txt(orden, 'estatus')}',
              style: pw.TextStyle(
                  fontSize: 10.5,
                  fontWeight: pw.FontWeight.bold,
                  color: colorPrimario)),
          if (notas.isNotEmpty)
            pw.Text('Notas: $notas', style: const pw.TextStyle(fontSize: 9)),
          if (planoBytes != null) ...[
            pw.SizedBox(height: 8),
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.all(6),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: colorBorde, width: 1.2),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Image(
                pw.MemoryImage(planoBytes),
                width: 530,
                height: 205,
                fit: pw.BoxFit.contain,
              ),
            ),
          ],
          pw.SizedBox(height: 10),
          pw.TableHelper.fromTextArray(
            headers: [
              'CÓDIGO',
              'MATERIAL',
              'SECCIÓN / CORTE',
              'X TARIMA',
              'TOTAL LOTE'
            ],
            data: filasMat,
            headerStyle: pw.TextStyle(
                color: PdfColors.white,
                fontWeight: pw.FontWeight.bold,
                fontSize: 9),
            headerDecoration: pw.BoxDecoration(color: colorPrimario),
            border: pw.TableBorder.all(color: colorBorde),
          ),
          pw.SizedBox(height: 24),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
            children: [
              pw.Text('______________________\nEntrega Almacén MP',
                  style: const pw.TextStyle(fontSize: 9)),
              pw.Text('______________________\nResponsable Producción',
                  style: const pw.TextStyle(fontSize: 9)),
              pw.Text('______________________\nRecibe Prod. Terminado',
                  style: const pw.TextStyle(fontSize: 9)),
            ],
          ),
        ],
      ),
    );
    final bytes = await pdf.save();
    await _entregarPdf(bytes, '${txt(orden, 'folio')}.pdf',
        compartirDirecto: compartirDirecto);
  }
  static Future<void> imprimirVenta(
    Map<String, dynamic> venta,
    List<Map<String, dynamic>> items, {
    bool compartirDirecto = false,
  }) async {
    final cfg = await DBHelper.obtenerConfig();
    final empresa = txt(cfg, 'nombre_negocio',
        def: 'SOLUCIONES INTEGRALES E INNOVACIONES');
    final rfcEmpresa = txt(cfg, 'rfc', def: 'VAAG8208193D5');
    final direccion = txt(cfg, 'direccion',
        def: 'Fray Martín de Porres 330, Colonia Padre Nieves, Cortazar, Gto.');
    final pdf = pw.Document();
    final colorPrimario = PdfColor.fromHex('#1B5E20');
    final colorBorde = PdfColor.fromHex('#C8E6C9');

    final filas = items
        .map((it) => <String>[
              txt(it, 'descripcion'),
              numVal(it, 'cantidad').toStringAsFixed(0),
              _pesos(numVal(it, 'precio_unitario')),
              _pesos(numVal(it, 'subtotal')),
            ])
        .toList();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          _encabezadoEjecutivo(
            empresa: empresa,
            rfc: rfcEmpresa,
            direccion: direccion,
            subtituloEmpresa:
                'Fabricación y Suministro de Tarimas, Huacales y Embalaje Industrial',
            etiquetaDoc: 'NOTA DE VENTA',
            tituloFolio: 'VENTA #${txt(venta, 'folio')}',
            fecha: txt(venta, 'fecha'),
            colorPrimario: colorPrimario,
          ),
          pw.SizedBox(height: 14),
          pw.Text('CLIENTE: ${txt(venta, 'cliente_nombre').toUpperCase()}',
              style:
                  pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
          pw.Text(
              'RFC: ${txt(venta, 'cliente_rfc')} | C.P.: ${txt(venta, 'cliente_cp')} | ESTATUS: ${txt(venta, 'estatus')}',
              style: const pw.TextStyle(fontSize: 9.5)),
          pw.Text('Dirección de Entrega: ${txt(venta, 'direccion_entrega')}',
              style: const pw.TextStyle(fontSize: 9.5)),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headers: ['PRODUCTO / MODELO', 'CANT.', 'P. UNITARIO', 'IMPORTE'],
            data: filas,
            headerStyle: pw.TextStyle(
                color: PdfColors.white,
                fontWeight: pw.FontWeight.bold,
                fontSize: 9),
            headerDecoration: pw.BoxDecoration(color: colorPrimario),
            border: pw.TableBorder.all(color: colorBorde),
          ),
          pw.SizedBox(height: 14),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text('Subtotal: ${_pesos(numVal(venta, 'subtotal'))}'),
                pw.Text('IVA (16%): ${_pesos(numVal(venta, 'iva'))}'),
                pw.Text(
                    'TOTAL A PAGAR: ${_pesos(numVal(venta, 'total'))}',
                    style: pw.TextStyle(
                        fontSize: 13,
                        fontWeight: pw.FontWeight.bold,
                        color: colorPrimario)),
              ],
            ),
          ),
        ],
      ),
    );
    final bytes = await pdf.save();
    await _entregarPdf(bytes, 'Nota_Venta_${txt(venta, 'folio')}.pdf',
        compartirDirecto: compartirDirecto);
  }

  static Future<void> imprimirNotaEmbalaje({
    required Map<String, dynamic> nota,
    required List<Map<String, dynamic>> partidas,
    Map<String, dynamic>? clienteEmisor,
    String? rutaCertificadoPdf,
    String? nombreCertificado,
    bool compartirDirecto = false,
  }) async {
    final cfg = await DBHelper.obtenerConfig();
    final usarCliente = clienteEmisor != null;

    final empresa = usarCliente
        ? txt(clienteEmisor, 'nombre')
        : txt(cfg, 'nombre_negocio',
            def: 'SOLUCIONES INTEGRALES E INNOVACIONES');
    final rfcEmisor = usarCliente
        ? txt(clienteEmisor, 'rfc', def: 'N/A')
        : txt(cfg, 'rfc', def: 'VAAG8208193D5');
    final dirEmisor = usarCliente
        ? '${txt(clienteEmisor, 'direccion_fiscal')} ${txt(clienteEmisor, 'cp').isNotEmpty ? 'CP ${txt(clienteEmisor, 'cp')}' : ''}'
        : txt(cfg, 'direccion',
            def:
                'Fray Martín de Porres 330, Colonia Padre Nieves, Cortazar, Gto.');

    final pdf = pw.Document();
    final colorPrimario = PdfColor.fromHex('#1B5E20');
    final colorBorde = PdfColor.fromHex('#C8E6C9');
    final colorTextoGris = PdfColor.fromHex('#424242');

    int idx = 1;
    final filas = partidas
        .map((p) => <String>[
              '${idx++}',
              txt(p, 'codigo', def: '-'),
              txt(p, 'descripcion'),
              txt(p, 'unidad', def: 'PZA'),
              numVal(p, 'cantidad').toStringAsFixed(0),
            ])
        .toList();

    final receptor = txt(nota, 'receptor_nombre');
    final dirEntrega = txt(nota, 'receptor_direccion');
    final horaSalida = txt(nota, 'hora_salida');
    final horaArribo = txt(nota, 'hora_arribo');
    final obs = txt(nota, 'observaciones');
    final deParteDe = txt(nota, 'de_parte_de');

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          _encabezadoEjecutivo(
            empresa: empresa,
            rfc: rfcEmisor,
            direccion: dirEmisor,
            subtituloEmpresa:
                'Embalaje Industrial, Tarimas y Remisión de Mercancía',
            etiquetaDoc: 'REMISIÓN / ENTREGA',
            tituloFolio: 'ENTREGA #${txt(nota, 'folio')}',
            fecha: txt(nota, 'fecha'),
            colorPrimario: colorPrimario,
          ),
          pw.SizedBox(height: 16),
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              color: PdfColors.grey100,
              border: pw.Border(
                  left: pw.BorderSide(color: colorPrimario, width: 4)),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                if (deParteDe.isNotEmpty) ...[
                  pw.Text(
                    'DE PARTE DE: ${deParteDe.toUpperCase()}',
                    style: pw.TextStyle(
                      fontSize: 10,
                      fontWeight: pw.FontWeight.bold,
                      color: colorPrimario,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                ],
                pw.Text('DATOS DE ENTREGA / DESTINATARIO:',
                    style: pw.TextStyle(
                        fontSize: 8,
                        fontWeight: pw.FontWeight.bold,
                        color: colorTextoGris)),
                pw.SizedBox(height: 2),
                pw.Text(
                    receptor.isNotEmpty
                        ? receptor.toUpperCase()
                        : 'ENTREGA GENERAL',
                    style: pw.TextStyle(
                        fontSize: 13,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.black)),
                if (dirEntrega.isNotEmpty)
                  pw.Text('Lugar de Entrega: $dirEntrega',
                      style:
                          pw.TextStyle(fontSize: 9.5, color: colorTextoGris)),
                pw.SizedBox(height: 4),
                pw.Row(
                  children: [
                    pw.Text(
                      'Hora de Salida: ${horaSalida.isNotEmpty ? horaSalida : '___________'}',
                      style: pw.TextStyle(
                          fontSize: 9.5,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.black),
                    ),
                    pw.SizedBox(width: 24),
                    pw.Text(
                      'Hora de Arribo: ${horaArribo.isNotEmpty ? horaArribo : '___________'}',
                      style: pw.TextStyle(
                          fontSize: 9.5,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.black),
                    ),
                  ],
                ),
                if (obs.isNotEmpty) ...[
                  pw.SizedBox(height: 3),
                  pw.Text('Observaciones: $obs',
                      style: pw.TextStyle(
                          fontSize: 9.5,
                          fontWeight: pw.FontWeight.bold,
                          color: colorPrimario)),
                ],
                if (nombreCertificado != null &&
                    nombreCertificado.isNotEmpty) ...[
                  pw.SizedBox(height: 3),
                  pw.Text(
                      'Certificado de Tratamiento Adjunto: $nombreCertificado',
                      style: pw.TextStyle(
                          fontSize: 9.5,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.blue900)),
                ],
              ],
            ),
          ),
          pw.SizedBox(height: 14),
          pw.Text('RELACIÓN DE MATERIAL Y EMBALAJE ENTREGADO:',
              style: pw.TextStyle(
                  fontSize: 10,
                  fontWeight: pw.FontWeight.bold,
                  color: colorPrimario)),
          pw.SizedBox(height: 8),
          pw.TableHelper.fromTextArray(
            headers: [
              'PART.',
              'CÓDIGO',
              'DESCRIPCIÓN DEL PRODUCTO',
              'UNIDAD',
              'CANTIDAD'
            ],
            data: filas,
            headerStyle: pw.TextStyle(
                color: PdfColors.white,
                fontWeight: pw.FontWeight.bold,
                fontSize: 9),
            headerDecoration: pw.BoxDecoration(color: colorPrimario),
cellStyle: const pw.TextStyle(fontSize: 10),
cellPadding:
const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 9),
border: pw.TableBorder.all(color: colorBorde, width: 0.8),
cellAlignments: {
0: pw.Alignment.center,
1: pw.Alignment.centerLeft,
2: pw.Alignment.centerLeft,
3: pw.Alignment.center,
4: pw.Alignment.centerRight,
},
),
pw.SizedBox(height: 34),
pw.Row(
mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
children: [
pw.Column(
children: [
pw.Container(width: 170, height: 1, color: PdfColors.grey700),
pw.SizedBox(height: 4),
pw.Text('Entrega (Nombre y Firma)',
style: pw.TextStyle(
fontWeight: pw.FontWeight.bold, fontSize: 9)),
pw.Text(
deParteDe.isNotEmpty ? '$deParteDe ($empresa)' : empresa,
style: const pw.TextStyle(fontSize: 8)),
],
),
pw.Column(
children: [
pw.Container(width: 170, height: 1, color: PdfColors.grey700),
pw.SizedBox(height: 4),
pw.Text('Recibe de Conformidad',
style: pw.TextStyle(
fontWeight: pw.FontWeight.bold, fontSize: 9)),
pw.Text(
receptor.isNotEmpty ? receptor : 'Cliente / Almacén',
style: const pw.TextStyle(fontSize: 8)),
],
),
],
),
],
),
);
if (rutaCertificadoPdf != null && rutaCertificadoPdf.isNotEmpty) {
final archCert = File(rutaCertificadoPdf);
if (await archCert.exists()) {
final bytesCert = await archCert.readAsBytes();
await for (final page in Printing.raster(bytesCert, dpi: 150)) {
final imgBytes = await page.toPng();
final imgPdf = pw.MemoryImage(imgBytes);
pdf.addPage(
pw.Page(
pageFormat: PdfPageFormat.letter,
margin: const pw.EdgeInsets.all(14),
build: (_) => pw.Center(
child: pw.Image(imgPdf, fit: pw.BoxFit.contain),
),
),
);
}
}
}
final bytes = await pdf.save();
await _entregarPdf(
bytes,
'Nota_Entrega${txt(nota, 'folio')}.pdf',
compartirDirecto: compartirDirecto,
);
}
static Future imprimirNotaVenta(
Map<String, dynamic> venta,
List<Map<String, dynamic>> items, {
bool compartirDirecto = false,
}) async {
final cfg = await DBHelper.obtenerConfig();
final empresa = txt(cfg, 'nombre_negocio',
def: 'SOLUCIONES INTEGRALES E INNOVACIONES');
final rfcEmpresa = txt(cfg, 'rfc', def: 'VAAG8208193D5');
final direccion = txt(cfg, 'direccion',
def: 'Fray Martín de Porres 330, Colonia Padre Nieves, Cortazar, Gto.');
final pdf = pw.Document();
final colorPrimario = PdfColor.fromHex('#1B5E20');
final colorBorde = PdfColor.fromHex('#C8E6C9');
final filas = items
.map((it) => [
numVal(it, 'cantidad').toStringAsFixed(0),
txt(it, 'descripcion'),
_pesos(numVal(it, 'precio_unitario')),
_pesos(numVal(it, 'subtotal')),
])
.toList();
pdf.addPage(
pw.MultiPage(
pageFormat: PdfPageFormat.letter,
margin: const pw.EdgeInsets.all(28),
build: (context) => [
_encabezadoEjecutivo(
empresa: empresa,
rfc: rfcEmpresa,
direccion: direccion,
subtituloEmpresa:
'Fabricación de Tarimas, Huacales y Embalaje Industrial',
etiquetaDoc: 'NOTA DE VENTA / REMISIÓN',
tituloFolio: 'VENTA #${txt(venta, 'folio')}',
fecha: txt(venta, 'fecha'),
colorPrimario: colorPrimario,
),
pw.SizedBox(height: 12),
pw.Text('CLIENTE: ${txt(venta, 'cliente_nombre').toUpperCase()}',
style:
pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
if (txt(venta, 'cliente_rfc').isNotEmpty)
pw.Text(
'RFC: ${txt(venta, 'cliente_rfc')} | C.P.: ${txt(venta, 'cliente_cp')}',
style: const pw.TextStyle(fontSize: 9.5)),
if (txt(venta, 'direccion_entrega').isNotEmpty)
pw.Text('ENTREGA: ${txt(venta, 'direccion_entrega')}',
style: const pw.TextStyle(fontSize: 9.5)),
pw.SizedBox(height: 12),
pw.TableHelper.fromTextArray(
headers: ['CANT.', 'DESCRIPCIÓN', 'P. UNIT. S/IVA', 'SUBTOTAL'],
data: filas,
headerStyle: pw.TextStyle(
color: PdfColors.white,
fontWeight: pw.FontWeight.bold,
fontSize: 9),
headerDecoration: pw.BoxDecoration(color: colorPrimario),
border: pw.TableBorder.all(color: colorBorde),
),
pw.SizedBox(height: 12),
pw.Align(
alignment: pw.Alignment.centerRight,
child: pw.Column(
crossAxisAlignment: pw.CrossAxisAlignment.end,
children: [
pw.Text('Subtotal: ${_pesos(numVal(venta, 'subtotal'))}',
style: const pw.TextStyle(fontSize: 10)),
pw.Text('IVA (16%): ${_pesos(numVal(venta, 'iva'))}',
style: const pw.TextStyle(fontSize: 10)),
pw.Text('TOTAL: ${_pesos(numVal(venta, 'total'))}',
style: pw.TextStyle(
fontSize: 12,
fontWeight: pw.FontWeight.bold,
color: colorPrimario)),
],
),
),
if (txt(venta, 'uuid_sat').isNotEmpty) ...[
pw.SizedBox(height: 10),
pw.Text('Folio Fiscal CFDI (UUID): ${txt(venta, 'uuid_sat')}',
style: pw.TextStyle(
fontSize: 8.5,
fontWeight: pw.FontWeight.bold,
color: colorPrimario)),
],
],
),
);
final bytes = await pdf.save();
await _entregarPdf(
bytes,
'Nota_Venta${txt(venta, 'folio')}.pdf',
compartirDirecto: compartirDirecto,
);
}
}
