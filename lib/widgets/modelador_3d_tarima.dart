import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../utils/calculos_madera.dart';

class Modelador3DTarima extends StatefulWidget {
  final GlobalKey? boundaryKey;
  final String tipoProducto;
  final double largoIn;
  final double anchoIn;
  final double altoIn;

  // Cama Superior (Tarima)
  final int tablasSup;
  final bool supAlLargo;
  final double gSupIn;
  final double aSupIn;
  final bool conTablasPunta;
  final double aSupPuntaIn;

  // Cama Inferior / Patines (Tarima)
  final int tablasInf;
  final bool infAlLargo;
  final double gInfIn;
  final double aInfIn;

  // Tacones o Barrotes (Tarima)
  final int taconesLargo;
  final int taconesAncho;
  final bool barroteAlLargo;
  final double gTacIn;
  final double aTacIn;
  final double hTacIn;
  final bool dosTiposTacon;
  final double gTac2In;
  final double aTac2In;
  final double hTac2In;


  // Amarres / Entrelazado de Tacones (Tarima)
  final int tablasEnlaceSup;
  final int tablasEnlaceInf;
  final bool enlaceAlLargo;
  final double gAmarreIn;
  final double aAmarreIn;

  // Extras de Tarima
  final bool conSaques;
  final double voladoAlaIn;
  final bool conDiagonales;
  final bool accPostesEsquina;
  final double accAlturaPosteIn;
  final bool accLarguerosSup;
  final bool accGrapas;

   // Ingeniería Independiente de Huacal / Caja de Madera
  final bool hMedidaInterior;
  final String hTipoBase;
  final int hBasePolines;
  final int hBaseTablas;
  final bool hBasePatinesInf;
  final int hLatPostes;
  final int hLatTravesanos;
  final String hLatDiagTipo;
  final String hLatDiagClaro;
  final int hCabPostes;
  final int hCabTravesanos;
  final String hCabDiagTipo;
  final int hTapaTablas;
  final int hTapaBarrotes;
  final bool hTapaBarAlLargo;
  final bool hConTapa;

  final String subensambleActivo;
  final bool modoLaminaPdf;
  final List<Map<String, dynamic>> itemsDespiece;

  const Modelador3DTarima({
    super.key,
    this.boundaryKey,
    required this.tipoProducto,
    required this.largoIn,
    required this.anchoIn,
    this.altoIn = 0,
    this.tablasSup = 7,
    this.supAlLargo = false,
    this.gSupIn = 0.75,
    this.aSupIn = 3.5,
    this.conTablasPunta = false,
    this.aSupPuntaIn = 5.5,
    this.tablasInf = 3,
    this.infAlLargo = false,
    this.gInfIn = 0.75,
    this.aInfIn = 3.5,
    this.taconesLargo = 3,
    this.taconesAncho = 3,
    this.barroteAlLargo = true,
    this.gTacIn = 3.5,
    this.aTacIn = 3.5,
    this.hTacIn = 4.0,
    this.dosTiposTacon = false,
    this.gTac2In = 4.0,
    this.aTac2In = 5.5,
    this.hTac2In = 4.0,
    this.tablasEnlaceSup = 3,
    this.tablasEnlaceInf = 0,
    this.enlaceAlLargo = true,
    this.gAmarreIn = 0.75,
    this.aAmarreIn = 3.5,
    this.conSaques = false,
    this.voladoAlaIn = 0.0,
    this.conDiagonales = true,
    this.accPostesEsquina = false,
    this.accAlturaPosteIn = 30.0,
    this.accLarguerosSup = false,
    this.accGrapas = false,
      this.hMedidaInterior = false,
    this.hTipoBase = 'BARROTE',
    this.hBasePolines = 3,
    this.hBaseTablas = 6,
    this.hBasePatinesInf = false,
    this.hLatPostes = 3,
    this.hLatTravesanos = 3,
    this.hLatDiagTipo = 'En V (2 por lado)',
    this.hLatDiagClaro = 'Todos los claros',
    this.hCabPostes = 2,
    this.hCabTravesanos = 3,
    this.hCabDiagTipo = '1 Diagonal (/)',
    this.hTapaTablas = 5,
    this.hTapaBarrotes = 2,
    this.hTapaBarAlLargo = false,
    this.hConTapa = true,
    this.subensambleActivo = 'TODO',
    this.modoLaminaPdf = false,
    this.itemsDespiece = const [],
  });
  static Map<String, double> extraerEscalaReal(Modelador3DTarima w) {
    double gSup = w.gSupIn, aSup = w.aSupIn, cantSup = w.tablasSup.toDouble();
    double aSupPunta = w.aSupPuntaIn;
    double gInf = w.gInfIn, aInf = w.aInfIn, cantInf = w.tablasInf.toDouble();
    double gAmSup = w.gAmarreIn,
        aAmSup = w.aAmarreIn,
        cantAmSup = w.tablasEnlaceSup.toDouble();
    double gAmInf = w.gAmarreIn,
        aAmInf = w.aAmarreIn,
        cantAmInf = w.tablasEnlaceInf.toDouble();
    double gTac = w.gTacIn, aTac = w.aTacIn, hTac = w.hTacIn;
    double gTac2 = w.gTac2In, aTac2 = w.aTac2In;
    double gBar = 1.75, aBar = 3.5;

    final reg =
        RegExp(r'([0-9./\s]+)"\s*x\s*([0-9./\s]+)"\s*x\s*([0-9./\s]+)"');
    for (final it in w.itemsDespiece) {
      final det = (it['detalle_corte']?.toString() ?? '').toLowerCase();
      final cant = double.tryParse(it['cantidad']?.toString() ?? '') ?? 0;
      final m = reg.firstMatch(det);
      if (m == null) continue;
      final g = CalculosMadera.parsearFraccion(m.group(1) ?? '');
      final a = CalculosMadera.parsearFraccion(m.group(2) ?? '');
      final l = CalculosMadera.parsearFraccion(m.group(3) ?? '');
      if (g <= 0 || a <= 0) continue;

      if (det.contains('tabla punta')) {
        aSupPunta = a;
      } else if (det.contains('cama superior') || det.contains('duela sup')) {
        gSup = g;
        aSup = a;
        if (cant > 0 && !w.conTablasPunta) cantSup = cant;
      } else if (det.contains('patín inferior') ||
          det.contains('patin inferior')) {
        gInf = g;
        aInf = a;
        if (cant > 0) cantInf = cant;
      } else if (det.contains('amarre superior') ||
          det.contains('enlace superior')) {
        gAmSup = g;
        aAmSup = a;
        if (cant > 0) cantAmSup = cant;
      } else if (det.contains('amarre inferior') ||
          det.contains('enlace inferior')) {
        gAmInf = g;
        aAmInf = a;
        if (cant > 0) cantAmInf = cant;
      } else if (det.contains('tacón esquinero') ||
          det.contains('tacon esquinero')) {
        gTac2 = g;
        aTac2 = a;
        if (l > 0) hTac = l;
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
      'aSupPunta': aSupPunta,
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
      'gTac2': gTac2,
      'aTac2': aTac2,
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
    final tipoLow = widget.tipoProducto.toLowerCase();
    final esHuacal = tipoLow.contains('huacal') || tipoLow.contains('caja');
    final extraExt = (esHuacal && widget.hMedidaInterior) ? 3.5 : 0.0;
    final extraAlt = (esHuacal && widget.hMedidaInterior) ? 5.0 : 0.0;

    final l = (widget.largoIn > 0 ? widget.largoIn : 48.0) + extraExt;
    final w = (widget.anchoIn > 0 ? widget.anchoIn : 40.0) + extraExt;
    final hBase =
        (widget.altoIn > 0 ? widget.altoIn : (esHuacal ? 36.0 : 5.5)) + extraAlt;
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
                    '${l.toStringAsFixed(1)}" × ${w.toStringAsFixed(1)}" × ${hTotal.toStringAsFixed(1)}"${(esHuacal && widget.hMedidaInterior) ? ' (Ext)' : ''}',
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
    bool alLargo,
    Color baseColor,
  ) {
    final altPuente = dy * 0.56;
    final altPata = dy - altPuente;

    if (alLargo) {
      final largoPata = dx * 0.22;
      final largoCentro = dx * 0.24;
      _drawBox(
          canvas, size, scale, x0, y0 + altPata, z0, dx, altPuente, dz, baseColor);
      _drawBox(canvas, size, scale, x0, y0, z0, largoPata, altPata, dz, baseColor);
      _drawBox(canvas, size, scale, x0 + (dx - largoCentro) / 2, y0, z0,
          largoCentro, altPata, dz, baseColor);
      _drawBox(canvas, size, scale, x0 + dx - largoPata, y0, z0, largoPata,
          altPata, dz, baseColor);
    } else {
      final largoPata = dz * 0.22;
      final largoCentro = dz * 0.24;
      _drawBox(
          canvas, size, scale, x0, y0 + altPata, z0, dx, altPuente, dz, baseColor);
      _drawBox(canvas, size, scale, x0, y0, z0, dx, altPata, largoPata, baseColor);
      _drawBox(canvas, size, scale, x0, y0, z0 + (dz - largoCentro) / 2, dx,
          altPata, largoCentro, baseColor);
      _drawBox(canvas, size, scale, x0, y0, z0 + dz - largoPata, dx, altPata,
          largoPata, baseColor);
    }
  }

  void _dibujarCapaTablas(
    Canvas canvas,
    Size size,
    double scale,
    double l,
    double w,
    double y0,
    double grosor,
    double anchoTabla,
    int cantidad,
    bool alLargo,
    Color colorTabla, {
    bool conTablasPunta = false,
    double anchoPunta = 5.5,
  }) {
    if (cantidad <= 0) return;
    final hx = l / 2;
    final hz = w / 2;
    final n = cantidad.clamp(1, 20);

    if (alLargo) {
      final aBase = anchoTabla.clamp(1.5, w * 0.45);
      final aPunta =
          (conTablasPunta ? anchoPunta : aBase).clamp(1.5, w * 0.45);
      final List<double> anchos = List.generate(
          n, (idx) => (idx == 0 || idx == n - 1) ? aPunta : aBase);
      final sumaAnchos = anchos.fold<double>(0, (s, v) => s + v);
      final espacio = n > 1 ? ((w - sumaAnchos) / (n - 1)).clamp(0.0, w) : 0.0;
      double zPos = -hz;
      for (int i = 0; i < n; i++) {
        _drawBox(canvas, size, scale, -hx, y0, zPos, l, grosor, anchos[i],
            colorTabla);
        zPos += anchos[i] + espacio;
      }
    } else {
      final aBase = anchoTabla.clamp(1.5, l * 0.45);
      final aPunta =
          (conTablasPunta ? anchoPunta : aBase).clamp(1.5, l * 0.45);
      final List<double> anchos = List.generate(
          n, (idx) => (idx == 0 || idx == n - 1) ? aPunta : aBase);
      final sumaAnchos = anchos.fold<double>(0, (s, v) => s + v);
      final espacio = n > 1 ? ((l - sumaAnchos) / (n - 1)).clamp(0.0, l) : 0.0;
      double xPos = -hx;
      for (int i = 0; i < n; i++) {
        _drawBox(canvas, size, scale, xPos, y0, -hz, anchos[i], grosor, w,
            colorTabla);
        xPos += anchos[i] + espacio;
      }
    }
  }
  void _drawDiagonal3D(
    Canvas canvas,
    Size size,
    double scale,
    Offset pA,
    Offset pB,
    double grosor,
    Color color,
  ) {
    final p = Paint()
      ..color = color
      ..strokeWidth = (grosor * scale).clamp(2.5, 7.0)
      ..strokeCap = StrokeCap.butt;
    final borde = Paint()
      ..color = const Color(0xFF4A3520)
      ..strokeWidth = (grosor * scale).clamp(2.5, 7.0) + 1.4
      ..strokeCap = StrokeCap.butt;
    canvas.drawLine(pA, pB, borde);
    canvas.drawLine(pA, pB, p);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final tipoLow = widget.tipoProducto.toLowerCase();
    final esHuacal = tipoLow.contains('huacal');
    final esCaja = tipoLow.contains('caja');
    final esHuacalOCaja = esHuacal || esCaja;
    final esTacon = tipoLow.contains('tacon') || tipoLow.contains('tacón');
    final usaSaque = widget.conSaques || tipoLow.contains('saque');
    final ala = widget.voladoAlaIn.clamp(0.0, 4.5);

    final extraExt = (esHuacalOCaja && widget.hMedidaInterior) ? 3.5 : 0.0;
    final extraAlt = (esHuacalOCaja && widget.hMedidaInterior) ? 5.0 : 0.0;

    final l = (widget.largoIn > 0 ? widget.largoIn : 48.0) + extraExt;
    final w = (widget.anchoIn > 0 ? widget.anchoIn : 40.0) + extraExt;

    final esc = Modelador3DTarima.extraerEscalaReal(widget);
    final gSup = esc['gSup']!;
    final aSup = esc['aSup']!;
    final aSupPunta = esc['aSupPunta']!;
    final gInf = esc['gInf']!;
    final aInf = esc['aInf']!;
    final gAmSup = esc['gAmSup']!;
    final aAmSup = esc['aAmSup']!;
    final gAmInf = esc['gAmInf']!;
    final aAmInf = esc['aAmInf']!;
    final gTac = esc['gTac']!.clamp(2.0, 6.0);
    final aTac = esc['aTac']!.clamp(2.0, 6.0);
    final hTac = esc['hTac']!.clamp(2.5, 6.5);
    final gTac2 = esc['gTac2']!.clamp(2.0, 8.0);
    final aTac2 = esc['aTac2']!.clamp(2.0, 8.0);
    final gBar = esc['gBar']!.clamp(1.0, 4.0);
    final aBar = esc['aBar']!.clamp(2.5, 6.0);

    final nInf = (widget.itemsDespiece.isNotEmpty
            ? esc['cantInf']!.round()
            : widget.tablasInf)
        .clamp(0, 8);
    final nEnlInf = (widget.itemsDespiece.isNotEmpty
            ? esc['cantAmInf']!.round()
            : widget.tablasEnlaceInf)
        .clamp(0, 6);
    final nEnlSup = (widget.itemsDespiece.isNotEmpty
            ? esc['cantAmSup']!.round()
            : widget.tablasEnlaceSup)
        .clamp(0, 6);
    final nSup = (widget.itemsDespiece.isNotEmpty
            ? esc['cantSup']!.round()
            : widget.tablasSup)
        .clamp(2, 20);

    final altCalculadaBase = esTacon
        ? (gInf +
            (nEnlInf > 0 ? gAmInf : 0.0) +
            hTac +
            (nEnlSup > 0 ? gAmSup : 0.0) +
            gSup)
        : (gInf + aBar + gSup);
    final altBase = esHuacalOCaja
        ? (widget.hBasePatinesInf ? 5.0 : 4.25)
        : (widget.altoIn > 0 ? widget.altoIn : altCalculadaBase);
    final hBase = esHuacalOCaja
        ? ((widget.altoIn > 0 ? widget.altoIn : 36.0) + extraAlt)
        : altBase;
    final hTotal = (!esHuacalOCaja && widget.accPostesEsquina)
        ? (hBase + widget.accAlturaPosteIn)
        : hBase;

    final maxDim = math.max(l, math.max(w, hTotal));
    final factorEscala = widget.modoLaminaPdf
        ? (hTotal > 15 ? 0.74 : 0.90)
        : (hTotal > 15 ? 0.74 : 0.84);
    final scale = (math.min(size.width, size.height) * factorEscala) / maxDim;

    final hx = l / 2;
    final hz = w / 2;
    const madTabla = Color(0xFFD9A362);
    const madPolin = Color(0xFFC28644);
    const madAmarre = Color(0xFFCE9452);

        double yCursor = 0.0;
    final nTacL = widget.taconesLargo.clamp(2, 6);
    final nTacA = widget.taconesAncho.clamp(2, 5);

    // ---------------------------------------------------------
    // RAMA INDEPENDIENTE 1: HUACAL / CAJA CON BASE PALET REAL
    // ---------------------------------------------------------
    if (esHuacalOCaja) {

      final baseUp = widget.hTipoBase.toUpperCase();
      final baseEsTacon = baseUp.contains('TACON');
      final baseConSaque = baseUp.contains('SAQUE');

      // 1. Patines inferiores de la base (si lleva)
      if (nInf > 0) {
        _dibujarCapaTablas(canvas, size, scale, l, w, yCursor, gInf, aInf,
            nInf, widget.infAlLargo, madTabla);
        yCursor += gInf;
      }
      if (baseEsTacon && nEnlInf > 0 && nInf > 0) {
        _dibujarCapaTablas(canvas, size, scale, l, w, yCursor, gAmInf, aAmInf,
            nEnlInf, widget.enlaceAlLargo, madAmarre);
        yCursor += gAmInf;
      }

      // 2. Barrotes o Tacones de la base
      final hSoporteBase = baseEsTacon ? hTac : aBar;
      if (baseEsTacon) {
        for (int i = 0; i < nTacL; i++) {
          for (int j = 0; j < nTacA; j++) {
            final esEsq =
                (i == 0 || i == nTacL - 1) && (j == 0 || j == nTacA - 1);
            final gAct = (widget.dosTiposTacon && esEsq) ? gTac2 : gTac;
            final aAct = (widget.dosTiposTacon && esEsq) ? aTac2 : aTac;
            final px = -hx + i * ((l - gAct) / math.max(1, nTacL - 1));
            final pz = -hz + j * ((w - aAct) / math.max(1, nTacA - 1));
            _drawBox(
                canvas,
                size,
                scale,
                px,
                yCursor,
                pz,
                gAct,
                hSoporteBase,
                aAct,
                (widget.dosTiposTacon && esEsq) ? madAmarre : madPolin);
          }
        }
      } else {
        if (widget.barroteAlLargo) {
          for (int j = 0; j < nTacA; j++) {
            final pz = -hz + j * ((w - gBar) / math.max(1, nTacA - 1));
            if (baseConSaque) {
              _drawBarroteConSaque(canvas, size, scale, -hx, yCursor, pz, l,
                  hSoporteBase, gBar, true, madPolin);
            } else {
              _drawBox(canvas, size, scale, -hx, yCursor, pz, l, hSoporteBase,
                  gBar, madPolin);
            }
          }
        } else {
          for (int i = 0; i < nTacL; i++) {
            final px = -hx + i * ((l - gBar) / math.max(1, nTacL - 1));
            if (baseConSaque) {
              _drawBarroteConSaque(canvas, size, scale, px, yCursor, -hz, gBar,
                  hSoporteBase, w, false, madPolin);
            } else {
              _drawBox(canvas, size, scale, px, yCursor, -hz, gBar,
                  hSoporteBase, w, madPolin);
            }
          }
        }
      }
      yCursor += hSoporteBase;

      if (baseEsTacon && nEnlSup > 0) {
        _dibujarCapaTablas(canvas, size, scale, l, w, yCursor, gAmSup, aAmSup,
            nEnlSup, widget.enlaceAlLargo, madAmarre);
        yCursor += gAmSup;
      }

      // 3. Cama superior / piso de la base
      final nPiso = esCaja ? (w / aSup).ceil().clamp(4, 24) : nSup;
      _dibujarCapaTablas(
        canvas,
        size,
        scale,
        l,
        w,
        yCursor,
        gSup,
        aSup,
        nPiso,
        widget.supAlLargo,
        madTabla,
        conTablasPunta: widget.conTablasPunta,
        anchoPunta: aSupPunta,
      );
      yCursor += gSup;


      // Cuerpo del Huacal / Caja (Postes, Largueros, Travesaños y Diagonales)
      final hCuerpo = (hBase - yCursor - (widget.hConTapa ? 1.5 : 0.0))
          .clamp(10.0, 120.0);
      final yTopCuerpo = yCursor + hCuerpo;

      // Postes en costados (Largo)
      final nPostLat = widget.hLatPostes.clamp(2, 6);
      for (int i = 0; i < nPostLat; i++) {
        final px = -hx + i * ((l - 2.0) / math.max(1, nPostLat - 1));
        _drawBox(canvas, size, scale, px, yCursor, -hz + 0.75, 2.0, hCuerpo,
            2.0, madPolin);
        _drawBox(canvas, size, scale, px, yCursor, hz - 2.75, 2.0, hCuerpo,
            2.0, madPolin);
      }

      // Postes intermedios en frentes / cabeceras (Ancho)
      final nPostCab = widget.hCabPostes.clamp(2, 5);
      for (int j = 1; j < nPostCab - 1; j++) {
        final pz = -hz + j * ((w - 2.0) / (nPostCab - 1));
        _drawBox(canvas, size, scale, -hx + 0.75, yCursor, pz, 2.0, hCuerpo,
            2.0, madPolin);
        _drawBox(canvas, size, scale, hx - 2.75, yCursor, pz, 2.0, hCuerpo,
            2.0, madPolin);
      }

      // Largueros horizontales en Costados (Largo)
      final nTravLat = esCaja
          ? (hCuerpo / 3.5).ceil().clamp(3, 30)
          : widget.hLatTravesanos.clamp(2, 12);
      for (int t = 0; t < nTravLat; t++) {
        final py =
            yCursor + t * ((hCuerpo - 3.5) / math.max(1, nTravLat - 1));
        _drawBox(canvas, size, scale, -hx, py, -hz, l, 3.5, 0.75, madTabla);
        _drawBox(
            canvas, size, scale, -hx, py, hz - 0.75, l, 3.5, 0.75, madTabla);
      }

      // Travesaños horizontales en Frentes / Cabeceras (Ancho)
      final nTravCab = esCaja
          ? (hCuerpo / 3.5).ceil().clamp(3, 30)
          : widget.hCabTravesanos.clamp(2, 12);
      for (int t = 0; t < nTravCab; t++) {
        final py =
            yCursor + t * ((hCuerpo - 3.5) / math.max(1, nTravCab - 1));
        _drawBox(canvas, size, scale, -hx, py, -hz, 0.75, 3.5, w, madTabla);
        _drawBox(
            canvas, size, scale, hx - 0.75, py, -hz, 0.75, 3.5, w, madTabla);
      }

            // Diagonales en Costados por Claro seleccionado
      final numClaros = math.max(1, nPostLat - 1);
      final anchoClaro = l / numClaros;
      for (int c = 0; c < numClaros; c++) {
        bool dibujarEnClaro = false;
        if (widget.hLatDiagClaro == 'Todos los claros') {
          dibujarEnClaro = true;
        } else if (widget.hLatDiagClaro == 'Solo extremos') {
          dibujarEnClaro = (c == 0 || c == numClaros - 1);
        } else if (widget.hLatDiagClaro == 'Claro ${c + 1}') {
          dibujarEnClaro = true;
        }
        if (!dibujarEnClaro || widget.hLatDiagTipo.contains('Sin')) continue;

        final xIni = -hx + c * anchoClaro + 1.0;
        final xFin = -hx + (c + 1) * anchoClaro - 1.0;
        final xMid = (xIni + xFin) / 2;

        for (final zCara in [hz - 0.4, -hz + 0.4]) {
          if (widget.hLatDiagTipo.contains('V')) {
            _drawDiagonal3D(canvas, size, scale,
                _proj(xIni, yCursor + 1, zCara, size, scale),
                _proj(xMid, yTopCuerpo - 1, zCara, size, scale), 2.5, madAmarre);
            _drawDiagonal3D(canvas, size, scale,
                _proj(xMid, yTopCuerpo - 1, zCara, size, scale),
                _proj(xFin, yCursor + 1, zCara, size, scale), 2.5, madAmarre);
          } else if (widget.hLatDiagTipo.contains('X')) {
            _drawDiagonal3D(canvas, size, scale,
                _proj(xIni, yCursor + 1, zCara, size, scale),
                _proj(xFin, yTopCuerpo - 1, zCara, size, scale), 2.5, madAmarre);
            _drawDiagonal3D(canvas, size, scale,
                _proj(xIni, yTopCuerpo - 1, zCara, size, scale),
                _proj(xFin, yCursor + 1, zCara, size, scale), 2.5, madAmarre);
          } else {
            _drawDiagonal3D(canvas, size, scale,
                _proj(xIni, yCursor + 1, zCara, size, scale),
                _proj(xFin, yTopCuerpo - 1, zCara, size, scale), 2.5, madAmarre);
          }
        }
      }

      // Tapa Superior con barrotes orientables (Al Ancho o Al Largo)
      if (widget.hConTapa) {
        final nBarTapa = widget.hTapaBarrotes.clamp(0, 6);
        if (nBarTapa > 0) {
          _dibujarCapaTablas(canvas, size, scale, l, w, yTopCuerpo, 0.75, 3.5,
              nBarTapa, widget.hTapaBarAlLargo, madAmarre);
        }
        final yTapa = yTopCuerpo + (nBarTapa > 0 ? 0.75 : 0.0);
        final nTapa = esCaja
            ? ((w / 3.5).ceil().clamp(4, 24))
            : widget.hTapaTablas.clamp(2, 16);
        _dibujarCapaTablas(
            canvas, size, scale, l, w, yTapa, 0.75, 3.5, nTapa, true, madTabla);
      }
      // Diagonales en Cabeceras (X = +hx y X = -hx)
      for (final xCara in [hx - 0.4, -hx + 0.4]) {
        if (widget.hCabDiagTipo.contains('V')) {
          _drawDiagonal3D(
              canvas,
              size,
              scale,
              _proj(xCara, yCursor + 1, -hz + 1, size, scale),
              _proj(xCara, yTopCuerpo - 1, 0, size, scale),
              2.5,
              madAmarre);
          _drawDiagonal3D(
              canvas,
              size,
              scale,
              _proj(xCara, yTopCuerpo - 1, 0, size, scale),
              _proj(xCara, yCursor + 1, hz - 1, size, scale),
              2.5,
              madAmarre);
        } else if (widget.hCabDiagTipo.contains('X')) {
          _drawDiagonal3D(
              canvas,
              size,
              scale,
              _proj(xCara, yCursor + 1, -hz + 1, size, scale),
              _proj(xCara, yTopCuerpo - 1, hz - 1, size, scale),
              2.5,
              madAmarre);
          _drawDiagonal3D(
              canvas,
              size,
              scale,
              _proj(xCara, yTopCuerpo - 1, -hz + 1, size, scale),
              _proj(xCara, yCursor + 1, hz - 1, size, scale),
              2.5,
              madAmarre);
        } else if (!widget.hCabDiagTipo.contains('Sin')) {
          _drawDiagonal3D(
              canvas,
              size,
              scale,
              _proj(xCara, yCursor + 1, -hz + 1, size, scale),
              _proj(xCara, yTopCuerpo - 1, hz - 1, size, scale),
              2.5,
              madAmarre);
        }
      }

// Tapa Superior
if (widget.hConTapa) {
final nBarTapa = widget.hTapaBarrotes.clamp(0, 5);
for (int b = 0; b < nBarTapa; b++) {
final px = -hx + b * ((l - 3.5) / math.max(1, nBarTapa - 1));
_drawBox(canvas, size, scale, px, yTopCuerpo, -hz, 3.5, 0.75, w,
madAmarre);
}
final yTapa = yTopCuerpo + (nBarTapa > 0 ? 0.75 : 0.0);
final nTapa = esCaja
? ((w / 3.5).ceil().clamp(4, 24))
: widget.hTapaTablas.clamp(2, 16);
_dibujarCapaTablas(
canvas, size, scale, l, w, yTapa, 0.75, 3.5, nTapa, true, madTabla);
}
return;
}
// ---------------------------------------------------------
// RAMA INDEPENDIENTE 2: TARIMA DE BARROTE O TACÓN (Intacta)
// ---------------------------------------------------------
if (nInf > 0) {
_dibujarCapaTablas(
canvas,
size,
scale,
l,
w,
yCursor,
gInf,
aInf,
nInf,
widget.infAlLargo,
madTabla,
);
yCursor += gInf;
}
if (esTacon && nEnlInf > 0 && nInf > 0) {
_dibujarCapaTablas(
canvas,
size,
scale,
l,
w,
yCursor,
gAmInf,
aAmInf,
nEnlInf,
widget.enlaceAlLargo,
madAmarre,
);
yCursor += gAmInf;
}
final hBloque = esTacon ? hTac : aBar;
if (esTacon) {
for (int i = 0; i < nTacL; i++) {
for (int j = 0; j < nTacA; j++) {
final esEsquina =
(i == 0 || i == nTacL - 1) && (j == 0 || j == nTacA - 1);
final gActual =
(widget.dosTiposTacon && esEsquina) ? gTac2 : gTac;
final aActual =
(widget.dosTiposTacon && esEsquina) ? aTac2 : aTac;
final px = -hx +
ala +
i * ((l - 2 * ala - gActual) / math.max(1, nTacL - 1));
final pz = -hz + j * ((w - aActual) / math.max(1, nTacA - 1));
final esFrenteDer = (i == nTacL - 1 && j == nTacA - 1);
_drawBox(
canvas,
size,
scale,
px,
yCursor,
pz,
gActual,
hBloque,
aActual,
(widget.dosTiposTacon && esEsquina) ? madAmarre : madPolin,
conSelloHt: esFrenteDer,
);
}
}
} else {
if (widget.barroteAlLargo) {
for (int j = 0; j < nTacA; j++) {
final pz =
-hz + ala + j * ((w - 2 * ala - gBar) / math.max(1, nTacA - 1));
if (usaSaque) {
_drawBarroteConSaque(canvas, size, scale, -hx, yCursor, pz, l,
hBloque, gBar, true, madPolin);
} else {
_drawBox(canvas, size, scale, -hx, yCursor, pz, l, hBloque, gBar,
madPolin);
}
}
} else {
for (int i = 0; i < nTacL; i++) {
final px =
-hx + ala + i * ((l - 2 * ala - gBar) / math.max(1, nTacL - 1));
if (usaSaque) {
_drawBarroteConSaque(canvas, size, scale, px, yCursor, -hz, gBar,
hBloque, w, false, madPolin);
} else {
_drawBox(canvas, size, scale, px, yCursor, -hz, gBar, hBloque, w,
madPolin);
}
}
}
}
yCursor += hBloque;
if (esTacon && nEnlSup > 0) {
_dibujarCapaTablas(
canvas,
size,
scale,
l,
w,
yCursor,
gAmSup,
aAmSup,
nEnlSup,
widget.enlaceAlLargo,
madAmarre,
);
yCursor += gAmSup;
}
_dibujarCapaTablas(
canvas,
size,
scale,
l,
w,
yCursor,
gSup,
aSup,
nSup,
widget.supAlLargo,
madTabla,
conTablasPunta: widget.conTablasPunta,
anchoPunta: aSupPunta,
);
yCursor += gSup;
if (widget.accPostesEsquina) {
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
    final tipoLow = widget.tipoProducto.toLowerCase();
    final esHuacal = tipoLow.contains('huacal');
    final esCaja = tipoLow.contains('caja');
    final esHuacalOCaja = esHuacal || esCaja;
    final extraExt = (esHuacalOCaja && widget.hMedidaInterior) ? 3.5 : 0.0;
    final extraAlt = (esHuacalOCaja && widget.hMedidaInterior) ? 5.0 : 0.0;

    final l = (widget.largoIn > 0 ? widget.largoIn : 48.0) + extraExt;
    final w = (widget.anchoIn > 0 ? widget.anchoIn : 40.0) + extraExt;
    final esTacon = tipoLow.contains('tacon') || tipoLow.contains('tacón');
    final usaSaque = widget.conSaques || tipoLow.contains('saque');
    final ala = widget.voladoAlaIn.clamp(0.0, 4.5);

    final esc = Modelador3DTarima.extraerEscalaReal(widget);
    final gSup = esc['gSup']!;
    final aSup = esc['aSup']!;
    final aSupPunta = esc['aSupPunta']!;
    final gInf = esc['gInf']!;
    final gAmSup = esc['gAmSup']!;
    final gAmInf = esc['gAmInf']!;
    final gTac = esc['gTac']!.clamp(2.0, 6.0);
    final aTac = esc['aTac']!.clamp(2.0, 6.0);
    final hTac = esc['hTac']!.clamp(2.5, 6.5);
    final gBar = esc['gBar']!.clamp(1.0, 4.0);
    final aBar = esc['aBar']!.clamp(2.5, 6.0);

    final nSup = (widget.itemsDespiece.isNotEmpty
            ? esc['cantSup']!.round()
            : widget.tablasSup)
        .clamp(2, 20);
    final nInf = (widget.itemsDespiece.isNotEmpty
            ? esc['cantInf']!.round()
            : widget.tablasInf)
        .clamp(0, 8);
    final nEnlSup = (widget.itemsDespiece.isNotEmpty
            ? esc['cantAmSup']!.round()
            : widget.tablasEnlaceSup)
        .clamp(0, 6);
    final nEnlInf = (widget.itemsDespiece.isNotEmpty
            ? esc['cantAmInf']!.round()
            : widget.tablasEnlaceInf)
        .clamp(0, 6);

    final hBase =
        (widget.altoIn > 0 ? widget.altoIn : (esHuacalOCaja ? 36.0 : 5.5)) +
            extraAlt;
    final hTot = (!esHuacalOCaja && widget.accPostesEsquina)
        ? (hBase + widget.accAlturaPosteIn)
        : hBase;

    final fillTabla = Paint()..color = const Color(0xFFE9C496);
    final fillPolin = Paint()..color = const Color(0xFFB57838);
    final fillAmarre = Paint()..color = const Color(0xFFC98E4B);
    final strokeMad = Paint()
      ..color = const Color(0xFF4A3520)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.95;
    final strokeOculto = Paint()
      ..color = const Color(0xFF6B7280)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.75;

    // 1. PLANTA SUPERIOR
    _dibujarTituloVista(canvas, const Offset(36, 4), '1. PLANTA SUPERIOR');
    final plantaRect =
        Rect.fromLTWH(36, 28, size.width * 0.44, size.height * 0.37);
    canvas.drawRect(plantaRect, strokeOculto);

    if (esHuacalOCaja) {
      final nTap = esCaja ? 8 : widget.hTapaTablas.clamp(2, 12);
      final hTabla = plantaRect.height / nTap;
      for (int i = 0; i < nTap; i++) {
        final rT = Rect.fromLTWH(
            plantaRect.left,
            plantaRect.top + i * hTabla,
            plantaRect.width,
            esCaja ? hTabla : (hTabla * 0.7));
        canvas.drawRect(rT, fillTabla);
        canvas.drawRect(rT, strokeMad);
      }
    } else if (widget.supAlLargo) {
      final escYPlanta = plantaRect.height / w;
      final aBasePx = (aSup * escYPlanta).clamp(2.5, plantaRect.height / nSup);
      final aPuntaPx = ((widget.conTablasPunta ? aSupPunta : aSup) * escYPlanta)
          .clamp(2.5, plantaRect.height / nSup);
      final anchosPx = List.generate(
          nSup, (i) => (i == 0 || i == nSup - 1) ? aPuntaPx : aBasePx);
      final sumaPx = anchosPx.fold<double>(0, (s, v) => s + v);
      final gapPx = nSup > 1
          ? ((plantaRect.height - sumaPx) / (nSup - 1))
              .clamp(0.0, plantaRect.height)
          : 0.0;
      double yPos = plantaRect.top;
      for (int i = 0; i < nSup; i++) {
        final rDuela =
            Rect.fromLTWH(plantaRect.left, yPos, plantaRect.width, anchosPx[i]);
        canvas.drawRect(rDuela, fillTabla);
        canvas.drawRect(rDuela, strokeMad);
        yPos += anchosPx[i] + gapPx;
      }
    } else {
      final escXPlanta = plantaRect.width / l;
      final aBasePx = (aSup * escXPlanta).clamp(2.5, plantaRect.width / nSup);
      final aPuntaPx = ((widget.conTablasPunta ? aSupPunta : aSup) * escXPlanta)
          .clamp(2.5, plantaRect.width / nSup);
      final anchosPx = List.generate(
          nSup, (i) => (i == 0 || i == nSup - 1) ? aPuntaPx : aBasePx);
      final sumaPx = anchosPx.fold<double>(0, (s, v) => s + v);
      final gapPx = nSup > 1
          ? ((plantaRect.width - sumaPx) / (nSup - 1))
              .clamp(0.0, plantaRect.width)
          : 0.0;
      double xPos = plantaRect.left;
      for (int i = 0; i < nSup; i++) {
        final rDuela =
            Rect.fromLTWH(xPos, plantaRect.top, anchosPx[i], plantaRect.height);
        canvas.drawRect(rDuela, fillTabla);
        canvas.drawRect(rDuela, strokeMad);
        xPos += anchosPx[i] + gapPx;
      }
    }

    final nTacL = widget.taconesLargo.clamp(2, 6);
    final nTacA = widget.taconesAncho.clamp(2, 5);
    if (!esHuacalOCaja) {
      final tacPxPlanta =
          ((esTacon ? gTac : gBar) * (plantaRect.width / l)).clamp(5.0, 16.0);
      final alaPx = ala * (plantaRect.width / l);
      for (int i = 0; i < nTacL; i++) {
        final tx = plantaRect.left +
            alaPx +
            i *
                ((plantaRect.width - 2 * alaPx - tacPxPlanta) /
                    math.max(1, nTacL - 1));
        _dibujarLineaPunteada(canvas, Offset(tx, plantaRect.top),
            Offset(tx, plantaRect.bottom), strokeOculto);
        _dibujarLineaPunteada(
            canvas,
            Offset(tx + tacPxPlanta, plantaRect.top),
            Offset(tx + tacPxPlanta, plantaRect.bottom),
            strokeOculto);
      }
    }

    _dibujarCotaCad(
      canvas,
      Offset(plantaRect.left, plantaRect.top - 9),
      Offset(plantaRect.right, plantaRect.top - 9),
      'L: ${l.toStringAsFixed(1)}" (${(l * 2.54).toStringAsFixed(0)} cm)',
    );
    _dibujarCotaCad(
      canvas,
      Offset(plantaRect.left - 16, plantaRect.top),
      Offset(plantaRect.left - 16, plantaRect.bottom),
      'A: ${w.toStringAsFixed(1)}"',
      vertical: true,
    );
      // 2. ELEVACIÓN FRONTAL
    _dibujarTituloVista(
        canvas, Offset(36, size.height * 0.50), '2. ELEVACIÓN FRONTAL');
    final frontRect = Rect.fromLTWH(
        36, size.height * 0.61, size.width * 0.44, size.height * 0.25);

    void dibujarBaseTarimaFrontal(Rect rBase) {
      final escY = rBase.height / hBase;
      final tSupH = (gSup * escY).clamp(3.0, 5.5);
      final tInfH = (gInf * escY).clamp(3.0, 5.5);
      final tAmSupH = (gAmSup * escY).clamp(2.5, 4.5);
      final tAmInfH = (gAmInf * escY).clamp(2.5, 4.5);

      final rSup = Rect.fromLTWH(rBase.left, rBase.top, rBase.width, tSupH);
      canvas.drawRect(rSup, fillTabla);
      canvas.drawRect(rSup, strokeMad);

      double yTop = rBase.top + tSupH;
      if (esTacon && nEnlSup > 0) {
        final rAmS = Rect.fromLTWH(rBase.left, yTop, rBase.width, tAmSupH);
        canvas.drawRect(rAmS, fillAmarre);
        canvas.drawRect(rAmS, strokeMad);
        yTop += tAmSupH;
      }

      double yBot = rBase.bottom;
      if (nInf > 0) {
        yBot -= tInfH;
        final rInf = Rect.fromLTWH(rBase.left, yBot, rBase.width, tInfH);
        canvas.drawRect(rInf, fillTabla);
        canvas.drawRect(rInf, strokeMad);
        if (esTacon && nEnlInf > 0) {
          yBot -= tAmInfH;
          final rAmI = Rect.fromLTWH(rBase.left, yBot, rBase.width, tAmInfH);
          canvas.drawRect(rAmI, fillAmarre);
          canvas.drawRect(rAmI, strokeMad);
        }
      }

      final alaFrontPx = ala * (rBase.width / l);
      final tacW =
          ((esTacon ? gTac : gBar) * (rBase.width / l)).clamp(6.0, 16.0);
      final tacH = math.max(6.0, yBot - yTop);
      for (int i = 0; i < nTacL; i++) {
        final tx = rBase.left +
            alaFrontPx +
            i *
                ((rBase.width - 2 * alaFrontPx - tacW) /
                    math.max(1, nTacL - 1));
        final rTac = Rect.fromLTWH(tx, yTop, tacW, tacH);
        canvas.drawRect(rTac, fillPolin);
        canvas.drawRect(rTac, strokeMad);
      }

      if (nTacL >= 2) {
        final xCotaEntrada = rBase.left + (rBase.width * 0.28);
        final altLibreIn = esTacon ? hTac : aBar;
        _dibujarCotaCad(
          canvas,
          Offset(xCotaEntrada, yTop),
          Offset(xCotaEntrada, yBot),
          '${altLibreIn.toStringAsFixed(1)}"',
          vertical: true,
        );
      }
    }

    if (!esHuacalOCaja && widget.accPostesEsquina) {
      final propBase = (hBase / hTot).clamp(0.18, 0.45);
      final baseH = (frontRect.height * propBase).clamp(14.0, 24.0);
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
            Rect.fromLTWH(frontRect.left, frontRect.top, frontRect.width, 5);
        canvas.drawRect(topBar, fillAmarre);
        canvas.drawRect(topBar, strokeMad);
      }
    } else if (!esHuacalOCaja) {
      dibujarBaseTarimaFrontal(frontRect);
    } else {
      // Elevación frontal de Huacal / Caja
      const baseH = 9.0;
      final cuerpoRect = Rect.fromLTWH(frontRect.left, frontRect.top,
          frontRect.width, frontRect.height - baseH);
      final baseRect = Rect.fromLTWH(
          frontRect.left, frontRect.bottom - baseH, frontRect.width, baseH);
      canvas.drawRect(baseRect, fillPolin);
      canvas.drawRect(baseRect, strokeMad);

      if (esCaja) {
        canvas.drawRect(cuerpoRect, fillTabla);
        canvas.drawRect(cuerpoRect, strokeMad);
      } else {
        final nTrav = widget.hLatTravesanos.clamp(2, 8);
        for (int t = 0; t < nTrav; t++) {
          final ty = cuerpoRect.top +
              t * ((cuerpoRect.height - 4.0) / math.max(1, nTrav - 1));
          final rL = Rect.fromLTWH(cuerpoRect.left, ty, cuerpoRect.width, 4.0);
          canvas.drawRect(rL, fillTabla);
          canvas.drawRect(rL, strokeMad);
        }
      }
      final nPost = widget.hLatPostes.clamp(2, 6);
      for (int p = 0; p < nPost; p++) {
        final px = cuerpoRect.left +
            p * ((cuerpoRect.width - 4.0) / math.max(1, nPost - 1));
        final rP = Rect.fromLTWH(px, cuerpoRect.top, 4.0, cuerpoRect.height);
        canvas.drawRect(rP, fillPolin);
        canvas.drawRect(rP, strokeMad);
      }
      if (widget.hLatDiagTipo.contains('V')) {
        canvas.drawLine(cuerpoRect.bottomLeft,
            Offset(cuerpoRect.center.dx, cuerpoRect.top), strokeMad);
        canvas.drawLine(Offset(cuerpoRect.center.dx, cuerpoRect.top),
            cuerpoRect.bottomRight, strokeMad);
      } else if (widget.hLatDiagTipo.contains('X')) {
        canvas.drawLine(cuerpoRect.bottomLeft, cuerpoRect.topRight, strokeMad);
        canvas.drawLine(cuerpoRect.topLeft, cuerpoRect.bottomRight, strokeMad);
      } else if (!widget.hLatDiagTipo.contains('Sin')) {
        canvas.drawLine(cuerpoRect.bottomLeft, cuerpoRect.topRight, strokeMad);
      }
    }

    _dibujarCotaCad(
      canvas,
      Offset(frontRect.right + 16, frontRect.top),
      Offset(frontRect.right + 16, frontRect.bottom),
      'H: ${hTot.toStringAsFixed(1)}"',
      vertical: true,
    );

    // 3. VISTA LATERAL
    _dibujarTituloVista(
        canvas, Offset(size.width * 0.61, 10), '3. VISTA LATERAL');
    final latRect = Rect.fromLTWH(
        size.width * 0.61, 28, size.width * 0.33, size.height * 0.37);

    if (!esHuacalOCaja) {
      final profRect = Rect.fromLTWH(
          latRect.left, latRect.center.dy - 19, latRect.width, 38);
      final escYLat = profRect.height / hBase;
      final tSupH = (gSup * escYLat).clamp(3.0, 6.0);
      final tInfH = (gInf * escYLat).clamp(3.0, 6.0);

      final rSupLat =
          Rect.fromLTWH(profRect.left, profRect.top, profRect.width, tSupH);
      canvas.drawRect(rSupLat, fillTabla);
      canvas.drawRect(rSupLat, strokeMad);

      final yTacT = profRect.top + tSupH;
      final tacH =
          profRect.height - tSupH - (nInf > 0 ? tInfH : 0);
      if (esTacon) {
        final tacW = (aTac * (profRect.width / w)).clamp(6.0, 16.0);
        for (int j = 0; j < nTacA; j++) {
          final tx = profRect.left +
              j * ((profRect.width - tacW) / math.max(1, nTacA - 1));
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

      if (nInf > 0) {
        final rPat = Rect.fromLTWH(
            profRect.left, profRect.bottom - tInfH, profRect.width, tInfH);
        canvas.drawRect(rPat, fillTabla);
        canvas.drawRect(rPat, strokeMad);
      }

      if (widget.accPostesEsquina) {
        const posteH = 26.0;
        final pLat1 =
            Rect.fromLTWH(profRect.left, profRect.top - posteH, 6, posteH);
        final pLat2 = Rect.fromLTWH(
            profRect.right - 6, profRect.top - posteH, 6, posteH);
        canvas.drawRect(pLat1, fillPolin);
        canvas.drawRect(pLat1, strokeMad);
        canvas.drawRect(pLat2, fillPolin);
        canvas.drawRect(pLat2, strokeMad);
        if (widget.accLarguerosSup) {
          final topLat = Rect.fromLTWH(
              profRect.left, profRect.top - posteH, profRect.width, 4.5);
          canvas.drawRect(topLat, fillAmarre);
          canvas.drawRect(topLat, strokeMad);
        }
      }

      _dibujarCotaCad(
        canvas,
        Offset(profRect.left, profRect.bottom + 13),
        Offset(profRect.right, profRect.bottom + 13),
        'A: ${w.toStringAsFixed(1)}" (${(w * 2.54).toStringAsFixed(0)} cm)',
      );

      final lSupTxt = (widget.supAlLargo ? l : w).toStringAsFixed(0);
      final lInfTxt = (widget.infAlLargo ? l : w).toStringAsFixed(0);
      final resumenSpec =
          'ESPECIFICACIÓN DE PIEZAS:\n'
          '• Cama Sup. (${widget.supAlLargo ? 'Largo' : 'Ancho'}): $nSup pzas (${gSup.toStringAsFixed(2)}"×${aSup.toStringAsFixed(1)}"×$lSupTxt")\n'
          '• ${esTacon ? 'Tacones (${nTacL}×${nTacA}): ${nTacL * nTacA} pzas (${gTac.toStringAsFixed(1)}"×${aTac.toStringAsFixed(1)}"×${hTac.toStringAsFixed(1)}")' : 'Barrotes: ${widget.barroteAlLargo ? nTacA : nTacL} pzas (${gBar.toStringAsFixed(2)}"×${aBar.toStringAsFixed(1)}")'}\n'
          '• Patines Inf. (${widget.infAlLargo ? 'Largo' : 'Ancho'}): $nInf pzas (${gInf.toStringAsFixed(2)}"×${esc['aInf']!.toStringAsFixed(1)}"×$lInfTxt")';
      final tpSpec = TextPainter(
        text: TextSpan(
          text: resumenSpec,
style: const TextStyle(
color: Color(0xFF1F2937),
fontSize: 6.8,
height: 1.35,
),
),
textDirection: TextDirection.ltr,
)..layout(maxWidth: size.width * 0.36);
tpSpec.paint(canvas, Offset(size.width * 0.60, size.height * 0.56));
} else {
canvas.drawRect(latRect, esCaja ? fillTabla : fillAmarre);
canvas.drawRect(latRect, strokeMad);
if (widget.hCabDiagTipo.contains('V')) {
canvas.drawLine(latRect.bottomLeft,
Offset(latRect.center.dx, latRect.top), strokeMad);
canvas.drawLine(Offset(latRect.center.dx, latRect.top),
latRect.bottomRight, strokeMad);
} else if (!widget.hCabDiagTipo.contains('Sin')) {
canvas.drawLine(latRect.bottomLeft, latRect.topRight, strokeMad);
}
_dibujarCotaCad(
canvas,
Offset(latRect.left, latRect.bottom + 12),
Offset(latRect.right, latRect.bottom + 12),
'A: ${w.toStringAsFixed(1)}" (${(w * 2.54).toStringAsFixed(0)} cm)',
);
final resumenHuacal =
'ESPECIFICACIÓN ${esCaja ? 'CAJA' : 'HUACAL'}:\n'
'• Base: ${widget.hBasePolines} polines + ${widget.hBaseTablas} tablas piso\n'
'• Laterales (×2): ${widget.hLatPostes} postes | ${widget.hLatDiagTipo}\n'
'• Cabeceras (×2): ${widget.hCabPostes} postes | ${widget.hCabDiagTipo}\n'
'• Tapa: ${widget.hConTapa ? '${widget.hTapaTablas} tablas + ${widget.hTapaBarrotes} barrotes' : 'Sin tapa'}';
final tpSpec = TextPainter(
text: TextSpan(
text: resumenHuacal,
style: const TextStyle(
color: Color(0xFF1F2937),
fontSize: 6.8,
height: 1.35,
),
),
textDirection: TextDirection.ltr,
)..layout(maxWidth: size.width * 0.36);
tpSpec.paint(canvas, Offset(size.width * 0.60, size.height * 0.56));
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
      titulo = 'SUBENSAMBLE 1: BASE / PISO DE CARGA';
      cotaX =
          'Largo: ${l.toStringAsFixed(1)}" (${(l * 2.54).toStringAsFixed(1)} cm)';
      cotaY = 'Ancho: ${w.toStringAsFixed(1)}"';
      canvas.drawRect(rect, fillMad);
      canvas.drawRect(rect, stroke);
      final nPol = widget.hBasePolines.clamp(2, 6);
      for (int j = 0; j < nPol; j++) {
        final py = rect.top + 6 + j * ((rect.height - 22) / math.max(1, nPol - 1));
        final rPol = Rect.fromLTWH(rect.left, py, rect.width, 10);
        canvas.drawRect(rPol, fillPolin);
        canvas.drawRect(rPol, stroke);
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
      cotaY = 'Alto: ${(h - 5.0).toStringAsFixed(1)}"';
      canvas.drawRect(rect, fillMad);
      canvas.drawRect(rect, stroke);
      if (widget.hLatDiagTipo.contains('V')) {
        canvas.drawLine(
            rect.bottomLeft, Offset(rect.center.dx, rect.top), stroke);
        canvas.drawLine(
            Offset(rect.center.dx, rect.top), rect.bottomRight, stroke);
      } else if (widget.hLatDiagTipo.contains('X')) {
        canvas.drawLine(rect.bottomLeft, rect.topRight, stroke);
        canvas.drawLine(rect.topLeft, rect.bottomRight, stroke);
      } else if (!widget.hLatDiagTipo.contains('Sin')) {
        canvas.drawLine(rect.bottomLeft, rect.topRight, stroke);
      }
    } else if (sub == 'CABECERAS') {
      titulo = 'SUBENSAMBLE 3: FRENTES / CABECERAS (×2 PIEZAS)';
      cotaX =
          'Ancho Cabecera: ${w.toStringAsFixed(1)}" (${(w * 2.54).toStringAsFixed(1)} cm)';
      cotaY = 'Alto: ${(h - 5.0).toStringAsFixed(1)}"';
      canvas.drawRect(rect, fillMad);
      canvas.drawRect(rect, stroke);
      if (widget.hCabDiagTipo.contains('V')) {
        canvas.drawLine(
            rect.bottomLeft, Offset(rect.center.dx, rect.top), stroke);
        canvas.drawLine(
            Offset(rect.center.dx, rect.top), rect.bottomRight, stroke);
      } else if (widget.hCabDiagTipo.contains('X')) {
        canvas.drawLine(rect.bottomLeft, rect.topRight, stroke);
        canvas.drawLine(rect.topLeft, rect.bottomRight, stroke);
      } else if (!widget.hCabDiagTipo.contains('Sin')) {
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
