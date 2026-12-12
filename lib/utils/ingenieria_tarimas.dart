import 'dart:math' as math;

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

  /// Convierte pulgadas a centímetros
  static double inToCm(double pulgadas) => pulgadas * 2.54;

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

  /// Calcula cortes desde pieza madre, piezas madre consumidas, PT útiles y PT de merma
  static Map<String, dynamic> calcularCorteDesdeMadre({
    required double grosorIn,
    required double anchoIn,
    required double largoCorteIn,
    required double cantidadPiezas,
    required double largoMadreIn,
    double anchoSierraIn = 0.125,
  }) {
    final g = grosorIn > 0 ? grosorIn : 0.75;
    final a = anchoIn > 0 ? anchoIn : 3.5;
    final lCorte = largoCorteIn > 0 ? largoCorteIn : 40.0;
    final cant = cantidadPiezas > 0 ? cantidadPiezas : 1.0;
    final lMadre = largoMadreIn >= lCorte ? largoMadreIn : lCorte;

    // Cuántos cortes salen de una pieza madre descontando disco de sierra
    int cortesPorMadre = 1;
    if (lMadre > lCorte) {
      cortesPorMadre =
          ((lMadre + anchoSierraIn) / (lCorte + anchoSierraIn)).floor();
      if (cortesPorMadre < 1) cortesPorMadre = 1;
    }

    final piezasMadreUsadas = cant / cortesPorMadre;
    final ptUtil = ((g * a * lCorte) / 144.0) * cant;
    final ptMadreTotal = ((g * a * lMadre) / 144.0) * piezasMadreUsadas;
    final ptMerma = (ptMadreTotal - ptUtil).clamp(0.0, 99999.0);
    final sobrantePorMadreIn =
        (lMadre - (cortesPorMadre * lCorte)).clamp(0.0, lMadre);

    return {
      'cortes_por_madre': cortesPorMadre,
      'piezas_madre_usadas': piezasMadreUsadas,
      'pt_util': ptUtil,
      'pt_merma': ptMerma,
      'pt_total_con_merma': ptUtil + ptMerma,
      'sobrante_por_madre_in': sobrantePorMadreIn,
    };
  }
  /// Optimiza cortes sobre tabla madre para minimizar desperdicio
  static Map<String, dynamic> optimizarCorte({
    required double largoTablaMadreIn,
    required double largoCortePrincipalIn,
    double largoCorteSecundarioIn = 4.0,
    double anchoSierraIn = 0.125,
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

  /// Cálculo estructural de resistencia de carga (kg) y peso propio estimado (kg)
  /// Basado en criterios NDS / ISO 8611 para madera de pino industrial
  static Map<String, dynamic> calcularResistenciaYPeso({
    required String tipoProducto,
    required double largoIn,
    required double anchoIn,
    required double altoIn,
    required int tablasSup,
    required int tablasInf,
    required int taconesFrontales,
    required int filasHaciaAtras,
    required bool entrelazarSup,
    required bool entrelazarInf,
    required bool conDiagonales,
    bool accPostesEsquina = false,
    double accAlturaPosteIn = 30.0,
    bool accLarguerosSup = false,
    double piesTablaresCotizados = 0.0,
    double grosorPromedioIn = 0.75,
    double anchoTablaPromedioIn = 3.5,
  }) {
    final l = largoIn > 0 ? largoIn : 48.0;
    final w = anchoIn > 0 ? anchoIn : 40.0;
    final h = altoIn > 0 ? altoIn : 30.0;
    final tipoLow = tipoProducto.toLowerCase();
    final esHuacal = tipoLow.contains('huacal') || tipoLow.contains('caja');
    final esTacon = tipoLow.contains('tacón') || tipoLow.contains('tacon');

    double ptTotal = piesTablaresCotizados;
    if (ptTotal <= 0) {
      final t = grosorPromedioIn > 0 ? grosorPromedioIn : 0.75;
      final a = anchoTablaPromedioIn > 0 ? anchoTablaPromedioIn : 3.5;
      final ptSup = tablasSup * ((t * a * w) / 144.0);
      final ptInf = tablasInf * ((t * a * w) / 144.0);
      final ptSoportes = esTacon
          ? (taconesFrontales * filasHaciaAtras * ((3.5 * 4.0 * 4.0) / 144.0))
          : (taconesFrontales * ((1.75 * 3.5 * l) / 144.0));
      final ptEnlace =
          ((entrelazarSup ? 3 : 0) + (entrelazarInf ? 2 : 0)) * ((t * a * l) / 144.0);
      ptTotal = ptSup + ptInf + ptSoportes + ptEnlace;

      if (!esHuacal && accPostesEsquina) {
        final hPoste = accAlturaPosteIn.clamp(12.0, 84.0);
        ptTotal += 4 * ((3.5 * 3.5 * hPoste) / 144.0);
        if (accLarguerosSup) {
          ptTotal += (2 * ((0.75 * 3.5 * l) / 144.0)) +
              (2 * ((0.75 * 3.5 * w) / 144.0));
        }
      }

      if (esHuacal) {
        final perimetro = 2 * (l + w);
        final ptPostes = 4 * ((1.75 * 3.5 * h) / 144.0);
        final ptCinturones = 3 * ((t * a * perimetro) / 144.0);
        final ptForro = (tipoLow.contains('caja') ? 0.95 : 0.55) *
            ((t * perimetro * h) / 144.0);
        final ptTapa = (t * w * l) / 144.0;
        final ptDiag = conDiagonales
            ? (4 * ((t * a * math.sqrt(l * l + h * h)) / 144.0))
            : 0.0;
        ptTotal += ptPostes + ptCinturones + ptForro + ptTapa + ptDiag;
      }
    }

    final pesoMaderaKg = ptTotal * 1.22;
    final pesoTotalKg = (pesoMaderaKg * 1.035).clamp(4.0, 850.0);

    final nApoyos = taconesFrontales.clamp(2, 6);
    final claroLibreIn = w / (nApoyos - 1);
    final tEff = grosorPromedioIn.clamp(0.5, 2.0);
    final aEff = anchoTablaPromedioIn.clamp(2.5, 6.0);

    final moduloSeccionTotal =
        tablasSup.clamp(2, 16) * ((aEff * tEff * tEff) / 6.0);
    double cargaDinamicaKg =
        ((moduloSeccionTotal * 1150.0 * 4.0) / claroLibreIn) * 0.4536;

    if (esTacon) {
      final factorMatriz = (filasHaciaAtras / 3.0).clamp(0.75, 1.45);
      cargaDinamicaKg *= factorMatriz;
      if (entrelazarSup) cargaDinamicaKg *= 1.18;
      if (entrelazarInf) cargaDinamicaKg *= 1.12;
    } else {
      cargaDinamicaKg *= 1.15;
    }

    cargaDinamicaKg = cargaDinamicaKg.clamp(250.0, 3500.0);

    final factorBaseInf = tablasInf >= 3 ? 2.8 : (tablasInf > 0 ? 2.4 : 2.0);
    final cargaEstaticaKg =
        (cargaDinamicaKg * factorBaseInf).clamp(600.0, 9500.0);
    final cargaRackKg =
        (cargaDinamicaKg * (esTacon && !entrelazarInf ? 0.55 : 0.68))
            .clamp(180.0, 2200.0);

    double cargaApilamientoKg = 0.0;
    if (esHuacal || accPostesEsquina) {
      final hRef = esHuacal ? h : accAlturaPosteIn;
      final factorEsbeltez = (48.0 / hRef.clamp(12.0, 96.0)).clamp(0.45, 1.35);
      cargaApilamientoKg = 950.0 * factorEsbeltez * (conDiagonales ? 1.40 : 1.0);
      if (l >= 60) cargaApilamientoKg *= 1.25;
      cargaApilamientoKg = cargaApilamientoKg.clamp(300.0, 4000.0);
    }

    return {
      'pt_estimados': ptTotal,
      'peso_kg': pesoTotalKg,
      'carga_dinamica_kg': cargaDinamicaKg,
      'carga_estatica_kg': cargaEstaticaKg,
      'carga_rack_kg': cargaRackKg,
      'carga_apilamiento_kg': cargaApilamientoKg,
      'es_huacal': esHuacal,
    };
  }
}
