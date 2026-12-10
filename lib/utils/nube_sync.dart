import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../db/db_helper.dart';

class NubeSync {
  static const String supabaseUrl = 'https://supabase.co';
  static const String supabaseKey =
      'sb_publishable_NSa9_LWs9O_N61ZM4ZQ8Bw_Otz7OvW3';

  static bool _inicializado = false;
  static bool _sincronizando = false;
  static Timer? _timerSync;

  static const List<String> _tablasSync = [
    'config',
    'materia_prima',
    'modelos',
    'modelo_items',
    'clientes',
    'proveedores',
    'compras',
    'compra_items',
    'cotizaciones',
    'ordenes_fabricacion',
    'ventas',
    'venta_items',
    'kardex_ajustes',
    'notas_embalaje',
    'catalogo_embalaje',
    'gastos_indirectos',
  ];

  static const Map<String, String> _claveUnica = {
    'materia_prima': 'codigo',
    'modelos': 'codigo',
    'clientes': 'codigo',
    'proveedores': 'codigo',
    'compras': 'folio',
    'cotizaciones': 'folio',
    'ordenes_fabricacion': 'folio',
    'ventas': 'folio',
    'notas_embalaje': 'folio',
    'catalogo_embalaje': 'codigo',
  };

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
    } catch (e) {
      debugPrint('Error iniciando NubeSync: $e');
    }
  }

  static Future<void> sincronizarAhora() async {
    if (!_inicializado || _sincronizando) return;
    _sincronizando = true;
    try {
      final client = Supabase.instance.client;
      final db = await DBHelper.database;

      for (final tabla in _tablasSync) {
        try {
          // 1. Verificar si la tabla existe localmente
          final existeLocal = await db.rawQuery(
            "SELECT name FROM sqlite_master WHERE type='table' AND name=?",
            [tabla],
          );
          if (existeLocal.isEmpty) continue;

          final campoUnico = _claveUnica[tabla];

          // 2. Subir registros locales hacia Supabase
          final locales = await db.query(tabla);
          if (locales.isNotEmpty) {
            if (campoUnico != null) {
              final sinId = locales.map((fila) {
                final copia = Map<String, dynamic>.from(fila);
                copia.remove('id');
                return copia;
              }).toList();
              await client
                  .from(tabla)
                  .upsert(sinId, onConflict: campoUnico);
            } else {
              await client.from(tabla).upsert(locales);
            }
          }

          // 3. Descargar registros remotos hacia SQLite local
          final remotos = await client.from(tabla).select();
          for (final row in remotos) {
            final mapRemoto = Map<String, dynamic>.from(row as Map);
            if (campoUnico != null && mapRemoto[campoUnico] != null) {
              final valUnico = mapRemoto[campoUnico];
              final yaExiste = await db.query(
                tabla,
                columns: ['id'],
                where: '$campoUnico = ?',
                whereArgs: [valUnico],
              );
              if (yaExiste.isNotEmpty) {
                final copiaUpdate = Map<String, dynamic>.from(mapRemoto);
                copiaUpdate.remove('id');
                await db.update(
                  tabla,
                  copiaUpdate,
                  where: '$campoUnico = ?',
                  whereArgs: [valUnico],
                );
              } else {
                await db.insert(
                  tabla,
                  mapRemoto,
                  conflictAlgorithm: ConflictAlgorithm.replace,
                );
              }
            } else {
              await db.insert(
                tabla,
                mapRemoto,
                conflictAlgorithm: ConflictAlgorithm.replace,
              );
            }
          }
        } catch (e) {
          debugPrint('Sync salto tabla $tabla: $e');
        }
      }
    } catch (e) {
      debugPrint('Error general NubeSync: $e');
    } finally {
      _sincronizando = false;
    }
  }
}
