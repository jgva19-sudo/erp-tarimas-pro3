import 'dart:math' as math;
import 'package:flutter/material.dart';

class Modelador3DTarima extends StatefulWidget {
  final GlobalKey? boundaryKey;
  final String tipoProducto;
  final double largoIn;
  final double anchoIn;
  final double altoIn;
  final int tablasSup;
  final int tablasInf;
  final int taconesFrontales;
  final int filasHaciaAtras;
  final int tablasEnlaceSup;
  final int tablasEnlaceInf;
  final bool entrelazarSup;
  final bool entrelazarInf;
  final bool conDiagonales;
  final int hLatPostes;
  final int hLatTravesanos;
  final String hLatDiagTipo;
  final int hCabPostes;
  final int hCabTravesanos;
  final String hCabDiagTipo;
  final int hTapaTablas;
  final String subensambleActivo;
  final bool modoLaminaPdf;
  final bool accPostesEsquina;
  final double accAlturaPosteIn;
  final bool accLarguerosSup;
  final bool accGrapas;

  const Modelador3DTarima({
    super.key,
    this.boundaryKey,
    required this.tipoProducto,
    required this.largoIn,
    required this.anchoIn,
    this.altoIn = 0,
    this.tablasSup = 6,
    this.tablasInf = 3,
    this.taconesFrontales = 3,
    this.filasHaciaAtras = 3,
    this.tablasEnlaceSup = 3,
    this.tablasEnlaceInf = 2,
    this.entrelazarSup = true,
    this.entrelazarInf = true,
    this.conDiagonales = true,
    this.hLatPostes = 3,
    this.hLatTravesanos = 3,
    this.hLatDiagTipo = 'En V (2 por lado)',
    this.hCabPostes = 2,
    this.hCabTravesanos = 3,
    this.hCabDiagTipo = '1 Diagonal (/)',
    this.hTapaTablas = 5,
    this.subensambleActivo = 'TODO',
    this.modoLaminaPdf = false,
    this.accPostesEsquina = false,
    this.accAlturaPosteIn = 30.0,
    this.accLarguerosSup = false,
    this.accGrapas = false,
  });

  @override
  State<Modelador3DTarima> createState() => _Modelador3DTarimaState();
}

class _Modelador3DTarimaState extends State<Modelador3DTarima> {
  double _rotY = 0.65;
  double _rotX = 0.42;

  String _fmtCota(double pulg) {
    final cm = pulg * 2.54;
    return '${pulg.toStringAsFixed(1)}" (${cm.toStringAsFixed(1)} cm)';
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.largoIn > 0 ? widget.largoIn : 48.0;
    final w = widget.anchoIn > 0 ? widget.anchoIn : 40.0;
    final tipoLow = widget.tipoProducto.toLowerCase();
    final esHuacal = tipoLow.contains('huacal') || tipoLow.contains('caja');
    final hBase = widget.altoIn > 0 ? widget.altoIn : (esHuacal ? 36.0 : 5.5);
    final hTotal = (!esHuacal && widget.accPostesEsquina)
        ? (hBase + widget.accAlturaPosteIn)
        : hBase;

    Widget contenido;
    if (widget.modoLaminaPdf) {
      contenido = Container(
        color: Colors.white,
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFF1B4332),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'PLANO TÉCNICO ACOTADO — ${widget.tipoProducto.toUpperCase()}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    'L: ${_fmtCota(l)} | A: ${_fmtCota(w)} | H: ${_fmtCota(hTotal)}',
                    style: const TextStyle(
                      color: Color(0xFFD8F3DC),
                      fontSize: 9.2,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.grey.shade300),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _Iso3DPainter(
                                widget: widget,
                                rotY: 0.62,
                                rotX: 0.40,
                              ),
                            ),
                          ),
                          const Positioned(
                            top: 4,
                            left: 6,
                            child: Text(
                              'VISTA ISOMÉTRICA 3D',
                              style: TextStyle(
                                fontSize: 8.5,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF1B4332),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 6,
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.grey.shade300),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: CustomPaint(
                        painter: _VistasAcotadasPainter(widget: widget),
                        child: Container(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    } else if (widget.subensambleActivo != 'TODO') {
      contenido = Container(
        color: const Color(0xFFFAF9F5),
        child: CustomPaint(
          painter: _SubensamblePainter(widget: widget),
          child: Container(),
        ),
      );
    } else {
      contenido = GestureDetector(
        onPanUpdate: (d) {
          setState(() {
            _rotY += d.delta.dx * 0.012;
            _rotX = (_rotX + d.delta.dy * 0.012).clamp(-1.1, 1.1);
          });
        },
        child: Container(
          color: const Color(0xFFFAF9F5),
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _Iso3DPainter(
                    widget: widget,
                    rotY: _rotY,
                    rotX: _rotX,
                  ),
                ),
              ),
              Positioned(
                top: 6,
                left: 8,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.68),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '${l.toStringAsFixed(1)}" × ${w.toStringAsFixed(1)}" × ${hTotal.toStringAsFixed(1)}"  •  Arrastra para girar 3D',
                    style: const TextStyle(color: Colors.white, fontSize: 10.5),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (widget.boundaryKey != null) {
      return RepaintBoundary(key: widget.boundaryKey, child: contenido);
    }
    return contenido;
  }
}
class _Iso3DPainter extends CustomPainter {
  final Modelador3DTarima widget;
  final double rotY;
  final double rotX;

  _Iso3DPainter({
    required this.widget,
    required this.rotY,
    required this.rotX,
  });

  Offset _proj(double x, double y, double z, Size size, double scale) {
    final cosY = math.cos(rotY);
    final sinY = math.sin(rotY);
    final cosX = math.cos(rotX);
    final sinX = math.sin(rotX);

    final x1 = x * cosY - z * sinY;
    final z1 = x * sinY + z * cosY;
    final y2 = y * cosX - z1 * sinX;

    return Offset(
      size.width * 0.5 + x1 * scale,
      size.height * 0.58 - y2 * scale,
    );
  }

  void _drawBox(
    Canvas canvas,
    Size size,
    double scale,
    double x0,
    double y0,
    double z0,
    double dx,
    double dy,
    double dz,
    Color baseColor,
  ) {
    final pts = [
      _proj(x0, y0, z0, size, scale),
      _proj(x0 + dx, y0, z0, size, scale),
      _proj(x0 + dx, y0, z0 + dz, size, scale),
      _proj(x0, y0, z0 + dz, size, scale),
      _proj(x0, y0 + dy, z0, size, scale),
      _proj(x0 + dx, y0 + dy, z0, size, scale),
      _proj(x0 + dx, y0 + dy, z0 + dz, size, scale),
      _proj(x0, y0 + dy, z0 + dz, size, scale),
    ];

    final stroke = Paint()
      ..color = const Color(0xFF4A3520)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85;

    void face(List<int> idx, Color c) {
      final path = Path()..moveTo(pts[idx[0]].dx, pts[idx[0]].dy);
      for (int i = 1; i < idx.length; i++) {
        path.lineTo(pts[idx[i]].dx, pts[idx[i]].dy);
      }
      path.close();
      canvas.drawPath(path, Paint()..color = c);
      canvas.drawPath(path, stroke);
    }

    face([0, 1, 5, 4], baseColor.withOpacity(0.88));
    face([1, 2, 6, 5], baseColor.withOpacity(0.75));
    face([2, 3, 7, 6], baseColor.withOpacity(0.92));
    face([3, 0, 4, 7], baseColor.withOpacity(0.80));
    face([4, 5, 6, 7], baseColor);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final l = widget.largoIn > 0 ? widget.largoIn : 48.0;
    final w = widget.anchoIn > 0 ? widget.anchoIn : 40.0;
    final tipoLow = widget.tipoProducto.toLowerCase();
    final esHuacal = tipoLow.contains('huacal') || tipoLow.contains('caja');
    final esTacon = tipoLow.contains('tacon') || tipoLow.contains('tacón');
    final hBase = widget.altoIn > 0 ? widget.altoIn : (esHuacal ? 36.0 : 5.5);
    final hTotal = (!esHuacal && widget.accPostesEsquina)
        ? (hBase + widget.accAlturaPosteIn)
        : hBase;

    final maxDim = math.max(l, math.max(w, hTotal));
    final scale = (math.min(size.width, size.height) * 0.56) / maxDim;

    final hx = l / 2;
    final hz = w / 2;
    const madTabla = Color(0xFFD9A05B);
    const madPolin = Color(0xFFB57838);
    const madRefuerzo = Color(0xFF9E6229);

    final altBase = esHuacal ? 5.5 : hBase;
    const tGrosor = 0.75;
    final pAlt = (altBase - 2 * tGrosor).clamp(2.5, 6.0);

    final nInf = widget.tablasInf.clamp(0, 8);
    if (nInf > 0) {
      final anchoInf = (l * 0.65) / nInf;
      for (int i = 0; i < nInf; i++) {
        final px = -hx + (i * (l - anchoInf) / math.max(1, nInf - 1));
        _drawBox(
            canvas, size, scale, px, 0, -hz, anchoInf, tGrosor, w, madTabla);
      }
    }

    final nTac = widget.taconesFrontales.clamp(2, 5);
    if (esTacon) {
      final nFilas = widget.filasHaciaAtras.clamp(2, 5);
      for (int i = 0; i < nTac; i++) {
        final px = -hx + (i * (l - 4.0) / (nTac - 1));
        for (int j = 0; j < nFilas; j++) {
          final pz = -hz + (j * (w - 4.0) / (nFilas - 1));
          _drawBox(
              canvas, size, scale, px, tGrosor, pz, 4.0, pAlt, 4.0, madPolin);
        }
      }
    } else {
      for (int i = 0; i < nTac; i++) {
        final px = -hx + (i * (l - 1.75) / (nTac - 1));
        _drawBox(
            canvas, size, scale, px, tGrosor, -hz, 1.75, pAlt, w, madPolin);
      }
    }

    final nSup = widget.tablasSup.clamp(2, 14);
    final anchoSup = (l * 0.78) / nSup;
    for (int i = 0; i < nSup; i++) {
      final px = -hx + (i * (l - anchoSup) / (nSup - 1));
      _drawBox(canvas, size, scale, px, altBase - tGrosor, -hz, anchoSup,
          tGrosor, w, madTabla);
    }

    if (!esHuacal && widget.accPostesEsquina) {
      final hPoste = widget.accAlturaPosteIn.clamp(12.0, 84.0);
      const sec = 3.5;
      final esquinas = [
        [-hx, -hz],
        [hx - sec, -hz],
        [-hx, hz - sec],
        [hx - sec, hz - sec],
      ];
      for (final sq in esquinas) {
        _drawBox(canvas, size, scale, sq[0], altBase, sq[1], sec, hPoste, sec,
            madPolin);
        if (widget.accGrapas) {
          _drawBox(
              canvas,
              size,
              scale,
              sq[0] - 0.1,
              altBase + 0.5,
              sq[1] - 0.1,
              sec + 0.2,
              1.2,
              sec + 0.2,
              Colors.blueGrey.shade700);
        }
      }
      if (widget.accLarguerosSup) {
        final yTop = altBase + hPoste - 3.5;
        _drawBox(
            canvas, size, scale, -hx, yTop, -hz, l, 3.5, 1.5, madRefuerzo);
        _drawBox(canvas, size, scale, -hx, yTop, hz - 1.5, l, 3.5, 1.5,
            madRefuerzo);
        _drawBox(
            canvas, size, scale, -hx, yTop, -hz, 1.5, 3.5, w, madRefuerzo);
        _drawBox(canvas, size, scale, hx - 1.5, yTop, -hz, 1.5, 3.5, w,
            madRefuerzo);
      }
    }

    if (esHuacal) {
      final hCuerpo = (hBase - altBase).clamp(12.0, 96.0);
      final nPostes = widget.hLatPostes.clamp(2, 5);
      for (int i = 0; i < nPostes; i++) {
        final px = -hx + (i * (l - 2.0) / (nPostes - 1));
        _drawBox(canvas, size, scale, px, altBase, -hz, 2.0, hCuerpo, 2.0,
            madPolin);
        _drawBox(canvas, size, scale, px, altBase, hz - 2.0, 2.0, hCuerpo, 2.0,
            madPolin);
      }

      final nTrav = widget.hLatTravesanos.clamp(2, 8);
      for (int t = 0; t < nTrav; t++) {
        final py = altBase + (t * (hCuerpo - 3.5) / (nTrav - 1));
        _drawBox(canvas, size, scale, -hx, py, -hz, l, 3.5, 0.75, madTabla);
        _drawBox(
            canvas, size, scale, -hx, py, hz - 0.75, l, 3.5, 0.75, madTabla);
        _drawBox(canvas, size, scale, -hx, py, -hz, 0.75, 3.5, w, madTabla);
        _drawBox(
            canvas, size, scale, hx - 0.75, py, -hz, 0.75, 3.5, w, madTabla);
      }

      final nTapa = widget.hTapaTablas.clamp(2, 12);
      final aTapa = (w * 0.85) / nTapa;
      for (int k = 0; k < nTapa; k++) {
        final pz = -hz + (k * (w - aTapa) / (nTapa - 1));
        _drawBox(
            canvas, size, scale, -hx, hBase, pz, l, 0.75, aTapa, madTabla);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _Iso3DPainter oldDelegate) => true;
}

class _VistasAcotadasPainter extends CustomPainter {
  final Modelador3DTarima widget;
  _VistasAcotadasPainter({required this.widget});

  void _dibujarCota(Canvas canvas, Offset a, Offset b, String texto) {
    final p = Paint()
      ..color = const Color(0xFF1B4332)
      ..strokeWidth = 1.0;
    canvas.drawLine(a, b, p);
    final tp = TextPainter(
      text: TextSpan(
        text: texto,
        style: const TextStyle(
          color: Color(0xFF1B4332),
          fontSize: 7.5,
          fontWeight: FontWeight.bold,
          backgroundColor: Colors.white,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final mid = Offset((a.dx + b.dx) / 2 - tp.width / 2,
        (a.dy + b.dy) / 2 - tp.height / 2);
    tp.paint(canvas, mid);
  }

  void _dibujarTituloVista(Canvas canvas, Offset pos, String titulo) {
    final tp = TextPainter(
      text: TextSpan(
        text: titulo,
        style: const TextStyle(
          color: Color(0xFF374151),
          fontSize: 7.2,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, pos);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final l = widget.largoIn > 0 ? widget.largoIn : 48.0;
    final w = widget.anchoIn > 0 ? widget.anchoIn : 40.0;
    final tipoLow = widget.tipoProducto.toLowerCase();
    final esHuacal = tipoLow.contains('huacal') || tipoLow.contains('caja');
    final hBase = widget.altoIn > 0 ? widget.altoIn : (esHuacal ? 36.0 : 5.5);
    final hTot = (!esHuacal && widget.accPostesEsquina)
        ? (hBase + widget.accAlturaPosteIn)
        : hBase;

    final fillMad = Paint()..color = const Color(0xFFE9C496);
    final fillRef = Paint()..color = const Color(0xFFB57838);
    final strokeMad = Paint()
      ..color = const Color(0xFF5C4024)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    // 1. VISTA EN PLANTA (SUPERIOR)
    _dibujarTituloVista(canvas, const Offset(28, 4), 'PLANTA SUPERIOR');
    final plantaRect =
        Rect.fromLTWH(28, 24, size.width * 0.42, size.height * 0.38);
    canvas.drawRect(plantaRect, fillMad);
    canvas.drawRect(plantaRect, strokeMad);
    final nSup = widget.tablasSup.clamp(2, 10);
    for (int i = 1; i < nSup; i++) {
      final x = plantaRect.left + (plantaRect.width * i / nSup);
      canvas.drawLine(
          Offset(x, plantaRect.top), Offset(x, plantaRect.bottom), strokeMad);
    }
    _dibujarCota(
        canvas,
        Offset(plantaRect.left, plantaRect.top - 9),
        Offset(plantaRect.right, plantaRect.top - 9),
        'L: ${l.toStringAsFixed(1)}" (${(l * 2.54).toStringAsFixed(0)}cm)');
    _dibujarCota(
        canvas,
        Offset(plantaRect.left - 13, plantaRect.top),
        Offset(plantaRect.left - 13, plantaRect.bottom),
        'A: ${w.toStringAsFixed(1)}"');

    // 2. ELEVACIÓN FRONTAL
    _dibujarTituloVista(
        canvas, Offset(28, size.height * 0.51), 'ELEVACIÓN FRONTAL');
    final frontRect = Rect.fromLTWH(
        28, size.height * 0.61, size.width * 0.42, size.height * 0.28);
    if (!esHuacal && widget.accPostesEsquina) {
      final baseRect = Rect.fromLTWH(
          frontRect.left, frontRect.bottom - 12, frontRect.width, 12);
      canvas.drawRect(baseRect, fillMad);
      canvas.drawRect(baseRect, strokeMad);
      final pIzq = Rect.fromLTWH(
          frontRect.left, frontRect.top, 8, frontRect.height - 12);
      final pDer = Rect.fromLTWH(
          frontRect.right - 8, frontRect.top, 8, frontRect.height - 12);
      canvas.drawRect(pIzq, fillRef);
      canvas.drawRect(pIzq, strokeMad);
      canvas.drawRect(pDer, fillRef);
      canvas.drawRect(pDer, strokeMad);
      if (widget.accLarguerosSup) {
        final topBar =
            Rect.fromLTWH(frontRect.left, frontRect.top, frontRect.width, 7);
        canvas.drawRect(topBar, fillRef);
        canvas.drawRect(topBar, strokeMad);
      }
    } else {
      canvas.drawRect(frontRect, fillMad);
      canvas.drawRect(frontRect, strokeMad);
    }
    _dibujarCota(
        canvas,
        Offset(frontRect.right + 14, frontRect.top),
        Offset(frontRect.right + 14, frontRect.bottom),
        'H: ${hTot.toStringAsFixed(1)}"');

    // 3. VISTA LATERAL
    _dibujarTituloVista(
        canvas, Offset(size.width * 0.62, 16), 'VISTA LATERAL');
    final latRect = Rect.fromLTWH(
        size.width * 0.62, 32, size.width * 0.28, size.height * 0.54);
    canvas.drawRect(latRect, fillMad);
    canvas.drawRect(latRect, strokeMad);
    _dibujarCota(
        canvas,
        Offset(latRect.left, latRect.bottom + 10),
        Offset(latRect.right, latRect.bottom + 10),
        '${w.toStringAsFixed(1)}" (${(w * 2.54).toStringAsFixed(0)}cm)');
  }

  @override
  bool shouldRepaint(covariant _VistasAcotadasPainter oldDelegate) => true;
}

class _SubensamblePainter extends CustomPainter {
  final Modelador3DTarima widget;
  _SubensamblePainter({required this.widget});

  @override
  void paint(Canvas canvas, Size size) {
    final l = widget.largoIn > 0 ? widget.largoIn : 48.0;
    final w = widget.anchoIn > 0 ? widget.anchoIn : 40.0;
    final h = widget.altoIn > 0 ? widget.altoIn : 36.0;
    final sub = widget.subensambleActivo;

    final fillMad = Paint()..color = const Color(0xFFD9A05B);
    final fillPolin = Paint()..color = const Color(0xFF9E6229);
    final stroke = Paint()
      ..color = const Color(0xFF3E2723)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final rect = Rect.fromLTWH(45, 36, size.width - 90, size.height - 72);
    String titulo = '';
    String cotaX = '';
    String cotaY = '';

    if (sub == 'BASE_PALET') {
      titulo = 'SUBENSAMBLE 1: BASE TIPO PALET (TACONES / BARROTES)';
      cotaX = 'Largo: ${l.toStringAsFixed(1)}" (${(l * 2.54).toStringAsFixed(1)} cm)';
      cotaY = 'Ancho: ${w.toStringAsFixed(1)}"';
      canvas.drawRect(rect, fillMad);
      canvas.drawRect(rect, stroke);
      for (int i = 0; i < 3; i++) {
        for (int j = 0; j < 3; j++) {
          final bx = rect.left + 8 + i * ((rect.width - 36) / 2);
          final by = rect.top + 8 + j * ((rect.height - 36) / 2);
          final rTac = Rect.fromLTWH(bx, by, 20, 20);
          canvas.drawRect(rTac, fillPolin);
          canvas.drawRect(rTac, stroke);
        }
      }
    } else if (sub == 'ACCESORIOS') {
      final hPoste = widget.accAlturaPosteIn.clamp(12.0, 84.0);
      titulo = 'REFUERZOS CAJA CARTÓN: 4 POSTES + MARCO TECHO + GRAPAS';
      cotaX = 'Marco Techo: ${l.toStringAsFixed(1)}" × ${w.toStringAsFixed(1)}"';
      cotaY = 'Poste: ${hPoste.toStringAsFixed(1)}"';
      final pIzq = Rect.fromLTWH(rect.left + 12, rect.top + 10, 18, rect.height - 10);
      final pDer = Rect.fromLTWH(rect.right - 30, rect.top + 10, 18, rect.height - 10);
      final techo = Rect.fromLTWH(rect.left + 8, rect.top, rect.width - 16, 14);
      canvas.drawRect(pIzq, fillPolin);
      canvas.drawRect(pIzq, stroke);
      canvas.drawRect(pDer, fillPolin);
      canvas.drawRect(pDer, stroke);
      canvas.drawRect(techo, fillMad);
      canvas.drawRect(techo, stroke);
    } else if (sub == 'LATERALES') {
      titulo = 'SUBENSAMBLE 2: COSTADOS / LATERALES (×2 PIEZAS)';
      cotaX = 'Largo Lateral: ${l.toStringAsFixed(1)}" (${(l * 2.54).toStringAsFixed(1)} cm)';
      cotaY = 'Alto: ${(h - 5.5).toStringAsFixed(1)}"';
      canvas.drawRect(rect, fillMad);
      canvas.drawRect(rect, stroke);
      if (widget.hLatDiagTipo.contains('V')) {
        canvas.drawLine(rect.bottomLeft, Offset(rect.center.dx, rect.top), stroke);
        canvas.drawLine(Offset(rect.center.dx, rect.top), rect.bottomRight, stroke);
      } else if (!widget.hLatDiagTipo.contains('Sin')) {
        canvas.drawLine(rect.bottomLeft, rect.topRight, stroke);
      }
    } else if (sub == 'CABECERAS') {
      titulo = 'SUBENSAMBLE 3: FRENTES / CABECERAS (×2 PIEZAS)';
      cotaX = 'Ancho Cabecera: ${w.toStringAsFixed(1)}" (${(w * 2.54).toStringAsFixed(1)} cm)';
      cotaY = 'Alto: ${(h - 5.5).toStringAsFixed(1)}"';
      canvas.drawRect(rect, fillMad);
      canvas.drawRect(rect, stroke);
      if (!widget.hCabDiagTipo.contains('Sin')) {
        canvas.drawLine(rect.bottomLeft, rect.topRight, stroke);
      }
    } else {
      titulo = 'SUBENSAMBLE 4: TAPA SUPERIOR (×1 PIEZA)';
      cotaX = 'Largo Tapa: ${l.toStringAsFixed(1)}" (${(l * 2.54).toStringAsFixed(1)} cm)';
      cotaY = 'Ancho: ${w.toStringAsFixed(1)}"';
      canvas.drawRect(rect, fillMad);
      canvas.drawRect(rect, stroke);
      final n = widget.hTapaTablas.clamp(2, 10);
      for (int i = 1; i < n; i++) {
        final y = rect.top + (rect.height * i / n);
        canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), stroke);
      }
    }

    void texto(String t, Offset pos, {double fs = 9.5}) {
      final tp = TextPainter(
        text: TextSpan(
          text: t,
          style: TextStyle(
            color: const Color(0xFF1B4332),
            fontSize: fs,
            fontWeight: FontWeight.bold,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, pos);
    }

    texto(titulo, const Offset(12, 10), fs: 9.2);
    texto(cotaX, Offset(rect.center.dx - 55, rect.bottom + 8));
    texto(cotaY, Offset(6, rect.center.dy - 6), fs: 9.0);
  }

  @override
  bool shouldRepaint(covariant _SubensamblePainter oldDelegate) => true;
}
