import 'dart:io';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';

String txt(Map<String, dynamic> map, String key, {String def = ''}) {
  final val = map[key];
  if (val == null) return def;
  return val.toString();
}

double numVal(Map<String, dynamic> map, String key, {double def = 0.0}) {
  final val = map[key];
  if (val == null) return def;
  if (val is num) return val.toDouble();
  return double.tryParse(val.toString()) ?? def;
}

class DBHelper {
  static Database? _db;

  static Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _initDB();
    return _db!;
  }

  static Future<String> obtenerRutaBD() async {
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      final docsDir = await getApplicationDocumentsDirectory();
      final carpeta = Directory(join(docsDir.path, 'ERP_Tarimas_Pro'));
      if (!await carpeta.exists()) {
        await carpeta.create(recursive: true);
      }
      return join(carpeta.path, 'erp_tarimas_pro_v1.db');
    }
    final dbPath = await getDatabasesPath();
    return join(dbPath, 'erp_tarimas_pro_v1.db');
  }

  static Future<void> _asegurarTablas(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS ordenes_fabricacion (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        folio TEXT UNIQUE,
        modelo_id INTEGER,
        cantidad REAL,
        fecha TEXT,
        estatus TEXT,
        notas TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS kardex_ajustes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        tipo_inv TEXT,
        item_nombre TEXT,
        movimiento TEXT,
        cantidad REAL,
        fecha TEXT,
        referencia TEXT
      )
    ''');
    final alters = [
      'ALTER TABLE modelos ADD COLUMN stock_terminado REAL DEFAULT 0',
      'ALTER TABLE modelos ADD COLUMN alto_in REAL DEFAULT 0',
      'ALTER TABLE cotizaciones ADD COLUMN alto_in REAL DEFAULT 0',
      'ALTER TABLE cotizaciones ADD COLUMN notas TEXT',
    ];
    for (final sql in alters) {
      try {
        await db.execute(sql);
      } catch (_) {}
    }
  }

  static Future<Database> _initDB() async {
    final path = await obtenerRutaBD();

    final database = await openDatabase(
      path,
      version: 2,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE config (
            id INTEGER PRIMARY KEY,
            nombre_negocio TEXT,
            rfc TEXT,
            direccion TEXT,
            telefono TEXT
          )
        ''');
        await db.insert('config', {
          'id': 1,
          'nombre_negocio': 'SOLUCIONES INTEGRALES E INNOVACIONES',
          'rfc': 'VAAG8208193D5',
          'direccion':
              'Fray Martín de Porres 330, Colonia Padre Nieves, Cortazar, Gto.',
          'telefono': ''
        });

        await db.execute('''
          CREATE TABLE materia_prima (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            codigo TEXT,
            nombre TEXT,
            categoria TEXT,
            grueso_in REAL,
            ancho_in REAL,
            largo_in REAL,
            pies_tablares_unidad REAL,
            costo_pie_tablar REAL,
            costo_unitario REAL,
            stock REAL,
            unidad TEXT
          )
        ''');

        await db.execute('''
          CREATE TABLE modelos (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            codigo TEXT,
            nombre TEXT,
            tipo TEXT,
            largo_in REAL,
            ancho_in REAL,
            alto_in REAL DEFAULT 0,
            costo_total REAL,
            precio_sugerido REAL,
            stock_terminado REAL DEFAULT 0
          )
        ''');

        await db.execute('''
          CREATE TABLE modelo_items (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            modelo_id INTEGER,
            materia_prima_id INTEGER,
            descripcion_pieza TEXT,
            cantidad REAL,
            detalle_corte TEXT,
            subtotal REAL
          )
        ''');

        await db.execute('''
          CREATE TABLE proveedores (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            codigo TEXT UNIQUE,
            nombre TEXT,
            rfc TEXT,
            telefono TEXT,
            contacto TEXT
          )
        ''');

        await db.execute('''
          CREATE TABLE compras (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            folio TEXT UNIQUE,
            proveedor_id INTEGER,
            fecha TEXT,
            estatus TEXT,
            subtotal REAL,
            iva REAL,
            total REAL
          )
        ''');

        await db.execute('''
          CREATE TABLE compra_items (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            compra_id INTEGER,
            materia_prima_id INTEGER,
            cantidad REAL,
            costo_pie_tablar REAL,
            costo_unitario REAL,
            subtotal REAL
          )
        ''');

        await db.execute('''
          CREATE TABLE clientes (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            codigo TEXT UNIQUE,
            nombre TEXT,
            rfc TEXT,
            cp TEXT,
            direccion_fiscal TEXT,
            direccion_entrega TEXT,
            telefono TEXT
          )
        ''');

        await db.execute('''
          CREATE TABLE cotizaciones (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            folio TEXT UNIQUE,
            cliente_nombre TEXT,
            modelo_id INTEGER,
            nombre_proyecto TEXT,
            tipo_producto TEXT,
            largo_in REAL,
            ancho_in REAL,
            alto_in REAL DEFAULT 0,
            fecha TEXT,
            precio_sin_iva REAL,
            iva REAL,
            total_con_iva REAL,
            notas TEXT
          )
        ''');

        await db.execute('''
          CREATE TABLE ventas (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            folio TEXT UNIQUE,
            cliente_id INTEGER,
            fecha TEXT,
            estatus TEXT,
            subtotal REAL,
            iva REAL,
            total REAL
          )
        ''');

        await db.execute('''
          CREATE TABLE venta_items (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            venta_id INTEGER,
            modelo_id INTEGER,
            descripcion TEXT,
            cantidad REAL,
            precio_unitario REAL,
            subtotal REAL
          )
        ''');
      },
    );

    await _asegurarTablas(database);
    return database;
  }

  static Future<Map<String, dynamic>> obtenerConfig() async {
    final db = await database;
    const datosFiscales = {
      'nombre_negocio': 'SOLUCIONES INTEGRALES E INNOVACIONES',
      'rfc': 'VAAG8208193D5',
      'direccion':
          'Fray Martín de Porres 330, Colonia Padre Nieves, Cortazar, Gto.',
      'telefono': '',
    };
    final res = await db.query('config', where: 'id = 1');
    if (res.isNotEmpty) {
      if (txt(res.first, 'rfc') != 'VAAG8208193D5') {
        await db.update('config', datosFiscales, where: 'id = 1');
        return {'id': 1, ...datosFiscales};
      }
      return res.first;
    }
    return datosFiscales;
  }

  static Future<String> obtenerNombreNegocio() async {
    final cfg = await obtenerConfig();
    return txt(cfg, 'nombre_negocio',
        def: 'SOLUCIONES INTEGRALES E INNOVACIONES');
  }

  static Future<String> generarFolioDiario(String tabla) async {
    final db = await database;
    final hoyPrefijo = DateFormat('yyMMdd').format(DateTime.now());
    final res = await db.rawQuery(
      "SELECT COUNT(*) as total FROM $tabla WHERE folio LIKE ?",
      ['$hoyPrefijo.%'],
    );
    final conteo = (res.first['total'] as int? ?? 0) + 1;
    final consecutivo = conteo.toString().padLeft(2, '0');
    return '$hoyPrefijo.$consecutivo';
  }

  static Future<String> generarFolioOF() async {
    final db = await database;
    final res = await db.rawQuery(
      "SELECT folio FROM ordenes_fabricacion WHERE folio LIKE 'OF-%'",
    );
    int maxNum = 0;
    for (final row in res) {
      final f = txt(row, 'folio');
      final partes = f.split('-');
      if (partes.length == 2) {
        final actual = int.tryParse(partes.last) ?? 0;
        if (actual > maxNum) maxNum = actual;
      }
    }
    final siguiente = (maxNum + 1).toString().padLeft(7, '0');
    return 'OF-$siguiente';
  }

  static Future<String> generarCodigoAscendente({
    required String tabla,
    required String prefijo,
    int inicio = 10001,
  }) async {
    final db = await database;
    final res = await db.rawQuery(
      "SELECT codigo FROM $tabla WHERE codigo LIKE ?",
      ['$prefijo-%'],
    );

    int maxNum = inicio - 1;
    for (final row in res) {
      final cod = txt(row, 'codigo');
      final partes = cod.split('-');
      if (partes.length == 2) {
        final numActual = int.tryParse(partes.last) ?? 0;
        if (numActual > maxNum) {
          maxNum = numActual;
        }
      }
    }
    return '$prefijo-${maxNum + 1}';
  }

  static Future<void> cerrarBD() async {
    if (_db != null) {
      await _db!.close();
      _db = null;
    }
  }
}
