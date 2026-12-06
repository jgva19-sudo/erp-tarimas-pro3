import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

class Modelador3DTarima extends StatefulWidget {
  final String tipoProducto;
  final double largoIn;
  final double anchoIn;
  final double altoIn;
  final int tablasSup;
  final int tablasInf;
  final GlobalKey? boundaryKey;

  const Modelador3DTarima({
    super.key,
    required this.tipoProducto,
    required this.largoIn,
    required this.anchoIn,
    this.altoIn = 0,
    this.tablasSup = 7,
    this.tablasInf = 3,
    this.boundaryKey,
  });

  static Future<Uint8List?> capturarImagen(GlobalKey key) async {
    try {
      final boundary =
          key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return null;
      final image = await boundary.toImage(pixelRatio: 2.5);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  @override
  State<Modelador3DTarima> createState() => _Modelador3DTarimaState();
}

class _Modelador3DTarimaState extends State<Modelador3DTarima> {
  double _rotY = -0.58;
  double _rotX = 0.42;
  double _zoom = 1.0;

  @override
  Widget build(BuildContext context) {
    final esHuacal = widget.tipoProducto.toLowerCase().contains('huacal') ||
        widget.tipoProducto.toLowerCase().contains('embalaje');
    final largo = widget.largoIn > 0 ? widget.largoIn : 48.0;
    final ancho = widget.anchoIn > 0 ? widget.anchoIn : 40.0;
    final alto =
        widget.altoIn > 0 ? widget.altoIn : (esHuacal ? 36.0 : 5.5);

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.grey.shade100, Colors.green.shade50],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.green.shade300),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              children: [
                const Icon(Icons.view_in_ar,
                    color: Color(0xFF1B5E20), size: 20),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Vista 3D: ${widget.tipoProducto} (${largo.toStringAsFixed(1)}" x ${ancho.toStringAsFixed(1)}"${esHuacal ? ' x ${alto.toStringAsFixed(1)}"' : ''})',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                        color: Color(0xFF1B5E20)),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.zoom_out, size: 18),
                  visualDensity: VisualDensity.compact,
                  onPressed: () =>
                      setState(() => _zoom = (_zoom - 0.15).clamp(0.5, 2.2)),
                ),
                IconButton(
                  icon: const Icon(Icons.zoom_in, size: 18),
                  visualDensity: VisualDensity.compact,
                  onPressed: () =>
                      setState(() => _zoom = (_zoom + 0.15).clamp(0.5, 2.2)),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh, size: 18),
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Centrar vista',
                  onPressed: () => setState(() {
                    _rotY = -0.58;
                    _rotX = 0.42;
                    _zoom = 1.0;
                  }),
                ),
              ],
            ),
          ),
          RepaintBoundary(
            key: widget.boundaryKey,
            child: Container(
              height: 210,
              width: double.infinity,
              color: Colors.white,
              child: GestureDetector(
                onPanUpdate: (details) {
                  setState(() {
                    _rotY += details.delta.dx * 0.012;
                    _rotX = (_rotX + details.delta.dy * 0.012).clamp(-1.3, 1.3);
                  });
                },
                child: CustomPaint(
                  painter: _Tarima3DPainter(
                    tipoProducto: widget.tipoProducto,
                    largo: largo,
                    ancho: ancho,
                    alto: alto,
                    tablasSup: widget.tablasSup.clamp(2, 16),
                    tablasInf: widget.tablasInf.clamp(2, 8),
                    rotX: _rotX,
                    rotY: _rotY,
                    zoom: _zoom,
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _leyendaColor(const Color(0xFFD7A86E), 'Cama Sup.'),
                _leyendaColor(const Color(0xFFA66E38), 'Soporte/Polín'),
                _leyendaColor(const Color(0xFF7A4922), 'Base/Cama Inf.'),
                const Text('Arrastra para girar 360°',
                    style: TextStyle(fontSize: 10.5, color: Colors.black54)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _leyendaColor(Color c, String texto) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration:
              BoxDecoration(color: c, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(width: 4),
        Text(texto, style: const TextStyle(fontSize: 10.5)),
      ],
    );
  }
}

class _Caja3D {
  final double x1, y1, z1, x2, y2, z2;
  final Color colorBase;
  _Caja3D(this.x1, this.y1, this.z1, this.x2, this.y2, this.z2, this.colorBase);
}

class _Tarima3DPainter extends CustomPainter {
  final String tipoProducto;
  final double largo;
  final double ancho;
  final double alto;
  final int tablasSup;
  final int tablasInf;
  final double rotX;
  final double rotY;
  final double zoom;

  _Tarima3DPainter({
    required this.tipoProducto,
    required this.largo,
    required this.ancho,
    required this.alto,
    required this.tablasSup,
    required this.tablasInf,
    required this.rotX,
    required this.rotY,
    required this.zoom,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cajas = <_Caja3D>[];
    final tipo = tipoProducto.toLowerCase();
    final esHuacal = tipo.contains('huacal') || tipo.contains('embalaje');
    final esTacon = tipo.contains('tacón') || tipo.contains('tacon');
    final esResaque = tipo.contains('resaque');

    final maxDim = math.max(largo, math.max(ancho, esHuacal ? alto : 10.0));
    final escala = (math.min(size.width, size.height) * 0.62 / maxDim) * zoom;

    final L = largo * escala;
    final W = ancho * escala;
    final H = (esHuacal ? alto : 5.5) * escala;

    final halfL = L / 2;
    final halfW = W / 2;
    final baseZ = esHuacal ? -H / 2 : -H * 0.8;

    final grosorTabla = math.max(2.5, 0.75 * escala);
    final altoSoporte = math.max(6.0, 3.75 * escala);

    const colSup = Color(0xFFD7A86E);
    const colSop = Color(0xFFA66E38);
    const colInf = Color(0xFF7A4922);
    const colHuacal = Color(0xFFC59358);

    final anchoTablaInf = (W * 0.65) / tablasInf;
    for (int i = 0; i < tablasInf; i++) {
      final yPos = -halfW +
          (tablasInf == 1
              ? (W - anchoTablaInf) / 2
              : i * (W - anchoTablaInf) / (tablasInf - 1));
      cajas.add(_Caja3D(
        -halfL,
        yPos,
        baseZ,
        halfL,
        yPos + anchoTablaInf,
        baseZ + grosorTabla,
        colInf,
      ));
    }

    final zSoporteInf = baseZ + grosorTabla;
    final zSoporteSup = zSoporteInf + altoSoporte;

    if (esTacon) {
      final taconL = L * 0.12;
      final taconW = W * 0.12;
      final xs = [-halfL, -taconL / 2, halfL - taconL];
      final ys = [-halfW, -taconW / 2, halfW - taconW];
      for (final x in xs) {
        for (final y in ys) {
          cajas.add(_Caja3D(
              x, y, zSoporteInf, x + taconL, y + taconW, zSoporteSup, colSop));
        }
      }
      for (final y in ys) {
        cajas.add(_Caja3D(-halfL, y, zSoporteSup, halfL, y + taconW,
            zSoporteSup + grosorTabla * 0.8, colSop));
      }
    } else {
      final barroteW = math.max(4.0, 1.75 * escala);
      final ys = [-halfW, -barroteW / 2, halfW - barroteW];
      for (final y in ys) {
        if (esResaque) {
          final seg = L * 0.24;
          cajas.add(_Caja3D(-halfL, y, zSoporteInf, -halfL + seg, y + barroteW,
              zSoporteSup, colSop));
          cajas.add(_Caja3D(
              -seg / 2, y, zSoporteInf, seg / 2, y + barroteW, zSoporteSup, colSop));
          cajas.add(_Caja3D(halfL - seg, y, zSoporteInf, halfL, y + barroteW,
              zSoporteSup, colSop));
          cajas.add(_Caja3D(-halfL, y, zSoporteSup - grosorTabla * 0.9, halfL,
              y + barroteW, zSoporteSup, colSop));
        } else {
          cajas.add(_Caja3D(
              -halfL, y, zSoporteInf, halfL, y + barroteW, zSoporteSup, colSop));
        }
      }
    }

    final zCamaSup = esTacon ? zSoporteSup + grosorTabla * 0.8 : zSoporteSup;

    final anchoTablaSup = (W * 0.78) / tablasSup;
    for (int i = 0; i < tablasSup; i++) {
      final yPos = -halfW +
          (tablasSup == 1
              ? (W - anchoTablaSup) / 2
              : i * (W - anchoTablaSup) / (tablasSup - 1));
      cajas.add(_Caja3D(
        -halfL,
        yPos,
        zCamaSup,
        halfL,
        yPos + anchoTablaSup,
        zCamaSup + grosorTabla,
        colSup,
      ));
    }

    if (esHuacal) {
      final zBaseHuacal = zCamaSup + grosorTabla;
      final zTopeHuacal = baseZ + H;
      final poste = math.max(4.5, 2.0 * escala);

      final esquinas = [
        [-halfL, -halfW],
        [halfL - poste, -halfW],
        [-halfL, halfW - poste],
        [halfL - poste, halfW - poste],
      ];
      for (final eq in esquinas) {
        cajas.add(_Caja3D(eq[0], eq[1], zBaseHuacal, eq[0] + poste,
            eq[1] + poste, zTopeHuacal, colSop));
      }

      const niveles = 4;
      final altoDuela = (zTopeHuacal - zBaseHuacal) / (niveles * 1.6);
      for (int n = 0; n < niveles; n++) {
        final zD = zBaseHuacal +
            n * ((zTopeHuacal - zBaseHuacal - altoDuela) / (niveles - 1));
        cajas.add(_Caja3D(-halfL, -halfW, zD, halfL, -halfW + grosorTabla,
            zD + altoDuela, colHuacal));
        cajas.add(_Caja3D(-halfL, halfW - grosorTabla, zD, halfL, halfW,
            zD + altoDuela, colHuacal));
        cajas.add(_Caja3D(-halfL, -halfW, zD, -halfL + grosorTabla, halfW,
            zD + altoDuela, colHuacal));
        cajas.add(_Caja3D(halfL - grosorTabla, -halfW, zD, halfL, halfW,
            zD + altoDuela, colHuacal));
      }
    }
    Offset proyectar(double x, double y, double z) {
      final cosY = math.cos(rotY);
      final sinY = math.sin(rotY);
      final x1 = x * cosY - y * sinY;
      final y1 = x * sinY + y * cosY;

      final cosX = math.cos(rotX);
      final sinX = math.sin(rotX);
      final y2 = y1 * cosX - z * sinX;

      return Offset(size.width / 2 + x1, size.height / 2 + y2);
    }

    double profundidad(double x, double y, double z) {
      final cosY = math.cos(rotY);
      final sinY = math.sin(rotY);
      final y1 = x * sinY + y * cosY;

      final cosX = math.cos(rotX);
      final sinX = math.sin(rotX);
      return y1 * sinX + z * cosX;
    }

    final carasRender = <Map<String, dynamic>>[];

    for (final c in cajas) {
      final vertices = [
        [c.x1, c.y1, c.z1],
        [c.x2, c.y1, c.z1],
        [c.x2, c.y2, c.z1],
        [c.x1, c.y2, c.z1],
        [c.x1, c.y1, c.z2],
        [c.x2, c.y1, c.z2],
        [c.x2, c.y2, c.z2],
        [c.x1, c.y2, c.z2],
      ];

        final definicionCaras = [
        {'idx': <int>[4, 5, 6, 7], 'luz': 1.08},
        {'idx': <int>[0, 1, 2, 3], 'luz': 0.65},
        {'idx': <int>[0, 1, 5, 4], 'luz': 0.92},
        {'idx': <int>[2, 3, 7, 6], 'luz': 0.85},
        {'idx': <int>[1, 2, 6, 5], 'luz': 0.78},
        {'idx': <int>[3, 0, 4, 7], 'luz': 0.96},
      ];


      for (final fc in definicionCaras) {
        final idx = fc['idx'] as List<int>;
        final luz = fc['luz'] as double;
        double profSum = 0;
        final pts = <Offset>[];
        for (final i in idx) {
          final v = vertices[i];
          profSum += profundidad(v[0], v[1], v[2]);
          pts.add(proyectar(v[0], v[1], v[2]));
        }

        final hsl = HSLColor.fromColor(c.colorBase);
        final colorCara = hsl
            .withLightness((hsl.lightness * luz).clamp(0.15, 0.92))
            .toColor();

        carasRender.add({
          'prof': profSum / 4.0,
          'pts': pts,
          'color': colorCara,
        });
      }
    }

    carasRender.sort(
        (a, b) => (a['prof'] as double).compareTo(b['prof'] as double));

    final paintBorde = Paint()
      ..color = const Color(0xFF3E2723).withOpacity(0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;

    for (final cara in carasRender) {
      final pts = cara['pts'] as List<Offset>;
      final path = Path()
        ..moveTo(pts[0].dx, pts[0].dy)
        ..lineTo(pts[1].dx, pts[1].dy)
        ..lineTo(pts[2].dx, pts[2].dy)
        ..lineTo(pts[3].dx, pts[3].dy)
        ..close();

      canvas.drawPath(path, Paint()..color = cara['color'] as Color);
      canvas.drawPath(path, paintBorde);
    }

    final tpL = TextPainter(
      text: TextSpan(
        text: 'Largo: ${largo.toStringAsFixed(1)}"',
        style: const TextStyle(
            color: Color(0xFF1B5E20),
            fontSize: 10,
            fontWeight: FontWeight.bold),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tpL.paint(canvas, const Offset(8, 6));

    final tpA = TextPainter(
      text: TextSpan(
        text: 'Ancho: ${ancho.toStringAsFixed(1)}"',
        style: const TextStyle(
            color: Color(0xFF1B5E20),
            fontSize: 10,
            fontWeight: FontWeight.bold),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tpA.paint(canvas, Offset(8, 20));
  }

  @override
  bool shouldRepaint(covariant _Tarima3DPainter oldDelegate) => true;
}
