import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../db/db_helper.dart';
import 'calculos_madera.dart';

class GeneradorPdf {
  static double calcularConsumoRealUnitario(Map<String, dynamic> item) {
    final cantPiezas = numVal(item, 'cantidad');
    final esMadera = txt(item, 'categoria') == 'Madera';
    if (!esMadera) return cantPiezas;

    final detalle = txt(item, 'detalle_corte');
    final matchCorte = RegExp(r'Corte:\s*([0-9./\s]+)"').firstMatch(detalle);
    double largoUsar = numVal(item, 'largo_in');
    if (matchCorte != null) {
      final parsed = CalculosMadera.parsearFraccion(matchCorte.group(1) ?? '');
      if (parsed > 0) largoUsar = parsed;
    }

    final ptPorPieza = CalculosMadera.calcularPiesTablares(
      gruesoIn: numVal(item, 'grueso_in'),
      anchoIn: numVal(item, 'ancho_in'),
      largoIn: largoUsar,
    );
    return ptPorPieza * cantPiezas;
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
      padding: const pw.EdgeInsets.all(16),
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
                    style: pw.TextStyle(color: PdfColors.white, fontSize: 15, fontWeight: pw.FontWeight.bold)),
                pw.Text(subtituloEmpresa,
                    style: pw.TextStyle(color: PdfColor.fromHex('#C8E6C9'), fontSize: 9.5)),
                pw.Text('RFC: $rfc',
                    style: pw.TextStyle(color: PdfColors.white, fontSize: 9, fontWeight: pw.FontWeight.bold)),
                pw.Text(direccion, style: const pw.TextStyle(color: PdfColors.white, fontSize: 8.5)),
              ],
            ),
          ),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: pw.BoxDecoration(color: PdfColors.white, borderRadius: pw.BorderRadius.circular(6)),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(etiquetaDoc, style: pw.TextStyle(color: colorPrimario, fontSize: 8, fontWeight: pw.FontWeight.bold)),
                pw.Text(tituloFolio, style: pw.TextStyle(color: PdfColors.black, fontSize: 13, fontWeight: pw.FontWeight.bold)),
                pw.Text('Fecha: $fecha', style: pw.TextStyle(color: PdfColor.fromHex('#424242'), fontSize: 9)),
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
  ]) async {
    final cfg = await DBHelper.obtenerConfig();
    final empresa = txt(cfg, 'nombre_negocio', def: 'SOLUCIONES INTEGRALES E INNOVACIONES');
    final rfcEmpresa = txt(cfg, 'rfc', def: 'VAAG8208193D5');
    final direccion = txt(cfg, 'direccion', def: 'Fray Martín de Porres 330, Colonia Padre Nieves, Cortazar, Gto.');
    final pdf = pw.Document();
    final colorPrimario = PdfColor.fromHex('#1B5E20');
    final colorBorde = PdfColor.fromHex('#C8E6C9');
    final precioSinIva = numVal(cot, 'precio_sin_iva');
    final iva = numVal(cot, 'iva');
    final totalConIva = numVal(cot, 'total_con_iva');
    final dirigidoA = txt(cot, 'dirigido_a');
    final condicionesPago = txt(cot, 'condiciones_pago', def: '50% anticipo al confirmar pedido y 50% contra entrega.');

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          _encabezadoEjecutivo(
            empresa: empresa, rfc: rfcEmpresa, direccion: direccion,
            subtituloEmpresa: 'Fabricación de Tarimas, Huacales y Embalaje Industrial',
            etiquetaDoc: 'PROPUESTA COMERCIAL', tituloFolio: 'COTIZACIÓN #${txt(cot, 'folio')}',
            fecha: txt(cot, 'fecha'), colorPrimario: colorPrimario,
          ),
          pw.SizedBox(height: 14),
          pw.Text('CLIENTE: ${txt(cot, 'cliente_nombre').toUpperCase()}', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
          if (dirigidoA.isNotEmpty) pw.Text('DIRIGIDO A: $dirigidoA', style: pw.TextStyle(fontSize: 10, color: colorPrimario, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headers: ['MODELO', 'TIPO', 'MEDIDAS', 'P. UNIT.', 'IVA', 'TOTAL C/IVA'],
            data: [[
              txt(cot, 'nombre_proyecto'), txt(cot, 'tipo_producto'),
              '${numVal(cot, 'largo_in')}" x ${numVal(cot, 'ancho_in')}"',
              '\$${precioSinIva.toStringAsFixed(2)}', '\$${iva.toStringAsFixed(2)}', '\$${totalConIva.toStringAsFixed(2)}',
            ]],
            headerStyle: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold, fontSize: 9),
            headerDecoration: pw.BoxDecoration(color: colorPrimario),
            border: pw.TableBorder.all(color: colorBorde),
          ),
          pw.SizedBox(height: 14),
          pw.Text('CONDICIONES DE PAGO: $condicionesPago', style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold)),
          pw.Text('Vigencia de cotización: 15 días naturales.', style: const pw.TextStyle(fontSize: 9)),
          pw.SizedBox(height: 28),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
            children: [
              pw.Text('Atentamente: $empresa', style: const pw.TextStyle(fontSize: 9)),
              pw.Text('Acepta: ${dirigidoA.isNotEmpty ? dirigidoA : txt(cot, 'cliente_nombre')}', style: const pw.TextStyle(fontSize: 9)),
            ],
          ),
        ],
      ),
    );
    await Printing.layoutPdf(onLayout: (format) async => pdf.save());
  }
  static Future<void> imprimirOrdenCompra(
    Map<String, dynamic> compra,
    List<Map<String, dynamic>> items,
  ) async {
    final cfg = await DBHelper.obtenerConfig();
    final empresa = txt(cfg, 'nombre_negocio', def: 'SOLUCIONES INTEGRALES E INNOVACIONES');
    final rfcEmpresa = txt(cfg, 'rfc', def: 'VAAG8208193D5');
    final direccion = txt(cfg, 'direccion', def: 'Fray Martín de Porres 330, Colonia Padre Nieves, Cortazar, Gto.');
    final pdf = pw.Document();
    final colorPrimario = PdfColor.fromHex('#1B5E20');
    final colorBorde = PdfColor.fromHex('#C8E6C9');
    final dirigidoA = txt(compra, 'dirigido_a');

    final filas = items.map((it) => <String>[
      txt(it, 'mp_codigo', def: '-'), txt(it, 'mp_nombre'),
      numVal(it, 'cantidad').toStringAsFixed(2),
      '\$${numVal(it, 'costo_pie_tablar').toStringAsFixed(2)}',
      '\$${numVal(it, 'costo_unitario').toStringAsFixed(2)}',
      '\$${numVal(it, 'subtotal').toStringAsFixed(2)}',
    ]).toList();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          _encabezadoEjecutivo(
            empresa: empresa, rfc: rfcEmpresa, direccion: direccion,
            subtituloEmpresa: 'Compras y Abastecimiento de Materia Prima',
            etiquetaDoc: 'ORDEN DE COMPRA', tituloFolio: 'ORDEN #${txt(compra, 'folio')}',
            fecha: txt(compra, 'fecha'), colorPrimario: colorPrimario,
          ),
          pw.SizedBox(height: 14),
          pw.Text('PROVEEDOR: ${txt(compra, 'proveedor_nombre').toUpperCase()} | ESTATUS: ${txt(compra, 'estatus')}',
              style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
          if (dirigidoA.isNotEmpty) pw.Text('DIRIGIDO A: $dirigidoA', style: pw.TextStyle(fontSize: 10, color: colorPrimario, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headers: ['CÓDIGO', 'MATERIA PRIMA', 'CANT.', 'COSTO PT', 'C. UNIT.', 'IMPORTE'],
            data: filas,
            headerStyle: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold, fontSize: 9),
            headerDecoration: pw.BoxDecoration(color: colorPrimario),
            border: pw.TableBorder.all(color: colorBorde),
          ),
          pw.SizedBox(height: 14),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text('Subtotal: \$${numVal(compra, 'subtotal').toStringAsFixed(2)}'),
                pw.Text('IVA (16%): \$${numVal(compra, 'iva').toStringAsFixed(2)}'),
                pw.Text('TOTAL ORDEN: \$${numVal(compra, 'total').toStringAsFixed(2)}',
                    style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: colorPrimario)),
              ],
            ),
          ),
        ],
      ),
    );
    await Printing.layoutPdf(onLayout: (format) async => pdf.save());
  }
  static Future<void> imprimirOrdenFabricacion(
    Map<String, dynamic> orden,
    List<Map<String, dynamic>> despiece,
  ) async {
    final cfg = await DBHelper.obtenerConfig();
    final empresa = txt(cfg, 'nombre_negocio', def: 'SOLUCIONES INTEGRALES E INNOVACIONES');
    final rfcEmpresa = txt(cfg, 'rfc', def: 'VAAG8208193D5');
    final direccion = txt(cfg, 'direccion', def: 'Fray Martín de Porres 330, Colonia Padre Nieves, Cortazar, Gto.');
    final pdf = pw.Document();
    final colorPrimario = PdfColor.fromHex('#1B5E20');
    final colorBorde = PdfColor.fromHex('#C8E6C9');
    final cantLote = numVal(orden, 'cantidad');
    final notas = txt(orden, 'notas');

    double granTotalPT = 0.0;
    final filasMat = despiece.map((d) {
      final esMadera = txt(d, 'categoria') == 'Madera';
      final cantPiezasUnit = numVal(d, 'cantidad');
      final consumoRealUnit = calcularConsumoRealUnitario(d);
      final totalAlmacenLote = consumoRealUnit * cantLote;
      final totalPiezasLote = cantPiezasUnit * cantLote;
      if (esMadera) granTotalPT += totalAlmacenLote;

      return <String>[
        txt(d, 'mp_codigo', def: '-'),
        txt(d, 'mp_nombre', def: txt(d, 'descripcion_pieza')),
        txt(d, 'detalle_corte'),
        '${totalPiezasLote.toStringAsFixed(0)} pzas',
        esMadera
            ? '${totalAlmacenLote.toStringAsFixed(2)} PT'
            : '${totalAlmacenLote.toStringAsFixed(2)} ${txt(d, 'unidad', def: 'pzas')}',
      ];
    }).toList();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          _encabezadoEjecutivo(
            empresa: empresa, rfc: rfcEmpresa, direccion: direccion,
            subtituloEmpresa: 'Control de Producción y Habilitado en Planta',
            etiquetaDoc: 'ORDEN DE PRODUCCIÓN', tituloFolio: txt(orden, 'folio'),
            fecha: txt(orden, 'fecha'), colorPrimario: colorPrimario,
          ),
          pw.SizedBox(height: 14),
          pw.Text('MODELO: ${txt(orden, 'mod_codigo')} - ${txt(orden, 'mod_nombre')}',
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
          pw.Text('CANTIDAD A PRODUCIR: ${cantLote.toStringAsFixed(0)} PIEZAS | ESTATUS: ${txt(orden, 'estatus')}',
              style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: colorPrimario)),
          if (notas.isNotEmpty) pw.Text('Notas: $notas', style: const pw.TextStyle(fontSize: 9.5)),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headers: ['CÓDIGO', 'MATERIAL', 'SECCIÓN / CORTE', 'PIEZAS LOTE', 'TOTAL ALMACÉN (PT)'],
            data: filasMat,
            headerStyle: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold, fontSize: 9),
            headerDecoration: pw.BoxDecoration(color: colorPrimario),
            border: pw.TableBorder.all(color: colorBorde),
          ),
          pw.SizedBox(height: 12),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              'TOTAL MADERA A DESCONTAR DE ALMACÉN: ${granTotalPT.toStringAsFixed(2)} PT',
              style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: colorPrimario),
            ),
          ),
          pw.SizedBox(height: 28),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
            children: [
              pw.Text('______________________\nEntrega Almacén MP', style: const pw.TextStyle(fontSize: 9)),
              pw.Text('______________________\nResponsable Producción', style: const pw.TextStyle(fontSize: 9)),
              pw.Text('______________________\nRecibe Prod. Terminado', style: const pw.TextStyle(fontSize: 9)),
            ],
          ),
        ],
      ),
    );
    await Printing.layoutPdf(onLayout: (format) async => pdf.save());
  }
  static Future<void> imprimirVenta(
    Map<String, dynamic> venta,
    List<Map<String, dynamic>> items,
  ) async {
    final empresa = await DBHelper.obtenerNombreNegocio();
    final pdf = pw.Document();

    final filas = items.map((it) => <String>[
      txt(it, 'descripcion'),
      numVal(it, 'cantidad').toStringAsFixed(2),
      '\$${numVal(it, 'precio_unitario').toStringAsFixed(2)}',
      '\$${numVal(it, 'subtotal').toStringAsFixed(2)}',
    ]).toList();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.letter,
        build: (context) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(empresa, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
              pw.Text('NOTA DE VENTA #${txt(venta, 'folio')}', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
            ],
          ),
          pw.Divider(),
          pw.Text('Cliente: ${txt(venta, 'cliente_nombre')} | RFC: ${txt(venta, 'cliente_rfc')}'),
          pw.Text('Entrega: ${txt(venta, 'direccion_entrega')} | Fecha: ${txt(venta, 'fecha')}'),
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
                pw.Text('Subtotal: \$${numVal(venta, 'subtotal').toStringAsFixed(2)}'),
                pw.Text('IVA (16%): \$${numVal(venta, 'iva').toStringAsFixed(2)}'),
                pw.Text('TOTAL A PAGAR: \$${numVal(venta, 'total').toStringAsFixed(2)}',
                    style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
              ],
            ),
          ),
        ],
      ),
    );
    await Printing.layoutPdf(onLayout: (format) async => pdf.save());
  }
}
