class CalculosMadera {
  /// Convierte textos como "3/4", "1 1/2" o "2.5" a número decimal en pulgadas.
  static double parsearFraccion(String texto) {
    final limpio = texto.trim();
    if (limpio.isEmpty) return 0.0;

    try {
      // Caso mixto: "1 1/2"
      if (limpio.contains(' ') && limpio.contains('/')) {
        final partes = limpio.split(' ');
        final entero = double.parse(partes[0]);
        final frac = partes[1].split('/');
        return entero + (double.parse(frac[0]) / double.parse(frac[1]));
      }
      // Caso fracción simple: "3/4"
      if (limpio.contains('/')) {
        final frac = limpio.split('/');
        final den = double.parse(frac[1]);
        if (den == 0) return 0.0;
        return double.parse(frac[0]) / den;
      }
      // Caso decimal o entero normal
      return double.parse(limpio);
    } catch (_) {
      return 0.0;
    }
  }

  /// Calcula los Pies Tablares (PT) de una pieza cuyas medidas están en PULGADAS.
  /// Fórmula estándar: (Grueso" * Ancho" * Largo") / 144
  static double calcularPiesTablares({
    required double gruesoIn,
    required double anchoIn,
    required double largoIn,
    double cantidad = 1.0,
  }) {
    if (gruesoIn <= 0 || anchoIn <= 0 || largoIn <= 0 || cantidad <= 0) {
      return 0.0;
    }
    return ((gruesoIn * anchoIn * largoIn) / 144.0) * cantidad;
  }

  /// Calcula el costo total de la madera según los pies tablares y su costo por PT.
  static double calcularCostoMadera({
    required double piesTablares,
    required double costoPorPieTablar,
  }) {
    return piesTablares * costoPorPieTablar;
  }

  /// Desglosa Subtotal, IVA (16%) y Total.
  static Map<String, double> calcularImpuestos(double subtotal) {
    final iva = subtotal * 0.16;
    final total = subtotal + iva;
    return {
      'subtotal': subtotal,
      'iva': iva,
      'total': total,
    };
  }
}
