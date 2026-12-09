import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../db/db_helper.dart';
import '../utils/generador_pdf.dart';
import '../utils/nube_sync.dart';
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

  Future<void> _asegurarTablasEmbalaje() async {
    final db = await DBHelper.database;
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
    for (final col in [
      'ALTER TABLE notas_embalaje ADD COLUMN certificado_id INTEGER DEFAULT 0',
      'ALTER TABLE notas_embalaje ADD COLUMN hora_salida TEXT',
      'ALTER TABLE notas_embalaje ADD COLUMN hora_arribo TEXT',
      'ALTER TABLE notas_embalaje ADD COLUMN de_parte_de TEXT',
    ]) {
      try {
        await db.execute(col);
      } catch (_) {}
    }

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
  }

  Future<String> _generarCodigoEmbalaje() async {
    await _asegurarTablasEmbalaje();
    final db = await DBHelper.database;
    final res = await db.rawQuery(
      "SELECT codigo FROM catalogo_embalaje WHERE codigo LIKE 'EMB-%'",
    );
    int maxNum = 0;
    for (final row in res) {
      final partes = txt(row, 'codigo').split('-');
      if (partes.length == 2) {
        final actual = int.tryParse(partes.last) ?? 0;
        if (actual > maxNum) maxNum = actual;
      }
    }
    return 'EMB-${(maxNum + 1).toString().padLeft(4, '0')}';
  }

  Future<void> _cargarNotas() async {
    await _asegurarTablasEmbalaje();
    final db = await DBHelper.database;
    final data = await db.rawQuery('''
      SELECT ne.*, ct.nombre as cert_nombre, ct.folio_cert as cert_folio,
             ct.ruta_archivo as cert_ruta
      FROM notas_embalaje ne
      LEFT JOIN certificados_tratamiento ct ON ne.certificado_id = ct.id
      ORDER BY ne.id DESC
    ''');
    if (mounted) {
      setState(() {
        _notasEntrega = data;
        _cargando = false;
      });
    }
  }
  Future<void> _abrirCatalogoEmbalaje() async {
    await _asegurarTablasEmbalaje();
    final db = await DBHelper.database;

    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateSheet) {
          return FutureBuilder<List<Map<String, dynamic>>>(
            future: db.query('catalogo_embalaje', orderBy: 'codigo ASC'),
            builder: (ctx, snap) {
              final listaEmb = snap.data ?? [];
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
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Catálogo Códigos Embalaje',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.bold)),
                        ElevatedButton.icon(
                          icon: const Icon(Icons.add),
                          label: const Text('Nuevo Código'),
                          onPressed: () async {
                            final sigCod = await _generarCodigoEmbalaje();
                            final codCtrl = TextEditingController(text: sigCod);
                            final descCtrl = TextEditingController();
                            final unidCtrl = TextEditingController(text: 'PZA');

                            if (!ctx.mounted) return;
                            await showDialog(
                              context: ctx,
                              builder: (dCtx) => AlertDialog(
                                title: const Text('Alta Código de Embalaje'),
                                content: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    TextField(
                                      controller: codCtrl,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'Código (Automático EMB-0001)'),
                                    ),
                                    TextField(
                                      controller: descCtrl,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'Descripción del Producto'),
                                    ),
                                    TextField(
                                      controller: unidCtrl,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'Unidad (PZA, PAQ, ROLLO, JGO)'),
                                    ),
                                  ],
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(dCtx),
                                    child: const Text('Cancelar'),
                                  ),
                                  ElevatedButton(
                                    onPressed: () async {
                                      if (descCtrl.text.trim().isEmpty) return;
                                      await db.insert(
                                        'catalogo_embalaje',
                                        {
                                          'codigo': codCtrl.text.trim(),
                                          'descripcion': descCtrl.text.trim(),
                                          'unidad': unidCtrl.text.trim().isEmpty
                                              ? 'PZA'
                                              : unidCtrl.text
                                                  .trim()
                                                  .toUpperCase(),
                                        },
                                        conflictAlgorithm:
                                            ConflictAlgorithm.replace,
                                      );
                                      if (dCtx.mounted) Navigator.pop(dCtx);
                                      setStateSheet(() {});
                                    },
                                    child: const Text('Guardar'),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                    const Divider(),
                    if (listaEmb.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('Sin códigos de embalaje registrados.'),
                      )
                    else
                      SizedBox(
                        height: 240,
                        child: ListView.builder(
                          itemCount: listaEmb.length,
                          itemBuilder: (ctx, i) {
                            final item = listaEmb[i];
                            return ListTile(
                              dense: true,
                              title: Text(
                                  '${txt(item, 'codigo')} - ${txt(item, 'descripcion')}'),
                              subtitle: Text('Unidad: ${txt(item, 'unidad')}'),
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
  Future<void> _abrirGestorCertificados() async {
    await _asegurarTablasEmbalaje();
    final db = await DBHelper.database;

    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateSheet) {
          return FutureBuilder<List<Map<String, dynamic>>>(
            future:
                db.query('certificados_tratamiento', orderBy: 'id DESC'),
            builder: (ctx, snap) {
              final certs = snap.data ?? [];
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
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Certificados NIMF-15 (PDF)',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.bold)),
                        ElevatedButton.icon(
                          icon: const Icon(Icons.upload_file),
                          label: const Text('Subir PDF'),
                          onPressed: () async {
                            final res = await FilePicker.platform.pickFiles(
                              type: FileType.custom,
                              allowedExtensions: ['pdf'],
                            );
                            if (res == null ||
                                res.files.single.path == null) {
                              return;
                            }
                            final rutaOrig = res.files.single.path!;
                            final nomCtrl = TextEditingController(
                                text: p.basenameWithoutExtension(rutaOrig));
                            final folCtrl = TextEditingController();

                            if (!ctx.mounted) return;
                            await showDialog(
                              context: ctx,
                              builder: (dCtx) => AlertDialog(
                                title: const Text('Guardar Certificado PDF'),
                                content: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    TextField(
                                      controller: nomCtrl,
                                      decoration: const InputDecoration(
                                          labelText: 'Nombre / Cliente'),
                                    ),
                                    TextField(
                                      controller: folCtrl,
                                      decoration: const InputDecoration(
                                          labelText: 'Folio del Certificado'),
                                    ),
                                  ],
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(dCtx),
                                    child: const Text('Cancelar'),
                                  ),
                                  ElevatedButton(
                                    onPressed: () async {
                                      final dbDir = await getDatabasesPath();
                                      final dirCerts = Directory(
                                          p.join(dbDir, 'certificados_pdf'));
                                      if (!await dirCerts.exists()) {
                                        await dirCerts.create(recursive: true);
                                      }
                                      final destino = p.join(
                                          dirCerts.path,
                                          '${DateTime.now().millisecondsSinceEpoch}_${p.basename(rutaOrig)}');
                                      await File(rutaOrig).copy(destino);
                                      await db.insert(
                                          'certificados_tratamiento', {
                                        'nombre': nomCtrl.text.trim(),
                                        'folio_cert': folCtrl.text.trim(),
                                        'fecha': DateFormat('yyyy-MM-dd')
                                            .format(DateTime.now()),
                                        'ruta_archivo': destino,
                                      });
                                      if (dCtx.mounted) Navigator.pop(dCtx);
                                      setStateSheet(() {});
                                    },
                                    child: const Text('Guardar'),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                    const Divider(),
                    if (certs.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('No hay certificados cargados aún.'),
                      )
                    else
                      SizedBox(
                        height: 220,
                        child: ListView.builder(
                          itemCount: certs.length,
                          itemBuilder: (ctx, i) {
                            final c = certs[i];
                            return ListTile(
                              leading: const Icon(Icons.picture_as_pdf,
                                  color: Colors.red),
                              title: Text(txt(c, 'nombre')),
                              subtitle: Text(
                                  'Folio: ${txt(c, 'folio_cert')} | Fecha: ${txt(c, 'fecha')}'),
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
  Future<void> _seleccionarYAdjuntarCertificado(
      Map<String, dynamic> nota) async {
    await _asegurarTablasEmbalaje();
    final db = await DBHelper.database;
    final certs =
        await db.query('certificados_tratamiento', orderBy: 'id DESC');
    if (certs.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text(
                'Primero sube un certificado PDF arriba en el ícono de escudo.')),
      );
      return;
    }
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Adjuntar Certificado a #${txt(nota, 'folio')}'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: certs.length,
            itemBuilder: (ctx, i) {
              final c = certs[i];
              return ListTile(
                leading:
                    const Icon(Icons.verified_user, color: Color(0xFF1B5E20)),
                title: Text(txt(c, 'nombre')),
                subtitle: Text('Folio: ${txt(c, 'folio_cert')}'),
                onTap: () async {
                  await db.update(
                    'notas_embalaje',
                    {'certificado_id': c['id']},
                    where: 'id = ?',
                    whereArgs: [nota['id']],
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  _cargarNotas();
                },
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _nuevaNotaEntrega() async {
    await _asegurarTablasEmbalaje();
    final db = await DBHelper.database;
    final clientes = await db.query('clientes', orderBy: 'nombre ASC');
    final modelos = await db.query('modelos', orderBy: 'codigo ASC');
    var catEmbalaje =
        await db.query('catalogo_embalaje', orderBy: 'codigo ASC');

    String modoEncabezado = 'PROPIO';
    int? emisorClienteId =
        clientes.isNotEmpty ? (clientes.first['id'] as int) : null;

    final deParteDeCtrl = TextEditingController(
      text: 'SOLUCIONES INTEGRALES E INNOVACIONES',
    );
    final receptorCtrl = TextEditingController();
    final calleCtrl = TextEditingController();
    final numDirCtrl = TextEditingController();
    final coloniaCtrl = TextEditingController();
    final ciudadCtrl = TextEditingController();
    final horaSalidaCtrl = TextEditingController(
        text: DateFormat('HH:mm').format(DateTime.now()));
    final horaArriboCtrl = TextEditingController();
    final obsCtrl = TextEditingController();

    final primerSigEmb = await _generarCodigoEmbalaje();
    final codigoProdCtrl = TextEditingController(text: primerSigEmb);
    final descProdCtrl = TextEditingController();
    final unidadProdCtrl = TextEditingController(text: 'PZA');
    final cantProdCtrl = TextEditingController(text: '1');

    List<Map<String, dynamic>> construirOpciones(
      List<Map<String, dynamic>> cat,
      List<Map<String, dynamic>> mods,
    ) {
      final lista = <Map<String, dynamic>>[];
      for (final m in mods) {
        lista.add({
          'tipo': 'MODELO',
          'codigo': txt(m, 'codigo'),
          'descripcion': txt(m, 'nombre'),
          'unidad': 'PZA',
          'stock': numVal(m, 'stock_terminado'),
        });
      }
      for (final e in cat) {
        lista.add({
          'tipo': 'EMB',
          'codigo': txt(e, 'codigo'),
          'descripcion': txt(e, 'descripcion'),
          'unidad': txt(e, 'unidad', def: 'PZA'),
          'stock': 999999.0,
        });
      }
      return lista;
    }

    var opcionesProductos = construirOpciones(catEmbalaje, modelos);
    final List<Map<String, dynamic>> partidas = [];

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
                  const Text('Nueva Orden / Nota de Entrega Embalaje',
                      style:
                          TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(
                          value: 'PROPIO', label: Text('Membrete Propio')),
                      ButtonSegment(
                          value: 'CLIENTE', label: Text('Membrete Cliente')),
                    ],
                    selected: {modoEncabezado},
                    onSelectionChanged: (s) {
                      setStateSheet(() {
                        modoEncabezado = s.first;
                        if (modoEncabezado == 'PROPIO') {
                          deParteDeCtrl.text =
                              'SOLUCIONES INTEGRALES E INNOVACIONES';
                        } else if (clientes.isNotEmpty) {
                          final cliSel = clientes.firstWhere(
                            (e) => e['id'] == emisorClienteId,
                            orElse: () => clientes.first,
                          );
                          deParteDeCtrl.text = txt(cliSel, 'nombre');
                        }
                      });
                    },
                  ),
                  if (modoEncabezado == 'CLIENTE' && clientes.isNotEmpty)
                    DropdownButtonFormField<int>(
                      value: emisorClienteId,
                      decoration: const InputDecoration(
                          labelText: 'Cliente Emisor del Formato'),
                      items: clientes
                          .map((c) => DropdownMenuItem<int>(
                                value: c['id'] as int,
                                child: Text(txt(c, 'nombre')),
                              ))
                          .toList(),
                      onChanged: (v) {
                        setStateSheet(() {
                          emisorClienteId = v;
                          final cliSel = clientes.firstWhere(
                            (e) => e['id'] == v,
                            orElse: () => clientes.first,
                          );
                          deParteDeCtrl.text = txt(cliSel, 'nombre');
                        });
                      },
                    ),
                  if (clientes.isNotEmpty)
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Elegir De Parte de Quién (Rápido)',
                      ),
                      items: [
                        const DropdownMenuItem<String>(
                          value: 'SOLUCIONES INTEGRALES E INNOVACIONES',
                          child: Text(
                              'SOLUCIONES INTEGRALES E INNOVACIONES (Propio)'),
                        ),
                        ...clientes.map((c) => DropdownMenuItem<String>(
                              value: txt(c, 'nombre'),
                              child: Text(txt(c, 'nombre')),
                            )),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setStateSheet(() => deParteDeCtrl.text = val);
                        }
                      },
                    ),
                  TextField(
                    controller: deParteDeCtrl,
                    decoration: const InputDecoration(
                      labelText: 'De parte de quién (Remitente / Entrega) *',
                    ),
                  ),
                  if (clientes.isNotEmpty)
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      decoration: const InputDecoration(
                          labelText: 'Autocompletar Cliente Destino'),
                      items: clientes
                          .map((c) => DropdownMenuItem<String>(
                                value: txt(c, 'nombre'),
                                child: Text(txt(c, 'nombre')),
                              ))
                          .toList(),
                      onChanged: (nom) {
                        if (nom == null) return;
                        final cli = clientes
                            .firstWhere((e) => txt(e, 'nombre') == nom);
                        setStateSheet(() {
                          receptorCtrl.text = nom;
                          calleCtrl.text = txt(cli, 'direccion_entrega');
                        });
                      },
                    ),
                  TextField(
                      controller: receptorCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Cliente / Destino *')),
                  Row(
                    children: [
                      Expanded(
                          flex: 3,
                          child: TextField(
                              controller: calleCtrl,
                              decoration: const InputDecoration(
                                  labelText: 'Calle / Parque Ind.'))),
                      const SizedBox(width: 6),
                      Expanded(
                          child: TextField(
                              controller: numDirCtrl,
                              decoration:
                                  const InputDecoration(labelText: 'No.'))),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                          child: TextField(
                              controller: coloniaCtrl,
                              decoration:
                                  const InputDecoration(labelText: 'Colonia'))),
                      const SizedBox(width: 6),
                      Expanded(
                          child: TextField(
                              controller: ciudadCtrl,
                              decoration:
                                  const InputDecoration(labelText: 'Ciudad'))),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                          child: TextField(
                              controller: horaSalidaCtrl,
                              decoration: const InputDecoration(
                                  labelText: 'Hora Salida'))),
                      const SizedBox(width: 8),
                      Expanded(
                          child: TextField(
                              controller: horaArriboCtrl,
                              decoration: const InputDecoration(
                                  labelText: 'Hora Arribo'))),
                    ],
                  ),
                  TextField(
                      controller: obsCtrl,
                      decoration:
                          const InputDecoration(labelText: 'Observaciones')),
                  const Divider(),
                  if (opcionesProductos.isNotEmpty)
                    DropdownButtonFormField<int>(
                      isExpanded: true,
                      decoration: const InputDecoration(
                          labelText: 'Seleccionar Tarima o Código Embalaje'),
                      items: opcionesProductos.asMap().entries.map((entry) {
                        final op = entry.value;
                        final esMod = op['tipo'] == 'MODELO';
                        final stk = numVal(op, 'stock');
                        final hay = !esMod || stk > 0;
                        return DropdownMenuItem<int>(
                          value: entry.key,
                          child: Row(
                            children: [
                              Icon(
                                hay ? Icons.check_circle : Icons.cancel,
                                color: hay ? Colors.green : Colors.red,
                                size: 16,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  esMod
                                      ? '${txt(op, 'codigo')} - ${txt(op, 'descripcion')} (Disp: ${stk.toStringAsFixed(0)})'
                                      : '${txt(op, 'codigo')} - ${txt(op, 'descripcion')}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                      onChanged: (idx) {
                        if (idx == null) return;
                        final op = opcionesProductos[idx];
                        setStateSheet(() {
                          codigoProdCtrl.text = txt(op, 'codigo');
                          descProdCtrl.text = txt(op, 'descripcion');
                          unidadProdCtrl.text = txt(op, 'unidad');
                        });
                      },
                    ),
                  Row(
                    children: [
                      Expanded(
                          flex: 2,
                          child: TextField(
                              controller: codigoProdCtrl,
                              decoration:
                                  const InputDecoration(labelText: 'Código'))),
                      const SizedBox(width: 6),
                      Expanded(
                          flex: 3,
                          child: TextField(
                              controller: descProdCtrl,
                              decoration: const InputDecoration(
                                  labelText: 'Descripción'))),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                          child: TextField(
                              controller: cantProdCtrl,
                              keyboardType: TextInputType.number,
                              decoration:
                                  const InputDecoration(labelText: 'Cant.'))),
                      const SizedBox(width: 6),
                      Expanded(
                          child: TextField(
                              controller: unidadProdCtrl,
                              decoration:
                                  const InputDecoration(labelText: 'Unidad'))),
                      IconButton(
                        icon: const Icon(Icons.add_circle,
                            color: Color(0xFF1B5E20), size: 34),
                        onPressed: () async {
                          final cant = double.tryParse(cantProdCtrl.text) ?? 0;
                          if (cant <= 0 || descProdCtrl.text.trim().isEmpty) {
                            return;
                          }
                          final codFinal = codigoProdCtrl.text.trim();
                          final descFinal = descProdCtrl.text.trim();
                          final unidFinal = unidadProdCtrl.text.trim().isEmpty
                              ? 'PZA'
                              : unidadProdCtrl.text.trim().toUpperCase();

                          final modMatch = modelos.where((m) =>
                              txt(m, 'codigo').toUpperCase() ==
                              codFinal.toUpperCase());
                          if (modMatch.isNotEmpty) {
                            final disp =
                                numVal(modMatch.first, 'stock_terminado');
                            double yaAgregado = 0;
                            for (final pItem in partidas) {
                              if (txt(pItem, 'codigo').toUpperCase() ==
                                  codFinal.toUpperCase()) {
                                yaAgregado += numVal(pItem, 'cantidad');
                              }
                            }
                            if ((cant + yaAgregado) > disp) {
                              if (ctx.mounted) {
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                        'ORDEN BLOQUEADA: Solo hay ${disp.toStringAsFixed(0)} pzas terminadas disponibles de $codFinal.'),
                                    backgroundColor: Colors.red.shade700,
                                  ),
                                );
                              }
                              return;
                            }
                          }

                          if (codFinal.toUpperCase().startsWith('EMB-')) {
                            await db.insert(
                              'catalogo_embalaje',
                              {
                                'codigo': codFinal.toUpperCase(),
                                'descripcion': descFinal,
                                'unidad': unidFinal,
                              },
                              conflictAlgorithm: ConflictAlgorithm.ignore,
                            );
                            catEmbalaje = await db.query('catalogo_embalaje',
                                orderBy: 'codigo ASC');
                          }

                          final sigEmb = await _generarCodigoEmbalaje();
                          setStateSheet(() {
opcionesProductos =
construirOpciones(catEmbalaje, modelos);
partidas.add({
'codigo': codFinal,
'descripcion': descFinal,
'unidad': unidFinal,
'cantidad': cant,
});
codigoProdCtrl.text = sigEmb;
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
final pItem = entry.value;
return ListTile(
dense: true,
contentPadding: EdgeInsets.zero,
title: Text(
'${numVal(pItem, 'cantidad').toStringAsFixed(0)} ${txt(pItem, 'unidad')} | ${txt(pItem, 'codigo')} - ${txt(pItem, 'descripcion')}'),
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
style: ElevatedButton.styleFrom(
backgroundColor: const Color(0xFF1B5E20),
foregroundColor: Colors.white,
),
onPressed: partidas.isEmpty
? null
: () async {
final modsAct = await db.query('modelos');
final List faltantes = [];
for (final pItem in partidas) {
final codReq =
txt(pItem, 'codigo').toUpperCase();
final cantReq = numVal(pItem, 'cantidad');
for (final m in modsAct) {
if (txt(m, 'codigo').toUpperCase() ==
codReq) {
final disp = numVal(m, 'stock_terminado');
if (cantReq > disp) {
faltantes.add(
'• $codReq (${txt(m, 'nombre')}): Req. ${cantReq.toStringAsFixed(0)} / Disp. ${disp.toStringAsFixed(0)}');
}
}
}
}
if (faltantes.isNotEmpty) {
if (ctx.mounted) {
await showDialog(
context: ctx,
builder: (dCtx) => AlertDialog(
title: const Text(
'Orden Bloqueada: Sin Stock',
style: TextStyle(color: Colors.red),
),
content: Text(
'No hay existencias suficientes para generar esta orden de embalaje:\n\n${faltantes.join('\n')}',
),
actions: [
TextButton(
onPressed: () => Navigator.pop(dCtx),
child: const Text('Cerrar'),
),
ElevatedButton.icon(
icon: const Icon(Icons.send),
label: const Text('Alertar WhatsApp'),
onPressed: () async {
Navigator.pop(dCtx);
await WhatsAppHelper.enviarReporte(
context,
'🚨 ALERTA FALTANTE PARA EMBALAJE\n'
'Cliente: ${receptorCtrl.text.trim()}\n'
'Faltante en almacén:\n${faltantes.join('\n')}',
);
},
),
],
),
);
}
return;
}
for (final pItem in partidas) {
final codReq =
txt(pItem, 'codigo').toUpperCase();
final cantReq = numVal(pItem, 'cantidad');
await db.rawUpdate(
'UPDATE modelos SET stock_terminado = MAX(0, COALESCE(stock_terminado, 0) - ?) WHERE UPPER(codigo) = ?',
[cantReq, codReq],
);
}
final folio = await DBHelper.generarFolioDiario(
'notas_embalaje');
final fecha = DateFormat('yyyy-MM-dd')
.format(DateTime.now());
final List partesDir = [];
if (calleCtrl.text.trim().isNotEmpty) {
partesDir.add(calleCtrl.text.trim());
}
if (numDirCtrl.text.trim().isNotEmpty) {
partesDir.add('#${numDirCtrl.text.trim()}');
}
if (coloniaCtrl.text.trim().isNotEmpty) {
partesDir
.add('Col. ${coloniaCtrl.text.trim()}');
}
if (ciudadCtrl.text.trim().isNotEmpty) {
partesDir.add(ciudadCtrl.text.trim());
}
final direccionCompleta = partesDir.join(', ');
await db.insert('notas_embalaje', {
'folio': folio,
'fecha': fecha,
'modo_encabezado': modoEncabezado,
'emisor_id': modoEncabezado == 'CLIENTE'
? emisorClienteId
: 0,
'de_parte_de': deParteDeCtrl.text.trim(),
'receptor_nombre': receptorCtrl.text.trim(),
'receptor_direccion': direccionCompleta,
'hora_salida': horaSalidaCtrl.text.trim(),
'hora_arribo': horaArriboCtrl.text.trim(),
'observaciones': obsCtrl.text.trim(),
'items_json': jsonEncode(partidas),
'certificado_id': 0,
});
await NubeSync.sincronizarAhora();
if (ctx.mounted) Navigator.pop(ctx);
_cargarNotas();
if (mounted) {
final lineas = partidas
.map((e) =>
'• ${numVal(e, 'cantidad').toStringAsFixed(0)} ${txt(e, 'unidad')} [${txt(e, 'codigo')}] - ${txt(e, 'descripcion')}')
.join('\n');
await WhatsAppHelper.enviarReporte(
context,
'📦 NOTA DE ENTREGA EMBALAJE\n'
'Folio: #$folio\n'
'De parte de: ${deParteDeCtrl.text.trim()}\n'
'Destino: ${receptorCtrl.text.trim()}\n'
'Dirección: $direccionCompleta\n'
'Salida: ${horaSalidaCtrl.text.trim()} | Arribo: ${horaArriboCtrl.text.trim()}\n'
'Fecha: $fecha\n\n'
'Material entregado:\n$lineas',
);
}
},
child: const Text('Guardar Orden / Nota de Entrega'),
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
    Future<void> _convertirNotaAFacturaVenta(Map<String, dynamic> nota) async {
    final db = await DBHelper.database;
    final rawItems = txt(nota, 'items_json');
    final List<Map<String, dynamic>> partidas = rawItems.startsWith('[')
        ? (jsonDecode(rawItems) as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList()
        : [];

    if (partidas.isEmpty) return;

    final cliRes = await db.query(
      'clientes',
      where: 'nombre = ?',
      whereArgs: [txt(nota, 'receptor_nombre')],
    );
    final cli = cliRes.isNotEmpty ? cliRes.first : <String, dynamic>{};

    final preciosCtrls = List.generate(
      partidas.length,
      (_) => TextEditingController(text: '0.00'),
    );

    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Facturar Embalaje #${txt(nota, 'folio')}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Cliente: ${txt(nota, 'receptor_nombre')}',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              const Text(
                'Captura el precio unitario SIN IVA para pasar esta entrega a Ventas / Siigo:',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 10),
              ...List.generate(partidas.length, (i) {
                final pItem = partidas[i];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: TextField(
                    controller: preciosCtrls[i],
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText:
                          'P. Unit s/IVA: ${numVal(pItem, 'cantidad').toStringAsFixed(0)} ${txt(pItem, 'unidad')} - ${txt(pItem, 'descripcion')}',
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                );
              }),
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
              double subtotal = 0;
              final List<Map<String, dynamic>> itemsVenta = [];

              for (int i = 0; i < partidas.length; i++) {
                final pItem = partidas[i];
                final cant = numVal(pItem, 'cantidad');
                final pUnit = double.tryParse(preciosCtrls[i].text) ?? 0.0;
                final sub = cant * pUnit;
                subtotal += sub;
                itemsVenta.add({
                  'descripcion':
                      'SERVICIO EMBALAJE (${txt(pItem, 'codigo')}): ${txt(pItem, 'descripcion')} [Entrega #${txt(nota, 'folio')}]',
                  'cantidad': cant,
                  'precio_unitario': pUnit,
                  'subtotal': sub,
                });
              }

              if (subtotal <= 0) return;
              final iva = subtotal * 0.16;
              final total = subtotal + iva;
              final folioVenta = await DBHelper.generarFolioDiario('ventas');
              final fechaHoy = DateFormat('yyyy-MM-dd').format(DateTime.now());

              final ventaId = await db.insert('ventas', {
                'folio': folioVenta,
                'cliente_nombre': txt(nota, 'receptor_nombre'),
                'cliente_rfc': txt(cli, 'rfc'),
                'cliente_cp': txt(cli, 'cp'),
                'direccion_entrega': txt(nota, 'receptor_direccion'),
                'regimen_receptor': txt(cli, 'regimen_fiscal',
                    def: '601 - General de Ley Personas Morales'),
                'uso_cfdi':
                    txt(cli, 'uso_cfdi', def: 'G03 - Gastos en general'),
                'forma_pago': '03 - Transferencia electrónica de fondos',
                'metodo_pago': 'PUE - Pago en una sola exhibición',
                'uuid_sat': '',
                'fecha': fechaHoy,
                'estatus': 'PENDIENTE PAGO',
                'subtotal': subtotal,
                'iva': iva,
                'total': total,
              });

              for (final iv in itemsVenta) {
                await db.insert('venta_items', {
                  'venta_id': ventaId,
                  'modelo_id': null,
                  'descripcion': iv['descripcion'],
                  'cantidad': iv['cantidad'],
                  'precio_unitario': iv['precio_unitario'],
                  'subtotal': iv['subtotal'],
                });
              }

              await NubeSync.sincronizarAhora();
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Listo: Creada Venta #$folioVenta por \$${total.toStringAsFixed(2)}. Abre Ventas -> CFDI SAT.',
                    ),
                    backgroundColor: const Color(0xFF1B5E20),
                  ),
                );
              }
            },
            child: const Text('Enviar a Ventas / Siigo'),
          ),
        ],
      ),
    );
  }

  Future<void> _procesarPdfNotaEntrega(
    Map<String, dynamic> nota, {
    required bool compartirDirecto,
  }) async {
    final db = await DBHelper.database;
    final modo = txt(nota, 'modo_encabezado', def: 'PROPIO');
    Map<String, dynamic>? clienteEmisor;

    if (modo == 'CLIENTE') {
      final emisorIdInt =
          int.tryParse(nota['emisor_id']?.toString() ?? '') ?? 0;
      if (emisorIdInt > 0) {
        final res = await db.query(
          'clientes',
          where: 'id = ?',
          whereArgs: [emisorIdInt],
        );
        if (res.isNotEmpty) clienteEmisor = res.first;
      }
      if (clienteEmisor == null && txt(nota, 'emisor_nombre').isNotEmpty) {
        final resNom = await db.query(
          'clientes',
          where: 'nombre = ?',
          whereArgs: [txt(nota, 'emisor_nombre')],
        );
        if (resNom.isNotEmpty) clienteEmisor = resNom.first;
      }
    }

    final notaConEmisor = Map<String, dynamic>.from(nota);
    if (clienteEmisor != null) {
      notaConEmisor['emisor_nombre'] = txt(clienteEmisor, 'nombre');
      notaConEmisor['emisor_rfc'] = txt(clienteEmisor, 'rfc');
      notaConEmisor['emisor_direccion'] = txt(clienteEmisor, 'direccion_fiscal',
          def: txt(clienteEmisor, 'direccion_entrega'));
    }

    final rawItems = txt(nota, 'items_json');
    final List<Map<String, dynamic>> partidas = rawItems.startsWith('[')
        ? (jsonDecode(rawItems) as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList()
        : [];

    final certRuta = txt(nota, 'cert_ruta');
    final certNombre = txt(nota, 'cert_nombre');
    final certFolio = txt(nota, 'cert_folio');
    final descCert = certNombre.isNotEmpty
        ? '$certNombre ${certFolio.isNotEmpty ? '(Folio: $certFolio)' : ''}'
        : '';

    await GeneradorPdf.imprimirNotaEmbalaje(
      nota: notaConEmisor,
      partidas: partidas,
      clienteEmisor: clienteEmisor,
      rutaCertificadoPdf: certRuta,
      nombreCertificado: descCert,
      compartirDirecto: compartirDirecto,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Embalaje y Entregas'),
        actions: [
          IconButton(
            icon: const Icon(Icons.category),
            tooltip: 'Catálogo Códigos Embalaje (EMB-0001)',
            onPressed: _abrirCatalogoEmbalaje,
          ),
          IconButton(
            icon: const Icon(Icons.verified_user),
            tooltip: 'Certificados de Tratamiento (Subir PDF)',
            onPressed: _abrirGestorCertificados,
          ),
          IconButton(
            icon: const Icon(Icons.contacts),
            tooltip: 'Agenda de Clientes y Direcciones',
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
                    final esCliente = txt(n, 'modo_encabezado') == 'CLIENTE';
                    final deParte = txt(n, 'de_parte_de');
                    final certNom = txt(n, 'cert_nombre');
                    final hSal = txt(n, 'hora_salida');
                    final hArr = txt(n, 'hora_arribo');

                    return Card(
                      margin: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
'Entrega #${txt(n, 'folio')} - ${txt(n, 'receptor_nombre', def: 'Cliente')}',
style: const TextStyle(
fontWeight: FontWeight.bold, fontSize: 15),
),
Text(
'Fecha: ${txt(n, 'fecha')} | Formato: ${esCliente ? 'Encabezado Cliente' : 'Soluciones Integrales'}'
'${deParte.isNotEmpty ? '\nDe parte de: $deParte' : ''}\n'
'Destino: ${txt(n, 'receptor_direccion')}'
'${(hSal.isNotEmpty || hArr.isNotEmpty) ? '\nSalida: $hSal | Arribo: $hArr' : ''}',
style: const TextStyle(fontSize: 13),
),
if (certNom.isNotEmpty)
Padding(
padding: const EdgeInsets.only(top: 4),
child: Text(
'✔ Certificado Adjunto: $certNom',
style: const TextStyle(
fontSize: 12,
fontWeight: FontWeight.bold,
color: Color(0xFF1B5E20)),
),
),
const SizedBox(height: 8),
Row(
children: [
Expanded(
child: OutlinedButton(
onPressed: () =>
_seleccionarYAdjuntarCertificado(n),
child: const Text('Adjuntar',
style: TextStyle(fontSize: 11)),
),
),
const SizedBox(width: 4),
Expanded(
child: OutlinedButton(
onPressed: () =>
_convertirNotaAFacturaVenta(n),
child: const Text('Facturar',
style: TextStyle(
fontSize: 11,
fontWeight: FontWeight.bold)),
),
),
const SizedBox(width: 4),
Expanded(
child: OutlinedButton(
onPressed: () => _procesarPdfNotaEntrega(n,
compartirDirecto: false),
child: const Text('Ver PDF',
style: TextStyle(fontSize: 11)),
),
),
const SizedBox(width: 4),
Expanded(
child: ElevatedButton(
onPressed: () => _procesarPdfNotaEntrega(n,
compartirDirecto: true),
child: const Text('Enviar',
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
