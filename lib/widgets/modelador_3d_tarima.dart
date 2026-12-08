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
  final int taconesFrontales;
  final int filasHaciaAtras;
  final int tablasEnlace;
  final bool entrelazarTacones;
  final GlobalKey? boundaryKey;

  const Modelador3DTarima({
    super.key,
    required this.tipoProducto,
    required this.largoIn,
    required this.anchoIn,
    this.altoIn = 0,
    this.tablasSup = 7,
    this.tablasInf = 3,
    this.taconesFrontales = 3,
    this.filasHaciaAtras = 3,
    this.tablasEnlace = 3,
    this.entrelazarTacones = true,
    this.boundaryKey,
  });

  static Future<Uint8List?> capturarImagen(GlobalKey key) async {
    try {
      final boundary =
          key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return null;
      final image = await boundary.toImage(pixelRatio: 2.8);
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
  bool _vistaExplosiva = false;
  bool _conTapaHuacal = true;
  bool _mostrarSelloHT = true;

  @override
  Widget build(BuildContext context) {
    final esHuacal = widget.tipoProducto.toLowerCase().contains('huacal') ||
        widget.tipoProducto.toLowerCase().contains('embalaje');
    final esTacon = widget.tipoProducto.toLowerCase().contains('tacón') ||
        widget.tipoProducto.toLowerCase().contains('tacon');
    final largo = widget.largoIn > 0 ? widget.largoIn : 48.0;
    final ancho = widget.anchoIn > 0 ? widget.anchoIn : 40.0;
    final alto = widget.altoIn > 0 ? widget.altoIn : (esHuacal ? 36.0 : 5.5);

    final totalTacones = widget.taconesFrontales * widget.filasHaciaAtras;
    final resumenPiezas = esTacon
        ? '${widget.taconesFrontales}x${widget.filasHaciaAtras}=$totalTacones tacones | ${widget.tablasSup} sup | ${widget.tablasInf} inf'
        : '${widget.taconesFrontales} barrotes | ${widget.tablasSup} sup | ${widget.tablasInf} inf';

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.grey.shade100, Colors.green.shade50],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.green.shade400, width: 1.2),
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'CAD 3D: ${widget.tipoProducto}',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12.5,
                            color: Color(0xFF1B5E20)),
                      ),
                      Text(
                        '${largo.toStringAsFixed(1)}" x ${ancho.toStringAsFixed(1)}" | $resumenPiezas',
                        style: const TextStyle(
                            fontSize: 10.5, color: Colors.black87),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.zoom_out, size: 18),
                  visualDensity: VisualDensity.compact,
                  onPressed: () =>
                      setState(() => _zoom = (_zoom - 0.15).clamp(0.5, 2.3)),
                ),
                IconButton(
                  icon: const Icon(Icons.zoom_in, size: 18),
                  visualDensity: VisualDensity.compact,
                  onPressed: () =>
                      setState(() => _zoom = (_zoom + 0.15).clamp(0.5, 2.3)),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: Row(
              children: [
                _botonCamara('Isométrica', () {
                  setState(() {
                    _rotY = -0.58;
                    _rotX = 0.42;
                  });
                }),
                const SizedBox(width: 4),
                _botonCamara('Planta', () {
                  setState(() {
                    _rotY = 0.0;
                    _rotX = 1.52;
                  });
                }),
                const SizedBox(width: 4),
                _botonCamara('Frontal', () {
                  setState(() {
                    _rotY = 0.0;
                    _rotX = 0.04;
                  });
                }),
                const SizedBox(width: 4),
                _botonCamara('Lateral', () {
                  setState(() {
                    _rotY = -1.57;
                    _rotX = 0.04;
                  });
                }),
                const SizedBox(width: 6),
                FilterChip(
                  label: const Text('Despiece', style: TextStyle(fontSize: 11)),
                  selected: _vistaExplosiva,
                  visualDensity: VisualDensity.compact,
                  onSelected: (v) => setState(() => _vistaExplosiva = v),
                ),
                const SizedBox(width: 4),
                FilterChip(
                  label: const Text('NIMF-15', style: TextStyle(fontSize: 11)),
                  selected: _mostrarSelloHT,
                  visualDensity: VisualDensity.compact,
                  onSelected: (v) => setState(() => _mostrarSelloHT = v),
                ),
                if (esHuacal) ...[
                  const SizedBox(width: 4),
                  FilterChip(
                    label: const Text('Tapa Sup.',
                        style: TextStyle(fontSize: 11)),
                    selected: _conTapaHuacal,
                    visualDensity: VisualDensity.compact,
                    onSelected: (v) => setState(() => _conTapaHuacal = v),
                  ),
                ],
              ],
            ),
          ),
          RepaintBoundary(
            key: widget.boundaryKey,
            child: Container(
              height: 235,
              width: double.infinity,
              color: Colors.white,
              child: GestureDetector(
                onPanUpdate: (details) {
                  setState(() {
                    _rotY += details.delta.dx * 0.012;
                    _rotX =
                        (_rotX + details.delta.dy * 0.012).clamp(-1.55, 1.55);
                  });
                },
                child: CustomPaint(
                  painter: _Tarima3DPainter(
                    tipoProducto: widget.tipoProducto,
                    largo: largo,
                    ancho: ancho,
                    alto: alto,
                    tablasSup: widget.tablasSup.clamp(1, 20),
                    tablasInf: widget.tablasInf.clamp(0, 10),
                    taconesFrontales: widget.taconesFrontales.clamp(2, 6),
                    filasHaciaAtras: widget.filasHaciaAtras.clamp(2, 6),
                    tablasEnlace: widget.tablasEnlace.clamp(0, 8),
                    entrelazarTacones: widget.entrelazarTacones,
                    rotX: _rotX,
                    rotY: _rotY,
                    zoom: _zoom,
                    vistaExplosiva: _vistaExplosiva,
                    conTapaHuacal: _conTapaHuacal,
                    mostrarSelloHT: _mostrarSelloHT,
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
                _leyendaColor(const Color(0xFFC68B53), 'Enlace'),
                _leyendaColor(const Color(0xFFA66E38), 'Tacón/Barrote'),
                _leyendaColor(const Color(0xFF7A4922), 'Cama Inf.'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _botonCamara(String texto, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.green.shade300),
        ),
        child: Text(
          texto,
          style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1B5E20)),
        ),
      ),
    );
  }

  Widget _leyendaColor(Color c, String texto) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration:
              BoxDecoration(color: c, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(width: 3),
        Text(texto, style: const TextStyle(fontSize: 10)),
      ],
    );
  }
}
class _Caja3D {
  final double x1, y1, z1, x2, y2, z2;
  final Color colorBase;
  final bool esSelloHT;
  _Caja3D(
    this.x1,
    this.y1,
    this.z1,
    this.x2,
    this.y2,
    this.z2,
    this.colorBase, {
    this.esSelloHT = false,
  });
}

class _Tarima3DPainter extends CustomPainter {
  final String tipoProducto;
  final double largo;
  final double ancho;
  final double alto;
  final int tablasSup;
  final int tablasInf;
  final int taconesFrontales;
  final int filasHaciaAtras;
  final int tablasEnlace;
  final bool entrelazarTacones;
  final double rotX;
  final double rotY;
  final double zoom;
  final bool vistaExplosiva;
  final bool conTapaHuacal;
  final bool mostrarSelloHT;

  _Tarima3DPainter({
    required this.tipoProducto,
    required this.largo,
    required this.ancho,
    required this.alto,
    required this.tablasSup,
    required this.tablasInf,
    required this.taconesFrontales,
    required this.filasHaciaAtras,
    required this.tablasEnlace,
    required this.entrelazarTacones,
    required this.rotX,
    required this.rotY,
    required this.zoom,
    required this.vistaExplosiva,
    required this.conTapaHuacal,
    required this.mostrarSelloHT,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cajas = <_Caja3D>[];
    final tipo = tipoProducto.toLowerCase();
    final esHuacal = tipo.contains('huacal') || tipo.contains('embalaje');
    final esTacon = tipo.contains('tacón') || tipo.contains('tacon');
    final esResaque = tipo.contains('resaque');
    final esReciclada = tipo.contains('reciclada');

    final maxDim = math.max(largo, math.max(ancho, esHuacal ? alto : 11.0));
    final factorExplosivo = vistaExplosiva ? 0.78 : 1.0;
    final escala =
        (math.min(size.width, size.height) * 0.58 / maxDim) * zoom * factorExplosivo;

    final W = ancho * escala;
    final L = largo * escala;
    final H = (esHuacal ? alto : 5.5) * escala;

    final halfW = W / 2;
    final halfL = L / 2;
    final expOffset = vistaExplosiva ? 14.0 * zoom : 0.0;
    final baseZ = (esHuacal ? -H / 2 : -H * 0.75) - expOffset;

    final grosorTabla = math.max(2.6, 0.75 * escala);
    final altoSoporte = math.max(6.5, 3.75 * escala);

    final colSup =
        esReciclada ? const Color(0xFFC19A6B) : const Color(0xFFDEB178);
    final colSupAlt =
        esReciclada ? const Color(0xFFA87E52) : const Color(0xFFD2A164);
    final colSop =
        esReciclada ? const Color(0xFF8C6239) : const Color(0xFFA66E38);
    final colEnlace =
        esReciclada ? const Color(0xFF9E7043) : const Color(0xFFC68B53);
    final colInf =
        esReciclada ? const Color(0xFF6B4423) : const Color(0xFF7A4922);
    final colHuacal = const Color(0xFFCCA068);

    if (tablasInf > 0) {
      final anchoTablaInf = math.min((W * 0.68) / tablasInf, 4.2 * escala);
      for (int i = 0; i < tablasInf; i++) {
        final xPos = -halfW +
            (tablasInf == 1
                ? (W - anchoTablaInf) / 2
                : i * (W - anchoTablaInf) / (tablasInf - 1));
        cajas.add(_Caja3D(
          xPos,
          -halfL,
          baseZ,
          xPos + anchoTablaInf,
          halfL,
          baseZ + grosorTabla,
          colInf,
        ));
      }
    }

    final zSoporteInf =
        (tablasInf > 0 ? baseZ + grosorTabla : baseZ) + expOffset;
    final zSoporteSup = zSoporteInf + altoSoporte;

    if (esTacon) {
      final colsFrente = taconesFrontales.clamp(2, 6);
      final filasAtras = filasHaciaAtras.clamp(2, 6);
      final taconW = math.min(W * 0.14, 4.2 * escala);
      final taconL = math.min(L * 0.14, 4.2 * escala);

      final xs = List.generate(
        colsFrente,
        (ix) => -halfW + ix * (W - taconW) / (colsFrente - 1),
      );
      final ys = List.generate(
        filasAtras,
        (iy) => -halfL + iy * (L - taconL) / (filasAtras - 1),
      );

      for (int ix = 0; ix < xs.length; ix++) {
        for (int iy = 0; iy < ys.length; iy++) {
          final x = xs[ix];
          final y = ys[iy];
          cajas.add(_Caja3D(
            x,
            y,
            zSoporteInf,
            x + taconW,
            y + taconL,
            zSoporteSup,
            colSop,
            esSelloHT: mostrarSelloHT && ix == 0 && iy == 0,
          ));
        }
      }
    } else {
      final numBarrotes = taconesFrontales.clamp(2, 6);
      final barroteW = math.max(4.5, 1.75 * escala);
      final xs = List.generate(
        numBarrotes,
        (ix) => -halfW + ix * (W - barroteW) / (numBarrotes - 1),
      );

      for (int ix = 0; ix < xs.length; ix++) {
        final x = xs[ix];
        if (esResaque) {
          final seg = L * 0.24;
          cajas.add(_Caja3D(x, -halfL, zSoporteInf, x + barroteW, -halfL + seg,
              zSoporteSup, colSop));
          cajas.add(_Caja3D(
            x,
            -seg / 2,
            zSoporteInf,
            x + barroteW,
            seg / 2,
            zSoporteSup,
            colSop,
            esSelloHT: mostrarSelloHT && ix == 0,
          ));
          cajas.add(_Caja3D(x, halfL - seg, zSoporteInf, x + barroteW, halfL,
              zSoporteSup, colSop));
          cajas.add(_Caja3D(x, -halfL, zSoporteSup - grosorTabla * 0.9,
              x + barroteW, halfL, zSoporteSup, colSop));
        } else {
          cajas.add(_Caja3D(
            x,
            -halfL,
            zSoporteInf,
            x + barroteW,
            halfL,
            zSoporteSup,
            colSop,
            esSelloHT: mostrarSelloHT && ix == 0,
          ));
        }
      }
    }
    double zActual = zSoporteSup;
    if (entrelazarTacones && tablasEnlace > 0) {
      final zEnlace = zActual + (expOffset * 0.65);
      final anchoEnlace = math.min((W * 0.65) / tablasEnlace, 4.0 * escala);
      for (int i = 0; i < tablasEnlace; i++) {
        final xPos = -halfW +
            (tablasEnlace == 1
                ? (W - anchoEnlace) / 2
                : i * (W - anchoEnlace) / (tablasEnlace - 1));
        cajas.add(_Caja3D(
          xPos,
          -halfL,
          zEnlace,
          xPos + anchoEnlace,
          halfL,
          zEnlace + grosorTabla * 0.92,
          colEnlace,
        ));
      }
      zActual = zEnlace + grosorTabla * 0.92;
    }

    final zCamaSup = zActual + expOffset;
    final anchoTablaSup = math.min((L * 0.80) / tablasSup, 4.2 * escala);
    for (int i = 0; i < tablasSup; i++) {
      final yPos = -halfL +
          (tablasSup == 1
              ? (L - anchoTablaSup) / 2
              : i * (L - anchoTablaSup) / (tablasSup - 1));
      cajas.add(_Caja3D(
        -halfW,
        yPos,
        zCamaSup,
        halfW,
        yPos + anchoTablaSup,
        zCamaSup + grosorTabla,
        i % 2 == 0 ? colSup : colSupAlt,
      ));
    }

    if (esHuacal) {
      final zBaseHuacal = zCamaSup + grosorTabla + (expOffset * 0.6);
      final zTopeHuacal = zBaseHuacal + (H - (5.5 * escala));
      final poste = math.max(4.5, 2.0 * escala);

      final esquinas = [
        [-halfW, -halfL],
        [halfW - poste, -halfL],
        [-halfW, halfL - poste],
        [halfW - poste, halfL - poste],
      ];
      for (final eq in esquinas) {
        cajas.add(_Caja3D(eq[0], eq[1], zBaseHuacal, eq[0] + poste,
            eq[1] + poste, zTopeHuacal, colSop));
      }

      const niveles = 4;
      final altoDuela = (zTopeHuacal - zBaseHuacal) / (niveles * 1.55);
      for (int n = 0; n < niveles; n++) {
        final zD = zBaseHuacal +
            n * ((zTopeHuacal - zBaseHuacal - altoDuela) / (niveles - 1));
        cajas.add(_Caja3D(-halfW, -halfL, zD, halfW, -halfL + grosorTabla,
            zD + altoDuela, colHuacal));
        cajas.add(_Caja3D(-halfW, halfL - grosorTabla, zD, halfW, halfL,
            zD + altoDuela, colHuacal));
        cajas.add(_Caja3D(-halfW, -halfL, zD, -halfW + grosorTabla, halfL,
            zD + altoDuela, colHuacal));
        cajas.add(_Caja3D(halfW - grosorTabla, -halfL, zD, halfW, halfL,
            zD + altoDuela, colHuacal));
      }

      if (conTapaHuacal) {
        final zTapa = zTopeHuacal + (expOffset * 0.8);
        for (int i = 0; i < 5; i++) {
          final yPos = -halfL + i * (L - anchoTablaSup) / 4;
          cajas.add(_Caja3D(
            -halfW,
            yPos,
            zTapa,
            halfW,
            yPos + anchoTablaSup,
            zTapa + grosorTabla,
            colSup,
          ));
        }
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
        {'idx': <int>[4, 5, 6, 7], 'luz': 1.08, 'esSup': true, 'esFrente': false},
        {'idx': <int>[0, 1, 2, 3], 'luz': 0.65, 'esSup': false, 'esFrente': false},
        {'idx': <int>[0, 1, 5, 4], 'luz': 0.92, 'esSup': false, 'esFrente': true},
        {'idx': <int>[2, 3, 7, 6], 'luz': 0.85, 'esSup': false, 'esFrente': false},
        {'idx': <int>[1, 2, 6, 5], 'luz': 0.78, 'esSup': false, 'esFrente': false},
        {'idx': <int>[3, 0, 4, 7], 'luz': 0.96, 'esSup': false, 'esFrente': false},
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
          'esSup': fc['esSup'] == true,
          'sello': (fc['esFrente'] == true) && c.esSelloHT,
        });
      }
    }

    carasRender.sort(
        (a, b) => (a['prof'] as double).compareTo(b['prof'] as double));

    final paintBorde = Paint()
      ..color = const Color(0xFF3E2723).withOpacity(0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85;

    final paintVeta = Paint()
      ..color = const Color(0xFF5D4037).withOpacity(0.18)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7;

    final paintClavo = Paint()
      ..color = const Color(0xFF263238).withOpacity(0.65)
      ..style = PaintingStyle.fill;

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

      if (cara['esSup'] == true) {
        final m1 = Offset.lerp(pts[0], pts[3], 0.35)!;
        final m2 = Offset.lerp(pts[1], pts[2], 0.35)!;
        final m3 = Offset.lerp(pts[0], pts[3], 0.70)!;
        final m4 = Offset.lerp(pts[1], pts[2], 0.70)!;
        canvas.drawLine(m1, m2, paintVeta);
        canvas.drawLine(m3, m4, paintVeta);

        canvas.drawCircle(Offset.lerp(m1, m2, 0.08)!, 1.1, paintClavo);
        canvas.drawCircle(Offset.lerp(m3, m4, 0.08)!, 1.1, paintClavo);
        canvas.drawCircle(Offset.lerp(m1, m2, 0.92)!, 1.1, paintClavo);
        canvas.drawCircle(Offset.lerp(m3, m4, 0.92)!, 1.1, paintClavo);
      }

      if (cara['sello'] == true) {
        final centro = Offset(
          (pts[0].dx + pts[1].dx + pts[2].dx + pts[3].dx) / 4,
          (pts[0].dy + pts[1].dy + pts[2].dy + pts[3].dy) / 4,
        );
        final tpSello = TextPainter(
          text: const TextSpan(
            text: 'IPPC\nMX-HT',
            style: TextStyle(
              color: Color(0xFF1A237E),
              fontSize: 6.5,
              fontWeight: FontWeight.bold,
              height: 1.0,
            ),
          ),
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
        )..layout();
        tpSello.paint(
            canvas,
            Offset(centro.dx - tpSello.width / 2,
                centro.dy - tpSello.height / 2));
      }
    }

    final pF1 = proyectar(-halfW, halfL + 10, baseZ);
    final pF2 = proyectar(halfW, halfL + 10, baseZ);
    final paintCota = Paint()
      ..color = const Color(0xFF1B5E20)
      ..strokeWidth = 1.1;
    canvas.drawLine(pF1, pF2, paintCota);

    final tpL = TextPainter(
      text: TextSpan(
        text:
            'Frente: ${ancho.toStringAsFixed(1)}" | Fondo: ${largo.toStringAsFixed(1)}"',
        style: const TextStyle(
            color: Color(0xFF1B5E20),
            fontSize: 10,
            fontWeight: FontWeight.bold),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tpL.paint(canvas, const Offset(8, 6));
  }

  @override
  bool shouldRepaint(covariant _Tarima3DPainter oldDelegate) => true;
}
