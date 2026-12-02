import 'package:flutter/material.dart';
import '../db/db_helper.dart';

class CatalogosPage extends StatefulWidget {
  final int tabInicial;
  const CatalogosPage({super.key, this.tabInicial = 0});

  @override
  State<CatalogosPage> createState() => _CatalogosPageState();
}

class _CatalogosPageState extends State<CatalogosPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  List<Map<String, dynamic>> _clientes = [];
  List<Map<String, dynamic>> _proveedores = [];
  bool _cargando = true;

  static const List<String> _regimenesSat = [
    '601 - General de Ley Personas Morales',
    '603 - Personas Morales con Fines no Lucrativos',
    '612 - Personas Físicas con Actividades Empresariales',
    '616 - Sin obligaciones fiscales',
    '621 - Incorporación Fiscal',
    '626 - Régimen Simplificado de Confianza (RESICO)',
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
    _tabCtrl =
        TabController(length: 2, vsync: this, initialIndex: widget.tabInicial);
    _tabCtrl.addListener(() => setState(() {}));
    _cargarTodo();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _asegurarColumnasFiscales() async {
    final db = await DBHelper.database;
    try {
      await db.execute(
          "ALTER TABLE clientes ADD COLUMN regimen_fiscal TEXT DEFAULT '601 - General de Ley Personas Morales'");
    } catch (_) {}
    try {
      await db.execute(
          "ALTER TABLE clientes ADD COLUMN uso_cfdi TEXT DEFAULT 'G01 - Adquisición de mercancías'");
    } catch (_) {}
  }

  Future<void> _cargarTodo() async {
    await _asegurarColumnasFiscales();
    final db = await DBHelper.database;
    final clis = await db.query('clientes', orderBy: 'codigo ASC');
    final provs = await db.query('proveedores', orderBy: 'codigo ASC');
    setState(() {
      _clientes = clis;
      _proveedores = provs;
      _cargando = false;
    });
  }

  Future<String> _generarCodigo5Digitos({
    required String tabla,
    required String prefijo,
  }) async {
    final db = await DBHelper.database;
    final res = await db.rawQuery(
      "SELECT codigo FROM $tabla WHERE codigo LIKE ?",
      ['$prefijo-%'],
    );
    int maxNum = 0;
    for (final row in res) {
      final cod = txt(row, 'codigo');
      final partes = cod.split('-');
      if (partes.length == 2) {
        final actual = int.tryParse(partes.last) ?? 0;
        if (actual > maxNum) maxNum = actual;
      }
    }
    final siguiente = (maxNum + 1).toString().padLeft(5, '0');
    return '$prefijo-$siguiente';
  }
  Future<void> _abrirFormCliente({Map<String, dynamic>? cliente}) async {
    await _asegurarColumnasFiscales();
    final db = await DBHelper.database;
    final esEdicion = cliente != null;
    final codigoAuto = esEdicion
        ? txt(cliente, 'codigo')
        : await _generarCodigo5Digitos(tabla: 'clientes', prefijo: 'CLI');

    final codCtrl = TextEditingController(text: codigoAuto);
    final nomCtrl =
        TextEditingController(text: esEdicion ? txt(cliente, 'nombre') : '');
    final rfcCtrl =
        TextEditingController(text: esEdicion ? txt(cliente, 'rfc') : '');
    final cpCtrl =
        TextEditingController(text: esEdicion ? txt(cliente, 'cp') : '');
    final dirFiscalCtrl = TextEditingController(
        text: esEdicion ? txt(cliente, 'direccion_fiscal') : '');
    final dirEntregaCtrl = TextEditingController(
        text: esEdicion ? txt(cliente, 'direccion_entrega') : '');
    final telCtrl =
        TextEditingController(text: esEdicion ? txt(cliente, 'telefono') : '');

    String regimenSel = esEdicion
        ? txt(cliente, 'regimen_fiscal', def: _regimenesSat.first)
        : _regimenesSat.first;
    if (!_regimenesSat.contains(regimenSel)) {
      regimenSel = _regimenesSat.first;
    }

    String usoCfdiSel = esEdicion
        ? txt(cliente, 'uso_cfdi', def: _usosCfdiSat.first)
        : _usosCfdiSat.first;
    if (!_usosCfdiSat.contains(usoCfdiSel)) {
      usoCfdiSel = _usosCfdiSat.first;
    }

    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateSheet) => Padding(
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
                Text(
                  esEdicion
                      ? 'Editar Cliente (${txt(cliente, 'codigo')})'
                      : 'Nuevo Cliente ($codigoAuto)',
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.bold),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: codCtrl,
                        decoration: const InputDecoration(
                            labelText: 'Código (CLI-00001)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: nomCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Nombre Fiscal (Sin S.A. de C.V.)',
                        ),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: rfcCtrl,
                        decoration: const InputDecoration(labelText: 'RFC'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: cpCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'C.P. Fiscal'),
                      ),
                    ),
                  ],
                ),
                DropdownButtonFormField<String>(
                  value: regimenSel,
                  isExpanded: true,
                  decoration: const InputDecoration(
                      labelText: 'Régimen Fiscal Receptor (SAT)'),
                  items: _regimenesSat.map((r) {
                    return DropdownMenuItem<String>(value: r, child: Text(r));
                  }).toList(),
                  onChanged: (v) => setStateSheet(() => regimenSel = v!),
                ),
                DropdownButtonFormField<String>(
                  value: usoCfdiSel,
                  isExpanded: true,
                  decoration:
                      const InputDecoration(labelText: 'Uso de CFDI habitual'),
                  items: _usosCfdiSat.map((u) {
                    return DropdownMenuItem<String>(value: u, child: Text(u));
                  }).toList(),
                  onChanged: (v) => setStateSheet(() => usoCfdiSel = v!),
                ),
                TextField(
                  controller: telCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                      labelText: 'Teléfono / WhatsApp (10 dígitos)'),
                ),
                TextField(
                  controller: dirFiscalCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Dirección Fiscal'),
                ),
                TextField(
                  controller: dirEntregaCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Dirección de Entrega / Planta'),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () async {
                      if (nomCtrl.text.trim().isEmpty) return;
                      final datos = {
                        'codigo': codCtrl.text.trim(),
                        'nombre': nomCtrl.text.trim(),
                        'rfc': rfcCtrl.text.trim().toUpperCase(),
                        'cp': cpCtrl.text.trim(),
                        'regimen_fiscal': regimenSel,
                        'uso_cfdi': usoCfdiSel,
                        'direccion_fiscal': dirFiscalCtrl.text.trim(),
                        'direccion_entrega': dirEntregaCtrl.text.trim().isEmpty
                            ? dirFiscalCtrl.text.trim()
                            : dirEntregaCtrl.text.trim(),
                        'telefono': telCtrl.text.trim(),
                      };
                      if (esEdicion) {
                        await db.update('clientes', datos,
                            where: 'id = ?', whereArgs: [cliente['id']]);
                      } else {
                        await db.insert('clientes', datos);
                      }
                      if (ctx.mounted) Navigator.pop(ctx);
                      _cargarTodo();
                    },
                    child: const Text('Guardar Cliente'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
  Future<void> _abrirFormProveedor({Map<String, dynamic>? proveedor}) async {
    final db = await DBHelper.database;
    final esEdicion = proveedor != null;
    final codigoAuto = esEdicion
        ? txt(proveedor, 'codigo')
        : await _generarCodigo5Digitos(tabla: 'proveedores', prefijo: 'PROV');

    final codCtrl = TextEditingController(text: codigoAuto);
    final nomCtrl = TextEditingController(
        text: esEdicion ? txt(proveedor, 'nombre') : '');
    final rfcCtrl =
        TextEditingController(text: esEdicion ? txt(proveedor, 'rfc') : '');
    final telCtrl = TextEditingController(
        text: esEdicion ? txt(proveedor, 'telefono') : '');
    final contactoCtrl = TextEditingController(
        text: esEdicion ? txt(proveedor, 'contacto') : '');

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
              Text(
                esEdicion
                    ? 'Editar Proveedor (${txt(proveedor, 'codigo')})'
                    : 'Nuevo Proveedor ($codigoAuto)',
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: codCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Código (PROV-00001)'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: nomCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Nombre / Aserradero'),
                    ),
                  ),
                ],
              ),
              TextField(
                controller: rfcCtrl,
                decoration: const InputDecoration(labelText: 'RFC'),
              ),
              TextField(
                controller: contactoCtrl,
                decoration: const InputDecoration(
                    labelText: 'Nombre de Contacto / Vendedor'),
              ),
              TextField(
                controller: telCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                    labelText: 'Teléfono / WhatsApp (10 dígitos)'),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () async {
                    if (nomCtrl.text.trim().isEmpty) return;
                    final datos = {
                      'codigo': codCtrl.text.trim(),
                      'nombre': nomCtrl.text.trim(),
                      'rfc': rfcCtrl.text.trim().toUpperCase(),
                      'telefono': telCtrl.text.trim(),
                      'contacto': contactoCtrl.text.trim(),
                    };
                    if (esEdicion) {
                      await db.update('proveedores', datos,
                          where: 'id = ?', whereArgs: [proveedor['id']]);
                    } else {
                      await db.insert('proveedores', datos);
                    }
                    if (ctx.mounted) Navigator.pop(ctx);
                    _cargarTodo();
                  },
                  child: const Text('Guardar Proveedor'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
  @override
  Widget build(BuildContext context) {
    final enClientes = _tabCtrl.index == 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Agenda Clientes y Proveedores'),
        bottom: TabBar(
          controller: _tabCtrl,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.amberAccent,
          tabs: const [
            Tab(icon: Icon(Icons.business), text: 'Clientes (CLI)'),
            Tab(icon: Icon(Icons.local_shipping), text: 'Proveedores (PROV)'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () =>
            enClientes ? _abrirFormCliente() : _abrirFormProveedor(),
        icon: const Icon(Icons.add),
        label: Text(enClientes ? 'Nuevo Cliente' : 'Nuevo Proveedor'),
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabCtrl,
              children: [
                _clientes.isEmpty
                    ? const Center(
                        child: Text('No hay clientes registrados.'))
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 80),
                        itemCount: _clientes.length,
                        itemBuilder: (ctx, i) {
                          final c = _clientes[i];
                          return Card(
                            margin: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            child: ListTile(
                              title: Text(
                                '${txt(c, 'codigo')} - ${txt(c, 'nombre')}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold),
                              ),
                              subtitle: Text(
                                'RFC: ${txt(c, 'rfc')} | C.P.: ${txt(c, 'cp')}\n'
                                'Régimen: ${txt(c, 'regimen_fiscal')}\n'
                                'Uso CFDI: ${txt(c, 'uso_cfdi')}',
                              ),
                              trailing: const Icon(Icons.edit,
                                  color: Color(0xFF1B5E20)),
                              onTap: () => _abrirFormCliente(cliente: c),
                            ),
                          );
                        },
                      ),
                _proveedores.isEmpty
                    ? const Center(
                        child: Text('No hay proveedores registrados.'))
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 80),
                        itemCount: _proveedores.length,
                        itemBuilder: (ctx, i) {
                          final p = _proveedores[i];
                          return Card(
                            margin: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            child: ListTile(
                              title: Text(
                                '${txt(p, 'codigo')} - ${txt(p, 'nombre')}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold),
                              ),
                              subtitle: Text(
                                'Contacto: ${txt(p, 'contacto')} | Tel: ${txt(p, 'telefono', def: 'Sin tel')}\n'
                                'RFC: ${txt(p, 'rfc')}',
                              ),
                              trailing: const Icon(Icons.edit,
                                  color: Color(0xFF1B5E20)),
                              onTap: () => _abrirFormProveedor(proveedor: p),
                            ),
                          );
                        },
                      ),
              ],
            ),
    );
  }
}
