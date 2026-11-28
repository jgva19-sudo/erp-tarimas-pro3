import 'package:flutter/material.dart';
import '../db/db_helper.dart';
import '../utils/calculos_madera.dart';

class InventariosPage extends StatefulWidget {
  const InventariosPage({super.key});

  @override
  State<InventariosPage> createState() => _InventariosPageState();
}

class _InventariosPageState extends State<InventariosPage> {
  List<Map<String, dynamic>> _materias = [];
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    _cargarInventario();
  }

  Future<void> _cargarInventario() async {
    final db = await DBHelper.database;
    final data = await db.query('materia_prima', orderBy: 'nombre ASC');
    setState(() {
      _materias = data;
      _cargando = false;
    });
  }

  Future<void> _abrirFormularioMateria({Map<String, dynamic>? item}) async {
    final esEdicion = item != null;
    final codCtrl = TextEditingController(text: esEdicion ? txt(item, 'codigo') : '');
    final nomCtrl = TextEditingController(text: esEdicion ? txt(item, 'nombre') : '');
    final gruesoCtrl = TextEditingController(
        text: esEdicion ? numVal(item, 'grueso_in').toString() : '');
    final anchoCtrl = TextEditingController(
        text: esEdicion ? numVal(item, 'ancho_in').toString() : '');
    final largoCtrl = TextEditingController(
        text: esEdicion ? numVal(item, 'largo_in').toString() : '');
    final costoPtCtrl = TextEditingController(
        text: esEdicion ? numVal(item, 'costo_pie_tablar').toString() : '');
    final stockCtrl = TextEditingController(
        text: esEdicion ? numVal(item, 'stock').toString() : '0');
    String categoria = esEdicion ? txt(item, 'categoria', def: 'Madera') : 'Madera';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDlg) {
          final g = CalculosMadera.parsearFraccion(gruesoCtrl.text);
          final a = CalculosMadera.parsearFraccion(anchoCtrl.text);
          final l = CalculosMadera.parsearFraccion(largoCtrl.text);
          final pt = CalculosMadera.calcularPiesTablares(
              gruesoIn: g, anchoIn: a, largoIn: l);
          final cPt = double.tryParse(costoPtCtrl.text) ?? 0.0;
          final cUnit = categoria == 'Madera'
              ? CalculosMadera.calcularCostoMadera(
                  piesTablares: pt, costoPorPieTablar: cPt)
              : cPt;

          return AlertDialog(
            title: Text(esEdicion ? 'Editar Materia Prima' : 'Nueva Materia Prima'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    value: categoria,
                    decoration: const InputDecoration(labelText: 'Categoría'),
                    items: const [
                      DropdownMenuItem(value: 'Madera', child: Text('Madera (Pie Tablar)')),
                      DropdownMenuItem(value: 'Clavos/Herrajes', child: Text('Clavos / Herrajes')),
                      DropdownMenuItem(value: 'Otros', child: Text('Otros Insumos')),
                    ],
                    onChanged: (v) => setStateDlg(() => categoria = v ?? 'Madera'),
                  ),
                  TextField(
                    controller: codCtrl,
                    decoration: const InputDecoration(labelText: 'Código (Ej. TAB-3/4)'),
                  ),
                  TextField(
                    controller: nomCtrl,
                    decoration: const InputDecoration(labelText: 'Nombre / Descripción'),
                  ),
                  if (categoria == 'Madera') ...[
                    const SizedBox(height: 8),
                    const Text('Medidas en pulgadas (acepta fracciones ej: 3/4, 1 1/2):',
                        style: TextStyle(fontSize: 12, color: Colors.grey)),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: gruesoCtrl,
                            decoration: const InputDecoration(labelText: 'Grueso"'),
                            onChanged: (_) => setStateDlg(() {}),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: anchoCtrl,
                            decoration: const InputDecoration(labelText: 'Ancho"'),
                            onChanged: (_) => setStateDlg(() {}),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: largoCtrl,
                            decoration: const InputDecoration(labelText: 'Largo"'),
                            onChanged: (_) => setStateDlg(() {}),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(8),
                      color: Colors.green.shade50,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('PT por pieza: ${pt.toStringAsFixed(3)}'),
                          Text('Costo pieza: \$${cUnit.toStringAsFixed(2)}',
                              style: const TextStyle(fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ],
                  TextField(
                    controller: costoPtCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: categoria == 'Madera'
                          ? 'Costo por Pie Tablar (\$)'
                          : 'Costo Unitario (\$)',
                    ),
                    onChanged: (_) => setStateDlg(() {}),
                  ),
                  TextField(
                    controller: stockCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Existencia inicial (acepta fracciones ej: 10 1/2)'),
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
                  final stockNum = CalculosMadera.parsearFraccion(stockCtrl.text);
                  final db = await DBHelper.database;
                  final datos = {
                    'codigo': codCtrl.text.trim(),
                    'nombre': nomCtrl.text.trim(),
                    'categoria': categoria,
                    'grueso_in': g,
                    'ancho_in': a,
                    'largo_in': l,
                    'pies_tablares_unidad': pt,
                    'costo_pie_tablar': cPt,
                    'costo_unitario': cUnit,
                    'stock': stockNum,
                    'unidad': categoria == 'Madera' ? 'PZA' : 'UND',
                  };

                  if (esEdicion) {
                    await db.update('materia_prima', datos,
                        where: 'id = ?', whereArgs: [item['id']]);
                  } else {
                    await db.insert('materia_prima', datos);
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                  _cargarInventario();
                },
                child: const Text('Guardar'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _ajustarStockRapido(Map<String, dynamic> item) async {
    final ajusteCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Ajustar Stock: ${txt(item, 'nombre')}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Stock actual: ${numVal(item, 'stock').toStringAsFixed(3)}'),
            const SizedBox(height: 8),
            TextField(
              controller: ajusteCtrl,
              decoration: const InputDecoration(
                labelText: 'Cantidad a sumar o restar (ej: 5.5 o -2 1/4)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () async {
              final texto = ajusteCtrl.text.trim();
              if (texto.isEmpty) return;
              final esNegativo = texto.startsWith('-');
              final limpio = esNegativo ? texto.substring(1) : texto;
              final delta = CalculosMadera.parsearFraccion(limpio) * (esNegativo ? -1 : 1);
              final nuevoStock = numVal(item, 'stock') + delta;

              final db = await DBHelper.database;
              await db.update(
                'materia_prima',
                {'stock': nuevoStock < 0 ? 0.0 : nuevoStock},
                where: 'id = ?',
                whereArgs: [item['id']],
              );
              if (ctx.mounted) Navigator.pop(ctx);
              _cargarInventario();
            },
            child: const Text('Aplicar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Almacén de Materia Prima')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _abrirFormularioMateria(),
        icon: const Icon(Icons.add),
        label: const Text('Materia Prima'),
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _materias.isEmpty
              ? const Center(child: Text('No hay materia prima registrada.'))
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 80),
                  itemCount: _materias.length,
                  itemBuilder: (ctx, i) {
                    final m = _materias[i];
                    final esMadera = txt(m, 'categoria') == 'Madera';
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: ListTile(
                        title: Text('${txt(m, 'codigo')} - ${txt(m, 'nombre')}',
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(
                          esMadera
                              ? 'Medidas: ${numVal(m, 'grueso_in')}" x ${numVal(m, 'ancho_in')}" x ${numVal(m, 'largo_in')}" | ${numVal(m, 'pies_tablares_unidad').toStringAsFixed(3)} PT\nCosto PT: \$${numVal(m, 'costo_pie_tablar').toStringAsFixed(2)} | Costo Pza: \$${numVal(m, 'costo_unitario').toStringAsFixed(2)}'
                              : 'Costo Unitario: \$${numVal(m, 'costo_unitario').toStringAsFixed(2)}',
                        ),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '${numVal(m, 'stock').toStringAsFixed(2)} ${txt(m, 'unidad')}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                  color: Color(0xFF1B5E20)),
                            ),
                            InkWell(
                              onTap: () => _ajustarStockRapido(m),
                              child: const Text('Ajustar +/-',
                                  style: TextStyle(
                                      color: Colors.blue,
                                      decoration: TextDecoration.underline)),
                            ),
                          ],
                        ),
                        onTap: () => _abrirFormularioMateria(item: m),
                      ),
                    );
                  },
                ),
    );
  }
}
