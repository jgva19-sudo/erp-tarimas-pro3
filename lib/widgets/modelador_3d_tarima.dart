import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../utils/calculos_madera.dart';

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
  final bool conSaques;
  final double voladoAlaIn;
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
  final List<Map<String, dynamic>> itemsDespiece;

  const Modelador3DTarima({
    super.key,
    this.boundaryKey,
    required this.tipoProducto,
    required this.largoIn,
    required this.anchoIn,
    this.altoIn = 0,
    this.tablasSup = 7,
    this.tablasInf = 3,
    this.taconesFrontales = 3,
    this.filasHaciaAtras = 3,
    this.tablasEnlaceSup = 3,
    this.tablasEnlaceInf = 0,
    this.entrelazarSup = true,
    this.entrelazarInf = false,
    this.conSaques = false,
    this.voladoAlaIn = 0.0,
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
    this.itemsDespiece = const [],
  });

  static Map<String, double> extraerEscalaReal(Modelador3DTarima w) {
    double gSup = 0.75, aSup = 3.5, cantSup = w.tablasSup.toDouble();
    double gInf = 0.75, aInf = 3.5, cantInf = w.tablasInf.toDouble();
    double gAmSup = 0.75, aAmSup = 3.5, cantAmSup = w.tablasEnlaceSup.toDouble();
    double gAmInf = 0.75, aAmInf = 3.5, cantAmInf = w.tablasEnlaceInf.toDouble();
    double gTac = 3.5, aTac = 3.5, hTac = 4.0;
    double gBar = 1.75, aBar = 3.5;

    final reg = RegExp(r'([0-9./\s]+)"\s*x\s*([0-9./\s]+)"\s*x\s*([0-9./\s]+)"');
    for (final it in w.itemsDespiece) {
      final det = (it['detalle_corte']?.toString() ?? '').toLowerCase();
      final cant = double.tryParse(it['cantidad']?.toString() ?? '') ?? 0;
      final m = reg.firstMatch(det);
      if (m == null) continue;
      final g = CalculosMadera.parsearFraccion(m.group(1) ?? '');
      final a = CalculosMadera.parsearFraccion(m.group(2) ?? '');
      final l = CalculosMadera.parsearFraccion(m.group(3) ?? '');
      if (g <= 0 || a <= 0) continue;

      if (det.contains('cama superior') || det.contains('duela sup')) {
        gSup = g;
        aSup = a;
        if (cant > 0) cantSup = cant;
      } else if (det.contains('patín inferior') || det.contains('patin inferior')) {
        gInf = g;
        aInf = a;
        if (cant > 0) cantInf = cant;
      } else if (det.contains('amarre superior') || det.contains('enlace superior')) {
        gAmSup = g;
        aAmSup = a;
        if (cant > 0) cantAmSup = cant;
      } else if (det.contains('amarre inferior') || det.contains('enlace inferior')) {
        gAmInf = g;
        aAmInf = a;
        if (cant > 0) cantAmInf = cant;
      } else if (det.contains('tacón') || det.contains('tacon')) {
        gTac = g;
        aTac = a;
        if (l > 0) hTac = l;
      } else if (det.contains('barrote') || det.contains('larguero corrido')) {
        gBar = g;
        aBar = a;
      }
    }

    return {
      'gSup': gSup,
      'aSup': aSup,
      'cantSup': cantSup,
      'gInf': gInf,
      'aInf': aInf,
      'cantInf': cantInf,
      'gAmSup': gAmSup,
      'aAmSup': aAmSup,
      'cantAmSup': cantAmSup,
      'gAmInf': gAmInf,
      'aAmInf': aAmInf,
      'cantAmInf': cantAmInf,
      'gTac': gTac,
      'aTac': aTac,
      'hTac': hTac,
      'gBar': gBar,
      'aBar': aBar,
    };
  }

  @override
  State<Modelador3DTarima> createState() => _Modelador3DTarimaState();
}
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../utils/calculos_madera.dart';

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
  final bool conSaques;
  final double voladoAlaIn;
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
  final List<Map<String, dynamic>> itemsDespiece;

  const Modelador3DTarima({
    super.key,
    this.boundaryKey,
    required this.tipoProducto,
    required this.largoIn,
    required this.anchoIn,
    this.altoIn = 0,
    this.tablasSup = 7,
    this.tablasInf = 3,
    this.taconesFrontales = 3,
    this.filasHaciaAtras = 3,
    this.tablasEnlaceSup = 3,
    this.tablasEnlaceInf = 0,
    this.entrelazarSup = true,
    this.entrelazarInf = false,
    this.conSaques = false,
    this.voladoAlaIn = 0.0,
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
    this.itemsDespiece = const [],
  });

  static Map<String, double> extraerEscalaReal(Modelador3DTarima w) {
    double gSup = 0.75, aSup = 3.5, cantSup = w.tablasSup.toDouble();
    double gInf = 0.75, aInf = 3.5, cantInf = w.tablasInf.toDouble();
    double gAmSup = 0.75, aAmSup = 3.5, cantAmSup = w.tablasEnlaceSup.toDouble();
    double gAmInf = 0.75, aAmInf = 3.5, cantAmInf = w.tablasEnlaceInf.toDouble();
    double gTac = 3.5, aTac = 3.5, hTac = 4.0;
    double gBar = 1.75, aBar = 3.5;

    final reg = RegExp(r'([0-9./\s]+)"\s*x\s*([0-9./\s]+)"\s*x\s*([0-9./\s]+)"');
    for (final it in w.itemsDespiece) {
      final det = (it['detalle_corte']?.toString() ?? '').toLowerCase();
      final cant = double.tryParse(it['cantidad']?.toString() ?? '') ?? 0;
      final m = reg.firstMatch(det);
      if (m == null) continue;
      final g = CalculosMadera.parsearFraccion(m.group(1) ?? '');
      final a = CalculosMadera.parsearFraccion(m.group(2) ?? '');
      final l = CalculosMadera.parsearFraccion(m.group(3) ?? '');
      if (g <= 0 || a <= 0) continue;

      if (det.contains('cama superior') || det.contains('duela sup')) {
        gSup = g;
        aSup = a;
        if (cant > 0) cantSup = cant;
      } else if (det.contains('patín inferior') || det.contains('patin inferior')) {
        gInf = g;
        aInf = a;
        if (cant > 0) cantInf = cant;
      } else if (det.contains('amarre superior') || det.contains('enlace superior')) {
        gAmSup = g;
        aAmSup = a;
        if (cant > 0) cantAmSup = cant;
      } else if (det.contains('amarre inferior') || det.contains('enlace inferior')) {
        gAmInf = g;
        aAmInf = a;
        if (cant > 0) cantAmInf = cant;
      } else if (det.contains('tacón') || det.contains('tacon')) {
        gTac = g;
        aTac = a;
        if (l > 0) hTac = l;
      } else if (det.contains('barrote') || det.contains('larguero corrido')) {
        gBar = g;
        aBar = a;
      }
    }

    return {
      'gSup': gSup,
      'aSup': aSup,
      'cantSup': cantSup,
      'gInf': gInf,
      'aInf': aInf,
      'cantInf': cantInf,
      'gAmSup': gAmSup,
      'aAmSup': aAmSup,
      'cantAmSup': cantAmSup,
      'gAmInf': gAmInf,
      'aAmInf': aAmInf,
      'cantAmInf': cantAmInf,
      'gTac': gTac,
      'aTac': aTac,
      'hTac': hTac,
      'gBar': gBar,
      'aBar': aBar,
    };
  }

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
                    'PLANO TÉCNICO A ESCALA — ${widget.tipoProducto.toUpperCase()}',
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
                              'VISTA ISOMÉTRICA 3D (ESCALA)',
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
            _rotX = (_rotX + d.delta.dy * 0.012).clamp(-1.45, 1.45);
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
                    '${l.toStringAsFixed(1)}" × ${w.toStringAsFixed(1)}" × ${hTotal.toStringAsFixed(1)}"',
                    style: const TextStyle(color: Colors.white, fontSize: 10.5),
                  ),
                ),
              ),
              Positioned(
                bottom: 6,
                right: 6,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _btnVista('3D', () {
                      setState(() {
                        _rotY = 0.65;
                        _rotX = 0.42;
                      });
                    }),
                    const SizedBox(width: 4),
                    _btnVista('Arriba', () {
                      setState(() {
                        _rotY = 0.0;
                        _rotX = 1.38;
                      });
                    }),
                    const SizedBox(width: 4),
                    _btnVista('Abajo', () {
                      setState(() {
                        _rotY = 0.0;
                        _rotX = -1.38;
                      });
                    }),
                  ],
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

  Widget _btnVista(String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFF1B4332).withOpacity(0.85),
          borderRadius: BorderRadius.circular(5),
        ),
        child: Text(
          label,
          style: const TextStyle(
              color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.bold),
        ),
      ),
    );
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
      size.height * 0.55 - y2 * scale,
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
    Color baseColor, {
    bool conSelloHt = false,
  }) {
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
      ..color = const Color(0xFF5A3E24)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.72;

    void face(List<int> idx, Color c) {
      final path = Path()..moveTo(pts[idx[0]].dx, pts[idx[0]].dy);
      for (int i = 1; i < idx.length; i++) {
        path.lineTo(pts[idx[i]].dx, pts[idx[i]].dy);
      }
      path.close();
      canvas.drawPath(path, Paint()..color = c);
      canvas.drawPath(path, stroke);
    }

    final hsl = HSLColor.fromColor(baseColor);
    final cTop =
        hsl.withLightness((hsl.lightness + 0.09).clamp(0.0, 0.92)).toColor();
    final cFront =
        hsl.withLightness((hsl.lightness - 0.03).clamp(0.0, 0.90)).toColor();
    final cSide =
        hsl.withLightness((hsl.lightness - 0.14).clamp(0.0, 0.85)).toColor();

    if (rotX < 0) {
      face([4, 5, 6, 7], cSide);
      face([0, 1, 5, 4], cFront);
      face([1, 2, 6, 5], cSide);
      face([2, 3, 7, 6], cFront);
      face([3, 0, 4, 7], cSide);
      face([0, 1, 2, 3], cTop);
    } else {
      face([0, 1, 5, 4], cFront);
      face([1, 2, 6, 5], cSide);
      face([2, 3, 7, 6], cFront);
      face([3, 0, 4, 7], cSide);
      face([4, 5, 6, 7], cTop);
    }

    if (conSelloHt) {
      final pCenter = Offset(
        (pts[1].dx + pts[2].dx + pts[5].dx + pts[6].dx) / 4,
        (pts[1].dy + pts[2].dy + pts[5].dy + pts[6].dy) / 4,
      );
      final selloRect = Rect.fromCenter(center: pCenter, width: 12, height: 6);
      canvas.drawRect(
        selloRect,
        Paint()
          ..color = const Color(0xFF3E2723).withOpacity(0.75)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8,
      );
    }
  }

  void _drawBarroteConSaque(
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
    final altPuente = dy * 0.56;
    final altPata = dy - altPuente;
    final largoPata = dz * 0.22;
    final largoCentro = dz * 0.24;

    // Puente superior continuo
    _drawBox(
        canvas, size, scale, x0, y0 + altPata, z0, dx, altPuente, dz, baseColor);
    // 3 apoyos inferiores dejando 2 saques abiertos para uñas
    _drawBox(canvas, size, scale, x0, y0, z0, dx, altPata, largoPata, baseColor);
    _drawBox(canvas, size, scale, x0, y0, z0 + (dz - largoCentro) / 2, dx,
        altPata, largoCentro, baseColor);
    _drawBox(canvas, size, scale, x0, y0, z0 + dz - largoPata, dx, altPata,
        largoPata, baseColor);
  }

  void _drawClavos(
      Canvas canvas, Size size, double scale, double x, double y, double z) {
    final pt = _proj(x, y, z, size, scale);
    canvas.drawCircle(
        pt, 0.9, Paint()..color = const Color(0xFF3E2723).withOpacity(0.65));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final l = widget.largoIn > 0 ? widget.largoIn : 48.0;
    final w = widget.anchoIn > 0 ? widget.anchoIn : 40.0;
    final tipoLow = widget.tipoProducto.toLowerCase();
    final esHuacal = tipoLow.contains('huacal') || tipoLow.contains('caja');
    final esTacon = tipoLow.contains('tacon') || tipoLow.contains('tacón');
    final usaSaque = widget.conSaques || tipoLow.contains('saque');
    final ala = widget.voladoAlaIn.clamp(0.0, 4.5);

    final esc = Modelador3DTarima.extraerEscalaReal(widget);
    final gSup = esc['gSup']!;
    final aSup = esc['aSup']!.clamp(1.5, l * 0.45);
    final gInf = esc['gInf']!;
    final aInf = esc['aInf']!.clamp(1.5, l * 0.45);
    final gAmSup = esc['gAmSup']!;
    final aAmSup = esc['aAmSup']!.clamp(1.5, w * 0.45);
    final gAmInf = esc['gAmInf']!;
    final aAmInf = esc['aAmInf']!.clamp(1.5, w * 0.45);
    final gTac = esc['gTac']!.clamp(2.0, 6.0);
    final aTac = esc['aTac']!.clamp(2.0, 6.0);
    final hTac = esc['hTac']!.clamp(2.5, 6.5);
    final gBar = esc['gBar']!.clamp(1.0, 4.0);
    final aBar = esc['aBar']!.clamp(2.5, 6.0);

    final altCalculadaBase = esTacon
        ? (gInf +
            (widget.entrelazarInf ? gAmInf : 0.0) +
            hTac +
            (widget.entrelazarSup ? gAmSup : 0.0) +
            gSup)
        : (gInf + aBar + gSup);
    final altBase = esHuacal
        ? 5.5
        : (widget.altoIn > 0 ? widget.altoIn : altCalculadaBase);
    final hBase =
        esHuacal ? (widget.altoIn > 0 ? widget.altoIn : 36.0) : altBase;
    final hTotal = (!esHuacal && widget.accPostesEsquina)
        ? (hBase + widget.accAlturaPosteIn)
        : hBase;

    final maxDim = math.max(l, math.max(w, hTotal));
    final scale = (math.min(size.width, size.height) * 0.68) / maxDim;

    final hx = l / 2;
    final hz = w / 2;
    const madTabla = Color(0xFFD9A362);
    const madPolin = Color(0xFFC28644);
    const madAmarre = Color(0xFFCE9452);

    double yCursor = 0.0;

    final nInf = widget.tablasInf.clamp(0, 8);
    if (nInf > 0) {
      for (int i = 0; i < nInf; i++) {
        final px = -hx + (i * (l - aInf) / math.max(1, nInf - 1));
        _drawBox(
            canvas, size, scale, px, yCursor, -hz, aInf, gInf, w, madTabla);
      }
      yCursor += gInf;
    }

    if (esTacon && widget.entrelazarInf && nInf > 0) {
      final nEnlInf = widget.tablasEnlaceInf.clamp(2, 6);
      for (int j = 0; j < nEnlInf; j++) {
        final pz = -hz + (j * (w - aAmInf) / math.max(1, nEnlInf - 1));
        _drawBox(canvas, size, scale, -hx, yCursor, pz, l, gAmInf, aAmInf,
            madAmarre);
      }
      yCursor += gAmInf;
    }

    final nTac = widget.taconesFrontales.clamp(2, 5);
    final hBloque = esTacon ? hTac : aBar;
    if (esTacon) {
      final nFilas = widget.filasHaciaAtras.clamp(2, 5);
      for (int i = 0; i < nTac; i++) {
        final px = -hx + ala + (i * (l - 2 * ala - gTac) / math.max(1, nTac - 1));
        for (int j = 0; j < nFilas; j++) {
          final pz = -hz + (j * (w - aTac) / math.max(1, nFilas - 1));
          final esEsquinaFrente = (i == nTac - 1 && j == nFilas - 1);
          _drawBox(
            canvas,
            size,
            scale,
            px,
            yCursor,
            pz,
            gTac,
            hBloque,
            aTac,
            madPolin,
            conSelloHt: esEsquinaFrente,
          );
        }
      }
    } else {
      for (int i = 0; i < nTac; i++) {
        final px = -hx + ala + (i * (l - 2 * ala - gBar) / math.max(1, nTac - 1));
        if (usaSaque) {
          _drawBarroteConSaque(
              canvas, size, scale, px, yCursor, -hz, gBar, hBloque, w, madPolin);
        } else {
          _drawBox(canvas, size, scale, px, yCursor, -hz, gBar, hBloque, w,
              madPolin);
        }
      }
    }
    yCursor += hBloque;

    if (esTacon && widget.entrelazarSup) {
      final nEnlSup = widget.tablasEnlaceSup.clamp(2, 6);
      for (int j = 0; j < nEnlSup; j++) {
        final pz = -hz + (j * (w - aAmSup) / math.max(1, nEnlSup - 1));
        _drawBox(canvas, size, scale, -hx, yCursor, pz, l, gAmSup, aAmSup,
            madAmarre);
      }
      yCursor += gAmSup;
    }

    final nSup = widget.tablasSup.clamp(2, 16);
    for (int i = 0; i < nSup; i++) {
      final px = -hx + (i * (l - aSup) / math.max(1, nSup - 1));
      _drawBox(canvas, size, scale, px, yCursor, -hz, aSup, gSup, w, madTabla);

      for (int j = 0; j < 3; j++) {
        final pzClavo = -hz + (aTac * 0.5) + j * ((w - aTac) / 2);
        _drawClavos(canvas, size, scale, px + aSup * 0.3, yCursor + gSup,
            pzClavo - 0.6);
        _drawClavos(canvas, size, scale, px + aSup * 0.7, yCursor + gSup,
            pzClavo + 0.6);
      }
    }
    yCursor += gSup;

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
        _drawBox(canvas, size, scale, sq[0], yCursor, sq[1], sec, hPoste, sec,
            madPolin);
        if (widget.accGrapas) {
          _drawBox(
            canvas,
            size,
            scale,
            sq[0] - 0.1,
            yCursor + 0.5,
            sq[1] - 0.1,
            sec + 0.2,
            1.2,
            sec + 0.2,
            Colors.blueGrey.shade700,
          );
        }
      }
      if (widget.accLarguerosSup) {
        final yTop = yCursor + hPoste - 3.5;
        _drawBox(
            canvas, size, scale, -hx, yTop, -hz, l, 3.5, 1.5, madAmarre);
        _drawBox(canvas, size, scale, -hx, yTop, hz - 1.5, l, 3.5, 1.5,
            madAmarre);
        _drawBox(
            canvas, size, scale, -hx, yTop, -hz, 1.5, 3.5, w, madAmarre);
        _drawBox(canvas, size, scale, hx - 1.5, yTop, -hz, 1.5, 3.5, w,
            madAmarre);
      }
    }

    if (esHuacal) {
      final hCuerpo = (hBase - yCursor).clamp(12.0, 96.0);
      final nPostes = widget.hLatPostes.clamp(2, 5);
      for (int i = 0; i < nPostes; i++) {
        final px = -hx + (i * (l - 2.0) / math.max(1, nPostes - 1));
        _drawBox(canvas, size, scale, px, yCursor, -hz, 2.0, hCuerpo, 2.0,
            madPolin);
        _drawBox(canvas, size, scale, px, yCursor, hz - 2.0, 2.0, hCuerpo, 2.0,
            madPolin);
      }
      final nTrav = widget.hLatTravesanos.clamp(2, 8);
      for (int t = 0; t < nTrav; t++) {
        final py = yCursor + (t * (hCuerpo - 3.5) / math.max(1, nTrav - 1));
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
        final pz = -hz + (k * (w - aTapa) / math.max(1, nTapa - 1));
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

  void _dibujarCotaCad(
    Canvas canvas,
    Offset a,
    Offset b,
    String texto, {
    bool vertical = false,
  }) {
    final pLinea = Paint()
      ..color = const Color(0xFF1B4332)
      ..strokeWidth = 0.9;
    final pTope = Paint()
      ..color = const Color(0xFF1B4332)
      ..strokeWidth = 1.4;

    canvas.drawLine(a, b, pLinea);
    if (vertical) {
      canvas.drawLine(Offset(a.dx - 3, a.dy), Offset(a.dx + 3, a.dy), pTope);
      canvas.drawLine(Offset(b.dx - 3, b.dy), Offset(b.dx + 3, b.dy), pTope);
    } else {
      canvas.drawLine(Offset(a.dx, a.dy - 3), Offset(a.dx, a.dy + 3), pTope);
      canvas.drawLine(Offset(b.dx, b.dy - 3), Offset(b.dx, b.dy + 3), pTope);
    }

    final tp = TextPainter(
      text: TextSpan(
        text: ' $texto ',
        style: const TextStyle(
          color: Color(0xFF1B4332),
          fontSize: 7.2,
          fontWeight: FontWeight.bold,
          backgroundColor: Colors.white,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final mid = Offset(
      (a.dx + b.dx) / 2 - tp.width / 2,
      (a.dy + b.dy) / 2 - tp.height / 2,
    );
    tp.paint(canvas, mid);
  }

  void _dibujarLineaPunteada(Canvas canvas, Offset a, Offset b, Paint p) {
    const dash = 3.0;
    const gap = 2.5;
    final dist = (b - a).distance;
    if (dist <= 0) return;
    final dx = (b.dx - a.dx) / dist;
    final dy = (b.dy - a.dy) / dist;
    double d = 0;
    while (d < dist) {
      final seg = math.min(dash, dist - d);
      canvas.drawLine(
        Offset(a.dx + dx * d, a.dy + dy * d),
        Offset(a.dx + dx * (d + seg), a.dy + dy * (d + seg)),
        p,
      );
      d += dash + gap;
    }
  }

  void _dibujarTituloVista(Canvas canvas, Offset pos, String titulo) {
    final tp = TextPainter(
      text: TextSpan(
        text: titulo,
        style: const TextStyle(
          color: Color(0xFF1F2937),
          fontSize: 7.5,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.3,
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
    final esTacon = tipoLow.contains('tacon') || tipoLow.contains('tacón');
    final usaSaque = widget.conSaques || tipoLow.contains('saque');
    final ala = widget.voladoAlaIn.clamp(0.0, 4.5);

    final esc = Modelador3DTarima.extraerEscalaReal(widget);
    final gSup = esc['gSup']!;
    final aSup = esc['aSup']!.clamp(1.5, l * 0.45);
    final gInf = esc['gInf']!;
    final gAmSup = esc['gAmSup']!;
    final gAmInf = esc['gAmInf']!;
    final gTac = esc['gTac']!.clamp(2.0, 6.0);
    final aTac = esc['aTac']!.clamp(2.0, 6.0);
    final gBar = esc['gBar']!.clamp(1.0, 4.0);

    final hBase = widget.altoIn > 0 ? widget.altoIn : (esHuacal ? 36.0 : 5.5);
    final hTot = (!esHuacal && widget.accPostesEsquina)
        ? (hBase + widget.accAlturaPosteIn)
        : hBase;

    final fillTabla = Paint()..color = const Color(0xFFE9C496);
    final fillPolin = Paint()..color = const Color(0xFFB57838);
    final fillAmarre = Paint()..color = const Color(0xFFC98E4B);
    final strokeMad = Paint()
      ..color = const Color(0xFF4A3520)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;
    final strokeOculto = Paint()
      ..color = const Color(0xFF6B7280)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7;

    _dibujarTituloVista(canvas, const Offset(34, 4), '1. PLANTA SUPERIOR');
    final plantaRect =
        Rect.fromLTWH(34, 29, size.width * 0.43, size.height * 0.36);
    final escXPlanta = plantaRect.width / l;
    canvas.drawRect(plantaRect, strokeOculto);

    final nSup = widget.tablasSup.clamp(2, 16);
    final tablaPx = (aSup * escXPlanta).clamp(3.0, plantaRect.width / nSup);
    final espacioLibrePx =
        (plantaRect.width - (tablaPx * nSup)) / math.max(1, nSup - 1);
    for (int i = 0; i < nSup; i++) {
      final rx = plantaRect.left + i * (tablaPx + espacioLibrePx);
      final rDuela =
          Rect.fromLTWH(rx, plantaRect.top, tablaPx, plantaRect.height);
      canvas.drawRect(rDuela, fillTabla);
      canvas.drawRect(rDuela, strokeMad);
    }

    final nTac = widget.taconesFrontales.clamp(2, 5);
    final tacPxPlanta =
        ((esTacon ? gTac : gBar) * escXPlanta).clamp(4.0, 14.0);
    final alaPx = ala * escXPlanta;
    for (int i = 0; i < nTac; i++) {
      final tx = plantaRect.left +
          alaPx +
          i *
              ((plantaRect.width - 2 * alaPx - tacPxPlanta) /
                  math.max(1, nTac - 1));
      _dibujarLineaPunteada(canvas, Offset(tx, plantaRect.top),
          Offset(tx, plantaRect.bottom), strokeOculto);
      _dibujarLineaPunteada(
          canvas,
          Offset(tx + tacPxPlanta, plantaRect.top),
          Offset(tx + tacPxPlanta, plantaRect.bottom),
          strokeOculto);
    }

    _dibujarCotaCad(
      canvas,
      Offset(plantaRect.left, plantaRect.top - 9),
      Offset(plantaRect.right, plantaRect.top - 9),
      'L: ${l.toStringAsFixed(1)}" (${(l * 2.54).toStringAsFixed(0)} cm)',
    );
    _dibujarCotaCad(
      canvas,
      Offset(plantaRect.left - 15, plantaRect.top),
      Offset(plantaRect.left - 15, plantaRect.bottom),
      'A: ${w.toStringAsFixed(1)}"',
      vertical: true,
    );
    _dibujarTituloVista(
        canvas, Offset(34, size.height * 0.50), '2. ELEVACIÓN FRONTAL');
    final frontRect = Rect.fromLTWH(
        34, size.height * 0.61, size.width * 0.43, size.height * 0.28);

    void dibujarBaseTarimaFrontal(Rect rBase) {
      final escY = rBase.height / hBase;
      final tSupH = (gSup * escY).clamp(2.5, 6.0);
      final tInfH = (gInf * escY).clamp(2.5, 6.0);
      final tAmSupH = (gAmSup * escY).clamp(2.0, 5.0);
      final tAmInfH = (gAmInf * escY).clamp(2.0, 5.0);

      final rSup = Rect.fromLTWH(rBase.left, rBase.top, rBase.width, tSupH);
      canvas.drawRect(rSup, fillTabla);
      canvas.drawRect(rSup, strokeMad);

      double yTop = rBase.top + tSupH;
      if (esTacon && widget.entrelazarSup) {
        final rAmS = Rect.fromLTWH(rBase.left, yTop, rBase.width, tAmSupH);
        canvas.drawRect(rAmS, fillAmarre);
        canvas.drawRect(rAmS, strokeMad);
        yTop += tAmSupH;
      }

      double yBot = rBase.bottom;
      if (widget.tablasInf > 0) {
        yBot -= tInfH;
        final rInf = Rect.fromLTWH(rBase.left, yBot, rBase.width, tInfH);
        canvas.drawRect(rInf, fillTabla);
        canvas.drawRect(rInf, strokeMad);
        if (esTacon && widget.entrelazarInf) {
          yBot -= tAmInfH;
          final rAmI = Rect.fromLTWH(rBase.left, yBot, rBase.width, tAmInfH);
          canvas.drawRect(rAmI, fillAmarre);
          canvas.drawRect(rAmI, strokeMad);
        }
      }

      final alaFrontPx = ala * (rBase.width / l);
      final tacW =
          ((esTacon ? gTac : gBar) * (rBase.width / l)).clamp(5.0, 14.0);
      final tacH = (yBot - yTop).clamp(6.0, 32.0);
      for (int i = 0; i < nTac; i++) {
        final tx = rBase.left +
            alaFrontPx +
            i *
                ((rBase.width - 2 * alaFrontPx - tacW) /
                    math.max(1, nTac - 1));
        final rTac = Rect.fromLTWH(tx, yTop, tacW, tacH);
        canvas.drawRect(rTac, fillPolin);
        canvas.drawRect(rTac, strokeMad);
      }
    }

    if (!esHuacal && widget.accPostesEsquina) {
      final baseH = (frontRect.height * 0.34).clamp(14.0, 22.0);
      dibujarBaseTarimaFrontal(Rect.fromLTWH(
          frontRect.left, frontRect.bottom - baseH, frontRect.width, baseH));
      final pIzq = Rect.fromLTWH(
          frontRect.left, frontRect.top, 7, frontRect.height - baseH);
      final pDer = Rect.fromLTWH(
          frontRect.right - 7, frontRect.top, 7, frontRect.height - baseH);
      canvas.drawRect(pIzq, fillPolin);
      canvas.drawRect(pIzq, strokeMad);
      canvas.drawRect(pDer, fillPolin);
      canvas.drawRect(pDer, strokeMad);
      if (widget.accLarguerosSup) {
        final topBar =
            Rect.fromLTWH(frontRect.left, frontRect.top, frontRect.width, 6);
        canvas.drawRect(topBar, fillAmarre);
        canvas.drawRect(topBar, strokeMad);
      }
    } else if (!esHuacal) {
      dibujarBaseTarimaFrontal(frontRect);
    } else {
      final baseH = (frontRect.height * 0.24).clamp(11.0, 16.0);
      dibujarBaseTarimaFrontal(Rect.fromLTWH(
          frontRect.left, frontRect.bottom - baseH, frontRect.width, baseH));
      canvas.drawRect(
          Rect.fromLTWH(frontRect.left, frontRect.top, frontRect.width,
              frontRect.height - baseH),
          strokeMad);
    }

    _dibujarCotaCad(
      canvas,
      Offset(frontRect.right + 16, frontRect.top),
      Offset(frontRect.right + 16, frontRect.bottom),
      'H: ${hTot.toStringAsFixed(1)}"',
      vertical: true,
    );

    _dibujarTituloVista(
        canvas, Offset(size.width * 0.61, 14), '3. VISTA LATERAL');
    final latRect = Rect.fromLTWH(
        size.width * 0.61, 30, size.width * 0.30, size.height * 0.56);

    if (!esHuacal) {
      final profRect = Rect.fromLTWH(
          latRect.left, latRect.center.dy - 18, latRect.width, 36);
      final escYLat = profRect.height / hBase;
      final tSupH = (gSup * escYLat).clamp(3.0, 6.0);
      final tInfH = (gInf * escYLat).clamp(3.0, 6.0);

      final rSupLat =
          Rect.fromLTWH(profRect.left, profRect.top, profRect.width, tSupH);
      canvas.drawRect(rSupLat, fillTabla);
      canvas.drawRect(rSupLat, strokeMad);

      final yTacT = profRect.top + tSupH;
      final tacH =
          profRect.height - tSupH - (widget.tablasInf > 0 ? tInfH : 0);
      if (esTacon) {
        final nFilas = widget.filasHaciaAtras.clamp(2, 5);
        final tacW = (aTac * (profRect.width / w)).clamp(5.0, 14.0);
        for (int j = 0; j < nFilas; j++) {
          final tx = profRect.left +
              j * ((profRect.width - tacW) / math.max(1, nFilas - 1));
          final rTac = Rect.fromLTWH(tx, yTacT, tacW, tacH);
          canvas.drawRect(rTac, fillPolin);
          canvas.drawRect(rTac, strokeMad);
        }
      } else if (usaSaque) {
        final puenteH = tacH * 0.54;
        final pataH = tacH - puenteH;
        final pataW = profRect.width * 0.22;
        final centroW = profRect.width * 0.24;
        canvas.drawRect(
            Rect.fromLTWH(profRect.left, yTacT, profRect.width, puenteH),
            fillPolin);
        canvas.drawRect(
            Rect.fromLTWH(profRect.left, yTacT, profRect.width, puenteH),
            strokeMad);
        for (final pxPata in [
          profRect.left,
          profRect.left + (profRect.width - centroW) / 2,
          profRect.right - pataW
        ]) {
          final wActual =
              pxPata == profRect.left + (profRect.width - centroW) / 2
                  ? centroW
                  : pataW;
          final rPata =
              Rect.fromLTWH(pxPata, yTacT + puenteH, wActual, pataH);
          canvas.drawRect(rPata, fillPolin);
          canvas.drawRect(rPata, strokeMad);
        }
      } else {
        final rBar =
            Rect.fromLTWH(profRect.left, yTacT, profRect.width, tacH);
        canvas.drawRect(rBar, fillPolin);
        canvas.drawRect(rBar, strokeMad);
      }

      if (widget.tablasInf > 0) {
        final rPat = Rect.fromLTWH(
            profRect.left, profRect.bottom - tInfH, profRect.width, tInfH);
        canvas.drawRect(rPat, fillTabla);
        canvas.drawRect(rPat, strokeMad);
      }

      _dibujarCotaCad(
        canvas,
        Offset(profRect.left, profRect.bottom + 14),
        Offset(profRect.right, profRect.bottom + 14),
        'A: ${w.toStringAsFixed(1)}" (${(w * 2.54).toStringAsFixed(0)} cm)',
      );
    } else {
      canvas.drawRect(latRect, fillTabla);
      canvas.drawRect(latRect, strokeMad);
      _dibujarCotaCad(
        canvas,
        Offset(latRect.left, latRect.bottom + 12),
        Offset(latRect.right, latRect.bottom + 12),
        'A: ${w.toStringAsFixed(1)}" (${(w * 2.54).toStringAsFixed(0)} cm)',
      );
    }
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
      titulo = 'SUBENSAMBLE 1: BASE TIPO PALET (TACONES Y AMARRES)';
      cotaX =
          'Largo: ${l.toStringAsFixed(1)}" (${(l * 2.54).toStringAsFixed(1)} cm)';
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
      cotaX =
          'Marco Techo: ${l.toStringAsFixed(1)}" × ${w.toStringAsFixed(1)}"';
      cotaY = 'Poste: ${hPoste.toStringAsFixed(1)}"';
      final pIzq =
          Rect.fromLTWH(rect.left + 12, rect.top + 10, 18, rect.height - 10);
      final pDer =
          Rect.fromLTWH(rect.right - 30, rect.top + 10, 18, rect.height - 10);
      final techo =
          Rect.fromLTWH(rect.left + 8, rect.top, rect.width - 16, 14);
      canvas.drawRect(pIzq, fillPolin);
      canvas.drawRect(pIzq, stroke);
      canvas.drawRect(pDer, fillPolin);
      canvas.drawRect(pDer, stroke);
      canvas.drawRect(techo, fillMad);
      canvas.drawRect(techo, stroke);
    } else if (sub == 'LATERALES') {
      titulo = 'SUBENSAMBLE 2: COSTADOS / LATERALES (×2 PIEZAS)';
      cotaX =
          'Largo Lateral: ${l.toStringAsFixed(1)}" (${(l * 2.54).toStringAsFixed(1)} cm)';
      cotaY = 'Alto: ${(h - 5.5).toStringAsFixed(1)}"';
      canvas.drawRect(rect, fillMad);
      canvas.drawRect(rect, stroke);
      if (widget.hLatDiagTipo.contains('V')) {
        canvas.drawLine(
            rect.bottomLeft, Offset(rect.center.dx, rect.top), stroke);
        canvas.drawLine(
            Offset(rect.center.dx, rect.top), rect.bottomRight, stroke);
      } else if (!widget.hLatDiagTipo.contains('Sin')) {
        canvas.drawLine(rect.bottomLeft, rect.topRight, stroke);
      }
    } else if (sub == 'CABECERAS') {
      titulo = 'SUBENSAMBLE 3: FRENTES / CABECERAS (×2 PIEZAS)';
      cotaX =
'Ancho Cabecera: ${w.toStringAsFixed(1)}" (${(w * 2.54).toStringAsFixed(1)} cm)';
cotaY = 'Alto: ${(h - 5.5).toStringAsFixed(1)}"';
canvas.drawRect(rect, fillMad);
canvas.drawRect(rect, stroke);
if (!widget.hCabDiagTipo.contains('Sin')) {
canvas.drawLine(rect.bottomLeft, rect.topRight, stroke);
}
} else {
titulo = 'SUBENSAMBLE 4: TAPA SUPERIOR (×1 PIEZA)';
cotaX =
'Largo Tapa: ${l.toStringAsFixed(1)}" (${(l * 2.54).toStringAsFixed(1)} cm)';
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
