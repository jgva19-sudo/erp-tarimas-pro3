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

  static const List<Map<String, String>> _tiposModelo = [
    {'nombre': 'Tarima Tacón', 'prefijo': 'TT'},
    {'nombre': 'Tarima Barrote Liso', 'prefijo': 'TBARLI'},
    {'nombre': 'Tarima Barrote Resaque', 'prefijo': 'TBARRE'},
    {'nombre': 'Huacal', 'prefijo': 'THUA'},
    {'nombre': 'Tarima Reciclada', 'prefijo': 'TREC'},
    {'nombre': 'Embalaje Especial', 'prefijo': 'TEMB'},
  ];

  static const List<String> _seccionesDespiece = [
    'Polín / Tacón',
    'Tabla Superior',
    'Tabla Inferior',
    'Barrote / Cargador',
    'Postes / Largueros',
    'Herrajes / Clavos',
  ];

  @override
  void initState() {
    super.initState();
    _cargarModelos();
  }

  Future<void> _cargarModelos() async {
    final db = await DBHelper.database;
    final data = await db.query('modelos', orderBy: 'codigo ASC');
    setState(() {
      _modelos = data;
      _cargando = false;
    });
  }

  Future<void> _abrirConstructorModelo({Map<String, dynamic>? modeloExistente}) async {
    final db = await DBHelper.database;
    final materias = await db.query('materia_prima', orderBy: 'codigo ASC');
    if (materias.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Primero registra materia prima en Almacén.')),
      );
      return;
    }

    final esEdicion = modeloExistente != null;
    String tipoSeleccionado = esEdicion
        ? txt(modeloExistente, 'tipo', def: 'Tarima Tacón')
        : 'Tarima Tacón';

    String codigoInicial = esEdicion
        ? txt(modeloExistente, 'codigo')
        : await DBHelper.generarCodigoAscendente(
            tabla: 'modelos',
            prefijo: 'TT',
            inicio: 1000001,
          );

    final codCtrl = TextEditingController(text: codigoInicial);
    final nomCtrl = TextEditingController(
        text: esEdicion ? txt(modeloExistente, 'nombre') : 'Tarima Tacón ');
    final largoCtrl = TextEditingController(
        text: esEdicion ? numVal(modeloExistente, 'largo_in').toString() : '');
    final anchoCtrl = TextEditingController(
        text: esEdicion ? numVal(modeloExistente, 'ancho_in').toString() : '');
    final precioCtrl = TextEditingController(
        text: esEdicion ? numVal(modeloExistente, 'precio_sugerido').toString() : '');

    List<Map<String, dynamic>> listaMateriales = [];
    if (esEdicion) {
      final previos = await db.rawQuery('''
        SELECT mi.*, mp.codigo as mp_codigo, mp.nombre as mp_nombre, mp.costo_unitario
        FROM modelo_items mi
        LEFT JOIN materia_prima mp ON mi.materia_prima_id = mp.id
        WHERE mi.modelo_id = ?
      ''', [modeloExistente['id']]);
      listaMateriales = previos.map((e) => Map<String, dynamic>.from(e)).toList();
    }

    String seccionActual = _seccionesDespiece.first;
    int mpId = materias.first['id'] as int;
    final largoCorteCtrl = TextEditingController();
    final cantCtrl = TextEditingController(text: '1');
    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateSheet) {
          double costoTotal = 0;
          for (final item in listaMateriales) {
            costoTotal += numVal(item, 'subtotal');
          }

          // Cálculo en tiempo real de la pieza que se está capturando
          final mpActual = materias.firstWhere((e) => e['id'] == mpId);
          final esMaderaActual = txt(mpActual, 'categoria') == 'Madera';
          final largoCorteIn = CalculosMadera.parsearFraccion(largoCorteCtrl.text);
          final cantPiezas = CalculosMadera.parsearFraccion(cantCtrl.text);

          double costoUnitarioCalculado = numVal(mpActual, 'costo_unitario');
          double ptCorte = numVal(mpActual, 'pies_tablares_unidad');

          if (esMaderaActual && largoCorteIn > 0) {
            ptCorte = CalculosMadera.calcularPiesTablares(
              gruesoIn: numVal(mpActual, 'grueso_in'),
              anchoIn: numVal(mpActual, 'ancho_in'),
              largoIn: largoCorteIn,
            );
            costoUnitarioCalculado = CalculosMadera.calcularCostoMadera(
              piesTablares: ptCorte,
              costoPorPieTablar: numVal(mpActual, 'costo_pie_tablar'),
            );
          }
          final subtotalPreview = costoUnitarioCalculado * (cantPiezas > 0 ? cantPiezas : 0);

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
                  Text(
                    esEdicion ? 'Editar Modelo y Despiece' : 'Nuevo Modelo con Conversión de Cortes',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  if (!esEdicion)
                    DropdownButtonFormField<String>(
                      value: tipoSeleccionado,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Tipo de Producto'),
                      items: _tiposModelo.map((t) {
                        return DropdownMenuItem<String>(
                          value: t['nombre'],
                          child: Text('${t['nombre']} (${t['prefijo']})'),
                        );
                      }).toList(),
                      onChanged: (v) async {
                        if (v == null) return;
                        final info = _tiposModelo.firstWhere((e) => e['nombre'] == v);
                        final nuevoCod = await DBHelper.generarCodigoAscendente(
                          tabla: 'modelos',
                          prefijo: info['prefijo']!,
                          inicio: 1000001,
                        );
                        setStateSheet(() {
                          tipoSeleccionado = v;
                          codCtrl.text = nuevoCod;
                          nomCtrl.text = '$v ';
                        });
                      },
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: codCtrl,
                          decoration: const InputDecoration(labelText: 'Código'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: nomCtrl,
                          decoration: const InputDecoration(labelText: 'Nombre del Modelo'),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: largoCtrl,
                          decoration: const InputDecoration(labelText: 'Largo Gral"'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: anchoCtrl,
                          decoration: const InputDecoration(labelText: 'Ancho Gral"'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: precioCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'Precio Venta (\$)'),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 18, thickness: 1.5),
                  const Text('AGREGAR MATERIALES POR SECCIÓN',
                      style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1B5E20))),
                  DropdownButtonFormField<String>(
                    value: seccionActual,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Sección'),
                    items: _seccionesDespiece.map((s) {
                      return DropdownMenuItem<String>(value: s, child: Text(s));
                    }).toList(),
                    onChanged: (v) => setStateSheet(() => seccionActual = v!),
                  ),
                  DropdownButtonFormField<int>(
                    value: mpId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Materia Prima'),
                    items: materias.map((m) {
                      final esMad = txt(m, 'categoria') == 'Madera';
                      return DropdownMenuItem<int>(
                        value: m['id'] as int,
                        child: Text(esMad
                            ? '${txt(m, 'codigo')} - ${txt(m, 'nombre')} (\$${numVal(m, 'costo_pie_tablar').toStringAsFixed(2)}/PT)'
                            : '${txt(m, 'codigo')} - ${txt(m, 'nombre')} (\$${numVal(m, 'costo_unitario').toStringAsFixed(4)}/pza)'),
                      );
                    }).toList(),
                    onChanged: (v) => setStateSheet(() {
                      mpId = v!;
                      largoCorteCtrl.clear();
                    }),
                  ),
                  Row(
                    children: [
                      if (esMaderaActual)
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: largoCorteCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Largo corte" (Ej. 5 o 40)',
                              helperText: 'Vacío = pieza entera',
                            ),
                            onChanged: (_) => setStateSheet(() {}),
                          ),
                        ),
                      if (esMaderaActual) const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: cantCtrl,
                          decoration: InputDecoration(
                            labelText: esMaderaActual ? 'Piezas' : 'Cant. (Ej. 15)',
                          ),
                          onChanged: (_) => setStateSheet(() {}),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_circle, color: Color(0xFF1B5E20), size: 36),
                        tooltip: 'Agregar a la lista',
                        onPressed: () {
                          if (cantPiezas <= 0) return;
                          final corteTexto = esMaderaActual && largoCorteIn > 0
                              ? '$seccionActual | Corte: ${largoCorteCtrl.text.trim()}" (${ptCorte.toStringAsFixed(3)} PT c/u)'
                              : '$seccionActual | \$${costoUnitarioCalculado.toStringAsFixed(4)} c/u';

                          setStateSheet(() {
                            listaMateriales.add({
                              'materia_prima_id': mpActual['id'],
                              'mp_codigo': txt(mpActual, 'codigo'),
                              'mp_nombre': txt(mpActual, 'nombre'),
                              'descripcion_pieza': txt(mpActual, 'nombre'),
                              'cantidad': cantPiezas,
                              'detalle_corte': corteTexto,
                              'subtotal': subtotalPreview,
                            });
                            largoCorteCtrl.clear();
                          });
                        },
                      ),
                    ],
                  ),
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 6),
                    padding: const EdgeInsets.all(6),
                    color: Colors.amber.shade50,
                    child: Text(
                      'Cálculo pieza: \$${costoUnitarioCalculado.toStringAsFixed(4)} c/u  ×  ${cantPiezas.toStringAsFixed(2)}  =  \$${subtotalPreview.toStringAsFixed(2)}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (listaMateriales.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Text('Aún no has agregado materiales a la lista.',
                          style: TextStyle(color: Colors.grey)),
                    )
                  else
                    Container(
                      constraints: const BoxConstraints(maxHeight: 180),
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.grey.shade300),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: listaMateriales.length,
                        itemBuilder: (ctx, idx) {
                          final it = listaMateriales[idx];
                          return ListTile(
                            dense: true,
                            title: Text(
                                '${numVal(it, 'cantidad')}x ${txt(it, 'mp_codigo')} ${txt(it, 'mp_nombre')}'),
                            subtitle: Text(txt(it, 'detalle_corte')),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('\$${numVal(it, 'subtotal').toStringAsFixed(2)}',
                                    style: const TextStyle(fontWeight: FontWeight.bold)),
                                IconButton(
                                  icon: const Icon(Icons.delete, color: Colors.red, size: 20),
                                  onPressed: () {
                                    setStateSheet(() {
                                      listaMateriales.removeAt(idx);
                                    });
                                  },
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    color: Colors.green.shade50,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Renglones: ${listaMateriales.length}'),
                        Text('COSTO TOTAL: \$${costoTotal.toStringAsFixed(2)}',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                                color: Color(0xFF1B5E20))),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () async {
                        if (nomCtrl.text.trim().isEmpty) return;
                        final datosModelo = {
                          'codigo': codCtrl.text.trim(),
                          'nombre': nomCtrl.text.trim(),
                          'tipo': tipoSeleccionado,
                          'largo_in': CalculosMadera.parsearFraccion(largoCtrl.text),
                          'ancho_in': CalculosMadera.parsearFraccion(anchoCtrl.text),
                          'costo_total': costoTotal,
                          'precio_sugerido': double.tryParse(precioCtrl.text) ?? 0.0,
                        };

                        int modeloId;
                        if (esEdicion) {
                          modeloId = modeloExistente['id'] as int;
                          await db.update('modelos', datosModelo,
                              where: 'id = ?', whereArgs: [modeloId]);
                          await db.delete('modelo_items',
                              where: 'modelo_id = ?', whereArgs: [modeloId]);
                        } else {
                          modeloId = await db.insert('modelos', datosModelo);
                        }

                        for (final it in listaMateriales) {
                          await db.insert('modelo_items', {
                            'modelo_id': modeloId,
                            'materia_prima_id': it['materia_prima_id'],
                            'descripcion_pieza': txt(it, 'mp_nombre', def: txt(it, 'descripcion_pieza')),
                            'cantidad': numVal(it, 'cantidad'),
                            'detalle_corte': txt(it, 'detalle_corte'),
                            'subtotal': numVal(it, 'subtotal'),
                          });
                        }

                        if (ctx.mounted) Navigator.pop(ctx);
                        _cargarModelos();
                      },
                      child: const Text('Guardar Modelo Completo'),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Modelos y Despiece')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _abrirConstructorModelo(),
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
                        trailing: const Icon(Icons.edit_note, color: Color(0xFF1B5E20)),
                        onTap: () => _abrirConstructorModelo(modeloExistente: m),
                      ),
                    );
                  },
                ),
    );
  }
}
