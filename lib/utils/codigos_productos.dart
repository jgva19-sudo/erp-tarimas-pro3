import '../database/db_helper.dart';

class CodigosProductos {
  static const Map<String, String> tiposProducto = {
    'TT': 'Tarima de Tacón',
    'TBL': 'Tarima Barrote Liso',
    'TBR': 'Tarima Barrote Resaque',
    'THUA': 'Huacal de Madera',
    'TREC': 'Tarima Reciclada',
  };

  static String detectarPrefijo(String tipoONombre) {
    final t = tipoONombre.toUpperCase();
    if (t.contains('TACON') || t.contains('TACÓN') || t.startsWith('TT')) {
      return 'TT';
    }
    if (t.contains('RESAQUE') || t.startsWith('TBR')) {
      return 'TBR';
    }
    if (t.contains('LISO') || t.contains('BARROTE') || t.startsWith('TBL')) {
      return 'TBL';
    }
    if (t.contains('HUACAL') || t.startsWith('THUA')) {
      return 'THUA';
    }
    if (t.contains('RECICLADA') || t.startsWith('TREC')) {
      return 'TREC';
    }
    return 'TT';
  }

  static Future<String> siguienteCodigo(String prefijo) async {
    final db = await DBHelper.database;
    final pref = prefijo.toUpperCase().trim();

    int maxNum = 1000000;
    for (final tabla in ['productos', 'modelos']) {
      try {
        final res = await db.rawQuery(
          "SELECT codigo FROM $tabla WHERE UPPER(codigo) LIKE ?",
          ['$pref-%'],
        );
        for (final r in res) {
          final cod = (r['codigo'] ?? '').toString().toUpperCase();
          final partes = cod.split('-');
          if (partes.length == 2) {
            final n = int.tryParse(partes.last) ?? 0;
            if (n > maxNum) maxNum = n;
          }
        }
      } catch (_) {}
    }

    return '$pref-${maxNum + 1}';
  }
}
