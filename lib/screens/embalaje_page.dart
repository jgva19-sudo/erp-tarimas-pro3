import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../db/db_helper.dart';
import '../utils/generador_pdf.dart';
import '../utils/whatsapp_helper.dart';
import 'catalogos_page.dart';

class EmbalajePage extends StatefulWidget {
  const EmbalajePage({super.key});

  @override
  State<EmbalajePage> createState() => _EmbalajePageState();
}

class _EmbalajePageState extends State<EmbalajePage> {
  List<Map<String, dynamic>> _notasEntrega = [];
  bool _cargando = true;

  @override
  void initState() {
    super.initState();
    _cargarNotas();
  }

  Future<void> _asegurarTablaEmbalaje() async {
    final db = await DBHelper.database;
    await db.execute('''
      CREATE TABLE IF NOT EXISTS notas_embalaje (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        folio TEXT UNIQUE,
        fecha TEXT,
        modo_encabezado TEXT,
        emisor_id INTEGER,
        receptor_nombre TEXT,
        receptor_direccion TEXT,
        observaciones TEXT,
        items_json TEXT
      )
    ''');
  }

  Future<void> _cargarNotas() async {
    await _asegurarTablaEmbalaje();
    final db = await DBHelper.database;
    final data = await db.query('notas_embalaje', orderBy: 'id DESC');
    setState(() {
      _notasEntrega = data;
      _cargando = false;
    });
  }
  Future<void> _nuevaNotaEntrega() async {
    await _asegurarTablaEmbalaje();
    final db = await DBHelper.database;
    final clientes = await db.query('clientes', orderBy: 'nombre ASC');
    final modelos = await db.query('modelos', orderBy: 'codigo ASC');

    String modoEncabezado = 'PROPIO'; // 'PROPIO' o 'CLIENTE'
    int emisorClienteId =
        clientes.isNotEmpty ? (clientes.first['id'] as int) : 0;

    final receptorCtrl = TextEditingController();
    final dirEntregaCtrl = TextEditingController();
    final obsCtrl = TextEditingController();

    int? modeloSelId =
        modelos.isNotEmpty ? (modelos.first['id'] as int) : null;
    final codigoProdCtrl = TextEditingController(
      text: modelos.isNotEmpty ? txt(modelos.first, 'codigo') : 'EMB-01',
    );
    final descProdCtrl = TextEditingController(
      text: modelos.isNotEmpty ? txt(modelos.first, 'nombre') : '',
    );
    final unidadProdCtrl = TextEditingController(text: 'PZA');
    final cantProdCtrl = TextEditingController(text: '10');

    List<Map<String, dynamic>> partidas = [];

    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateSheet) {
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
                  const Text('Nueva Nota de Entrega (Embalaje)',
                      style:
                          TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    value: modoEncabezado,
                    isExpanded: true,
                    decoration: const InputDecoration(
                        labelText: '1. Formato de Encabezado (Emisor)'),
                    items: const [
                      DropdownMenuItem(
                        value: 'PROPIO',
                        child: Text(
                            'SOLUCIONES INTEGRALES E INNOVACIONES (Propio)'),
                      ),
                      DropdownMenuItem(
                        value: 'CLIENTE',
                        child: Text('A nombre de Cliente dado de alta'),
                      ),
                    ],
                    onChanged: (v) =>
                        setStateSheet(() => modoEncabezado = v!),
                  ),
                  if (modoEncabezado == 'CLIENTE')
                    clientes.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.symmetric(vertical: 6),
                            child: Text(
                              'No hay clientes dados de alta. Agrégalos en el ícono de contactos arriba.',
                              style: TextStyle(color: Colors.red, fontSize: 12),
                            ),
                          )
                        : DropdownButtonFormField<int>(
                            value: emisorClienteId,
                            isExpanded: true,
                            decoration: const InputDecoration(
                                labelText: 'Seleccionar Cliente para Encabezado'),
                            items: clientes.map((c) {
                              return DropdownMenuItem<int>(
                                value: c['id'] as int,
                                child: Text(
                                    '${txt(c, 'codigo')} - ${txt(c, 'nombre')}'),
                              );
                            }).toList(),
                            onChanged: (v) =>
                                setStateSheet(() => emisorClienteId = v!),
                          ),
                  TextField(
                    controller: receptorCtrl,
                    decoration: const InputDecoration(
                      labelText: '2. Entregar a (Destinatario / Planta)',
                    ),
                  ),
                  TextField(
                    controller: dirEntregaCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Dirección / Punto de Entrega',
                    ),
                  ),
                  TextField(
                    controller: obsCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Observaciones / Orden o Transporte (Opcional)',
                    ),
                  ),
                  const Divider(height: 18, thickness: 1.5),
                  const Text('3. PRODUCTOS A ENTREGAR (SIN PRECIOS)',
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1B5E20))),
                  if (modelos.isNotEmpty)
                    DropdownButtonFormField<int>(
                      value: modeloSelId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                          labelText: 'Cargar desde Catálogo de Modelos (Opcional)'),
                      items: modelos.map((m) {
                        return DropdownMenuItem<int>(
                          value: m['id'] as int,
                          child:
                              Text('${txt(m, 'codigo')} - ${txt(m, 'nombre')}'),
                        );
                      }).toList(),
                      onChanged: (v) {
                        final mod = modelos.firstWhere((e) => e['id'] == v);
                        setStateSheet(() {
                          modeloSelId = v;
                          codigoProdCtrl.text = txt(mod, 'codigo');
                          descProdCtrl.text =
                              '${txt(mod, 'nombre')} (${numVal(mod, 'largo_in')}" x ${numVal(mod, 'ancho_in')}")';
                        });
                      },
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: codigoProdCtrl,
                          decoration:
                              const InputDecoration(labelText: 'Código'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: descProdCtrl,
                          decoration: const InputDecoration(
                              labelText: 'Descripción del Producto'),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: cantProdCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration:
                              const InputDecoration(labelText: 'Cantidad'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: unidadProdCtrl,
                          decoration:
                              const InputDecoration(labelText: 'Unidad (PZA)'),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.add_circle,
                            color: Color(0xFF1B5E20), size: 36),
                        tooltip: 'Agregar producto',
                        onPressed: () {
                          final cant =
                              double.tryParse(cantProdCtrl.text) ?? 0.0;
                          if (descProdCtrl.text.trim().isEmpty || cant <= 0) {
                            return;
                          }
                          setStateSheet(() {
                            partidas.add({
                              'codigo': codigoProdCtrl.text.trim(),
                              'descripcion': descProdCtrl.text.trim(),
                              'unidad': unidadProdCtrl.text.trim().isEmpty
                                  ? 'PZA'
                                  : unidadProdCtrl.text.trim().toUpperCase(),
                              'cantidad': cant,
                            });
                            descProdCtrl.clear();
                            cantProdCtrl.text = '1';
                          });
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ...partidas.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final p = entry.value;
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                          '${numVal(p, 'cantidad').toStringAsFixed(0)} ${txt(p, 'unidad')} | ${txt(p, 'codigo')} - ${txt(p, 'descripcion')}'),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete,
                            color: Colors.red, size: 18),
                        onPressed: () =>
                            setStateSheet(() => partidas.removeAt(idx)),
                      ),
                    );
                  }),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: partidas.isEmpty
                          ? null
                          : () async {
                              if (modoEncabezado == 'CLIENTE' &&
                                  clientes.isEmpty) {
                                return;
                              }
                              final folio = await DBHelper.generarFolioDiario(
                                  'notas_embalaje');
                              final fecha = DateFormat('yyyy-MM-dd')
                                  .format(DateTime.now());

                              final notaGuardar = {
                                'folio': folio,
                                'fecha': fecha,
                                'modo_encabezado': modoEncabezado,
                                'emisor_id': modoEncabezado == 'CLIENTE'
                                    ? emisorClienteId
                                    : 0,
                                'receptor_nombre': receptorCtrl.text.trim(),
                                'receptor_direccion':
                                    dirEntregaCtrl.text.trim(),
                                'observaciones': obsCtrl.text.trim(),
                                'items_json': jsonEncode(partidas),
                              };

                              await db.insert('notas_embalaje', notaGuardar);
                              if (ctx.mounted) Navigator.pop(ctx);
                              _cargarNotas();

                              if (mounted) {
                                final lineas = partidas
                                    .map((e) =>
                                        '• ${numVal(e, 'cantidad').toStringAsFixed(0)} ${txt(e, 'unidad')} - ${txt(e, 'descripcion')}')
                                    .join('\n');
                                await WhatsAppHelper.enviarReporte(
                                  context,
                                  '📦 *NOTA DE ENTREGA EMBALAJE*\n'
                                  'Folio: *#$folio*\n'
                                  'Destino: ${receptorCtrl.text.trim()}\n'
                                  'Fecha: $fecha\n\n'
                                  '*Material entregado:*\n$lineas',
                                );
                              }
                            },
                      child: const Text('Guardar Nota de Entrega'),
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

  Future<void> _verPdfNotaEntrega(Map<String, dynamic> nota) async {
    final db = await DBHelper.database;
    final modo = txt(nota, 'modo_encabezado', def: 'PROPIO');
    Map<String, dynamic>? clienteEmisor;

    if (modo == 'CLIENTE') {
      final res = await db.query('clientes',
          where: 'id = ?', whereArgs: [nota['emisor_id']]);
      if (res.isNotEmpty) {
        clienteEmisor = res.first;
      }
    }

    final rawItems = txt(nota, 'items_json');
    final List<Map<String, dynamic>> partidas = rawItems.startsWith('[')
        ? (jsonDecode(rawItems) as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList()
        : [];

    await GeneradorPdf.imprimirNotaEmbalaje(
      nota: nota,
      partidas: partidas,
      clienteEmisor: clienteEmisor,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Embalaje y Entregas'),
        actions: [
          IconButton(
            icon: const Icon(Icons.contacts),
            tooltip: 'Catálogo Clientes (Encabezados)',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const CatalogosPage(tabInicial: 0),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _nuevaNotaEntrega,
        icon: const Icon(Icons.note_add),
        label: const Text('Nota Entrega'),
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _notasEntrega.isEmpty
              ? const Center(
                  child: Text('No hay notas de entrega registradas.'))
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 80),
                  itemCount: _notasEntrega.length,
                  itemBuilder: (ctx, i) {
                    final n = _notasEntrega[i];
                    final esCliente =
                        txt(n, 'modo_encabezado') == 'CLIENTE';
                    return Card(
                      margin: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      child: ListTile(
                        title: Text(
                          'Entrega #${txt(n, 'folio')} - ${txt(n, 'receptor_nombre', def: 'Cliente')}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          'Fecha: ${txt(n, 'fecha')} | Formato: ${esCliente ? 'Encabezado Cliente' : 'Soluciones Integrales'}\n'
                          'Destino: ${txt(n, 'receptor_direccion')}',
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.picture_as_pdf,
                              color: Colors.red),
                          tooltip: 'PDF Nota de Entrega',
                          onPressed: () => _verPdfNotaEntrega(n),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
