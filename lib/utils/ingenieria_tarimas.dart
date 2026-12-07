class IngenieriaTarimas {
  static const Map<String, Map<String, double>> unidadesTransporte = {
    'Camioneta 3.5 Ton (14 ft)': {
      'largo_in': 168.0,
      'ancho_in': 84.0,
      'alto_in': 84.0,
      'tarifa_base_bajio': 1800.0,
    },
    'Camión Rabón (20 ft)': {
      'largo_in': 240.0,
      'ancho_in': 96.0,
      'alto_in': 96.0,
      'tarifa_base_bajio': 3200.0,
    },
    'Camión Torton (24 ft)': {
      'largo_in': 288.0,
      'ancho_in': 98.0,
      'alto_in': 102.0,
      'tarifa_base_bajio': 4500.0,
    },
    'Tráiler Caja Seca 53 ft': {
      'largo_in': 636.0,
      'ancho_in': 100.0,
      'alto_in': 108.0,
      'tarifa_base_bajio': 7800.0,
    },
  };

  /// Calcula cuántas tarimas o huacales caben en la unidad y el flete por pieza
  static Map<String, dynamic> calcularCubicaje({
    required String tipoUnidad,
    required double largoPiezaIn,
    required double anchoPiezaIn,
    required double altoPiezaIn,
    double costoFleteTotal = 0,
  }) {
    final unidad =
        unidadesTransporte[tipoUnidad] ?? unidadesTransporte.values.first;
    final uLargo = unidad['largo_in']!;
    final uAncho = unidad['ancho_in']!;
    final uAlto = unidad['alto_in']!;
    final fleteUsar =
        costoFleteTotal > 0 ? costoFleteTotal : unidad['tarifa_base_bajio']!;

    final l = largoPiezaIn > 0 ? largoPiezaIn : 48.0;
    final a = anchoPiezaIn > 0 ? anchoPiezaIn : 40.0;
    final h = altoPiezaIn > 0 ? altoPiezaIn : 5.5;

    // Acomodo normal vs rotado 90 grados en planta
    final capNormal = (uLargo / l).floor() * (uAncho / a).floor();
    final capRotado = (uLargo / a).floor() * (uAncho / l).floor();
    final piezasPorCama = capNormal > capRotado ? capNormal : capRotado;

    final camasAlto = (uAlto / h).floor().clamp(1, 30);
    final totalPiezas = (piezasPorCama * camasAlto).clamp(1, 5000);
    final fletePorPieza = fleteUsar / totalPiezas;

    return {
      'piezas_por_cama': piezasPorCama,
      'estibas_alto': camasAlto,
      'capacidad_total': totalPiezas,
      'flete_sugerido': fleteUsar,
      'flete_por_pieza': fletePorPieza,
    };
  }

  /// Optimiza cortes sobre tabla madre para minimizar desperdicio
  static Map<String, dynamic> optimizarCorte({
    required double largoTablaMadreIn,
    required double largoCortePrincipalIn,
    double largoCorteSecundarioIn = 4.0, // Ej. tacón de 4"
    double anchoSierraIn = 0.125, // 1/8" por disco de sierra
  }) {
    if (largoTablaMadreIn <= 0 || largoCortePrincipalIn <= 0) {
      return {
        'piezas_principales': 0,
        'sobrante_in': 0.0,
        'piezas_secundarias': 0,
        'desperdicio_final_in': 0.0,
        'aprovechamiento_pct': 0.0,
      };
    }

    int pzasPrincipales = 0;
    double restante = largoTablaMadreIn;
    while (restante >= largoCortePrincipalIn) {
      pzasPrincipales++;
      restante -= (largoCortePrincipalIn + anchoSierraIn);
    }
    if (restante < 0) restante = 0;

    int pzasSecundarias = 0;
    double sobranteFinal = restante;
    if (largoCorteSecundarioIn > 0) {
      while (sobranteFinal >= largoCorteSecundarioIn) {
        pzasSecundarias++;
        sobranteFinal -= (largoCorteSecundarioIn + anchoSierraIn);
      }
      if (sobranteFinal < 0) sobranteFinal = 0;
    }

    final usado = (pzasPrincipales * largoCortePrincipalIn) +
        (pzasSecundarias * largoCorteSecundarioIn);
    final pct = ((usado / largoTablaMadreIn) * 100).clamp(0.0, 100.0);

    return {
      'piezas_principales': pzasPrincipales,
      'sobrante_in': restante,
      'piezas_secundarias': pzasSecundarias,
      'desperdicio_final_in': sobranteFinal,
      'aprovechamiento_pct': pct,
    };
  }
}
