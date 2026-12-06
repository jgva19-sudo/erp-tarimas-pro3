import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../db/db_helper.dart';
import '../utils/calculos_madera.dart';
import '../utils/nube_sync.dart';

class InventariosPage extends StatefulWidget {
  const InventariosPage({super.key});

  @override
  State<InventariosPage> createState() => _InventariosPageState();
}

class _InventariosPageState extends State<InventariosPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  List<Map<String, dynamic>> _materias = [];
  List<Map<String, dynamic>> _modelosTerminados = [];
  List<Map<String, dynamic>> _movimientosMp = [];
  List<Map<String, dynamic>> _movimientosPt = [];
  String _filtroKardex = 'MP';
  String _busquedaMp = '';
  bool _cargando = true;

  static const Map<String, String> _prefijosMaterial = {
    'Tabla': 'TA',
    'Tabla Reciclada': 'TAREC',
    'Barrote Liso': 'BALI',
    'Barrote Resaque': 'BARRE',
    'Barrote Reciclado': 'BARREC',
    'Polín': 'PO',
    'Polín Reciclado': 'PORE',
    'Clavo': 'CLA',
    'Grapa': 'GRA',
    'Pija': 'PI',
    'Disco Sierra Mesa': 'DISCME',
    'Disco Sierra Guillotina': 'DISCGUI',
  };

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
    _tabCtrl.addListener(() {
      if (mounted) setState(() {});
    });
    _cargarTodo();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  String _generarCodigoConsecutivoPorTipo(String tipoSeleccionado) {
    final prefijo = _prefijosMaterial[tipoSeleccionado] ?? 'TA';
    int maxNum = 0;

    for (final mp in _materias) {
      final cod = txt(mp, 'codigo').toUpperCase();
      if (cod.startsWith('$prefijo-')) {
        final partes = cod.split('-');
        if (partes.length == 2) {
          final numActual = int.tryParse(partes.last) ?? 0;
          if (numActual > maxNum) maxNum = numActual;
        }
      }
    }
    final siguiente = (maxNum + 1).toString().padLeft(4, '0');
    return '$prefijo-$siguiente';
  }

  bool _esTipoMadera(String tipo) {
    return tipo == 'Tabla' ||
        tipo == 'Tabla Reciclada' ||
        tipo == 'Barrote Liso' ||
        tipo == 'Barrote Resaque' ||
        tipo == 'Barrote Reciclado' ||
        tipo == 'Polín' ||
        tipo == 'Polín Reciclado';
  }

  Future<void> _asegurarTablaKardex() async {
    final db = await DBHelper.database;
    await db.execute('''
      CREATE TABLE IF NOT EXISTS kardex_ajustes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        tipo_inv TEXT,
        item_nombre TEXT,
        movimiento TEXT,
        cantidad REAL,
        fecha TEXT,
        referencia TEXT
      )
    ''');
  }

  Future<void> _cargarTodo() async {
    final db = await DBHelper.database;

    try {
      final mps = await db.query('materia_prima', orderBy: 'codigo ASC');
      final mods = await db.query('modelos', orderBy: 'codigo ASC');
      if (mounted) {
        setState(() {
          _materias = mps;
          _modelosTerminados = mods;
          _cargando = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _cargando = false);
      return;
    }

    try {
      await _asegurarTablaKardex();
      final ajustes = await db.query('kardex_ajustes', orderBy: 'id DESC');
      final compras = await db.query('compras');
      final compraItems = await db.query('compra_items');
      final ordenesFab = await db.query('ordenes_fabricacion');
      final modeloItems = await db.query('modelo_items');
      final ventas = await db.query('ventas');
      final ventaItems = await db.query('venta_items');

      final Map<int, Map<String, dynamic>> mapaMp = {
        for (final m in _materias) ((m['id'] as int?) ?? 0): m
      };
      final Map<int, Map<String, dynamic>> mapaMod = {
        for (final m in _modelosTerminados) ((m['id'] as int?) ?? 0): m
      };
      final Map<int, Map<String, dynamic>> mapaCompra = {
        for (final c in compras) ((c['id'] as int?) ?? 0): c
      };
      final Map<int, Map<String, dynamic>> mapaVenta = {
        for (final v in ventas) ((v['id'] as int?) ?? 0): v
      };

      final List<Map<String, dynamic>> listaMp = [];
      for (final ci in compraItems) {
        final cId = (ci['compra_id'] as int?) ?? 0;
        final compra = mapaCompra[cId];
        if (compra != null && txt(compra, 'estatus').startsWith('RECIBIDA')) {
          final mpId = (ci['materia_prima_id'] as int?) ?? 0;
          final mp = mapaMp[mpId];
          listaMp.add({
            'tipo': 'ENTRADA',
            'fecha': txt(compra, 'fecha'),
            'item': mp != null
                ? '${txt(mp, 'codigo')} - ${txt(mp, 'nombre')}'
                : 'Materia Prima #$mpId',
            'cantidad': numVal(ci, 'cantidad'),
            'referencia': 'Compra #${txt(compra, 'folio')}',
          });
        }
      }

      final Map<int, List<Map<String, dynamic>>> despiecesPorModelo = {};
      for (final mi in modeloItems) {
        final mId = (mi['modelo_id'] as int?) ?? 0;
        despiecesPorModelo.putIfAbsent(mId, () => []).add(mi);
      }

      final List<Map<String, dynamic>> listaPt = [];
      for (final ofab in ordenesFab) {
        final cantLote = numVal(ofab, 'cantidad');
        final mId = (ofab['modelo_id'] as int?) ?? 0;
        final mod = mapaMod[mId];
        final nomMod = mod != null ? txt(mod, 'nombre') : 'Modelo #$mId';
        final codMod = mod != null ? txt(mod, 'codigo') : '';

        for (final d in (despiecesPorModelo[mId] ?? [])) {
          final mpId = (d['materia_prima_id'] as int?) ?? 0;
          final mp = mapaMp[mpId];
          final pzasTarima = numVal(d, 'cantidad');
          final totalCortes = pzasTarima * cantLote;
          final esMadera = mp != null && txt(mp, 'categoria') == 'Madera';
          final largoTabla = mp != null ? numVal(mp, 'largo_in') : 0.0;
          final match = RegExp(r'Corte\s+([0-9\s/\.]+)')
              .firstMatch(txt(d, 'detalle_corte'));
          final largoCorte = match != null
              ? CalculosMadera.parsearFraccion(match.group(1) ?? '')
              : 0.0;

          int pzasPorTabla = 1;
          if (esMadera &&
              largoTabla > 0 &&
              largoCorte > 0 &&
              largoCorte <= largoTabla) {
            pzasPorTabla = (largoTabla / largoCorte).floor();
            if (pzasPorTabla < 1) pzasPorTabla = 1;
          }
          final tablasCons = totalCortes / pzasPorTabla;

          listaMp.add({
            'tipo': 'SALIDA',
            'fecha': txt(ofab, 'fecha'),
            'item': mp != null
                ? '${txt(mp, 'codigo')} - ${txt(mp, 'nombre')}'
                : txt(d, 'descripcion_pieza', def: 'MP #$mpId'),
            'cantidad': tablasCons,
            'referencia': 'Producción ${txt(ofab, 'folio')} ($nomMod)',
          });
        }

        if (txt(ofab, 'estatus') == 'TERMINADA') {
          listaPt.add({
            'tipo': 'ENTRADA',
            'fecha': txt(ofab, 'fecha'),
            'item': '$codMod - $nomMod',
            'cantidad': cantLote,
            'referencia': 'Orden Terminada ${txt(ofab, 'folio')}',
          });
        }
      }

      for (final vi in ventaItems) {
        final vId = (vi['venta_id'] as int?) ?? 0;
        final venta = mapaVenta[vId];
        if (venta != null) {
          listaPt.add({
            'tipo': 'SALIDA',
            'fecha': txt(venta, 'fecha'),
            'item': txt(vi, 'descripcion'),
            'cantidad': numVal(vi, 'cantidad'),
            'referencia': 'Venta #${txt(venta, 'folio')}',
          });
        }
      }

      for (final aj in ajustes) {
        final mapa = {
          'tipo': txt(aj, 'movimiento'),
          'fecha': txt(aj, 'fecha'),
          'item': txt(aj, 'item_nombre'),
          'cantidad': numVal(aj, 'cantidad'),
          'referencia': txt(aj, 'referencia', def: 'Ajuste Manual'),
        };
        if (txt(aj, 'tipo_inv') == 'PT') {
          listaPt.add(mapa);
        } else {
          listaMp.add(mapa);
        }
      }

      listaMp.sort((a, b) => txt(b, 'fecha').compareTo(txt(a, 'fecha')));
      listaPt.sort((a, b) => txt(b, 'fecha').compareTo(txt(a, 'fecha')));

      if (mounted) {
        setState(() {
          _movimientosMp = listaMp;
          _movimientosPt = listaPt;
        });
      }
    } catch (_) {}
  }
  Future<void> _abrirFormularioMateriaPrima({
    String? tipoInicial,
    Map<String, dynamic>? mpExistente,
  }) async {
    final esEdicion = mpExistente != null;
    final tiposLista = _prefijosMaterial.keys.toList();

    String tipoSel = tipoInicial ?? tiposLista.first;
    if (esEdicion) {
      final codActual = txt(mpExistente, 'codigo').toUpperCase();
      for (final entry in _prefijosMaterial.entries) {
        if (codActual.startsWith('${entry.value}-')) {
          tipoSel = entry.key;
          break;
        }
      }
    }

    final codigoCtrl = TextEditingController(
      text: esEdicion
          ? txt(mpExistente, 'codigo')
          : _generarCodigoConsecutivoPorTipo(tipoSel),
    );
    final nombreCtrl = TextEditingController(
      text: esEdicion ? txt(mpExistente, 'nombre') : tipoSel,
    );
    final gruesoCtrl = TextEditingController(
      text: esEdicion ? numVal(mpExistente, 'grueso_in').toString() : '0.75',
    );
    final anchoCtrl = TextEditingController(
      text: esEdicion ? numVal(mpExistente, 'ancho_in').toString() : '3.5',
    );
    final largoCtrl = TextEditingController(
      text: esEdicion ? numVal(mpExistente, 'largo_in').toString() : '48',
    );
    final costoPtCtrl = TextEditingController(
      text:
          esEdicion ? numVal(mpExistente, 'costo_pie_tablar').toString() : '0',
    );
    final costoUnitCtrl = TextEditingController(
      text: esEdicion ? numVal(mpExistente, 'costo_unitario').toString() : '0',
    );
    final stockCtrl = TextEditingController(
      text: esEdicion ? numVal(mpExistente, 'stock').toString() : '0',
    );
    final unidadCtrl = TextEditingController(
      text: esEdicion
          ? txt(mpExistente, 'unidad', def: 'Pieza')
          : (_esTipoMadera(tipoSel) ? 'Pieza' : 'Caja / Unidad'),
    );
    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateSheet) {
          final esMadera = _esTipoMadera(tipoSel);
          final g = CalculosMadera.parsearFraccion(gruesoCtrl.text);
          final a = CalculosMadera.parsearFraccion(anchoCtrl.text);
          final l = CalculosMadera.parsearFraccion(largoCtrl.text);

          final ptCalculado = esMadera
              ? CalculosMadera.calcularPiesTablares(
                  gruesoIn: g, anchoIn: a, largoIn: l)
              : 0.0;

          final cPt = CalculosMadera.parsearFraccion(costoPtCtrl.text);
          final cUnitCalculado =
              (esMadera && cPt > 0) ? (ptCalculado * cPt) : 0.0;

          if (esMadera && cPt > 0) {
            costoUnitCtrl.text = cUnitCalculado.toStringAsFixed(2);
          }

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
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        esEdicion
                            ? 'Editar Materia Prima'
                            : 'Nueva Materia Prima',
                        style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1B5E20)),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: tipoSel,
                    decoration: const InputDecoration(
                      labelText: 'Categoría / Tipo de Material',
                      border: OutlineInputBorder(),
                    ),
                    items: tiposLista
                        .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                        .toList(),
                    onChanged: (val) {
                      if (val == null) return;
                      setStateSheet(() {
                        tipoSel = val;
                        if (!esEdicion) {
                          codigoCtrl.text =
                              _generarCodigoConsecutivoPorTipo(val);
                          nombreCtrl.text = val;
                          unidadCtrl.text =
                              _esTipoMadera(val) ? 'Pieza' : 'Caja / Unidad';
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: codigoCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Código',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: nombreCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Descripción / Nombre',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (esMadera) ...[
                    const SizedBox(height: 12),
                    const Text(
                      'Medidas en Pulgadas (acepta fracciones ej. 3/4, 1 1/2):',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: gruesoCtrl,
                            onChanged: (_) => setStateSheet(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Grueso (in)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: anchoCtrl,
                            onChanged: (_) => setStateSheet(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Ancho (in)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: largoCtrl,
                            onChanged: (_) => setStateSheet(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Largo (in)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.green.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.green.shade200),
                      ),
                      child: Text(
                        'Pies Tablares por Pieza: ${ptCalculado.toStringAsFixed(4)} PT',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1B5E20)),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      if (esMadera) ...[
                        Expanded(
                          child: TextField(
                            controller: costoPtCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            onChanged: (_) => setStateSheet(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Costo x PT (\$)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: TextField(
                          controller: costoUnitCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: const InputDecoration(
                            labelText: 'Costo Unitario (\$)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: stockCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Existencia (ej. 10.5 o 1/2)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: unidadCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Unidad',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1B5E20),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    icon: const Icon(Icons.save),
                    label: Text(
                      esEdicion ? 'GUARDAR CAMBIOS' : 'REGISTRAR MATERIA PRIMA',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    onPressed: () async {
                      final db = await DBHelper.database;
                      final datos = {
                        'codigo': codigoCtrl.text.trim().toUpperCase(),
                        'nombre': nombreCtrl.text.trim(),
                        'categoria': esMadera ? 'Madera' : 'Insumo',
                        'grueso_in': esMadera ? g : 0.0,
                        'ancho_in': esMadera ? a : 0.0,
                        'largo_in': esMadera ? l : 0.0,
                        'pies_tablares_unidad': esMadera ? ptCalculado : 0.0,
                        'costo_pie_tablar': esMadera ? cPt : 0.0,
                        'costo_unitario':
                            CalculosMadera.parsearFraccion(costoUnitCtrl.text),
                        'stock': CalculosMadera.parsearFraccion(stockCtrl.text),
                        'unidad': unidadCtrl.text.trim(),
                      };

                      if (esEdicion) {
                        await db.update(
                          'materia_prima',
                          datos,
                          where: 'id = ?',
                          whereArgs: [mpExistente['id']],
                        );
                        await _asegurarTablaKardex();
                        await db.insert('kardex_ajustes', {
                          'tipo_inv': 'MP',
                          'item_nombre':
                              '${datos['codigo']} - ${datos['nombre']}',
                          'movimiento': 'EDICIÓN',
                          'cantidad': datos['stock'],
                          'fecha':
                              DateFormat('yyyy-MM-dd').format(DateTime.now()),
                          'referencia': 'Modificación de ficha / stock',
                        });
                      } else {
                        await db.insert('materia_prima', datos);
                      }

                      await NubeSync.sincronizarAhora();
                      if (ctx.mounted) Navigator.pop(ctx);
                      await _cargarTodo();

                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(esEdicion
                                ? 'Cambios guardados en ${datos['codigo']}'
                                : 'Material ${datos['codigo']} registrado'),
                            backgroundColor: const Color(0xFF1B5E20),
                          ),
                        );
                      }
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
  Future<void> _ajustarStockMp(Map<String, dynamic> mp) async {
    final db = await DBHelper.database;
    final cantCtrl = TextEditingController();
    final motCtrl = TextEditingController(text: 'Ajuste físico inventario');
    String tipoMov = 'ENTRADA';

    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDlg) => AlertDialog(
          title: Text('Ajustar Stock: ${txt(mp, 'nombre')}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Existencia actual: ${numVal(mp, 'stock')}'),
              DropdownButtonFormField<String>(
                value: tipoMov,
                items: const [
                  DropdownMenuItem(value: 'ENTRADA', child: Text('Entrada (+)')),
                  DropdownMenuItem(value: 'SALIDA', child: Text('Salida (-)')),
                ],
                onChanged: (v) => setStateDlg(() => tipoMov = v!),
              ),
              TextField(
                controller: cantCtrl,
                decoration: const InputDecoration(
                    labelText: 'Cantidad (acepta fracciones ej. 2.5 o 1/2)'),
              ),
              TextField(
                controller: motCtrl,
                decoration: const InputDecoration(labelText: 'Motivo'),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancelar')),
            ElevatedButton(
              onPressed: () async {
                final c = CalculosMadera.parsearFraccion(cantCtrl.text);
                if (c <= 0) return;
                if (tipoMov == 'ENTRADA') {
                  await db.rawUpdate(
                    'UPDATE materia_prima SET stock = COALESCE(stock, 0) + ? WHERE id = ?',
                    [c, mp['id']],
                  );
                } else {
                  await db.rawUpdate(
                    'UPDATE materia_prima SET stock = MAX(0, COALESCE(stock, 0) - ?) WHERE id = ?',
                    [c, mp['id']],
                  );
                }
                await _asegurarTablaKardex();
                await db.insert('kardex_ajustes', {
                  'tipo_inv': 'MP',
                  'item_nombre': '${txt(mp, 'codigo')} - ${txt(mp, 'nombre')}',
                  'movimiento': tipoMov,
                  'cantidad': c,
                  'fecha': DateFormat('yyyy-MM-dd').format(DateTime.now()),
                  'referencia': motCtrl.text.trim(),
                });
                await NubeSync.sincronizarAhora();
                if (ctx.mounted) Navigator.pop(ctx);
                _cargarTodo();
              },
              child: const Text('Aplicar Ajuste'),
            ),
          ],
        ),
      ),
    );
  }
  Future<void> _ajustarStockPt(Map<String, dynamic> mod) async {
    final db = await DBHelper.database;
    final cantCtrl = TextEditingController();
    final motCtrl = TextEditingController(text: 'Ajuste físico terminado');
    String tipoMov = 'ENTRADA';

    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDlg) => AlertDialog(
          title: Text('Prod. Terminado: ${txt(mod, 'nombre')}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                  'Existencia actual: ${numVal(mod, 'stock_terminado').toStringAsFixed(0)} pzas'),
              DropdownButtonFormField<String>(
                value: tipoMov,
                items: const [
                  DropdownMenuItem(
                      value: 'ENTRADA', child: Text('Entrada (+) Terminado')),
                  DropdownMenuItem(
                      value: 'SALIDA', child: Text('Salida / Ajuste (-)')),
                ],
                onChanged: (v) => setStateDlg(() => tipoMov = v!),
              ),
              TextField(
                controller: cantCtrl,
                keyboardType: TextInputType.number,
                decoration:
                    const InputDecoration(labelText: 'Cantidad de piezas'),
              ),
              TextField(
                controller: motCtrl,
                decoration: const InputDecoration(labelText: 'Motivo / Nota'),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancelar')),
            ElevatedButton(
              onPressed: () async {
                final c = CalculosMadera.parsearFraccion(cantCtrl.text);
                if (c <= 0) return;
                if (tipoMov == 'ENTRADA') {
                  await db.rawUpdate(
                    'UPDATE modelos SET stock_terminado = COALESCE(stock_terminado, 0) + ? WHERE id = ?',
                    [c, mod['id']],
                  );
                } else {
                  await db.rawUpdate(
                    'UPDATE modelos SET stock_terminado = MAX(0, COALESCE(stock_terminado, 0) - ?) WHERE id = ?',
                    [c, mod['id']],
                  );
                }
                await _asegurarTablaKardex();
                await db.insert('kardex_ajustes', {
                  'tipo_inv': 'PT',
                  'item_nombre':
                      '${txt(mod, 'codigo')} - ${txt(mod, 'nombre')}',
                  'movimiento': tipoMov,
                  'cantidad': c,
                  'fecha': DateFormat('yyyy-MM-dd').format(DateTime.now()),
                  'referencia': motCtrl.text.trim(),
                });
                await NubeSync.sincronizarAhora();
                if (ctx.mounted) Navigator.pop(ctx);
                _cargarTodo();
              },
              child: const Text('Aplicar'),
            ),
          ],
        ),
      ),
    );
  }
  @override
  Widget build(BuildContext context) {
    double totalPiezasTerminadas = 0;
    double valorTotalTerminado = 0;
    for (final m in _modelosTerminados) {
      final st = numVal(m, 'stock_terminado');
      totalPiezasTerminadas += st;
      valorTotalTerminado += st * numVal(m, 'precio_sugerido');
    }

    final materiasFiltradas = _materias.where((mp) {
      if (_busquedaMp.isEmpty) return true;
      final q = _busquedaMp.toLowerCase();
      return txt(mp, 'codigo').toLowerCase().contains(q) ||
          txt(mp, 'nombre').toLowerCase().contains(q);
    }).toList();

    final listaKardexActiva =
        _filtroKardex == 'MP' ? _movimientosMp : _movimientosPt;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Inventarios y Movimientos'),
        actions: [
          IconButton(
            icon: const Icon(Icons.sync),
            tooltip: 'Sincronizar Nube',
            onPressed: () async {
              await NubeSync.sincronizarAhora();
              await _cargarTodo();
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabCtrl,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.amberAccent,
          tabs: const [
            Tab(icon: Icon(Icons.forest), text: 'Materia Prima'),
            Tab(icon: Icon(Icons.inventory), text: 'Prod. Terminado'),
            Tab(icon: Icon(Icons.swap_vert), text: 'Movimientos'),
          ],
        ),
      ),
      floatingActionButton: _tabCtrl.index == 0
          ? FloatingActionButton.extended(
              onPressed: () => _abrirFormularioMateriaPrima(),
              icon: const Icon(Icons.add),
              label: const Text('Materia Prima'),
            )
          : null,
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabCtrl,
              children: [
                Column(
                  children: [
                    SizedBox(
                      height: 46,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        children: _prefijosMaterial.entries.map((entry) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ActionChip(
                              backgroundColor: Colors.green.shade50,
                              label: Text(
                                '+ ${entry.value} (${entry.key})',
                                style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF1B5E20)),
                              ),
                              onPressed: () => _abrirFormularioMateriaPrima(
                                  tipoInicial: entry.key),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 4),
                      child: TextField(
                        onChanged: (v) => setState(() => _busquedaMp = v),
                        decoration: InputDecoration(
                          hintText: 'Buscar por código o material...',
                          prefixIcon: const Icon(Icons.search),
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: materiasFiltradas.isEmpty
                          ? const Center(
                              child: Text(
                                  'Toca un prefijo arriba o "+ Materia Prima" para dar de alta.'))
                          : ListView.builder(
                              padding: const EdgeInsets.only(bottom: 80),
                              itemCount: materiasFiltradas.length,
                              itemBuilder: (ctx, i) {
                                final mp = materiasFiltradas[i];
                                final stk = numVal(mp, 'stock');
                                final esMad =
                                    txt(mp, 'categoria') == 'Madera';
                                return Card(
                                  margin: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 5),
                                  child: ListTile(
                                    onTap: () => _abrirFormularioMateriaPrima(
                                        mpExistente: mp),
                                    title: Text(
                                        '${txt(mp, 'codigo')} - ${txt(mp, 'nombre')}',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold)),
                                    subtitle: Text(
                                      esMad
                                          ? 'Medida: ${numVal(mp, 'grueso_in')}" x ${numVal(mp, 'ancho_in')}" x ${numVal(mp, 'largo_in')}" | ${numVal(mp, 'pies_tablares_unidad').toStringAsFixed(3)} PT\nCosto: \$${numVal(mp, 'costo_unitario').toStringAsFixed(2)} | Stock: $stk ${txt(mp, 'unidad')}'
                                          : 'Insumo | Costo: \$${numVal(mp, 'costo_unitario').toStringAsFixed(2)} | Stock: $stk ${txt(mp, 'unidad')}',
                                    ),
                                    isThreeLine: true,
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          icon: const Icon(Icons.edit,
                                              color: Colors.blue),
                                          tooltip: 'Editar Materia Prima',
                                          onPressed: () =>
                                              _abrirFormularioMateriaPrima(
                                                  mpExistente: mp),
                                        ),
                                        IconButton(
                                          icon: const Icon(Icons.tune,
                                              color: Color(0xFF1B5E20)),
                                          tooltip: 'Ajustar Stock',
                                          onPressed: () => _ajustarStockMp(mp),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),

                // PESTAÑA 2: PRODUCTO TERMINADO
                Column(
                  children: [
                    Container(
                      margin: const EdgeInsets.all(12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.green.shade50,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.green.shade200),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          Column(
                            children: [
                              const Text('Total Tarimas Listas',
                                  style: TextStyle(fontSize: 12)),
                              Text(totalPiezasTerminadas.toStringAsFixed(0),
                                  style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF1B5E20))),
                            ],
                          ),
                          Column(
                            children: [
                              const Text('Valor Inventario',
                                  style: TextStyle(fontSize: 12)),
                              Text('\$${valorTotalTerminado.toStringAsFixed(2)}',
                                  style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF1B5E20))),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: _modelosTerminados.isEmpty
                          ? const Center(
                              child: Text('No hay modelos registrados aún.'))
                          : ListView.builder(
                              itemCount: _modelosTerminados.length,
                              itemBuilder: (ctx, i) {
                                final m = _modelosTerminados[i];
                                final st = numVal(m, 'stock_terminado');
                                return Card(
                                  margin: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 5),
                                  child: ListTile(
                                    title: Text(
                                        '${txt(m, 'codigo')} - ${txt(m, 'nombre')}',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold)),
                                    subtitle: Text(
                                        'Stock Terminado: ${st.toStringAsFixed(0)} pzas | Precio: \$${numVal(m, 'precio_sugerido').toStringAsFixed(2)}'),
                                    trailing: IconButton(
                                      icon: const Icon(Icons.edit_note,
                                          color: Color(0xFF1B5E20)),
                                      onPressed: () => _ajustarStockPt(m),
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),

                // PESTAÑA 3: KARDEX DE MOVIMIENTOS
                Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(8.0),
                      child: SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(
                              value: 'MP', label: Text('Materia Prima')),
                          ButtonSegment(
                              value: 'PT', label: Text('Prod. Terminado')),
                        ],
                        selected: {_filtroKardex},
                        onSelectionChanged: (s) =>
                            setState(() => _filtroKardex = s.first),
                      ),
                    ),
                    Expanded(
                      child: listaKardexActiva.isEmpty
                          ? const Center(
                              child: Text('Sin movimientos registrados.'))
                          : ListView.builder(
                              itemCount: listaKardexActiva.length,
                              itemBuilder: (ctx, i) {
                                final mov = listaKardexActiva[i];
                                final esEntrada = txt(mov, 'tipo') == 'ENTRADA';
                                return ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: esEntrada
                                        ? Colors.green.shade100
                                        : Colors.orange.shade100,
                                    child: Icon(
                                      esEntrada
                                          ? Icons.arrow_downward
                                          : Icons.arrow_upward,
                                      color: esEntrada
                                          ? Colors.green.shade800
                                          : Colors.orange.shade800,
                                    ),
                                  ),
                                  title: Text(txt(mov, 'item'),
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13)),
                                  subtitle: Text(
                                      '${txt(mov, 'fecha')} | ${txt(mov, 'referencia')}'),
                                  trailing: Text(
                                    '${esEntrada ? '+' : ''}${numVal(mov, 'cantidad')}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: esEntrada
                                          ? Colors.green.shade800
                                          : Colors.orange.shade900,
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}
