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
  final int cantSoportes;
  final int tablasSoporte;
  final GlobalKey? boundaryKey;

  const Modelador3DTarima({
    super.key,
    required this.tipoProducto,
    required this.largoIn,
    required this.anchoIn,
    this.altoIn = 0,
    this.tablasSup = 7,
    this.tablasInf = 3,
    this.cantSoportes = 9,
    this.tablasSoporte = 3,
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
    final largo = widget.largoIn > 0 ? widget.largoIn : 48.0;
    final ancho = widget.anchoIn > 0 ? widget.anchoIn : 40.0;
    final alto = widget.altoIn > 0 ? widget.altoIn : (esHuacal ? 36.0 : 5.5);

    final largoCm = (largo * 2.54).toStringAsFixed(1);
    final anchoCm = (ancho * 2.54).toStringAsFixed(1);
    final altoCm = (alto * 2.54).toStringAsFixed(1);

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
                        '${largo.toStringAsFixed(1)}" x ${ancho.toStringAsFixed(1)}"${esHuacal ? ' x ${alto.toStringAsFixed(1)}"' : ''} ($largoCm x $anchoCm${esHuacal ? ' x $altoCm' : ''} cm)',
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
                    cantSoportes: widget.cantSoportes.clamp(2, 16),
                    tablasSoporte: widget.tablasSoporte.clamp(0, 6),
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
                _leyendaColor(const Color(0xFFA66E38), 'Soporte/Tacón'),
                _leyendaColor(const Color(0xFF7A4922), 'Cama Inf.'),
                const Text('Gira 360°',
                    style: TextStyle(fontSize: 10.5, color: Colors.black54)),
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
  final bool conVetas;
  final bool esSelloHT;
  _Caja3D(
    this.x1,
    this.y1,
    this.z1,
    this.x2,
    this.y2,
    this.z2,
    this.colorBase, {
    this.conVetas = true,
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
  final int cantSoportes;
  final int tablasSoporte;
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
    required this.cantSoportes,
    required this.tablasSoporte,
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

    final L = largo * escala;
    final W = ancho * escala;
    final H = (esHuacal ? alto : 5.5) * escala;

    final halfL = L / 2;
    final halfW = W / 2;
    final expOffset = vistaExplosiva ? 15.0 * zoom : 0.0;
    final baseZ = (esHuacal ? -H / 2 : -H * 0.75) - expOffset;

    final grosorTabla = math.max(2.6, 0.75 * escala);
    final altoSoporte = math.max(6.5, 3.75 * escala);

    final colSup =
        esReciclada ? const Color(0xFFC19A6B) : const Color(0xFFDEB178);
    final colSupAlt =
        esReciclada ? const Color(0xFFA87E52) : const Color(0xFFD2A164);
    final colSop =
        esReciclada ? const Color(0xFF8C6239) : const Color(0xFFA66E38);
    final colSoporteIntermedio =
        esReciclada ? const Color(0xFF9E7043) : const Color(0xFFC68B53);
    final colInf =
        esReciclada ? const Color(0xFF6B4423) : const Color(0xFF7A4922);
    final colHuacal = const Color(0xFFCCA068);

    // 1. Cama inferior (si tablasInf > 0)
    if (tablasInf > 0) {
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
    }

    final zSoporteInf =
        (tablasInf > 0 ? baseZ + grosorTabla : baseZ) + expOffset;
    final zSoporteSup = zSoporteInf + altoSoporte;

    // 2. Estructura central: Tacones configurables (ej. 6, 9, 12) o Barrotes (2, 3, 4)
    if (esTacon) {
      final taconL = L * 0.13;
      final taconW = W * 0.13;
      final colsX = cantSoportes <= 6 ? 2 : (cantSoportes <= 9 ? 3 : 4);
      final filasY = (cantSoportes / colsX).ceil().clamp(2, 4);

      final xs = List.generate(
        colsX,
        (ix) => -halfL + ix * (L - taconL) / (colsX - 1),
      );
      final ys = List.generate(
        filasY,
        (iy) => -halfW + iy * (W - taconW) / (filasY - 1),
      );

      int colocados = 0;
      for (int ix = 0; ix < xs.length; ix++) {
        for (int iy = 0; iy < ys.length; iy++) {
          if (colocados >= cantSoportes) break;
          colocados++;
          final x = xs[ix];
          final y = ys[iy];
          final ponerSello = mostrarSelloHT && ix == 0 && iy == 0;
          cajas.add(_Caja3D(
            x,
            y,
            zSoporteInf,
            x + taconL,
            y + taconW,
            zSoporteSup,
            colSop,
            esSelloHT: ponerSello,
          ));
        }
      }
    } else {
      final numBarrotes = cantSoportes.clamp(2, 6);
      final barroteW = math.max(4.5, 1.75 * escala);
      final ys = List.generate(
        numBarrotes,
        (iy) => -halfW + iy * (W - barroteW) / (numBarrotes - 1),
      );

      for (int iy = 0; iy < ys.length; iy++) {
        final y = ys[iy];
        if (esResaque) {
          final seg = L * 0.24;
          cajas.add(_Caja3D(-halfL, y, zSoporteInf, -halfL + seg, y + barroteW,
              zSoporteSup, colSop));
          cajas.add(_Caja3D(
            -seg / 2,
            y,
            zSoporteInf,
            seg / 2,
            y + barroteW,
            zSoporteSup,
            colSop,
            esSelloHT: mostrarSelloHT && iy == 0,
          ));
          cajas.add(_Caja3D(halfL - seg, y, zSoporteInf, halfL, y + barroteW,
              zSoporteSup, colSop));
          cajas.add(_Caja3D(-halfL, y, zSoporteSup - grosorTabla * 0.9, halfL,
              y + barroteW, zSoporteSup, colSop));
        } else {
          cajas.add(_Caja3D(
            -halfL,
            y,
            zSoporteInf,
            halfL,
            y + barroteW,
            zSoporteSup,
            colSop,
            esSelloHT: mostrarSelloHT && iy == 0,
          ));
        }
      }
    }

    // 2B. Tablas de Soporte / Largueros intermedios (entre soportes y cama superior)
    double zActual = zSoporteSup;
    if (tablasSoporte > 0) {
      final zSoporteInter = zActual + (expOffset * 0.55);
      final anchoSop = math.max(4.5, 2.2 * escala);
      for (int i = 0; i < tablasSoporte; i++) {
        final yPos = -halfW +
            (tablasSoporte == 1
                ? (W - anchoSop) / 2
                : i * (W - anchoSop) / (tablasSoporte - 1));
        cajas.add(_Caja3D(
          -halfL,
          yPos,
          zSoporteInter,
          halfL,
          yPos + anchoSop,
          zSoporteInter + grosorTabla * 0.9,
          colSoporteIntermedio,
        ));
      }
      zActual = zSoporteInter + grosorTabla * 0.9;
    }

    final zCamaSup = zActual + expOffset;

    // 3. Cama superior (tablasSup)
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
        i % 2 == 0 ? colSup : colSupAlt,
      ));
    }

    // 4. Paredes y tapa si es Huacal
    if (esHuacal) {
      final zBaseHuacal = zCamaSup + grosorTabla + (expOffset * 0.6);
      final zTopeHuacal = zBaseHuacal + (H - (5.5 * escala));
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
      final altoDuela = (zTopeHuacal - zBaseHuacal) / (niveles * 1.55);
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

      if (conTapaHuacal) {
        final zTapa = zTopeHuacal + (expOffset * 0.8);
        for (int i = 0; i < 5; i++) {
          final yPos = -halfW + i * (W - anchoTablaSup) / 4;
          cajas.add(_Caja3D(
            -halfL,
            yPos,
            zTapa,
            halfL,
            yPos + anchoTablaSup,
            zTapa + grosorTabla,
            colSup,
          ));
        }
      }
    }
class _Caja3D {
  final double x1, y1, z1, x2, y2, z2;
  final Color colorBase;
  final bool conVetas;
  final bool esSelloHT;
  _Caja3D(
    this.x1,
    this.y1,
    this.z1,
    this.x2,
    this.y2,
    this.z2,
    this.colorBase, {
    this.conVetas = true,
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
  final int cantSoportes;
  final int tablasSoporte;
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
    required this.cantSoportes,
    required this.tablasSoporte,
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

    final L = largo * escala;
    final W = ancho * escala;
    final H = (esHuacal ? alto : 5.5) * escala;

    final halfL = L / 2;
    final halfW = W / 2;
    final expOffset = vistaExplosiva ? 15.0 * zoom : 0.0;
    final baseZ = (esHuacal ? -H / 2 : -H * 0.75) - expOffset;

    final grosorTabla = math.max(2.6, 0.75 * escala);
    final altoSoporte = math.max(6.5, 3.75 * escala);

    final colSup =
        esReciclada ? const Color(0xFFC19A6B) : const Color(0xFFDEB178);
    final colSupAlt =
        esReciclada ? const Color(0xFFA87E52) : const Color(0xFFD2A164);
    final colSop =
        esReciclada ? const Color(0xFF8C6239) : const Color(0xFFA66E38);
    final colSoporteIntermedio =
        esReciclada ? const Color(0xFF9E7043) : const Color(0xFFC68B53);
    final colInf =
        esReciclada ? const Color(0xFF6B4423) : const Color(0xFF7A4922);
    final colHuacal = const Color(0xFFCCA068);

    // 1. Cama inferior (si tablasInf > 0)
    if (tablasInf > 0) {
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
    }

    final zSoporteInf =
        (tablasInf > 0 ? baseZ + grosorTabla : baseZ) + expOffset;
    final zSoporteSup = zSoporteInf + altoSoporte;

    // 2. Estructura central: Tacones configurables (ej. 6, 9, 12) o Barrotes (2, 3, 4)
    if (esTacon) {
      final taconL = L * 0.13;
      final taconW = W * 0.13;
      final colsX = cantSoportes <= 6 ? 2 : (cantSoportes <= 9 ? 3 : 4);
      final filasY = (cantSoportes / colsX).ceil().clamp(2, 4);

      final xs = List.generate(
        colsX,
        (ix) => -halfL + ix * (L - taconL) / (colsX - 1),
      );
      final ys = List.generate(
        filasY,
        (iy) => -halfW + iy * (W - taconW) / (filasY - 1),
      );

      int colocados = 0;
      for (int ix = 0; ix < xs.length; ix++) {
        for (int iy = 0; iy < ys.length; iy++) {
          if (colocados >= cantSoportes) break;
          colocados++;
          final x = xs[ix];
          final y = ys[iy];
          final ponerSello = mostrarSelloHT && ix == 0 && iy == 0;
          cajas.add(_Caja3D(
            x,
            y,
            zSoporteInf,
            x + taconL,
            y + taconW,
            zSoporteSup,
            colSop,
            esSelloHT: ponerSello,
          ));
        }
      }
    } else {
      final numBarrotes = cantSoportes.clamp(2, 6);
      final barroteW = math.max(4.5, 1.75 * escala);
      final ys = List.generate(
        numBarrotes,
        (iy) => -halfW + iy * (W - barroteW) / (numBarrotes - 1),
      );

      for (int iy = 0; iy < ys.length; iy++) {
        final y = ys[iy];
        if (esResaque) {
          final seg = L * 0.24;
          cajas.add(_Caja3D(-halfL, y, zSoporteInf, -halfL + seg, y + barroteW,
              zSoporteSup, colSop));
          cajas.add(_Caja3D(
            -seg / 2,
            y,
            zSoporteInf,
            seg / 2,
            y + barroteW,
            zSoporteSup,
            colSop,
            esSelloHT: mostrarSelloHT && iy == 0,
          ));
          cajas.add(_Caja3D(halfL - seg, y, zSoporteInf, halfL, y + barroteW,
              zSoporteSup, colSop));
          cajas.add(_Caja3D(-halfL, y, zSoporteSup - grosorTabla * 0.9, halfL,
              y + barroteW, zSoporteSup, colSop));
        } else {
          cajas.add(_Caja3D(
            -halfL,
            y,
            zSoporteInf,
            halfL,
            y + barroteW,
            zSoporteSup,
            colSop,
            esSelloHT: mostrarSelloHT && iy == 0,
          ));
        }
      }
    }

    // 2B. Tablas de Soporte / Largueros intermedios (entre soportes y cama superior)
    double zActual = zSoporteSup;
    if (tablasSoporte > 0) {
      final zSoporteInter = zActual + (expOffset * 0.55);
      final anchoSop = math.max(4.5, 2.2 * escala);
      for (int i = 0; i < tablasSoporte; i++) {
        final yPos = -halfW +
            (tablasSoporte == 1
                ? (W - anchoSop) / 2
                : i * (W - anchoSop) / (tablasSoporte - 1));
        cajas.add(_Caja3D(
          -halfL,
          yPos,
          zSoporteInter,
          halfL,
          yPos + anchoSop,
          zSoporteInter + grosorTabla * 0.9,
          colSoporteIntermedio,
        ));
      }
      zActual = zSoporteInter + grosorTabla * 0.9;
    }

    final zCamaSup = zActual + expOffset;

    // 3. Cama superior (tablasSup)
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
        i % 2 == 0 ? colSup : colSupAlt,
      ));
    }

    // 4. Paredes y tapa si es Huacal
    if (esHuacal) {
      final zBaseHuacal = zCamaSup + grosorTabla + (expOffset * 0.6);
      final zTopeHuacal = zBaseHuacal + (H - (5.5 * escala));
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
      final altoDuela = (zTopeHuacal - zBaseHuacal) / (niveles * 1.55);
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

      if (conTapaHuacal) {
        final zTapa = zTopeHuacal + (expOffset * 0.8);
        for (int i = 0; i < 5; i++) {
          final yPos = -halfW + i * (W - anchoTablaSup) / 4;
          cajas.add(_Caja3D(
            -halfL,
            yPos,
            zTapa,
            halfL,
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

    final pL1 = proyectar(-halfL, halfW + 10, baseZ);
    final pL2 = proyectar(halfL, halfW + 10, baseZ);
    final paintCota = Paint()
      ..color = const Color(0xFF1B5E20)
      ..strokeWidth = 1.1;
    canvas.drawLine(pL1, pL2, paintCota);

    final tpL = TextPainter(
      text: TextSpan(
        text:
            'L: ${largo.toStringAsFixed(1)}" (${(largo * 2.54).toStringAsFixed(0)}cm) | A: ${ancho.toStringAsFixed(1)}" (${(ancho * 2.54).toStringAsFixed(0)}cm)',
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
