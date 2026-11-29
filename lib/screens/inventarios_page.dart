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

  static const List<Map<String, String>> _tiposMateria = [
    {'nombre': 'Tabla', 'prefijo': 'TA', 'cat': 'Madera'},
    {'nombre': 'Tabla Reciclada', 'prefijo': 'TAREC', 'cat': 'Madera'},
    {'nombre': 'Barrote Liso', 'prefijo': 'BARLI', 'cat': 'Madera'},
    {'nombre': 'Barrote Resaque', 'prefijo': 'BARRE', 'cat': 'Madera'},
    {'nombre': 'Barrote Reciclado', 'prefijo': 'BARREC', 'cat': 'Madera'},
    {'nombre': 'Polín', 'prefijo': 'PO', 'cat': 'Madera'},
    {'nombre': 'Polín Reciclado', 'prefijo': 'PORE', 'cat': 'Madera'},
    {'nombre': 'Clavo', 'prefijo': 'CLA', 'cat': 'Clavos/Herrajes'},
    {'nombre': 'Pegamento', 'prefijo': 'PEG', 'cat': 'Clavos/Herrajes'},
    {'nombre': 'Pija', 'prefijo': 'PIJ', 'cat': 'Clavos/Herrajes'},
  ];

  @override
  void initState() {
    super.initState();
    _cargarInventario();
  }

  Future<void> _cargarInventario() async {
    final db = await DBHelper.database;
    final data = await db.query('materia_prima', orderBy: 'codigo ASC');
    setState(() {
      _materias = data;
      _cargando = false;
    });
  }

  Future<void> _abrirFormularioMateria({Map<String, dynamic>? item}) async {
    final esEdicion = item != null;
    String tipoSeleccionado = 'Tabla';
    String categoria = esEdicion ? txt(item, 'categoria', def: 'Madera') : 'Madera';

    String codigoInicial = esEdicion
        ? txt(item, 'codigo')
        : await DBHelper.generarCodigoAscendente(
            tabla: 'materia_prima',
            prefijo: 'TA',
            inicio: 10001,
          );

    final codCtrl = TextEditingController(text: codigoInicial);
    final nomCtrl = TextEditingController(
        text: esEdicion ? txt(item, 'nombre') : 'Tabla ');
    final gruesoCtrl = TextEditingController(
        text: esEdicion ? numVal(item, 'grueso_in').toString() : '');
    final anchoCtrl = TextEditingController(
        text: esEdicion ? numVal(item, 'ancho_in').toString() : '');
    final largoCtrl = TextEditingController(
        text: esEdicion ? numVal(item, 'largo_in').toString() : '');
    final costoCajaPtCtrl = TextEditingController(
        text: esEdicion ? numVal(item, 'costo_pie_tablar').toString() : '');
    final piezasPorCajaCtrl = TextEditingController(
        text: esEdicion && numVal(item, 'pies_tablares_unidad') > 0
            ? numVal(item, 'pies_tablares_unidad').toStringAsFixed(0)
            : '1');
    final stockCtrl = TextEditingController(
        text: esEdicion ? numVal(item, 'stock').toString() : '0');

    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDlg) {
          final g = CalculosMadera.parsearFraccion(gruesoCtrl.text);
          final a = CalculosMadera.parsearFraccion(anchoCtrl.text);
          final l = CalculosMadera.parsearFraccion(largoCtrl.text);
          final pt = CalculosMadera.calcularPiesTablares(
              gruesoIn: g, anchoIn: a, largoIn: l);

          final costoBase = double.tryParse(costoCajaPtCtrl.text) ?? 0.0;
          final pzasCaja = double.tryParse(piezasPorCajaCtrl.text) ?? 1.0;

          final cUnit = categoria == 'Madera'
              ? CalculosMadera.calcularCostoMadera(
                  piesTablares: pt, costoPorPieTablar: costoBase)
              : (pzasCaja > 0 ? (costoBase / pzasCaja) : costoBase);

          return AlertDialog(
            title: Text(esEdicion ? 'Editar Materia Prima' : 'Nueva Materia Prima'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!esEdicion)
                    DropdownButtonFormField<String>(
                      value: tipoSeleccionado,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Tipo de Materia Prima'),
                      items: _tiposMateria.map((t) {
                        return DropdownMenuItem<String>(
                          value: t['nombre'],
                          child: Text('${t['nombre']} (${t['prefijo']})'),
                        );
                      }).toList(),
                      onChanged: (v) async {
                        if (v == null) return;
                        final info = _tiposMateria.firstWhere((e) => e['nombre'] == v);
                        final nuevoCod = await DBHelper.generarCodigoAscendente(
                          tabla: 'materia_prima',
                          prefijo: info['prefijo']!,
                          inicio: 10001,
                        );
                        setStateDlg(() {
                          tipoSeleccionado = v;
                          categoria = info['cat']!;
                          codCtrl.text = nuevoCod;
                          nomCtrl.text = '$v ';
                        });
                      },
                    ),
                  TextField(
                    controller: codCtrl,
                    decoration: const InputDecoration(labelText: 'Código Automático'),
                  ),
                  TextField(
                    controller: nomCtrl,
                    decoration: const InputDecoration(labelText: 'Nombre / Especificación'),
                  ),
                  if (categoria == 'Madera') ...[
                    const SizedBox(height: 8),
                    const Text('Medidas comerciales en pulgadas (acepta fracciones):',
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
                          Text('PT pieza: ${pt.toStringAsFixed(3)}'),
                          Text('Costo pieza: \$${cUnit.toStringAsFixed(2)}',
                              style: const TextStyle(fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ] else ...[
                    const SizedBox(height: 8),
                    TextField(
                      controller: piezasPorCajaCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Piezas / Unidades por Caja o Envase',
                        helperText: 'Ej. 9000 clavos por caja (1 si se compra suelto)',
                      ),
                      onChanged: (_) => setStateDlg(() {}),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(8),
                      color: Colors.blue.shade50,
                      child: Text(
                        'Costo Unitario calculado: \$${cUnit.toStringAsFixed(4)} por pieza',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                  TextField(
                    controller: costoCajaPtCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: categoria == 'Madera'
                          ? 'Costo por Pie Tablar (\$)'
                          : 'Costo de la Caja / Envase (\$)',
                    ),
                    onChanged: (_) => setStateDlg(() {}),
                  ),
                  TextField(
                    controller: stockCtrl,
                    decoration: InputDecoration(
                      labelText: categoria == 'Madera'
                          ? 'Existencia en piezas (ej: 50 o 10 1/2)'
                          : 'Existencia total en piezas sueltas (ej: 9000)',
                    ),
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
                    'pies_tablares_unidad': categoria == 'Madera' ? pt : pzasCaja,
                    'costo_pie_tablar': costoBase,
                    'costo_unitario': cUnit,
                    'stock': stockNum,
                    'unidad': 'PZA',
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
            Text('Stock actual: ${numVal(item, 'stock').toStringAsFixed(2)}'),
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
                              : 'Caja: \$${numVal(m, 'costo_pie_tablar').toStringAsFixed(2)} (${numVal(m, 'pies_tablares_unidad').toStringAsFixed(0)} pzas) | Unit: \$${numVal(m, 'costo_unitario').toStringAsFixed(4)}',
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
