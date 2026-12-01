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
        observaciones TEXT,
        items_json TEXT,
        certificado_id INTEGER DEFAULT 0
      )
    ''');
    try {
      await db.execute(
          'ALTER TABLE notas_embalaje ADD COLUMN certificado_id INTEGER DEFAULT 0');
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
                              'Certificado "${txt(c, 'nombre')}" adjuntado listo para imprimir.'),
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
    final modelos = await db.query('modelos', orderBy: 'codigo ASC');

    String modoEncabezado = 'PROPIO';
    int emisorClienteId =
        clientes.isNotEmpty ? (clientes.first['id'] as int) : 0;

    int? destinatarioAgendaId =
        clientes.isNotEmpty ? (clientes.first['id'] as int) : null;
    final receptorCtrl = TextEditingController(
      text: clientes.isNotEmpty ? txt(clientes.first, 'nombre') : '',
    );
    final dirEntregaCtrl = TextEditingController(
      text: clientes.isNotEmpty
          ? txt(clientes.first, 'direccion_entrega',
              def: txt(clientes.first, 'direccion_fiscal'))
          : '',
    );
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
                              dirEntregaCtrl.text = txt(sel, 'direccion_entrega',
                                  def: txt(sel, 'direccion_fiscal'));
                            });
                          },
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.person_add_alt_1,
                            color: Color(0xFF1B5E20)),
                        tooltip: 'Abrir Agenda de Clientes y Direcciones',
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
                              dirEntregaCtrl.text = txt(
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
                  TextField(
                    controller: dirEntregaCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Dirección / Punto de Entrega',
                    ),
                  ),
                  TextField(
                    controller: obsCtrl,
                    decoration: const InputDecoration(
                      labelText:
                          'Observaciones / Orden o Transporte (Opcional)',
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
                          labelText:
                              'Cargar desde Catálogo de Modelos (Opcional)'),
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
                                'certificado_id': 0,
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
                                  'Dirección: ${dirEntregaCtrl.text.trim()}\n'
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

    final certRuta = txt(nota, 'cert_ruta');
    final certNombre = txt(nota, 'cert_nombre');
    final certFolio = txt(nota, 'cert_folio');
    final descCert = certNombre.isNotEmpty
        ? '$certNombre ${certFolio.isNotEmpty ? '(Folio: $certFolio)' : ''}'
        : '';

    await GeneradorPdf.imprimirNotaEmbalaje(
      nota: nota,
      partidas: partidas,
      clienteEmisor: clienteEmisor,
      rutaCertificadoPdf: certRuta,
      nombreCertificado: descCert,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Embalaje y Entregas'),
        actions: [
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
                              'Destino: ${txt(n, 'receptor_direccion')}',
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
                                  child: OutlinedButton.icon(
                                    icon: const Icon(Icons.attach_file,
                                        size: 18),
                                    label: const Text('Adjuntar'),
                                    onPressed: () =>
                                        _seleccionarYAdjuntarCertificado(n),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ElevatedButton.icon(
                                    icon: const Icon(Icons.picture_as_pdf,
                                        size: 18),
                                    label: const Text('Imprimir PDF'),
                                    onPressed: () => _verPdfNotaEntrega(n),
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
