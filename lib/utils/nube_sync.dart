import 'dart:async';
import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../db/db_helper.dart';

class NubeSync {
  static const String supabaseUrl = 'https://supabase.co';
  static const String supabaseKey =
      'sb_publishable_NSa9_LWs9O_N61ZM4ZQ8Bw_Otz7OvW3';

  static bool _inicializado = false;
  static Timer? _timerSync;

  static const List<String> _tablasSync = [
    'materia_prima',
    'modelos',
    'modelo_items',
    'clientes',
    'proveedores',
    'compras',
    'compra_items',
    'ordenes_fabricacion',
    'ventas',
    'venta_items',
    'notas_embalaje',
    'catalogo_embalaje',
    'gastos_indirectos',
  ];

  static Future<void> iniciar() async {
    if (_inicializado) return;
    try {
      await Supabase.initialize(
        url: supabaseUrl,
        anonKey: supabaseKey,
      );
      _inicializado = true;
      await sincronizarAhora();

      _timerSync?.cancel();
      _timerSync = Timer.periodic(
        const Duration(seconds: 12),
        (_) => sincronizarAhora(),
      );
    } catch (_) {}
  }

  static Future<void> sincronizarAhora() async {
    if (!_inicializado) return;
    try {
      final client = Supabase.instance.client;
      final db = await DBHelper.database;

      for (final tabla in _tablasSync) {
        try {
          final locales = await db.query(tabla);
          if (locales.isNotEmpty) {
            await client.from(tabla).upsert(locales);
          }

          final remotos = await client.from(tabla).select();
          for (final row in remotos) {
            final mapRemoto = Map<String, dynamic>.from(row as Map);
            await db.insert(
              tabla,
              mapRemoto,
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
        } catch (_) {}
      }
    } catch (_) {}
  }
}
