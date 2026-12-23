import 'dart:io';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';

String txt(Map<String, dynamic> map, String key, {String def = ''}) {
  final val = map[key];
  if (val == null) return def;
  final str = val.toString().trim();
  return str.isEmpty ? def : str;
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

    await db.execute('''
      CREATE TABLE IF NOT EXISTS gastos_indirectos (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        folio TEXT UNIQUE,
        categoria TEXT,
        concepto TEXT,
        proveedor TEXT,
        fecha TEXT,
        subtotal REAL,
        iva REAL,
        total REAL,
        tiene_factura INTEGER DEFAULT 1
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS notas_embalaje (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        folio TEXT UNIQUE,
        fecha TEXT,
        modo_encabezado TEXT,
        emisor_id INTEGER,
        de_parte_de TEXT,
        receptor_nombre TEXT,
        receptor_direccion TEXT,
        hora_salida TEXT,
        hora_arribo TEXT,
        observaciones TEXT,
        items_json TEXT,
        certificado_id INTEGER DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS certificados_tratamiento (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nombre TEXT,
        folio_cert TEXT,
        fecha TEXT,
        ruta_archivo TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS catalogo_embalaje (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        codigo TEXT UNIQUE,
        descripcion TEXT,
        unidad TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS cotizacion_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        cotizacion_id INTEGER,
        cotizacion_folio TEXT,
        mp_codigo TEXT,
        mp_nombre TEXT,
        detalle_corte TEXT,
        cantidad REAL DEFAULT 1,
        pt_total REAL DEFAULT 0,
        pt_merma REAL DEFAULT 0,
        largo_madre_in REAL DEFAULT 96,
        costo_unitario REAL DEFAULT 0,
        subtotal REAL DEFAULT 0,
        es_auto INTEGER DEFAULT 1
      )
    ''');

    final alters = [
      'ALTER TABLE modelos ADD COLUMN stock_terminado REAL DEFAULT 0',
      'ALTER TABLE modelos ADD COLUMN alto_in REAL DEFAULT 0',
      'ALTER TABLE clientes ADD COLUMN regimen_fiscal TEXT DEFAULT \'601 - General de Ley Personas Morales\'',
      'ALTER TABLE clientes ADD COLUMN uso_cfdi TEXT DEFAULT \'G01 - Adquisición de mercancías\'',
      'ALTER TABLE ventas ADD COLUMN cliente_nombre TEXT',
      'ALTER TABLE ventas ADD COLUMN cliente_rfc TEXT',
      'ALTER TABLE ventas ADD COLUMN cliente_cp TEXT',
      'ALTER TABLE ventas ADD COLUMN direccion_entrega TEXT',
      'ALTER TABLE ventas ADD COLUMN regimen_receptor TEXT DEFAULT \'601 - General de Ley Personas Morales\'',
      'ALTER TABLE ventas ADD COLUMN uso_cfdi TEXT DEFAULT \'G01 - Adquisición de mercancías\'',
      'ALTER TABLE ventas ADD COLUMN forma_pago TEXT DEFAULT \'03 - Transferencia electrónica de fondos\'',
      'ALTER TABLE ventas ADD COLUMN metodo_pago TEXT DEFAULT \'PUE - Pago en una sola exhibición\'',
      'ALTER TABLE ventas ADD COLUMN uuid_sat TEXT DEFAULT \'\'',
      'ALTER TABLE cotizaciones ADD COLUMN alto_in REAL DEFAULT 0',
      'ALTER TABLE cotizaciones ADD COLUMN notas TEXT',
      'ALTER TABLE cotizaciones ADD COLUMN cantidad_lote REAL DEFAULT 1',
      'ALTER TABLE cotizaciones ADD COLUMN mano_obra REAL DEFAULT 0',
      'ALTER TABLE cotizaciones ADD COLUMN costo_materiales REAL DEFAULT 0',
      'ALTER TABLE cotizaciones ADD COLUMN total_pt REAL DEFAULT 0',
      'ALTER TABLE cotizaciones ADD COLUMN transporte REAL DEFAULT 0',
      'ALTER TABLE cotizaciones ADD COLUMN certificacion REAL DEFAULT 0',
      'ALTER TABLE cotizaciones ADD COLUMN utilidad_pct REAL DEFAULT 30',
      'ALTER TABLE cotizaciones ADD COLUMN precio_propuesto REAL DEFAULT 0',
      'ALTER TABLE cotizaciones ADD COLUMN condiciones_pago TEXT',
      'ALTER TABLE cotizaciones ADD COLUMN config_diseno TEXT',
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
      version: 3,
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
            codigo TEXT UNIQUE,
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
            codigo TEXT UNIQUE,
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
            regimen_fiscal TEXT DEFAULT '601 - General de Ley Personas Morales',
            uso_cfdi TEXT DEFAULT 'G01 - Adquisición de mercancías',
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
            cantidad_lote REAL DEFAULT 1,
            largo_in REAL,
            ancho_in REAL,
            alto_in REAL DEFAULT 0,
            total_pt REAL DEFAULT 0,
            costo_materiales REAL DEFAULT 0,
            mano_obra REAL DEFAULT 0,
            transporte REAL DEFAULT 0,
            certificacion REAL DEFAULT 0,
            utilidad_pct REAL DEFAULT 30,
            precio_propuesto REAL DEFAULT 0,
            fecha TEXT,
            precio_sin_iva REAL,
            iva REAL,
            total_con_iva REAL,
condiciones_pago TEXT,
config_diseno TEXT,
notas TEXT
)
''');
await db.execute('''
CREATE TABLE ventas (
id INTEGER PRIMARY KEY AUTOINCREMENT,
folio TEXT UNIQUE,
cliente_id INTEGER DEFAULT 0,
cliente_nombre TEXT,
cliente_rfc TEXT,
cliente_cp TEXT,
direccion_entrega TEXT,
regimen_receptor TEXT DEFAULT '601 - General de Ley Personas Morales',
uso_cfdi TEXT DEFAULT 'G01 - Adquisición de mercancías',
forma_pago TEXT DEFAULT '03 - Transferencia electrónica de fondos',
metodo_pago TEXT DEFAULT 'PUE - Pago en una sola exhibición',
uuid_sat TEXT DEFAULT '',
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
return {'id': 1, ...datosFiscales, 'telefono': txt(res.first, 'telefono')};
}
return res.first;
}
return datosFiscales;
}
static Future obtenerNombreNegocio() async {
final cfg = await obtenerConfig();
return txt(cfg, 'nombre_negocio',
def: 'SOLUCIONES INTEGRALES E INNOVACIONES');
}
static Future generarFolioDiario(String tabla) async {
final db = await database;
final hoyPrefijo = DateFormat('ddMMyy').format(DateTime.now());
final res = await db.rawQuery(
"SELECT COUNT(*) as total FROM $tabla WHERE folio LIKE ?",
['$hoyPrefijo.%'],
);
final conteo = (res.first['total'] as int? ?? 0) + 1;
final consecutivo = conteo.toString().padLeft(2, '0');
return '$hoyPrefijo.$consecutivo';
}
static Future generarFolioOF() async {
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
final siguiente = (maxNum + 1).toString().padLeft(5, '0');
return 'OF-$siguiente';
}
static Future<Map<String, double>> obtenerInversionMaterialActual() async {
final db = await database;
final resMP = await db.rawQuery('''
SELECT SUM(COALESCE(stock, 0) * COALESCE(costo_unitario, 0)) AS total_mp
FROM materia_prima
WHERE stock > 0
''');
final resPT = await db.rawQuery('''
SELECT SUM(
COALESCE(m.stock_terminado, 0) * COALESCE(
(SELECT SUM(COALESCE(mi.subtotal, 0)) FROM modelo_items mi WHERE mi.modelo_id = m.id),
m.costo_total,
0
)
) AS total_pt
FROM modelos m
WHERE m.stock_terminado > 0
''');
final double totalMP = numVal(resMP.first, 'total_mp');
final double totalPT = numVal(resPT.first, 'total_pt');
return {
'materia_prima': totalMP,
'producto_terminado': totalPT,
'inversion_total': totalMP + totalPT,
};
}
static Future<Map<String, dynamic>> obtenerDesgloseInversionMaterial() async {
final db = await database;
final desgloseMP = await db.rawQuery('''
SELECT
codigo,
nombre,
stock,
unidad,
costo_unitario,
(COALESCE(stock, 0) * COALESCE(costo_unitario, 0)) AS inversion
FROM materia_prima
WHERE stock > 0
ORDER BY inversion DESC
''');
final desglosePT = await db.rawQuery('''
SELECT
m.codigo,
m.nombre,
m.stock_terminado AS stock,
COALESCE(
(SELECT SUM(COALESCE(mi.subtotal, 0)) FROM modelo_items mi WHERE mi.modelo_id = m.id),
m.costo_total,
0
) AS costo_material_unitario,
(COALESCE(m.stock_terminado, 0) * COALESCE(
(SELECT SUM(COALESCE(mi.subtotal, 0)) FROM modelo_items mi WHERE mi.modelo_id = m.id),
m.costo_total,
0
)) AS inversion
FROM modelos m
WHERE m.stock_terminado > 0
ORDER BY inversion DESC
''');
return {
'materias_primas': desgloseMP,
'productos_terminados': desglosePT,
};
}
static Future cerrarBD() async {
if (_db != null) {
await _db!.close();
_db = null;
}
}
}
