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

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.tabInicial,
    );
    _tabCtrl.addListener(() => setState(() {}));
    _cargarCatalogos();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargarCatalogos() async {
    final db = await DBHelper.database;
    final cli = await db.query('clientes', orderBy: 'nombre ASC');
    final prov = await db.query('proveedores', orderBy: 'nombre ASC');
    setState(() {
      _clientes = cli;
      _proveedores = prov;
      _cargando = false;
    });
  }

  Future<void> _formularioCliente({Map<String, dynamic>? cliente}) async {
    final esEdicion = cliente != null;
    final codCtrl = TextEditingController(
        text: esEdicion ? txt(cliente, 'codigo') : '');
    final nomCtrl = TextEditingController(
        text: esEdicion ? txt(cliente, 'nombre') : '');
    final rfcCtrl = TextEditingController(
        text: esEdicion ? txt(cliente, 'rfc') : '');
    final cpCtrl = TextEditingController(
        text: esEdicion ? txt(cliente, 'cp') : '');
    final dirFiscalCtrl = TextEditingController(
        text: esEdicion ? txt(cliente, 'direccion_fiscal') : '');
    final dirEntregaCtrl = TextEditingController(
        text: esEdicion ? txt(cliente, 'direccion_entrega') : '');
    final telCtrl = TextEditingController(
        text: esEdicion ? txt(cliente, 'telefono') : '');

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(esEdicion ? 'Editar Cliente' : 'Nuevo Cliente'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: codCtrl,
                decoration: const InputDecoration(labelText: 'Código Único (Ej. CLI-01)'),
              ),
              TextField(
                controller: nomCtrl,
                decoration: const InputDecoration(labelText: 'Nombre / Razón Social'),
              ),
              TextField(
                controller: rfcCtrl,
                decoration: const InputDecoration(labelText: 'RFC'),
              ),
              TextField(
                controller: cpCtrl,
                decoration: const InputDecoration(labelText: 'Código Postal (CP)'),
              ),
              TextField(
                controller: dirFiscalCtrl,
                decoration: const InputDecoration(labelText: 'Dirección Fiscal'),
              ),
              TextField(
                controller: dirEntregaCtrl,
                decoration: const InputDecoration(labelText: 'Dirección de Entrega'),
              ),
              TextField(
                controller: telCtrl,
                decoration: const InputDecoration(labelText: 'Teléfono / Contacto'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (nomCtrl.text.trim().isEmpty) return;
              final db = await DBHelper.database;
              final datos = {
                'codigo': codCtrl.text.trim().isEmpty
                    ? 'CLI-${DateTime.now().millisecondsSinceEpoch.toString().substring(8)}'
                    : codCtrl.text.trim(),
                'nombre': nomCtrl.text.trim(),
                'rfc': rfcCtrl.text.trim(),
                'cp': cpCtrl.text.trim(),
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
              _cargarCatalogos();
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
  }
  Future<void> _formularioProveedor({Map<String, dynamic>? proveedor}) async {
    final esEdicion = proveedor != null;
    final codCtrl = TextEditingController(
        text: esEdicion ? txt(proveedor, 'codigo') : '');
    final nomCtrl = TextEditingController(
        text: esEdicion ? txt(proveedor, 'nombre') : '');
    final rfcCtrl = TextEditingController(
        text: esEdicion ? txt(proveedor, 'rfc') : '');
    final telCtrl = TextEditingController(
        text: esEdicion ? txt(proveedor, 'telefono') : '');
    final contactoCtrl = TextEditingController(
        text: esEdicion ? txt(proveedor, 'contacto') : '');

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(esEdicion ? 'Editar Proveedor' : 'Nuevo Proveedor'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: codCtrl,
                decoration: const InputDecoration(labelText: 'Código Único (Ej. PROV-01)'),
              ),
              TextField(
                controller: nomCtrl,
                decoration: const InputDecoration(labelText: 'Razón Social / Nombre'),
              ),
              TextField(
                controller: rfcCtrl,
                decoration: const InputDecoration(labelText: 'RFC'),
              ),
              TextField(
                controller: telCtrl,
                decoration: const InputDecoration(labelText: 'Teléfono'),
              ),
              TextField(
                controller: contactoCtrl,
                decoration: const InputDecoration(labelText: 'Persona de Contacto / Notas'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (nomCtrl.text.trim().isEmpty) return;
              final db = await DBHelper.database;
              final datos = {
                'codigo': codCtrl.text.trim().isEmpty
                    ? 'PROV-${DateTime.now().millisecondsSinceEpoch.toString().substring(8)}'
                    : codCtrl.text.trim(),
                'nombre': nomCtrl.text.trim(),
                'rfc': rfcCtrl.text.trim(),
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
              _cargarCatalogos();
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
  }
  @override
  Widget build(BuildContext context) {
    final esClientes = _tabCtrl.index == 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Catálogos (Clientes / Proveedores)'),
        bottom: TabBar(
          controller: _tabCtrl,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.amberAccent,
          tabs: const [
            Tab(icon: Icon(Icons.business), text: 'Clientes'),
            Tab(icon: Icon(Icons.local_shipping), text: 'Proveedores'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () =>
            esClientes ? _formularioCliente() : _formularioProveedor(),
        icon: const Icon(Icons.add),
        label: Text(esClientes ? 'Nuevo Cliente' : 'Nuevo Proveedor'),
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabCtrl,
              children: [
                // PESTAÑA 1: CLIENTES
                _clientes.isEmpty
                    ? const Center(child: Text('No hay clientes registrados.'))
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 80),
                        itemCount: _clientes.length,
                        itemBuilder: (ctx, i) {
                          final c = _clientes[i];
                          return Card(
                            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            child: ListTile(
                              title: Text('${txt(c, 'codigo')} - ${txt(c, 'nombre')}',
                                  style: const TextStyle(fontWeight: FontWeight.bold)),
                              subtitle: Text(
                                'RFC: ${txt(c, 'rfc', def: 'N/A')} | CP: ${txt(c, 'cp', def: 'N/A')}\nEntrega: ${txt(c, 'direccion_entrega')}\nTel: ${txt(c, 'telefono')}',
                              ),
                              trailing: const Icon(Icons.edit, color: Color(0xFF1B5E20)),
                              onTap: () => _formularioCliente(cliente: c),
                            ),
                          );
                        },
                      ),

                // PESTAÑA 2: PROVEEDORES
                _proveedores.isEmpty
                    ? const Center(child: Text('No hay proveedores registrados.'))
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 80),
                        itemCount: _proveedores.length,
                        itemBuilder: (ctx, i) {
                          final p = _proveedores[i];
                          return Card(
                            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            child: ListTile(
                              title: Text('${txt(p, 'codigo')} - ${txt(p, 'nombre')}',
                                  style: const TextStyle(fontWeight: FontWeight.bold)),
                              subtitle: Text(
                                'RFC: ${txt(p, 'rfc', def: 'N/A')} | Tel: ${txt(p, 'telefono')}\nContacto: ${txt(p, 'contacto')}',
                              ),
                              trailing: const Icon(Icons.edit, color: Color(0xFF1B5E20)),
                              onTap: () => _formularioProveedor(proveedor: p),
                            ),
                          );
                        },
                      ),
              ],
            ),
    );
  }
}
