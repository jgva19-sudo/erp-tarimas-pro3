import 'package:flutter/material.dart';
import '../db/db_helper.dart';
import '../utils/calculos_madera.dart';

class ModelosPage extends StatefulWidget {
  const ModelosPage({super.key});

  @override
  State<ModelosPage> createState() => _ModelosPageState();
}

class _ModelosPageState extends State<ModelosPage> {
  List<Map<String, dynamic>> _modelos = [];
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    _cargarModelos();
  }

  Future<void> _cargarModelos() async {
    final db = await DBHelper.database;
    final data = await db.query('modelos', orderBy: 'nombre ASC');
    setState(() {
      _modelos = data;
      _cargando = false;
    });
  }

  Future<void> _abrirFormularioModelo() async {
    final codCtrl = TextEditingController();
    final nomCtrl = TextEditingController();
    final largoCtrl = TextEditingController();
    final anchoCtrl = TextEditingController();
    final precioCtrl = TextEditingController();
    String tipo = 'Tarima';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDlg) => AlertDialog(
          title: const Text('Nuevo Modelo de Tarima / Huacal'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: tipo,
                  decoration: const InputDecoration(labelText: 'Tipo de Producto'),
                  items: const [
                    DropdownMenuItem(value: 'Tarima', child: Text('Tarima')),
                    DropdownMenuItem(value: 'Huacal', child: Text('Huacal')),
                    DropdownMenuItem(value: 'Embalaje', child: Text('Embalaje Especial')),
                  ],
                  onChanged: (v) => setStateDlg(() => tipo = v ?? 'Tarima'),
                ),
                TextField(
                  controller: codCtrl,
                  decoration: const InputDecoration(labelText: 'Código (Ej. TAR-48X40)'),
                ),
                TextField(
                  controller: nomCtrl,
                  decoration: const InputDecoration(labelText: 'Nombre del Modelo'),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: largoCtrl,
                        decoration: const InputDecoration(labelText: 'Largo (pulgadas)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: anchoCtrl,
                        decoration: const InputDecoration(labelText: 'Ancho (pulgadas)'),
                      ),
                    ),
                  ],
                ),
                TextField(
                  controller: precioCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Precio Venta Sugerido (\$)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            ElevatedButton(
              onPressed: () async {
                if (nomCtrl.text.trim().isEmpty) return;
                final db = await DBHelper.database;
                await db.insert('modelos', {
                  'codigo': codCtrl.text.trim(),
                  'nombre': nomCtrl.text.trim(),
                  'tipo': tipo,
                  'largo_in': CalculosMadera.parsearFraccion(largoCtrl.text),
                  'ancho_in': CalculosMadera.parsearFraccion(anchoCtrl.text),
                  'costo_total': 0.0,
                  'precio_sugerido': double.tryParse(precioCtrl.text) ?? 0.0,
                });
                if (ctx.mounted) Navigator.pop(ctx);
                _cargarModelos();
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }
  Future<void> _abrirDespieceModelo(Map<String, dynamic> modelo) async {
    final db = await DBHelper.database;
    final materias = await db.query('materia_prima', orderBy: 'nombre ASC');
    if (materias.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Primero registra materia prima en Almacén.')),
      );
      return;
    }

    int? mpSeleccionada = materias.first['id'] as int;
    final cantCtrl = TextEditingController(text: '1');
    final corteCtrl = TextEditingController();

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateSheet) {
          return FutureBuilder<List<Map<String, dynamic>>>(
            future: db.rawQuery('''
              SELECT mi.*, mp.nombre as mp_nombre, mp.costo_unitario
              FROM modelo_items mi
              LEFT JOIN materia_prima mp ON mi.materia_prima_id = mp.id
              WHERE mi.modelo_id = ?
            ''', [modelo['id']]),
            builder: (ctx, snap) {
              final items = snap.data ?? [];
              double totalCosto = 0;
              for (final it in items) {
                totalCosto += numVal(it, 'subtotal');
              }

              return Padding(
                padding: EdgeInsets.only(
                  left: 16,
                  right: 16,
                  top: 16,
                  bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Despiece: ${txt(modelo, 'nombre')}',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    Text('Costo actual de materiales: \$${totalCosto.toStringAsFixed(2)}',
                        style: const TextStyle(color: Color(0xFF1B5E20), fontWeight: FontWeight.bold)),
                    const Divider(),
                    DropdownButtonFormField<int>(
                      value: mpSeleccionada,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Materia Prima'),
                      items: materias.map((m) {
                        return DropdownMenuItem<int>(
                          value: m['id'] as int,
                          child: Text('${txt(m, 'codigo')} - ${txt(m, 'nombre')} (\$${numVal(m, 'costo_unitario').toStringAsFixed(2)})'),
                        );
                      }).toList(),
                      onChanged: (v) => setStateSheet(() => mpSeleccionada = v),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: cantCtrl,
                            decoration: const InputDecoration(labelText: 'Cant. (ej: 4 o 1/2)'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: corteCtrl,
                            decoration: const InputDecoration(labelText: 'Detalle corte (Ej. Polín 48")'),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.add_circle, color: Color(0xFF1B5E20), size: 32),
                          onPressed: () async {
                            final mp = materias.firstWhere((e) => e['id'] == mpSeleccionada);
                            final cant = CalculosMadera.parsearFraccion(cantCtrl.text);
                            if (cant <= 0) return;
                            final sub = cant * numVal(mp, 'costo_unitario');

                            await db.insert('modelo_items', {
                              'modelo_id': modelo['id'],
                              'materia_prima_id': mp['id'],
                              'descripcion_pieza': txt(mp, 'nombre'),
                              'cantidad': cant,
                              'detalle_corte': corteCtrl.text.trim(),
                              'subtotal': sub,
                            });

                            final nuevoCosto = totalCosto + sub;
                            await db.update('modelos', {'costo_total': nuevoCosto},
                                where: 'id = ?', whereArgs: [modelo['id']]);
                            corteCtrl.clear();
                            setStateSheet(() {});
                            _cargarModelos();
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 180,
                      child: ListView.builder(
                        itemCount: items.length,
                        itemBuilder: (ctx, i) {
                          final it = items[i];
                          return ListTile(
                            dense: true,
                            title: Text('${numVal(it, 'cantidad')}x ${txt(it, 'mp_nombre')}'),
                            subtitle: Text(txt(it, 'detalle_corte')),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('\$${numVal(it, 'subtotal').toStringAsFixed(2)}'),
                                IconButton(
                                  icon: const Icon(Icons.delete, color: Colors.red, size: 20),
                                  onPressed: () async {
                                    await db.delete('modelo_items',
                                        where: 'id = ?', whereArgs: [it['id']]);
                                    final nuevoCosto = totalCosto - numVal(it, 'subtotal');
                                    await db.update('modelos',
                                        {'costo_total': nuevoCosto < 0 ? 0.0 : nuevoCosto},
                                        where: 'id = ?', whereArgs: [modelo['id']]);
                                    setStateSheet(() {});
                                    _cargarModelos();
                                  },
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Modelos y Despiece')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _abrirFormularioModelo,
        icon: const Icon(Icons.add),
        label: const Text('Nuevo Modelo'),
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _modelos.isEmpty
              ? const Center(child: Text('No hay modelos registrados.'))
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 80),
                  itemCount: _modelos.length,
                  itemBuilder: (ctx, i) {
                    final m = _modelos[i];
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: ListTile(
                        title: Text('${txt(m, 'codigo')} - ${txt(m, 'nombre')}',
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(
                          '${txt(m, 'tipo')} | ${numVal(m, 'largo_in')}" x ${numVal(m, 'ancho_in')}"\nCosto Mat: \$${numVal(m, 'costo_total').toStringAsFixed(2)} | Sugerido: \$${numVal(m, 'precio_sugerido').toStringAsFixed(2)}',
                        ),
                        trailing: const Icon(Icons.list_alt, color: Color(0xFF1B5E20)),
                        onTap: () => _abrirDespieceModelo(m),
                      ),
                    );
                  },
                ),
    );
  }
}
