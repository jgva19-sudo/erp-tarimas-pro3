import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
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
  Future<void> _asegurarTablasEmbalaje() async {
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
        hora_salida TEXT,
        hora_arribo TEXT,
        observaciones TEXT,
        items_json TEXT,
        certificado_id INTEGER DEFAULT 0
      )
    ''');
    try {
      await db.execute(
          'ALTER TABLE notas_embalaje ADD COLUMN certificado_id INTEGER DEFAULT 0');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE notas_embalaje ADD COLUMN hora_salida TEXT');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE notas_embalaje ADD COLUMN hora_arribo TEXT');
    } catch (_) {}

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
      final cod = txt(row, 'codigo');
      final partes = cod.split('-');
      if (partes.length == 2) {
        final actual = int.tryParse(partes.last) ?? 0;
        if (actual > maxNum) maxNum = actual;
      }
    }
    final siguiente = (maxNum + 1).toString().padLeft(4, '0');
    return 'EMB-$siguiente';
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
    setState(() {
      _notasEntrega = data;
      _cargando = false;
    });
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
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: Center(
                          child: Text(
                              'Aún no hay códigos guardados. Toca "Nuevo Código" para crear EMB-0001.'),
                        ),
                      )
                    else
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 300),
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: listaEmb.length,
                          itemBuilder: (_, i) {
                            final item = listaEmb[i];
                            return ListTile(
                              dense: true,
                              title: Text(
                                '${txt(item, 'codigo')} - ${txt(item, 'descripcion')}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold),
                              ),
                              subtitle:
                                  Text('Unidad: ${txt(item, 'unidad')}'),
                              trailing: IconButton(
                                icon: const Icon(Icons.delete,
                                    color: Colors.red),
                                onPressed: () async {
                                  await db.delete('catalogo_embalaje',
                                      where: 'id = ?',
                                      whereArgs: [item['id']]);
                                  setStateSheet(() {});
                                },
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
              final listaCerts = snap.data ?? [];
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
                        const Text('Certificados de Tratamiento (PDF)',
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
                            final origen = File(res.files.single.path!);
                            final nombreOrig = res.files.single.name;

                            final nomCtrl = TextEditingController(
                              text: nombreOrig.replaceAll('.pdf', ''),
                            );
                            final folioCertCtrl = TextEditingController();

                            if (!ctx.mounted) return;
                            await showDialog(
                              context: ctx,
                              builder: (dCtx) => AlertDialog(
                                title: const Text('Datos del Certificado'),
                                content: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    TextField(
                                      controller: nomCtrl,
                                      decoration: const InputDecoration(
                                          labelText: 'Nombre / Descripción'),
                                    ),
                                    TextField(
                                      controller: folioCertCtrl,
                                      decoration: const InputDecoration(
                                          labelText:
                                              'Folio Certificado / Lote NIMF-15'),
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
                                      final carpetaCerts =
                                          Directory(p.join(dbDir, 'certs'));
                                      if (!await carpetaCerts.exists()) {
                                        await carpetaCerts.create(
                                            recursive: true);
                                      }
                                      final destino = p.join(
                                        carpetaCerts.path,
                                        'cert_${DateTime.now().millisecondsSinceEpoch}.pdf',
                                      );
                                      await origen.copy(destino);

                                      await db.insert(
                                          'certificados_tratamiento', {
                                        'nombre': nomCtrl.text.trim().isEmpty
                                            ? nombreOrig
                                            : nomCtrl.text.trim(),
                                        'folio_cert':
                                            folioCertCtrl.text.trim(),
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
                    if (listaCerts.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: Center(
                            child: Text(
                                'No hay certificados subidos. Toca "Subir PDF".')),
                      )
                    else
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 280),
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: listaCerts.length,
                          itemBuilder: (_, i) {
                            final c = listaCerts[i];
                            return ListTile(
                              leading: const Icon(Icons.picture_as_pdf,
                                  color: Colors.red),
                              title: Text(txt(c, 'nombre'),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                              subtitle: Text(
                                  'Folio: ${txt(c, 'folio_cert', def: 'S/N')} | Fecha: ${txt(c, 'fecha')}'),
                              trailing: IconButton(
                                icon: const Icon(Icons.delete,
                                    color: Colors.red),
                                onPressed: () async {
                                  await db.delete('certificados_tratamiento',
                                      where: 'id = ?', whereArgs: [c['id']]);
                                  setStateSheet(() {});
                                  _cargarNotas();
                                },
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
  Future<void> _seleccionarYAdjuntarCertificado(
      Map<String, dynamic> nota) async {
    await _asegurarTablasEmbalaje();
    final db = await DBHelper.database;
    final certs =
        await db.query('certificados_tratamiento', orderBy: 'id DESC');

    if (!mounted) return;
    if (certs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'No tienes certificados guardados. Súbelos primero en el ícono de escudo arriba.'),
        ),
      );
      return;
    }

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Adjuntar Certificado a #${txt(nota, 'folio')}'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(
                leading: const Icon(Icons.block, color: Colors.grey),
                title: const Text('Sin certificado adjunto'),
                onTap: () async {
                  await db.update('notas_embalaje', {'certificado_id': 0},
                      where: 'id = ?', whereArgs: [nota['id']]);
                  if (ctx.mounted) Navigator.pop(ctx);
                  _cargarNotas();
                },
              ),
              const Divider(),
              ...certs.map((c) {
                final seleccionado = nota['certificado_id'] == c['id'];
                return ListTile(
                  leading: Icon(
                    Icons.verified_user,
                    color: seleccionado
                        ? const Color(0xFF1B5E20)
                        : Colors.blueGrey,
                  ),
                  title: Text(txt(c, 'nombre'),
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(
                      'Folio: ${txt(c, 'folio_cert', def: 'S/N')} | ${txt(c, 'fecha')}'),
                  trailing: seleccionado
                      ? const Icon(Icons.check_circle,
                          color: Color(0xFF1B5E20))
                      : null,
                  onTap: () async {
                    await db.update(
                      'notas_embalaje',
                      {'certificado_id': c['id']},
                      where: 'id = ?',
                      whereArgs: [nota['id']],
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                    _cargarNotas();
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                              'Certificado "${txt(c, 'nombre')}" adjuntado listo para imprimir o enviar.'),
                          backgroundColor: const Color(0xFF1B5E20),
                        ),
                      );
                    }
                  },
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
  Future<void> _nuevaNotaEntrega() async {
    await _asegurarTablasEmbalaje();
    final db = await DBHelper.database;
    List<Map<String, dynamic>> clientes =
        await db.query('clientes', orderBy: 'nombre ASC');
    List<Map<String, dynamic>> modelos =
        await db.query('modelos', orderBy: 'codigo ASC');
    List<Map<String, dynamic>> catEmbalaje =
        await db.query('catalogo_embalaje', orderBy: 'codigo ASC');

    List<Map<String, String>> construirOpcionesProductos(
      List<Map<String, dynamic>> embs,
      List<Map<String, dynamic>> mods,
    ) {
      final List<Map<String, String>> lista = [];
      for (final e in embs) {
        final cod = txt(e, 'codigo');
        lista.add({
          'clave': 'EMB_$cod',
          'etiqueta': '[EMBALAJE] $cod - ${txt(e, 'descripcion')}',
          'codigo': cod,
          'descripcion': txt(e, 'descripcion'),
          'unidad': txt(e, 'unidad', def: 'PZA'),
        });
      }
      for (final m in mods) {
        final cod = txt(m, 'codigo');
        final desc =
            '${txt(m, 'nombre')} (${numVal(m, 'largo_in')}" x ${numVal(m, 'ancho_in')}")';
        lista.add({
          'clave': 'MOD_$cod',
          'etiqueta': '[MODELO] $cod - ${txt(m, 'nombre')}',
          'codigo': cod,
          'descripcion': desc,
          'unidad': 'PZA',
        });
      }
      return lista;
    }

    List<Map<String, String>> opcionesProductos =
        construirOpcionesProductos(catEmbalaje, modelos);

    String modoEncabezado = 'PROPIO';
    int emisorClienteId =
        clientes.isNotEmpty ? (clientes.first['id'] as int) : 0;

    int? destinatarioAgendaId =
        clientes.isNotEmpty ? (clientes.first['id'] as int) : null;
    final receptorCtrl = TextEditingController(
      text: clientes.isNotEmpty ? txt(clientes.first, 'nombre') : '',
    );

    final dirAgendaInicial = clientes.isNotEmpty
        ? txt(clientes.first, 'direccion_entrega',
            def: txt(clientes.first, 'direccion_fiscal'))
        : '';
    final calleCtrl = TextEditingController(text: dirAgendaInicial);
    final numDirCtrl = TextEditingController();
    final coloniaCtrl = TextEditingController();
    final ciudadCtrl = TextEditingController();

    final horaSalidaCtrl = TextEditingController(
      text: DateFormat('HH:mm').format(DateTime.now()),
    );
    final horaArriboCtrl = TextEditingController();
    final obsCtrl = TextEditingController();

    String? claveProdSel = opcionesProductos.isNotEmpty
        ? opcionesProductos.first['clave']
        : null;
    final codigoInicial = opcionesProductos.isNotEmpty
        ? opcionesProductos.first['codigo']!
        : await _generarCodigoEmbalaje();
    final codigoProdCtrl = TextEditingController(text: codigoInicial);
    final descProdCtrl = TextEditingController(
      text: opcionesProductos.isNotEmpty
          ? opcionesProductos.first['descripcion']!
          : '',
    );
    final unidadProdCtrl = TextEditingController(
      text: opcionesProductos.isNotEmpty
          ? opcionesProductos.first['unidad']!
          : 'PZA',
    );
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
                  if (modoEncabezado == 'CLIENTE' && clientes.isNotEmpty)
                    DropdownButtonFormField<int>(
                      value: emisorClienteId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                          labelText: 'Cliente que aparece en el Encabezado'),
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
                  const Divider(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          value: destinatarioAgendaId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                              labelText: '2. Elegir Destinatario de Agenda'),
                          items: clientes.map((c) {
                            return DropdownMenuItem<int>(
                              value: c['id'] as int,
                              child: Text(
                                  '${txt(c, 'codigo')} - ${txt(c, 'nombre')}'),
                            );
                          }).toList(),
                          onChanged: (v) {
                            if (v == null) return;
                            final sel =
                                clientes.firstWhere((e) => e['id'] == v);
                            setStateSheet(() {
                              destinatarioAgendaId = v;
                              receptorCtrl.text = txt(sel, 'nombre');
                              calleCtrl.text = txt(sel, 'direccion_entrega',
                                  def: txt(sel, 'direccion_fiscal'));
                              numDirCtrl.clear();
                              coloniaCtrl.clear();
                              ciudadCtrl.clear();
                            });
                          },
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.person_add_alt_1,
                            color: Color(0xFF1B5E20)),
                        tooltip: 'Abrir Agenda de Clientes (CLI-00001)',
                        onPressed: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  const CatalogosPage(tabInicial: 0),
                            ),
                          );
                          final nuevosCli = await db.query('clientes',
                              orderBy: 'nombre ASC');
                          setStateSheet(() {
                            clientes = nuevosCli;
                            if (clientes.isNotEmpty) {
                              destinatarioAgendaId =
                                  clientes.first['id'] as int;
                              emisorClienteId = clientes.first['id'] as int;
                              receptorCtrl.text =
                                  txt(clientes.first, 'nombre');
                              calleCtrl.text = txt(
                                  clientes.first, 'direccion_entrega',
                                  def: txt(clientes.first, 'direccion_fiscal'));
                            }
                          });
                        },
                      ),
                    ],
                  ),
                  TextField(
                    controller: receptorCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Entregar a (Nombre Destinatario / Planta)',
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: calleCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Calle',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: numDirCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Número',
                          ),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: coloniaCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Colonia',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: ciudadCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Ciudad / Estado',
                          ),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: horaSalidaCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Hora de Salida (Ej. 08:30)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: horaArriboCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Hora de Arribo (Ej. 10:15)',
                          ),
                        ),
                      ),
                    ],
                  ),
                  TextField(
                    controller: obsCtrl,
                    decoration: const InputDecoration(
                      labelText:
                          'Observaciones / Orden o Transporte (Opcional)',
                    ),
                  ),
                  const Divider(height: 18, thickness: 1.5),
                  const Text('3. PRODUCTOS A ENTREGAR (EMBALAJE / MODELOS)',
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1B5E20))),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: claveProdSel,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText:
                                'Elegir Código Embalaje o Modelo Guardado',
                          ),
                          items: opcionesProductos.map((op) {
                            return DropdownMenuItem<String>(
                              value: op['clave'],
                              child: Text(op['etiqueta'] ?? ''),
                            );
                          }).toList(),
                          onChanged: (v) {
                            if (v == null) return;
                            final sel = opcionesProductos
                                .firstWhere((e) => e['clave'] == v);
                            setStateSheet(() {
                              claveProdSel = v;
                              codigoProdCtrl.text = sel['codigo'] ?? '';
                              descProdCtrl.text = sel['descripcion'] ?? '';
                              unidadProdCtrl.text = sel['unidad'] ?? 'PZA';
                            });
                          },
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.playlist_add,
                            color: Color(0xFF1B5E20), size: 28),
                        tooltip: 'Nuevo Código EMB-0001 en Catálogo',
                        onPressed: () async {
                          await _abrirCatalogoEmbalaje();
                          catEmbalaje = await db.query('catalogo_embalaje',
                              orderBy: 'codigo ASC');
                          setStateSheet(() {
                            opcionesProductos = construirOpcionesProductos(
                                catEmbalaje, modelos);
                            if (opcionesProductos.isNotEmpty) {
                              claveProdSel = opcionesProductos.first['clave'];
                              codigoProdCtrl.text =
                                  opcionesProductos.first['codigo']!;
                              descProdCtrl.text =
                                  opcionesProductos.first['descripcion']!;
                              unidadProdCtrl.text =
                                  opcionesProductos.first['unidad']!;
                            }
                          });
                        },
                      ),
                    ],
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
                        tooltip: 'Agregar a la nota',
                        onPressed: () async {
                          final cant =
                              double.tryParse(cantProdCtrl.text) ?? 0.0;
                          if (descProdCtrl.text.trim().isEmpty || cant <= 0) {
                            return;
                          }
                          final codFinal = codigoProdCtrl.text.trim();
                          final descFinal = descProdCtrl.text.trim();
                          final unidFinal = unidadProdCtrl.text.trim().isEmpty
                              ? 'PZA'
                              : unidadProdCtrl.text.trim().toUpperCase();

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
                            opcionesProductos = construirOpcionesProductos(
                                catEmbalaje, modelos);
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

                              final List<String> partesDir = [];
                              if (calleCtrl.text.trim().isNotEmpty) {
                                partesDir.add(calleCtrl.text.trim());
                              }
                              if (numDirCtrl.text.trim().isNotEmpty) {
                                partesDir.add('#${numDirCtrl.text.trim()}');
                              }
                              if (coloniaCtrl.text.trim().isNotEmpty) {
                                partesDir.add('Col. ${coloniaCtrl.text.trim()}');
                              }
                              if (ciudadCtrl.text.trim().isNotEmpty) {
                                partesDir.add(ciudadCtrl.text.trim());
                              }
                              final direccionCompleta = partesDir.join(', ');

                              final notaGuardar = {
                                'folio': folio,
                                'fecha': fecha,
                                'modo_encabezado': modoEncabezado,
                                'emisor_id': modoEncabezado == 'CLIENTE'
                                    ? emisorClienteId
                                    : 0,
                                'receptor_nombre': receptorCtrl.text.trim(),
                                'receptor_direccion': direccionCompleta,
                                'hora_salida': horaSalidaCtrl.text.trim(),
                                'hora_arribo': horaArriboCtrl.text.trim(),
                                'observaciones': obsCtrl.text.trim(),
                                'items_json': jsonEncode(partidas),
                                'certificado_id': 0,
                              };

                              await db.insert('notas_embalaje', notaGuardar);
                              if (ctx.mounted) Navigator.pop(ctx);
                              _cargarNotas();

                              if (mounted) {
                                final lineas = partidas
                                    .map((e) =>
                                        '• ${numVal(e, 'cantidad').toStringAsFixed(0)} ${txt(e, 'unidad')} [${txt(e, 'codigo')}] - ${txt(e, 'descripcion')}')
                                    .join('\n');
                                await WhatsAppHelper.enviarReporte(
                                  context,
                                  '📦 *NOTA DE ENTREGA EMBALAJE*\n'
                                  'Folio: *#$folio*\n'
                                  'Destino: ${receptorCtrl.text.trim()}\n'
                                  'Dirección: $direccionCompleta\n'
                                  'Salida: ${horaSalidaCtrl.text.trim()} | Arribo: ${horaArriboCtrl.text.trim()}\n'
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
                'Captura el precio unitario SIN IVA para pasar esta entrega a Ventas / CFDI 4.0:',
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
                'uso_cfdi': txt(cli, 'uso_cfdi',
                    def: 'G03 - Gastos en general'),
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

              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Listo: Creada Venta #$folioVenta por \$${total.toStringAsFixed(2)}. Abre Ventas -> CFDI SAT para copiar los datos.',
                    ),
                    backgroundColor: const Color(0xFF1B5E20),
                  ),
                );
              }
            },
            child: const Text('Enviar a Ventas / SAT'),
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
      final emisorIdInt = int.tryParse(nota['emisor_id']?.toString() ?? '') ?? 0;
      if (emisorIdInt > 0) {
        final res = await db.query(
          'clientes',
          where: 'id = ?',
          whereArgs: [emisorIdInt],
        );
        if (res.isNotEmpty) {
          clienteEmisor = res.first;
        }
      }
      if (clienteEmisor == null && txt(nota, 'emisor_nombre').isNotEmpty) {
        final resNom = await db.query(
          'clientes',
          where: 'nombre = ?',
          whereArgs: [txt(nota, 'emisor_nombre')],
        );
        if (resNom.isNotEmpty) {
          clienteEmisor = resNom.first;
        }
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
                    final esCliente =
                        txt(n, 'modo_encabezado') == 'CLIENTE';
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
                              'Fecha: ${txt(n, 'fecha')} | Formato: ${esCliente ? 'Encabezado Cliente' : 'Soluciones Integrales'}\n'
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
