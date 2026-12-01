class CalculosMadera {
  /// Convierte entradas con enteros o fracciones como "40", "3/4", "1 1/2", "3 5/8" a decimal
  static double parsearFraccion(String entrada) {
    final limpio = entrada.trim().replaceAll('"', '').replaceAll("'", '');
    if (limpio.isEmpty) return 0.0;

    final directo = double.tryParse(limpio);
    if (directo != null) return directo;

    final partes = limpio.split(RegExp(r'\s+'));
    double total = 0.0;

    for (final parte in partes) {
      if (parte.contains('/')) {
        final frac = parte.split('/');
        if (frac.length == 2) {
          final num = double.tryParse(frac[0].trim()) ?? 0.0;
          final den = double.tryParse(frac[1].trim()) ?? 1.0;
          if (den != 0) {
            total += (num / den);
          }
        }
      } else {
        total += double.tryParse(parte) ?? 0.0;
      }
    }
    return total;
  }

  /// Fórmula estándar de Pies Tablares: (Grueso" x Ancho" x Largo") / 144
  static double calcularPiesTablares({
    required double gruesoIn,
    required double anchoIn,
    required double largoIn,
  }) {
    if (gruesoIn <= 0 || anchoIn <= 0 || largoIn <= 0) return 0.0;
    return (gruesoIn * anchoIn * largoIn) / 144.0;
  }

  /// Costo unitario de una pieza de madera según sus pies tablares
  static double calcularCostoMadera({
    required double piesTablares,
    required double costoPorPieTablar,
  }) {
    return piesTablares * costoPorPieTablar;
  }

  /// Calcula IVA (16%) ADICIONAL sobre un precio base sin IVA (usado en Ventas y Cotizaciones)
  static Map<String, double> calcularImpuestos(double subtotal,
      {double tasaIva = 0.16}) {
    final iva = subtotal * tasaIva;
    final total = subtotal + iva;
    return {
      'subtotal': subtotal,
      'iva': iva,
      'total': total,
    };
  }

  /// Desglosa el IVA (16%) de un importe que YA INCLUYE IVA (usado en Materia Prima y Compras)
  static Map<String, double> desglosarIvaIncluido(double totalConIva,
      {double tasaIva = 0.16}) {
    final subtotal = totalConIva / (1.0 + tasaIva);
    final iva = totalConIva - subtotal;
    return {
      'subtotal': subtotal,
      'iva': iva,
      'total': totalConIva,
    };
  }
}
