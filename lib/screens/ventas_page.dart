import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../db/db_helper.dart';
import '../utils/calculos_madera.dart';
import '../utils/generador_pdf.dart';
import '../utils/nube_sync.dart';
import '../utils/respaldo_helper.dart';
import '../utils/whatsapp_helper.dart';
import 'catalogos_page.dart';
import 'estadisticas_page.dart';
import 'gastos_page.dart';

class VentasPage extends StatefulWidget {
  const VentasPage({super.key});

  @override
  State<VentasPage> createState() => _VentasPageState();
}

class _VentasPageState extends State<VentasPage> {
  List<Map<String, dynamic>> _ventas = [];
  bool _cargando = true;

  static const List<String> _formasPagoSat = [
    '03 - Transferencia electrónica de fondos',
    '01 - Efectivo',
    '02 - Cheque nominativo',
    '99 - Por definir',
  ];

  static const List<String> _metodosPagoSat = [
    'PUE - Pago en una sola exhibición',
    'PPD - Pago en parcialidades o diferido',
  ];

  static const List<String> _usosCfdiSat = [
    'G01 - Adquisición de mercancías',
    'G03 - Gastos en general',
    'S01 - Sin efectos fiscales',
    'CP01 - Pagos',
  ];

  @override
  void initState() {
    super.initState();
    _cargarVentas();
  }
  Future<void> _asegurarTablasVentas() async {
    final db = await DBHelper.database;
    await db.execute('''
      CREATE TABLE IF NOT EXISTS ventas (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        folio TEXT,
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
      CREATE TABLE IF NOT EXISTS venta_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        venta_id INTEGER,
        modelo_id INTEGER,
        descripcion TEXT,
        cantidad REAL,
        precio_unitario REAL,
        subtotal REAL
      )
    ''');

    final colsVentas = [
      "ALTER TABLE ventas ADD COLUMN folio TEXT DEFAULT ''",
      "ALTER TABLE ventas ADD COLUMN cliente_id INTEGER DEFAULT 0",
      "ALTER TABLE ventas ADD COLUMN cliente_nombre TEXT DEFAULT ''",
      "ALTER TABLE ventas ADD COLUMN cliente_rfc TEXT DEFAULT ''",
      "ALTER TABLE ventas ADD COLUMN cliente_cp TEXT DEFAULT ''",
      "ALTER TABLE ventas ADD COLUMN direccion_entrega TEXT DEFAULT ''",
      "ALTER TABLE ventas ADD COLUMN regimen_receptor TEXT DEFAULT '601 - General de Ley Personas Morales'",
      "ALTER TABLE ventas ADD COLUMN uso_cfdi TEXT DEFAULT 'G01 - Adquisición de mercancías'",
      "ALTER TABLE ventas ADD COLUMN forma_pago TEXT DEFAULT '03 - Transferencia electrónica de fondos'",
      "ALTER TABLE ventas ADD COLUMN metodo_pago TEXT DEFAULT 'PUE - Pago en una sola exhibición'",
      "ALTER TABLE ventas ADD COLUMN uuid_sat TEXT DEFAULT ''",
      "ALTER TABLE ventas ADD COLUMN fecha TEXT DEFAULT ''",
      "ALTER TABLE ventas ADD COLUMN estatus TEXT DEFAULT 'PENDIENTE PAGO'",
      "ALTER TABLE ventas ADD COLUMN subtotal REAL DEFAULT 0",
      "ALTER TABLE ventas ADD COLUMN iva REAL DEFAULT 0",
      "ALTER TABLE ventas ADD COLUMN total REAL DEFAULT 0",
    ];
    for (final sql in colsVentas) {
      try {
        await db.execute(sql);
      } catch (_) {}
    }

    final colsItems = [
      "ALTER TABLE venta_items ADD COLUMN venta_id INTEGER DEFAULT 0",
      "ALTER TABLE venta_items ADD COLUMN modelo_id INTEGER",
      "ALTER TABLE venta_items ADD COLUMN descripcion TEXT DEFAULT ''",
      "ALTER TABLE venta_items ADD COLUMN cantidad REAL DEFAULT 0",
      "ALTER TABLE venta_items ADD COLUMN precio_unitario REAL DEFAULT 0",
      "ALTER TABLE venta_items ADD COLUMN subtotal REAL DEFAULT 0",
    ];
    for (final sql in colsItems) {
      try {
        await db.execute(sql);
      } catch (_) {}
    }
  }

  Future<int> _insertarSeguro(
      String tabla, Map<String, dynamic> datosPropuestos) async {
    final db = await DBHelper.database;
    final info = await db.rawQuery('PRAGMA table_info($tabla)');
    final Map<String, dynamic> datosLimpios = {};

    for (final col in info) {
      final nombreCol = col['name'].toString();
      if (nombreCol == 'id') continue;
      if (datosPropuestos.containsKey(nombreCol)) {
        datosLimpios[nombreCol] = datosPropuestos[nombreCol];
      } else if ((col['notnull'] as int? ?? 0) == 1 && col['dflt_value'] == null) {
        final tipo = col['type'].toString().toUpperCase();
        datosLimpios[nombreCol] =
            (tipo.contains('INT') || tipo.contains('REAL')) ? 0 : '';
      }
    }
    return await db.insert(tabla, datosLimpios);
  }
  Future<void> _cargarVentas() async {
    try {
      await _asegurarTablasVentas();
      final db = await DBHelper.database;
      final data = await db.query('ventas', orderBy: 'id DESC');
      if (mounted) {
        setState(() {
          _ventas = data;
          _cargando = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _cargando = false);
      }
    }
  }

  Future<void> _abrirAsistenteCfdiSat(Map<String, dynamic> venta) async {
    await _asegurarTablasVentas();
    final db = await DBHelper.database;
    final cfg = await DBHelper.obtenerConfig();
    final items = await db
        .query('venta_items', where: 'venta_id = ?', whereArgs: [venta['id']]);

    final uuidCtrl = TextEditingController(text: txt(venta, 'uuid_sat'));
    final nombreFiscalReceptor = txt(venta, 'cliente_nombre')
        .toUpperCase()
        .replaceAll(
            RegExp(
                r',?\s*(S\.?A\.?\s*DE\s*C\.?V\.?|S\.?\s*DE\s*R\.?L\.?\s*DE\s*C\.?V\.?|S\.?C\.?|A\.?C\.?)$'),
            '')
        .trim();

    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Datos CFDI 4.0 Portal SAT — Venta #${txt(venta, 'folio')}',
                  style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1B5E20))),
              const Text(
                'Toca cualquier dato para copiarlo y pegarlo directo en sat.gob.mx:',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const Divider(),
              _filaCopiable(ctx, 'Emisor RFC',
                  txt(cfg, 'rfc', def: 'VAAG8208193D5')),
              _filaCopiable(ctx, 'Régimen Emisor',
                  '612 - Personas Físicas con Actividades Empresariales y Profesionales'),
              _filaCopiable(ctx, 'Lugar Expedición (C.P.)', '38300'),
              const Divider(),
              _filaCopiable(ctx, 'Receptor RFC', txt(venta, 'cliente_rfc')),
              _filaCopiable(
                  ctx, 'Nombre Fiscal (Sin régimen)', nombreFiscalReceptor),
              _filaCopiable(
                  ctx, 'C.P. Fiscal Receptor', txt(venta, 'cliente_cp')),
              _filaCopiable(
                  ctx, 'Régimen Receptor', txt(venta, 'regimen_receptor')),
              _filaCopiable(ctx, 'Uso de CFDI', txt(venta, 'uso_cfdi')),
              _filaCopiable(ctx, 'Forma de Pago', txt(venta, 'forma_pago')),
              _filaCopiable(ctx, 'Método de Pago', txt(venta, 'metodo_pago')),
              const Divider(),
              const Text('CONCEPTOS CFDI 4.0 (Claves SAT automáticas):',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              ...items.map((it) {
                final desc = txt(it, 'descripcion');
                final esServicioEmb =
                    desc.toUpperCase().contains('SERVICIO EMBALAJE');
                final claveSat = esServicioEmb
                    ? 'ClaveProdServ: 78121500 (Servicios de embalaje) | ClaveUnidad: E48 (Unidad de servicio) | ObjImp: 02'
                    : 'ClaveProdServ: 24112700 (Palets o tarimas) | ClaveUnidad: H87 (Pieza) | ObjImp: 02';
                final cant = numVal(it, 'cantidad').toStringAsFixed(0);
                final pUnit = numVal(it, 'precio_unitario').toStringAsFixed(2);
                final sub = numVal(it, 'subtotal').toStringAsFixed(2);
                return Card(
                  color: Colors.green.shade50,
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(claveSat,
                            style: const TextStyle(
                                fontSize: 11, fontWeight: FontWeight.bold)),
                        Text(
                            'Cant: $cant | Desc: $desc | ValUnit: \$$pUnit | Importe: \$$sub',
                            style: const TextStyle(fontSize: 12)),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            icon: const Icon(Icons.copy, size: 16),
                            label: const Text('Copiar Descripción'),
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: desc));
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                const SnackBar(
                                    content: Text('Descripción copiada')),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
              const SizedBox(height: 6),
              Text(
                'Subtotal: \$${numVal(venta, 'subtotal').toStringAsFixed(2)} | IVA 16%: \$${numVal(venta, 'iva').toStringAsFixed(2)} | TOTAL: \$${numVal(venta, 'total').toStringAsFixed(2)}',
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              const Divider(),
              TextField(
                controller: uuidCtrl,
                decoration: const InputDecoration(
                  labelText: 'Folio Fiscal / UUID Timbrado (Opcional)',
                  helperText:
                      'Pégalo aquí cuando la timbres en el SAT para marcarla como FACTURADA',
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.verified),
                  label: const Text('Guardar Folio Fiscal (UUID)'),
                  onPressed: () async {
                    await db.update(
                      'ventas',
                      {'uuid_sat': uuidCtrl.text.trim().toUpperCase()},
                      where: 'id = ?',
                      whereArgs: [venta['id']],
                    );
                    await NubeSync.sincronizarAhora();
                    if (ctx.mounted) Navigator.pop(ctx);
                    _cargarVentas();
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
  Widget _filaCopiable(BuildContext ctx, String etiqueta, String valor) {
    return InkWell(
      onTap: () {
        if (valor.isEmpty) return;
        Clipboard.setData(ClipboardData(text: valor));
        ScaffoldMessenger.of(ctx).showSnackBar(
          SnackBar(
            content: Text('$etiqueta copiado: $valor'),
            duration: const Duration(seconds: 1),
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(
              child: RichText(
                text: TextSpan(
                  style: const TextStyle(color: Colors.black87, fontSize: 13),
                  children: [
                    TextSpan(
                        text: '$etiqueta: ',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    TextSpan(text: valor.isEmpty ? '(Sin dato)' : valor),
                  ],
                ),
              ),
            ),
            const Icon(Icons.copy, size: 16, color: Color(0xFF1B5E20)),
          ],
        ),
      ),
    );
  }
  Future<void> _nuevaVenta() async {
    await _asegurarTablasVentas();
    final db = await DBHelper.database;
    final clientes = await db.query('clientes', orderBy: 'nombre ASC');
    final modelos = await db.query('modelos', orderBy: 'codigo ASC');

    int? clienteSelId =
        clientes.isNotEmpty ? (clientes.first['id'] as int) : null;
    final clienteCtrl = TextEditingController(
        text: clientes.isNotEmpty ? txt(clientes.first, 'nombre') : '');
    final rfcCtrl = TextEditingController(
        text: clientes.isNotEmpty ? txt(clientes.first, 'rfc') : '');
    final cpCtrl = TextEditingController(
        text: clientes.isNotEmpty ? txt(clientes.first, 'cp') : '');
    final dirCtrl = TextEditingController(
        text: clientes.isNotEmpty
            ? txt(clientes.first, 'direccion_entrega')
            : '');

    String regimenReceptor = clientes.isNotEmpty
        ? txt(clientes.first, 'regimen_fiscal',
            def: '601 - General de Ley Personas Morales')
        : '601 - General de Ley Personas Morales';
    String usoCfdiSel = clientes.isNotEmpty
        ? txt(clientes.first, 'uso_cfdi', def: _usosCfdiSat.first)
        : _usosCfdiSat.first;
    if (!_usosCfdiSat.contains(usoCfdiSel)) usoCfdiSel = _usosCfdiSat.first;

    String formaPagoSel = _formasPagoSat.first;
    String metodoPagoSel = _metodosPagoSat.first;

    int? modeloId = modelos.isNotEmpty ? (modelos.first['id'] as int) : null;
    final descManualCtrl = TextEditingController(
      text: modelos.isNotEmpty
          ? '${txt(modelos.first, 'codigo')} - ${txt(modelos.first, 'nombre')}'
          : 'Tarima de madera estándar',
    );
    final cantCtrl = TextEditingController(text: '10');
    final precioUnitCtrl = TextEditingController(
      text: modelos.isNotEmpty
          ? numVal(modelos.first, 'precio_sugerido').toStringAsFixed(2)
          : '180.00',
    );
    List<Map<String, dynamic>> partidas = [];
    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateSheet) {
          double subtotal = 0;
          for (final p in partidas) {
            subtotal += numVal(p, 'subtotal');
          }
          final imp = CalculosMadera.calcularImpuestos(subtotal);

          return Padding(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 16,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Nueva Nota de Venta / Pre-Factura CFDI',
                      style:
                          TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  if (clientes.isNotEmpty)
                    DropdownButtonFormField<int>(
                      value: clienteSelId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                          labelText: 'Seleccionar Cliente Registrado'),
                      items: clientes.map((c) {
                        return DropdownMenuItem<int>(
                          value: c['id'] as int,
                          child: Text('${txt(c, 'codigo')} - ${txt(c, 'nombre')}'),
                        );
                      }).toList(),
                      onChanged: (v) {
                        final cli = clientes.firstWhere((e) => e['id'] == v);
                        setStateSheet(() {
                          clienteSelId = v;
                          clienteCtrl.text = txt(cli, 'nombre');
                          rfcCtrl.text = txt(cli, 'rfc');
                          cpCtrl.text = txt(cli, 'cp');
                          dirCtrl.text = txt(cli, 'direccion_entrega');
                          regimenReceptor = txt(cli, 'regimen_fiscal',
                              def: '601 - General de Ley Personas Morales');
                          final uCli = txt(cli, 'uso_cfdi');
                          if (_usosCfdiSat.contains(uCli)) {
                            usoCfdiSel = uCli;
                          }
                        });
                      },
                    ),
                  TextField(
                      controller: clienteCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Cliente / Razón Social *')),
                  Row(
                    children: [
                      Expanded(
                          flex: 2,
                          child: TextField(
                              controller: rfcCtrl,
                              decoration:
                                  const InputDecoration(labelText: 'RFC'))),
                      const SizedBox(width: 8),
                      Expanded(
                          child: TextField(
                              controller: cpCtrl,
                              decoration:
                                  const InputDecoration(labelText: 'C.P.'))),
                    ],
                  ),
                  TextField(
                      controller: dirCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Dirección de Entrega')),
                  DropdownButtonFormField<String>(
                    value: usoCfdiSel,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Uso de CFDI'),
                    items: _usosCfdiSat.map((u) {
                      return DropdownMenuItem<String>(value: u, child: Text(u));
                    }).toList(),
                    onChanged: (v) => setStateSheet(() => usoCfdiSel = v!),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: formaPagoSel,
                          isExpanded: true,
                          decoration:
                              const InputDecoration(labelText: 'Forma Pago'),
                          items: _formasPagoSat.map((f) {
                            return DropdownMenuItem<String>(
                                value: f, child: Text(f));
                          }).toList(),
                          onChanged: (v) =>
                              setStateSheet(() => formaPagoSel = v!),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: metodoPagoSel,
                          isExpanded: true,
                          decoration:
                              const InputDecoration(labelText: 'Método Pago'),
                          items: _metodosPagoSat.map((m) {
                            return DropdownMenuItem<String>(
                                value: m, child: Text(m));
                          }).toList(),
                          onChanged: (v) =>
                              setStateSheet(() => metodoPagoSel = v!),
                        ),
                      ),
                    ],
                  ),
                  const Divider(),
                  if (modelos.isNotEmpty)
                    DropdownButtonFormField<int>(
                      value: modeloId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                          labelText: 'Elegir Modelo Guardado (Opcional)'),
                      items: modelos.map((m) {
                        final disp = numVal(m, 'stock_terminado');
                        return DropdownMenuItem<int>(
                          value: m['id'] as int,
                          child: Text(
                              '${txt(m, 'codigo')} - ${txt(m, 'nombre')} (Disp: ${disp.toStringAsFixed(0)})'),
                        );
                      }).toList(),
                      onChanged: (v) {
                        final sel = modelos.firstWhere((e) => e['id'] == v);
                        setStateSheet(() {
                          modeloId = v;
                          descManualCtrl.text =
                              '${txt(sel, 'codigo')} - ${txt(sel, 'nombre')}';
                          precioUnitCtrl.text =
                              numVal(sel, 'precio_sugerido').toStringAsFixed(2);
                        });
                      },
                    ),
                  TextField(
                    controller: descManualCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Concepto / Producto a Vender'),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: cantCtrl,
                          keyboardType: TextInputType.number,
                          decoration:
                              const InputDecoration(labelText: 'Cantidad'),
                          onChanged: (_) => setStateSheet(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: precioUnitCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: const InputDecoration(
                              labelText: 'Precio Unit. (\$)'),
                          onChanged: (_) => setStateSheet(() {}),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_circle,
                            color: Color(0xFF1B5E20), size: 36),
                        tooltip: 'Agregar partida',
                        onPressed: () {
                          final cant = double.tryParse(cantCtrl.text) ?? 0;
                          final pUnit =
                              double.tryParse(precioUnitCtrl.text) ?? 0;
                          if (cant <= 0 || descManualCtrl.text.trim().isEmpty) {
                            return;
                          }
                          setStateSheet(() {
                            partidas.add({
                              'modelo_id': modeloId,
                              'descripcion': descManualCtrl.text.trim(),
                              'cantidad': cant,
                              'precio_unitario': pUnit,
                              'subtotal': cant * pUnit,
                            });
                          });
                        },
                      ),
                    ],
                  ),
                  ...partidas.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final p = entry.value;
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                          '${numVal(p, 'cantidad').toStringAsFixed(0)}x ${txt(p, 'descripcion')}'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                              '\$${numVal(p, 'subtotal').toStringAsFixed(2)}'),
                          IconButton(
                            icon: const Icon(Icons.delete,
                                color: Colors.red, size: 18),
                            onPressed: () =>
                                setStateSheet(() => partidas.removeAt(idx)),
                          ),
                        ],
                      ),
                    );
                  }),
                  const Divider(),
                  Text('Subtotal: \$${imp['subtotal']!.toStringAsFixed(2)}'),
                  Text('IVA (16%): \$${imp['iva']!.toStringAsFixed(2)}'),
                  Text('TOTAL: \$${imp['total']!.toStringAsFixed(2)}',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () async {
                        if (partidas.isEmpty) {
                          final cantAuto = double.tryParse(cantCtrl.text) ?? 0;
                          final pUnitAuto =
                              double.tryParse(precioUnitCtrl.text) ?? 0;
                          if (cantAuto > 0 &&
                              descManualCtrl.text.trim().isNotEmpty) {
                            partidas.add({
                              'modelo_id': modeloId,
                              'descripcion': descManualCtrl.text.trim(),
                              'cantidad': cantAuto,
                              'precio_unitario': pUnitAuto,
                              'subtotal': cantAuto * pUnitAuto,
                            });
                          } else {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(
                                content: Text(
                                    'Escribe una cantidad mayor a 0 y una descripción.'),
                                backgroundColor: Colors.orange,
                              ),
                            );
                            return;
                          }
                        }

                        try {
                          await _asegurarTablasVentas();
                          double subFinal = 0;
                          for (final p in partidas) {
                            subFinal += numVal(p, 'subtotal');
                          }
                          final impFinal =
                              CalculosMadera.calcularImpuestos(subFinal);

                          final folio =
                              'V-${DateFormat('yyMMddHHmm').format(DateTime.now())}';
                          final fecha =
                              DateFormat('yyyy-MM-dd').format(DateTime.now());
                          final nomCli = clienteCtrl.text.trim().isEmpty
                              ? 'VENTA MOSTRADOR / GENERAL'
                              : clienteCtrl.text.trim();

                          final ventaId = await _insertarSeguro('ventas', {
                            'folio': folio,
                            'cliente_id': clienteSelId ?? 0,
                            'cliente_nombre': nomCli,
                            'cliente_rfc': rfcCtrl.text.trim().toUpperCase(),
                            'cliente_cp': cpCtrl.text.trim(),
                            'direccion_entrega': dirCtrl.text.trim(),
                            'regimen_receptor': regimenReceptor,
                            'uso_cfdi': usoCfdiSel,
                            'forma_pago': formaPagoSel,
                            'metodo_pago': metodoPagoSel,
                            'uuid_sat': '',
                            'fecha': fecha,
                            'estatus': 'PENDIENTE PAGO',
                            'subtotal': impFinal['subtotal'],
                            'iva': impFinal['iva'],
                            'total': impFinal['total'],
                          });

                          final List<String> lineasMsg = [];
                          for (final p in partidas) {
                            await _insertarSeguro('venta_items', {
                              'venta_id': ventaId,
                              'modelo_id': p['modelo_id'],
                              'descripcion': p['descripcion'],
                              'cantidad': p['cantidad'],
                              'precio_unitario': p['precio_unitario'],
                              'subtotal': p['subtotal'],
                            });

                            if (p['modelo_id'] != null) {
                              try {
                                await db.rawUpdate(
                                  'UPDATE modelos SET stock_terminado = MAX(0, COALESCE(stock_terminado, 0) - ?) WHERE id = ?',
                                  [p['cantidad'], p['modelo_id']],
                                );
                              } catch (_) {}
                            }
                            lineasMsg.add(
                                '• ${numVal(p, 'cantidad').toStringAsFixed(0)}x ${txt(p, 'descripcion')}');
                          }

                          await NubeSync.sincronizarAhora();
                          if (ctx.mounted) Navigator.pop(ctx);
                          await _cargarVentas();

                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                    'Nota de Venta #$folio emitida con éxito.'),
                                backgroundColor: const Color(0xFF1B5E20),
                              ),
                            );
                            await WhatsAppHelper.enviarReporte(
                              context,
                              '🚚 *NOTA DE VENTA / SALIDA DE TARIMAS*\n'
                              'Folio: *#$folio*\n'
                              'Cliente: $nomCli\n'
                              'RFC: ${rfcCtrl.text.trim().toUpperCase()} | Uso: $usoCfdiSel\n'
                              'Fecha: $fecha\n\n'
                              '*Detalle:*\n${lineasMsg.join('\n')}\n\n'
                              'Subtotal: \$${impFinal['subtotal']!.toStringAsFixed(2)}\n'
                              'IVA: \$${impFinal['iva']!.toStringAsFixed(2)}\n'
                              'Total a Cobrar: *\$${impFinal['total']!.toStringAsFixed(2)}*',
                            );
                          }
                        } catch (e) {
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(
                                content: Text('Error al emitir venta: $e'),
                                backgroundColor: Colors.red,
                              ),
                            );
                          }
                        }
                      },
                      child: const Text('Generar Venta y Descontar Inventario'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
  Future<void> _marcarPagada(Map<String, dynamic> venta) async {
    final db = await DBHelper.database;
    await db.update('ventas', {'estatus': 'PAGADA'},
        where: 'id = ?', whereArgs: [venta['id']]);
    await NubeSync.sincronizarAhora();
    _cargarVentas();
  }

  Future<void> _procesarPdfVenta(
    Map<String, dynamic> venta, {
    required bool compartirDirecto,
  }) async {
    final db = await DBHelper.database;
    final items = await db
        .query('venta_items', where: 'venta_id = ?', whereArgs: [venta['id']]);
    await GeneradorPdf.imprimirVenta(
      venta,
      items,
      compartirDirecto: compartirDirecto,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ventas y Facturación SAT'),
        actions: [
          IconButton(
            icon: const Icon(Icons.receipt_long),
            tooltip: 'Gastos Indirectos (Luz, Renta, Gasolina)',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const GastosPage(),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.bar_chart),
            tooltip: 'Estadísticas Compras vs Ventas y Utilidad Neta',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const EstadisticasPage(),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.contacts),
            tooltip: 'Catálogo Clientes y Proveedores',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const CatalogosPage(tabInicial: 0),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.cloud_upload),
            tooltip: 'Respaldo de Datos',
            onPressed: () => RespaldoHelper.mostrarMenuRespaldo(context),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _nuevaVenta,
        icon: const Icon(Icons.point_of_sale),
        label: const Text('Nueva Venta'),
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _ventas.isEmpty
              ? const Center(child: Text('No hay ventas registradas.'))
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 80),
                  itemCount: _ventas.length,
                  itemBuilder: (ctx, i) {
                    final v = _ventas[i];
                    final pendiente = txt(v, 'estatus') != 'PAGADA';
                    final totalTxt = numVal(v, 'total').toStringAsFixed(2);
                    final uuidTxt = txt(v, 'uuid_sat');
                    return Card(
                      margin: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Venta #${txt(v, 'folio')} - ${txt(v, 'cliente_nombre')}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            Text(
                              'Fecha: ${txt(v, 'fecha')} | Total: \$$totalTxt | ${txt(v, 'estatus')}'
                              '${uuidTxt.isNotEmpty ? '\n✔ CFDI Timbrado: $uuidTxt' : '\n⏳ Pendiente de Facturar en SAT'}',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: uuidTxt.isNotEmpty
                                    ? const Color(0xFF1B5E20)
                                    : Colors.black87,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                if (pendiente) ...[
                                  Expanded(
                                    child: OutlinedButton(
                                      onPressed: () => _marcarPagada(v),
                                      child: const Text('Cobrar',
                                          style: TextStyle(fontSize: 11)),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                ],
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () => _abrirAsistenteCfdiSat(v),
                                    child: const Text('CFDI SAT',
                                        style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold)),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () => _procesarPdfVenta(v,
                                        compartirDirecto: false),
                                    child: const Text('Ver PDF',
                                        style: TextStyle(fontSize: 11)),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: ElevatedButton(
                                    onPressed: () => _procesarPdfVenta(v,
                                        compartirDirecto: true),
                                    child: const Text('Enviar PDF',
                                        style: TextStyle(fontSize: 11)),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
