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
  });

  @override
  State<Modelador3DTarima> createState() => _Modelador3DTarimaState();
}

class _Modelador3DTarimaState extends State<Modelador3DTarima> {
  double _rotY = 0.65;
  double _rotX = 0.42;

  @override
  Widget build(BuildContext context) {
    final esTacon = widget.tipoProducto.toLowerCase().contains('tacón') ||
        widget.tipoProducto.toLowerCase().contains('tacon');

    return Container(
      height: 245,
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFFF3F6F4),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFB7E4C7), width: 1.2),
      ),
      child: Stack(
        children: [
          GestureDetector(
            onPanUpdate: (d) {
              setState(() {
                _rotY += d.delta.dx * 0.012;
                _rotX = (_rotX - d.delta.dy * 0.012).clamp(0.08, 1.35);
              });
            },
            child: RepaintBoundary(
              key: widget.boundaryKey,
              child: Container(
                color: const Color(0xFFF8FAF9),
                width: double.infinity,
                height: double.infinity,
                child: CustomPaint(
                  painter: Tarima3DPainter(
                    tipoProducto: widget.tipoProducto,
                    largoIn: widget.largoIn > 0 ? widget.largoIn : 48,
                    anchoIn: widget.anchoIn > 0 ? widget.anchoIn : 40,
                    altoIn: widget.altoIn,
                    tablasSup: widget.tablasSup,
                    tablasInf: widget.tablasInf,
                    taconesFrontales: widget.taconesFrontales,
                    filasHaciaAtras: widget.filasHaciaAtras,
                    tablasEnlaceSup: widget.tablasEnlaceSup,
                    tablasEnlaceInf: widget.tablasEnlaceInf,
                    entrelazarSup: widget.entrelazarSup,
                    entrelazarInf: widget.entrelazarInf,
                    rotY: _rotY,
                    rotX: _rotX,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 8,
            left: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.92),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                esTacon
                    ? 'CAD 3D • Matriz ${widget.taconesFrontales}x${widget.filasHaciaAtras} tacones'
                    : 'CAD 3D • ${widget.tipoProducto}',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1B4332),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 6,
            right: 8,
            child: Row(
              children: [
                Text(
                  'Arrastra para rotar',
                  style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
                ),
                const SizedBox(width: 4),
                InkWell(
                  onTap: () => setState(() {
                    _rotY = 0.65;
                    _rotX = 0.42;
                  }),
                  child: const Icon(Icons.refresh,
                      size: 18, color: Color(0xFF1B4332)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class Tarima3DPainter extends CustomPainter {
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
  final double rotY;
  final double rotX;

  Tarima3DPainter({
    required this.tipoProducto,
    required this.largoIn,
    required this.anchoIn,
    required this.altoIn,
    required this.tablasSup,
    required this.tablasInf,
    required this.taconesFrontales,
    required this.filasHaciaAtras,
    required this.tablasEnlaceSup,
    required this.tablasEnlaceInf,
    required this.entrelazarSup,
    required this.entrelazarInf,
    required this.rotY,
    required this.rotX,
  });
  @override
  void paint(Canvas canvas, Size size) {
    final maxDim =
        math.max(largoIn, math.max(anchoIn, altoIn > 0 ? altoIn : 10));
    final escala = (math.min(size.width, size.height) * 0.56) / maxDim;

    final W = anchoIn * escala;
    final L = largoIn * escala;
    final tTabla = 0.75 * escala;
    final hTacon = 3.75 * escala;

    final tipoLow = tipoProducto.toLowerCase();
    final esHuacal = tipoLow.contains('huacal') || tipoLow.contains('caja');
    final esTacon = tipoLow.contains('tacón') || tipoLow.contains('tacon');

    final List<_Caja3D> piezas = [];

    if (esHuacal) {
      final H = (altoIn > 0 ? altoIn : 30.0) * escala;
      piezas.add(
          _Caja3D(-W / 2, 0, -L / 2, W, tTabla, L, const Color(0xFFD4A373)));
      piezas.add(_Caja3D(
          -W / 2, H - tTabla, -L / 2, W, tTabla, L, const Color(0xFFE6CCB2)));
      final postes = [
        [-W / 2, -L / 2],
        [W / 2 - tTabla * 2, -L / 2],
        [-W / 2, L / 2 - tTabla * 2],
        [W / 2 - tTabla * 2, L / 2 - tTabla * 2],
      ];
      for (final p in postes) {
        piezas.add(_Caja3D(p[0], tTabla, p[1], tTabla * 2, H - tTabla * 2,
            tTabla * 2, const Color(0xFFB08968)));
      }
      const niveles = 4;
      for (int i = 1; i < niveles; i++) {
        final yNiv = (H / niveles) * i;
        piezas.add(_Caja3D(
            -W / 2, yNiv, -L / 2, W, tTabla, tTabla, const Color(0xFFEDE0D4)));
        piezas.add(_Caja3D(-W / 2, yNiv, L / 2 - tTabla, W, tTabla, tTabla,
            const Color(0xFFEDE0D4)));
        piezas.add(_Caja3D(
            -W / 2, yNiv, -L / 2, tTabla, tTabla, L, const Color(0xFFDDB892)));
        piezas.add(_Caja3D(W / 2 - tTabla, yNiv, -L / 2, tTabla, tTabla, L,
            const Color(0xFFDDB892)));
      }
    } else {
      double yActual = 0.0;

      // 1. Tablas Inferiores (cama inferior transversal)
      if (tablasInf > 0) {
        final anchoTablaInf =
            (L / (tablasInf * 1.45)).clamp(tTabla * 1.5, L / tablasInf);
        final pasoInf =
            tablasInf > 1 ? (L - anchoTablaInf) / (tablasInf - 1) : 0.0;
        for (int i = 0; i < tablasInf; i++) {
          final zPos =
              tablasInf == 1 ? -anchoTablaInf / 2 : -L / 2 + i * pasoInf;
          piezas.add(_Caja3D(-W / 2, yActual, zPos, W, tTabla, anchoTablaInf,
              const Color(0xFFC89B6E)));
        }
        yActual += tTabla;
      }

      // 2. Entrelazado Inferior (con 2 tablas = laterales izquierdo y derecho debajo de tacones)
      if (esTacon && entrelazarInf) {
        final nEnlaceInf = tablasEnlaceInf.clamp(2, 6);
        final wEnlaceInf = 3.8 * escala;
        final pasoEnlaceInf = (W - wEnlaceInf) / (nEnlaceInf - 1);
        for (int e = 0; e < nEnlaceInf; e++) {
          final xPos = -W / 2 + e * pasoEnlaceInf;
          piezas.add(_Caja3D(xPos, yActual, -L / 2, wEnlaceInf, tTabla, L,
              const Color(0xFFB5835A)));
        }
        yActual += tTabla;
      }

      // 3. Tacones o Barrotes
      final cols = taconesFrontales.clamp(2, 6);
      final filas = esTacon ? filasHaciaAtras.clamp(2, 6) : 1;
      final wSoporte = (esTacon ? 4.0 : 1.75) * escala;
      final pasoX = cols > 1 ? (W - wSoporte) / (cols - 1) : 0.0;

      if (esTacon) {
        final dTacon = 4.0 * escala;
        final pasoZ = filas > 1 ? (L - dTacon) / (filas - 1) : 0.0;
        for (int c = 0; c < cols; c++) {
          final xPos = -W / 2 + c * pasoX;
          for (int f = 0; f < filas; f++) {
            final zPos = -L / 2 + f * pasoZ;
            piezas.add(_Caja3D(xPos, yActual, zPos, wSoporte, hTacon, dTacon,
                const Color(0xFFA47148)));
          }
        }
      } else {
        for (int c = 0; c < cols; c++) {
          final xPos = -W / 2 + c * pasoX;
          piezas.add(_Caja3D(xPos, yActual, -L / 2, wSoporte, hTacon, L,
              const Color(0xFFA47148)));
        }
      }
      yActual += hTacon;

      // 4. Entrelazado Superior (largueros de enlace encima de tacones)
      if (esTacon && entrelazarSup) {
        final nEnlaceSup = tablasEnlaceSup.clamp(2, 6);
        final wEnlaceSup = 3.8 * escala;
        final pasoEnlaceSup = (W - wEnlaceSup) / (nEnlaceSup - 1);
        for (int e = 0; e < nEnlaceSup; e++) {
          final xPos = -W / 2 + e * pasoEnlaceSup;
          piezas.add(_Caja3D(xPos, yActual, -L / 2, wEnlaceSup, tTabla, L,
              const Color(0xFFD4A373)));
        }
        yActual += tTabla;
      }

      // 5. Tablas Superiores (cama superior cruzada)
      final nSup = tablasSup.clamp(2, 16);
      final anchoTablaSup = (L / (nSup * 1.32)).clamp(tTabla * 1.2, L / nSup);
      final pasoSup = nSup > 1 ? (L - anchoTablaSup) / (nSup - 1) : 0.0;
      for (int i = 0; i < nSup; i++) {
        final zPos = -L / 2 + i * pasoSup;
        piezas.add(_Caja3D(-W / 2, yActual, zPos, W, tTabla, anchoTablaSup,
            const Color(0xFFE6CCB2)));
      }
    }

    Offset proyectar(double x, double y, double z) {
      final cosY = math.cos(rotY);
      final sinY = math.sin(rotY);
      final x1 = x * cosY - z * sinY;
      final z1 = x * sinY + z * cosY;

      final cosX = math.cos(rotX);
      final sinX = math.sin(rotX);
      final y2 = y * cosX - z1 * sinX;

      return Offset(size.width / 2 + x1, size.height * 0.62 - y2);
    }

    double profundidad(_Caja3D b) {
      final cx = b.x + b.w / 2;
      final cy = b.y + b.h / 2;
      final cz = b.z + b.d / 2;
      final z1 = cx * math.sin(rotY) + cz * math.cos(rotY);
      return cy * math.sin(rotX) + z1 * math.cos(rotX);
    }

    piezas.sort((a, b) => profundidad(a).compareTo(profundidad(b)));

    final bordePaint = Paint()
      ..color = const Color(0xFF4A3520)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;

    for (final b in piezas) {
      final p000 = proyectar(b.x, b.y, b.z);
      final p100 = proyectar(b.x + b.w, b.y, b.z);
      final p110 = proyectar(b.x + b.w, b.y + b.h, b.z);
      final p010 = proyectar(b.x, b.y + b.h, b.z);
      final p001 = proyectar(b.x, b.y, b.z + b.d);
      final p101 = proyectar(b.x + b.w, b.y, b.z + b.d);
      final p111 = proyectar(b.x + b.w, b.y + b.h, b.z + b.d);
      final p011 = proyectar(b.x, b.y + b.h, b.z + b.d);

      final caras = [
        [p010, p110, p111, p011],
        [p000, p100, p110, p010],
        [p001, p101, p111, p011],
        [p100, p101, p111, p110],
        [p000, p001, p011, p010],
      ];

      final tonos = [
        b.color,
        Color.lerp(b.color, Colors.black, 0.14)!,
        Color.lerp(b.color, Colors.black, 0.10)!,
        Color.lerp(b.color, Colors.black, 0.22)!,
        Color.lerp(b.color, Colors.black, 0.18)!,
      ];

      for (int c = 0; c < caras.length; c++) {
        final path = Path()..addPolygon(caras[c], true);
        canvas.drawPath(path, Paint()..color = tonos[c]);
        canvas.drawPath(path, bordePaint);
      }
    }

    final tp = TextPainter(
      text: TextSpan(
        text: '${largoIn.toStringAsFixed(0)}" Largo x ${anchoIn.toStringAsFixed(0)}" Ancho'
            '${altoIn > 0 ? ' x ${altoIn.toStringAsFixed(0)}" Alto' : ''}',
        style: const TextStyle(
          color: Color(0xFF1B4332),
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(12, size.height - 22));
  }

  @override
  bool shouldRepaint(covariant Tarima3DPainter oldDelegate) => true;
}

class _Caja3D {
  final double x, y, z, w, h, d;
  final Color color;
  _Caja3D(this.x, this.y, this.z, this.w, this.h, this.d, this.color);
}
