import 'dart:async';
import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../db/db_helper.dart';

class NubeSync {
  static const String _projectRef = 'vxmoyvshjgccnbumftpl';
  static const String supabaseUrl = 'https://$_projectRef.supabase.co';

  static const String supabaseKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InZ4bW95dnNoamdjY25idW1mdHBsIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTYzNDM5ODAsImV4cCI6MjExMTkxOTk4MH0.w0QGdB4jj4ovgMdin-GOuAxI7ySjsgt4TvNq1W-pwe8';

  static bool _inicializado = false;
  static bool _sincronizando = false;
  static Timer? _timerSync;
  static String ultimoEstado = 'Sin sincronizar aún';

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
    'cotizacion_items',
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
    'gastos_indirectos': 'folio',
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
        const Duration(seconds: 20),
        (_) => sincronizarAhora(),
      );
    } catch (e) {
      ultimoEstado = 'Error init: $e';
    }
  }

  static Future<Map<String, dynamic>> _filtrarColumnasLocales(
    Database db,
    String tabla,
    Map<String, dynamic> fila,
  ) async {
    final info = await db.rawQuery('PRAGMA table_info($tabla)');
    final colsValidas = info.map((c) => c['name'].toString()).toSet();
    final limpio = <String, dynamic>{};
    fila.forEach((k, v) {
      if (colsValidas.contains(k)) {
        limpio[k] = v;
      }
    });
    return limpio;
  }

  static Future<void> _subirConRespaldoColumna(
    SupabaseClient client,
    String tabla,
    List<Map<String, dynamic>> filas,
    String? campoUnico,
  ) async {
    if (filas.isEmpty) return;
    try {
      if (campoUnico != null) {
        await client.from(tabla).upsert(filas, onConflict: campoUnico);
      } else {
        await client.from(tabla).upsert(filas);
      }
    } catch (e) {
      final msg = e.toString();
      final match =
          RegExp(r"Could not find the '([^']+)' column").firstMatch(msg);
      if (match != null) {
        final colFaltante = match.group(1)!;
        final recortadas = filas.map((f) {
          final c = Map<String, dynamic>.from(f);
          c.remove(colFaltante);
          return c;
        }).toList();
        await _subirConRespaldoColumna(client, tabla, recortadas, campoUnico);
      } else if (filas.length > 1) {
        // Si falla el lote, intenta fila por fila para no perder las demás
        for (final f in filas) {
          try {
            await _subirConRespaldoColumna(client, tabla, [f], campoUnico);
          } catch (_) {}
        }
      } else {
        rethrow;
      }
    }
  }

  static Future<String> sincronizarAhora({BuildContext? context}) async {
    if (!_inicializado) {
      await iniciar();
    }
    if (!_inicializado) {
      if (context != null && context.mounted) {
        _mostrarAviso(context, ultimoEstado, esError: true);
      }
      return ultimoEstado;
    }
    if (_sincronizando) return 'Sincronización en curso...';

    _sincronizando = true;
    int subidos = 0;
    int bajados = 0;
    final List<String> errores = [];

    try {
      final client = Supabase.instance.client;
      final db = await DBHelper.database;

      for (final tabla in _tablasSync) {
        try {
          final existeLocal = await db.rawQuery(
            "SELECT name FROM sqlite_master WHERE type='table' AND name=?",
            [tabla],
          );
          if (existeLocal.isEmpty) continue;

          final campoUnico = _claveUnica[tabla];

          // 1. SUBIR DATOS LOCALES -> SUPABASE
          final locales = await db.query(tabla);
          if (locales.isNotEmpty) {
            final preparar = locales.map((fila) {
              final copia = Map<String, dynamic>.from(fila);
              if (campoUnico != null) copia.remove('id');
              return copia;
            }).toList();
            await _subirConRespaldoColumna(client, tabla, preparar, campoUnico);
            subidos += locales.length;
          }

          // 2. DESCARGAR DATOS SUPABASE -> LOCAL
          final remotos = await client.from(tabla).select();
          for (final row in remotos) {
            final mapRemoto = await _filtrarColumnasLocales(
              db,
              tabla,
              Map<String, dynamic>.from(row as Map),
            );

            if (campoUnico != null &&
                mapRemoto[campoUnico] != null &&
                mapRemoto[campoUnico].toString().trim().isNotEmpty) {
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
                final copiaInsert = Map<String, dynamic>.from(mapRemoto);
                copiaInsert.remove('id');
                await db.insert(
                  tabla,
                  copiaInsert,
                  conflictAlgorithm: ConflictAlgorithm.ignore,
                );
              }
            } else {
              await db.insert(
                tabla,
                mapRemoto,
                conflictAlgorithm: ConflictAlgorithm.replace,
              );
            }
            bajados++;
          }
        } catch (e) {
          errores.add('$tabla: $e');
        }
      }

      if (errores.isNotEmpty) {
        ultimoEstado = 'Parcial (↑$subidos ↓$bajados) | ${errores.first}';
      } else {
        ultimoEstado = 'Nube OK: ↑$subidos subidos, ↓$bajados descargados';
      }
    } catch (e) {
      ultimoEstado = 'Error red: $e';
    } finally {
      _sincronizando = false;
    }

    if (context != null && context.mounted) {
      _mostrarAviso(context, ultimoEstado, esError: errores.isNotEmpty);
    }
    return ultimoEstado;
  }

  static void _mostrarAviso(BuildContext context, String msg,
      {bool esError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(fontSize: 12)),
        backgroundColor: esError ? Colors.red.shade800 : Colors.green.shade800,
        duration: const Duration(seconds: 6),
      ),
    );
  }
}
