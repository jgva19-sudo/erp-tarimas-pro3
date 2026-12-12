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
  });

  @override
  State<Modelador3DTarima> createState() => _Modelador3DTarimaState();
}

class _Modelador3DTarimaState extends State<Modelador3DTarima> {
  double _rotY = 0.65;
  double _rotX = 0.42;

  @override
  Widget build(BuildContext context) {
    final tipoLow = widget.tipoProducto.toLowerCase();
    final esTacon = tipoLow.contains('tacón') || tipoLow.contains('tacon');
    final esHuacal = tipoLow.contains('huacal') || tipoLow.contains('caja');

    return Container(
      height: 255,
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
                    conDiagonales: widget.conDiagonales,
                    hLatPostes: widget.hLatPostes,
                    hLatTravesanos: widget.hLatTravesanos,
                    hLatDiagTipo: widget.hLatDiagTipo,
                    hCabPostes: widget.hCabPostes,
                    hCabTravesanos: widget.hCabTravesanos,
                    hCabDiagTipo: widget.hCabDiagTipo,
                    hTapaTablas: widget.hTapaTablas,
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
                esHuacal
                    ? 'CAD 3D • Lat: ${widget.hLatPostes}P/${widget.hLatTravesanos}T • Cab: ${widget.hCabPostes}P/${widget.hCabTravesanos}T'
                    : (esTacon
                        ? 'CAD 3D • Matriz ${widget.taconesFrontales}x${widget.filasHaciaAtras} tacones'
                        : 'CAD 3D • ${widget.tipoProducto}'),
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
  final bool conDiagonales;
  final int hLatPostes;
  final int hLatTravesanos;
  final String hLatDiagTipo;
  final int hCabPostes;
  final int hCabTravesanos;
  final String hCabDiagTipo;
  final int hTapaTablas;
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
    required this.conDiagonales,
    this.hLatPostes = 3,
    this.hLatTravesanos = 3,
    this.hLatDiagTipo = 'En V (2 por lado)',
    this.hCabPostes = 2,
    this.hCabTravesanos = 3,
    this.hCabDiagTipo = '1 Diagonal (/)',
    this.hTapaTablas = 5,
    required this.rotY,
    required this.rotX,
  });

  void _agregarDiagonalZ(
    List<_Caja3D> piezas, {
    required double x,
    required double w,
    required double y1,
    required double y2,
    required double z1,
    required double z2,
    required double anchoTabla,
    required Color color,
  }) {
    const pasos = 14;
    final dz = (z2 - z1) / pasos;
    final dy = (y2 - y1) / pasos;
    for (int i = 0; i < pasos; i++) {
      final za = z1 + dz * i;
      final zb = z1 + dz * (i + 1);
      final ya = y1 + dy * i;
      final yb = y1 + dy * (i + 1);
      piezas.add(_Caja3D(
        x,
        math.min(ya, yb),
        math.min(za, zb),
        w,
        (yb - ya).abs() + anchoTabla * 0.55,
        (zb - za).abs() + anchoTabla * 0.55,
        color,
      ));
    }
  }

  void _agregarDiagonalX(
    List<_Caja3D> piezas, {
    required double z,
    required double d,
    required double y1,
    required double y2,
    required double x1,
    required double x2,
    required double anchoTabla,
    required Color color,
  }) {
    const pasos = 12;
    final dx = (x2 - x1) / pasos;
    final dy = (y2 - y1) / pasos;
    for (int i = 0; i < pasos; i++) {
      final xa = x1 + dx * i;
      final xb = x1 + dx * (i + 1);
      final ya = y1 + dy * i;
      final yb = y1 + dy * (i + 1);
      piezas.add(_Caja3D(
        math.min(xa, xb),
        math.min(ya, yb),
        z,
        (xb - xa).abs() + anchoTabla * 0.55,
        (yb - ya).abs() + anchoTabla * 0.55,
        d,
        color,
      ));
    }
  }

  void _dibujarPatronDiagonalZ(
    List<_Caja3D> piezas, {
    required String tipoDiag,
    required int postes,
    required double x,
    required double w,
    required double yInf,
    required double ySup,
    required double zIni,
    required double zFin,
    required double anchoTabla,
    required Color color,
  }) {
    if (!conDiagonales || tipoDiag == 'Sin diagonales') return;
    final claros = (postes - 1).clamp(1, 8);
    if (tipoDiag == '1 Diagonal (/)') {
      _agregarDiagonalZ(piezas,
          x: x, w: w, y1: yInf, y2: ySup, z1: zIni, z2: zFin, anchoTabla: anchoTabla, color: color);
    } else if (tipoDiag == '1 Diagonal (\\)') {
      _agregarDiagonalZ(piezas,
          x: x, w: w, y1: ySup, y2: yInf, z1: zIni, z2: zFin, anchoTabla: anchoTabla, color: color);
    } else if (tipoDiag == 'En V (2 por lado)') {
      final zMid = (zIni + zFin) / 2;
      _agregarDiagonalZ(piezas,
          x: x, w: w, y1: ySup, y2: yInf, z1: zIni, z2: zMid, anchoTabla: anchoTabla, color: color);
      _agregarDiagonalZ(piezas,
          x: x, w: w, y1: yInf, y2: ySup, z1: zMid, z2: zFin, anchoTabla: anchoTabla, color: color);
    } else if (tipoDiag == 'En X (Cruz)') {
      _agregarDiagonalZ(piezas,
          x: x, w: w, y1: yInf, y2: ySup, z1: zIni, z2: zFin, anchoTabla: anchoTabla, color: color);
      _agregarDiagonalZ(piezas,
          x: x, w: w, y1: ySup, y2: yInf, z1: zIni, z2: zFin, anchoTabla: anchoTabla, color: color);
    } else if (tipoDiag == 'Todos los claros') {
      final pasoZ = (zFin - zIni) / claros;
      for (int i = 0; i < claros; i++) {
        final za = zIni + i * pasoZ;
        final zb = zIni + (i + 1) * pasoZ;
        _agregarDiagonalZ(piezas,
            x: x,
            w: w,
            y1: i.isEven ? yInf : ySup,
            y2: i.isEven ? ySup : yInf,
            z1: za,
            z2: zb,
            anchoTabla: anchoTabla,
            color: color);
      }
    }
  }

  void _dibujarPatronDiagonalX(
    List<_Caja3D> piezas, {
    required String tipoDiag,
    required int postes,
    required double z,
    required double d,
    required double yInf,
    required double ySup,
    required double xIni,
    required double xFin,
    required double anchoTabla,
    required Color color,
  }) {
    if (!conDiagonales || tipoDiag == 'Sin diagonales') return;
    final claros = (postes - 1).clamp(1, 6);
    if (tipoDiag == '1 Diagonal (/)') {
      _agregarDiagonalX(piezas,
          z: z, d: d, y1: yInf, y2: ySup, x1: xIni, x2: xFin, anchoTabla: anchoTabla, color: color);
    } else if (tipoDiag == '1 Diagonal (\\)') {
      _agregarDiagonalX(piezas,
          z: z, d: d, y1: ySup, y2: yInf, x1: xIni, x2: xFin, anchoTabla: anchoTabla, color: color);
    } else if (tipoDiag == 'En V (2 por lado)') {
      final xMid = (xIni + xFin) / 2;
      _agregarDiagonalX(piezas,
          z: z, d: d, y1: ySup, y2: yInf, x1: xIni, x2: xMid, anchoTabla: anchoTabla, color: color);
      _agregarDiagonalX(piezas,
          z: z, d: d, y1: yInf, y2: ySup, x1: xMid, x2: xFin, anchoTabla: anchoTabla, color: color);
    } else if (tipoDiag == 'En X (Cruz)') {
      _agregarDiagonalX(piezas,
          z: z, d: d, y1: yInf, y2: ySup, x1: xIni, x2: xFin, anchoTabla: anchoTabla, color: color);
      _agregarDiagonalX(piezas,
          z: z, d: d, y1: ySup, y2: yInf, x1: xIni, x2: xFin, anchoTabla: anchoTabla, color: color);
    } else if (tipoDiag == 'Todos los claros') {
      final pasoX = (xFin - xIni) / claros;
      for (int i = 0; i < claros; i++) {
        final xa = xIni + i * pasoX;
        final xb = xIni + (i + 1) * pasoX;
        _agregarDiagonalX(piezas,
            z: z,
            d: d,
            y1: i.isEven ? yInf : ySup,
            y2: i.isEven ? ySup : yInf,
            x1: xa,
            x2: xb,
            anchoTabla: anchoTabla,
            color: color);
      }
    }
  }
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
    final esCajaCerrada = tipoLow.contains('caja');
    final esTacon = tipoLow.contains('tacón') || tipoLow.contains('tacon');

    final List<_Caja3D> piezas = [];
    double yActual = 0.0;

    if (tablasInf > 0) {
      final anchoTablaInf =
          (L / (tablasInf * 1.45)).clamp(tTabla * 1.5, L / tablasInf);
      final pasoInf =
          tablasInf > 1 ? (L - anchoTablaInf) / (tablasInf - 1) : 0.0;
      for (int i = 0; i < tablasInf; i++) {
        final zPos =
            tablasInf == 1 ? -anchoTablaInf / 2 : -L / 2 + i * pasoInf;
        piezas.add(_Caja3D(
            -W / 2, yActual, zPos, W, tTabla, anchoTablaInf, const Color(0xFFC89B6E)));
      }
      yActual += tTabla;
    }

    if ((esTacon || esHuacal) && entrelazarInf) {
      final nEnlaceInf = tablasEnlaceInf.clamp(2, 6);
      final wEnlaceInf = 3.8 * escala;
      final pasoEnlaceInf = (W - wEnlaceInf) / (nEnlaceInf - 1);
      for (int e = 0; e < nEnlaceInf; e++) {
        final xPos = -W / 2 + e * pasoEnlaceInf;
        piezas.add(_Caja3D(
            xPos, yActual, -L / 2, wEnlaceInf, tTabla, L, const Color(0xFFB5835A)));
      }
      yActual += tTabla;
    }

    final cols = taconesFrontales.clamp(2, 6);
    final filas = (esTacon || esHuacal) ? filasHaciaAtras.clamp(2, 6) : 1;
    final wSoporte = ((esTacon || esHuacal) ? 4.0 : 1.75) * escala;
    final pasoX = cols > 1 ? (W - wSoporte) / (cols - 1) : 0.0;

    if (esTacon || esHuacal) {
      final dTacon = 4.0 * escala;
      final pasoZ = filas > 1 ? (L - dTacon) / (filas - 1) : 0.0;
      for (int c = 0; c < cols; c++) {
        final xPos = -W / 2 + c * pasoX;
        for (int f = 0; f < filas; f++) {
          final zPos = -L / 2 + f * pasoZ;
          piezas.add(_Caja3D(
              xPos, yActual, zPos, wSoporte, hTacon, dTacon, const Color(0xFFA47148)));
        }
      }
    } else {
      for (int c = 0; c < cols; c++) {
        final xPos = -W / 2 + c * pasoX;
        piezas.add(_Caja3D(
            xPos, yActual, -L / 2, wSoporte, hTacon, L, const Color(0xFFA47148)));
      }
    }
    yActual += hTacon;

    if ((esTacon || esHuacal) && entrelazarSup) {
      final nEnlaceSup = tablasEnlaceSup.clamp(2, 6);
      final wEnlaceSup = 3.8 * escala;
      final pasoEnlaceSup = (W - wEnlaceSup) / (nEnlaceSup - 1);
      for (int e = 0; e < nEnlaceSup; e++) {
        final xPos = -W / 2 + e * pasoEnlaceSup;
        piezas.add(_Caja3D(
            xPos, yActual, -L / 2, wEnlaceSup, tTabla, L, const Color(0xFFD4A373)));
      }
      yActual += tTabla;
    }

    final nSup = tablasSup.clamp(2, 16);
    final anchoTablaSup = (L / (nSup * 1.32)).clamp(tTabla * 1.2, L / nSup);
    final pasoSup = nSup > 1 ? (L - anchoTablaSup) / (nSup - 1) : 0.0;
    for (int i = 0; i < nSup; i++) {
      final zPos = -L / 2 + i * pasoSup;
      piezas.add(_Caja3D(
          -W / 2, yActual, zPos, W, tTabla, anchoTablaSup, const Color(0xFFE6CCB2)));
    }
    yActual += tTabla;

    if (esHuacal) {
      final hCuerpo = ((altoIn > 0 ? altoIn : 30.0) * escala - yActual)
          .clamp(12.0 * escala, 90.0 * escala);
      final wPoste = 2.2 * escala;
      final tListon = 0.85 * escala;
      final hCinturon = tListon * 2.5;

      // Postes de los 2 Laterales (repartidos a lo largo de L)
      final nPostesLat = hLatPostes.clamp(2, 8);
      final pasoPosteLat = (L - wPoste) / (nPostesLat - 1);
      for (int i = 0; i < nPostesLat; i++) {
        final zP = -L / 2 + i * pasoPosteLat;
        piezas.add(_Caja3D(
            -W / 2, yActual, zP, wPoste, hCuerpo, wPoste, const Color(0xFF9C6644)));
        piezas.add(_Caja3D(W / 2 - wPoste, yActual, zP, wPoste, hCuerpo,
            wPoste, const Color(0xFF9C6644)));
      }

      // Postes intermedios de las 2 Cabeceras (repartidos a lo ancho de W)
      final nPostesCab = hCabPostes.clamp(2, 6);
      if (nPostesCab > 2) {
        final pasoPosteCab = (W - wPoste) / (nPostesCab - 1);
        for (int i = 1; i < nPostesCab - 1; i++) {
          final xP = -W / 2 + i * pasoPosteCab;
          piezas.add(_Caja3D(
              xP, yActual, -L / 2, wPoste, hCuerpo, wPoste, const Color(0xFF9C6644)));
          piezas.add(_Caja3D(xP, yActual, L / 2 - wPoste, wPoste, hCuerpo,
              wPoste, const Color(0xFF9C6644)));
        }
      }

      // Travesaños horizontales de los 2 Laterales
      final nTravLat = (esCajaCerrada ? 8 : hLatTravesanos).clamp(2, 10);
      final hTravLat = esCajaCerrada ? (hCuerpo / nTravLat) * 0.96 : hCinturon;
      final pasoTravLat = (hCuerpo - hTravLat) / (nTravLat - 1);
      for (int i = 0; i < nTravLat; i++) {
        final yT = yActual + i * pasoTravLat;
        piezas.add(_Caja3D(-W / 2, yT, -L / 2, tListon, hTravLat, L,
            const Color(0xFFE6CCB2)));
        piezas.add(_Caja3D(W / 2 - tListon, yT, -L / 2, tListon, hTravLat, L,
            const Color(0xFFE6CCB2)));
      }

      // Travesaños horizontales de las 2 Cabeceras
      final nTravCab = (esCajaCerrada ? 8 : hCabTravesanos).clamp(2, 10);
      final hTravCab = esCajaCerrada ? (hCuerpo / nTravCab) * 0.96 : hCinturon;
      final pasoTravCab = (hCuerpo - hTravCab) / (nTravCab - 1);
      for (int i = 0; i < nTravCab; i++) {
        final yT = yActual + i * pasoTravCab;
        piezas.add(_Caja3D(-W / 2, yT, -L / 2, W, hTravCab, tListon,
            const Color(0xFFDDB892)));
        piezas.add(_Caja3D(-W / 2, yT, L / 2 - tListon, W, hTravCab, tListon,
            const Color(0xFFDDB892)));
      }

      // Diagonales paramétricas en Laterales y Cabeceras
      const colorDiag = Color(0xFFB07D4F);
      final anchoDiag = 2.6 * escala;
      _dibujarPatronDiagonalZ(
        piezas,
        tipoDiag: hLatDiagTipo,
        postes: nPostesLat,
        x: -W / 2 - tListon * 0.3,
        w: tListon,
        yInf: yActual + hCinturon,
        ySup: yActual + hCuerpo - hCinturon,
        zIni: -L / 2 + wPoste,
        zFin: L / 2 - wPoste,
        anchoTabla: anchoDiag,
        color: colorDiag,
      );
      _dibujarPatronDiagonalZ(
        piezas,
        tipoDiag: hLatDiagTipo,
        postes: nPostesLat,
        x: W / 2 - tListon * 0.7,
        w: tListon,
        yInf: yActual + hCinturon,
        ySup: yActual + hCuerpo - hCinturon,
        zIni: -L / 2 + wPoste,
        zFin: L / 2 - wPoste,
        anchoTabla: anchoDiag,
        color: colorDiag,
      );
      _dibujarPatronDiagonalX(
        piezas,
        tipoDiag: hCabDiagTipo,
        postes: nPostesCab,
        z: -L / 2 - tListon * 0.3,
        d: tListon,
        yInf: yActual + hCinturon,
        ySup: yActual + hCuerpo - hCinturon,
        xIni: -W / 2 + wPoste,
        xFin: W / 2 - wPoste,
        anchoTabla: anchoDiag,
        color: colorDiag,
      );

      // Tapa superior del huacal/caja
      final yTapa = yActual + hCuerpo;
      final nTablasTapa =
          (esCajaCerrada ? 8 : hTapaTablas).clamp(0, 16);
      if (nTablasTapa > 0) {
        final anchoTablaTapa =
            (L / (nTablasTapa * (esCajaCerrada ? 1.03 : 1.35)))
                .clamp(tTabla * 1.2, L / nTablasTapa);
        final pasoTapa =
            nTablasTapa > 1 ? (L - anchoTablaTapa) / (nTablasTapa - 1) : 0.0;
        for (int t = 0; t < nTablasTapa; t++) {
          final zT =
              nTablasTapa == 1 ? -anchoTablaTapa / 2 : -L / 2 + t * pasoTapa;
          piezas.add(_Caja3D(-W / 2, yTapa, zT, W, tTabla, anchoTablaTapa,
              const Color(0xFFE6CCB2)));
        }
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

      return Offset(size.width / 2 + x1, size.height * 0.64 - y2);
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
      ..strokeWidth = 0.75;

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
 hLatPostes: hLatPostes,
                      hLatTravesanos: hLatTravesanos,
                      hLatDiagTipo: hLatDiagTipo,
                      hCabPostes: hCabPostes,
                      hCabTravesanos: hCabTravesanos,
                      hCabDiagTipo: hCabDiagTipo,
                      hTapaTablas: hTapaTablas,
