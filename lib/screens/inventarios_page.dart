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
  bool _cargando = true;

  static const Map<String, String> _prefijosMaterial = {
    'Tabla': 'TA',
    'Tabla Reciclada': 'TAREC',
    'Barrote Liso': 'BALI',
    'Barrote Resaque': 'BARRE',
    'Barrote Reciclado': 'BAREC',
    'Polín': 'PO',
    'Polín Reciclado': 'POREC',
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
      if (mounted) {
        setState(() => _cargando = false);
      }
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
            'referencia':
                'Venta #${txt(venta, 'folio')} (${txt(venta, 'cliente_nombre')})',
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
  Future<void> _nuevaMateriaPrima({String tipoInicial = 'Tabla'}) async {
    final db = await DBHelper.database;
    String tipoMaterial = tipoInicial;
    final codCtrl = TextEditingController(
      text: _generarCodigoConsecutivoPorTipo(tipoMaterial),
    );
    final nomCtrl = TextEditingController();
    final gruesoCtrl = TextEditingController(text: '3/4');
    final anchoCtrl = TextEditingController(text: '3 1/2');
    final largoCtrl = TextEditingController(text: '96');
    final pzasCajaCtrl = TextEditingController(text: '3000');
    final costoBaseCtrl = TextEditingController(text: '12.50');
    final stockCtrl = TextEditingController(text: '0');

    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateSheet) {
          final esMadera = _esTipoMadera(tipoMaterial);
          final g = CalculosMadera.parsearFraccion(gruesoCtrl.text);
          final a = CalculosMadera.parsearFraccion(anchoCtrl.text);
          final l = CalculosMadera.parsearFraccion(largoCtrl.text);
          final cBase = double.tryParse(costoBaseCtrl.text) ?? 0.0;
          final pzasC = double.tryParse(pzasCajaCtrl.text) ?? 1.0;

          final ptCalculado = esMadera
              ? CalculosMadera.calcularPiesTablares(
                  gruesoIn: g, anchoIn: a, largoIn: l)
              : pzasC;
          final costoUnitCalculado = esMadera
              ? (ptCalculado * cBase)
              : (pzasC > 0 ? (cBase / pzasC) : cBase);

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
                  const Text('Alta de Materia Prima (12 Códigos Automáticos)',
                      style: TextStyle(
                          fontSize: 16.5, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: DropdownButtonFormField<String>(
                          value: tipoMaterial,
                          isExpanded: true,
                          decoration: const InputDecoration(
                              labelText: 'Tipo de Material'),
                          items: _prefijosMaterial.entries.map((entry) {
                            return DropdownMenuItem<String>(
                              value: entry.key,
                              child: Text('${entry.value} - ${entry.key}'),
                            );
                          }).toList(),
                          onChanged: (v) {
                            if (v == null) return;
                            setStateSheet(() {
                              tipoMaterial = v;
                              codCtrl.text =
                                  _generarCodigoConsecutivoPorTipo(v);
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: codCtrl,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1B5E20)),
                          decoration:
                              const InputDecoration(labelText: 'Código Auto'),
                        ),
                      ),
                    ],
                  ),
                  TextField(
                    controller: nomCtrl,
                    decoration: InputDecoration(
                      labelText: esMadera
                          ? 'Descripción (ej. Tabla Pino 3/4x3 1/2x96)'
                          : 'Descripción (ej. Clavo Rollo 2" / Disco Sierra)',
                    ),
                  ),
                  if (esMadera)
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: gruesoCtrl,
                            decoration:
                                const InputDecoration(labelText: 'Grueso"'),
                            onChanged: (_) => setStateSheet(() {}),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: anchoCtrl,
                            decoration:
                                const InputDecoration(labelText: 'Ancho"'),
                            onChanged: (_) => setStateSheet(() {}),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: largoCtrl,
                            decoration:
                                const InputDecoration(labelText: 'Largo"'),
                            onChanged: (_) => setStateSheet(() {}),
                          ),
                        ),
                      ],
                    )
                  else
                    TextField(
                      controller: pzasCajaCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'Piezas por Caja / Rollo / Paquete'),
                      onChanged: (_) => setStateSheet(() {}),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: costoBaseCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                            labelText: esMadera
                                ? 'Costo x Pie Tablar (\$)'
                                : 'Costo x Caja/Rollo/Pza (\$)',
                          ),
                          onChanged: (_) => setStateSheet(() {}),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: stockCtrl,
                          decoration: const InputDecoration(
                              labelText: 'Existencia Inicial'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.green.shade50,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      esMadera
                          ? 'Cálculo: ${ptCalculado.toStringAsFixed(3)} Pies Tablares/pza | Costo Unitario: \$${costoUnitCalculado.toStringAsFixed(2)}'
                          : 'Costo por pieza individual: \$${costoUnitCalculado.toStringAsFixed(4)}',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          color: Color(0xFF1B5E20)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () async {
                        final descFinal = nomCtrl.text.trim().isEmpty
                            ? (esMadera
                                ? '$tipoMaterial ${gruesoCtrl.text}"x${anchoCtrl.text}"x${largoCtrl.text}"'
                                : tipoMaterial)
                            : nomCtrl.text.trim();

                        final stk =
                            CalculosMadera.parsearFraccion(stockCtrl.text);

                        await db.insert('materia_prima', {
                          'codigo': codCtrl.text.trim().toUpperCase(),
                          'nombre': descFinal,
                          'categoria': esMadera ? 'Madera' : 'Insumo',
                          'grueso_in': esMadera ? g : 0.0,
                          'ancho_in': esMadera ? a : 0.0,
                          'largo_in': esMadera ? l : 0.0,
                          'pies_tablares_unidad': ptCalculado,
                          'costo_pie_tablar': cBase,
                          'costo_unitario': costoUnitCalculado,
                          'stock': stk,
                        });

                        if (stk > 0) {
                          await _asegurarTablaKardex();
                          await db.insert('kardex_ajustes', {
                            'tipo_inv': 'MP',
                            'item_nombre':
                                '${codCtrl.text.trim().toUpperCase()} - $descFinal',
                            'movimiento': 'ENTRADA',
                            'cantidad': stk,
                            'fecha':
                                DateFormat('yyyy-MM-dd').format(DateTime.now()),
                            'referencia': 'Inventario Inicial',
                          });
                        }

                        await NubeSync.sincronizarAhora();
                        if (ctx.mounted) Navigator.pop(ctx);
                        _cargarTodo();
                      },
                      child: const Text('Guardar Materia Prima'),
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
  Future<void> _ajustarStockMp(Map<String, dynamic> mp) async {
    final db = await DBHelper.database;
    final cantCtrl = TextEditingController();
    final motCtrl = TextEditingController(text: 'Ajuste físico almacén');
    String tipoMov = 'ENTRADA';

    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDlg) => AlertDialog(
          title: Text('Ajuste: ${txt(mp, 'nombre')}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Stock actual: ${numVal(mp, 'stock').toStringAsFixed(2)}'),
              DropdownButtonFormField<String>(
                value: tipoMov,
                items: const [
                  DropdownMenuItem(
                      value: 'ENTRADA', child: Text('Entrada (+) al Stock')),
                  DropdownMenuItem(
                      value: 'SALIDA', child: Text('Salida / Merma (-)')),
                ],
                onChanged: (v) => setStateDlg(() => tipoMov = v!),
              ),
              TextField(
                controller: cantCtrl,
                decoration:
                    const InputDecoration(labelText: 'Cantidad (ej. 10 o 5 1/2)'),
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
                final c = double.tryParse(cantCtrl.text) ?? 0;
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
              onPressed: () => _nuevaMateriaPrima(),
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
                              onPressed: () =>
                                  _nuevaMateriaPrima(tipoInicial: entry.key),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    Expanded(
                      child: _materias.isEmpty
                          ? const Center(
                              child: Text(
                                  'Toca un prefijo arriba o "+ Materia Prima" para dar de alta.'))
                          : ListView.builder(
                              padding: const EdgeInsets.only(bottom: 80),
                              itemCount: _materias.length,
                              itemBuilder: (ctx, i) {
                                final mp = _materias[i];
                                final stk = numVal(mp, 'stock');
                                final esMad =
                                    txt(mp, 'categoria') == 'Madera';
                                return Card(
                                  margin: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 5),
                                  child: ListTile(
                                    title: Text(
                                        '${txt(mp, 'codigo')} - ${txt(mp, 'nombre')}',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold)),
                                    subtitle: Text(
                                      esMad
                                          ? 'Medida: ${numVal(mp, 'grueso_in')}" x ${numVal(mp, 'ancho_in')}" x ${numVal(mp, 'largo_in')}" | ${numVal(mp, 'pies_tablares_unidad').toStringAsFixed(3)} PT | Costo: \$${numVal(mp, 'costo_unitario').toStringAsFixed(2)}'
                                          : 'Insumo (${numVal(mp, 'pies_tablares_unidad').toStringAsFixed(0)} pzas/caja) | Costo Unit: \$${numVal(mp, 'costo_unitario').toStringAsFixed(4)}',
                                    ),
                                    trailing: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          stk.toStringAsFixed(2),
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold,
                                            color: stk > 0
                                                ? const Color(0xFF1B5E20)
                                                : Colors.red,
                                          ),
                                        ),
                                        const Text('en stock',
                                            style: TextStyle(fontSize: 11)),
                                      ],
                                    ),
                                    onTap: () => _ajustarStockMp(mp),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
                Column(
                  children: [
                    Card(
                      color: Colors.green.shade50,
                      margin: const EdgeInsets.all(12),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('TOTAL PRODUCTO TERMINADO',
                                    style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF1B5E20))),
                                Text(
                                  '${totalPiezasTerminadas.toStringAsFixed(0)} piezas',
                                  style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF1B5E20)),
                                ),
                              ],
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                const Text('Valor Venta Est.',
                                    style: TextStyle(
                                        fontSize: 11, color: Colors.black54)),
                                Text(
                                  '\$${valorTotalTerminado.toStringAsFixed(2)}',
                                  style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: _modelosTerminados.isEmpty
                          ? const Center(
                              child: Text('No hay modelos registrados.'))
                          : ListView.builder(
                              padding: const EdgeInsets.only(bottom: 80),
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
                                        '${txt(m, 'tipo')} (${numVal(m, 'largo_in')}" x ${numVal(m, 'ancho_in')}") | P. Sug: \$${numVal(m, 'precio_sugerido').toStringAsFixed(2)}'),
                                    trailing: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          '${st.toStringAsFixed(0)} pzas',
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold,
                                            color: st > 0
                                                ? const Color(0xFF1B5E20)
                                                : Colors.grey,
                                          ),
                                        ),
                                        const Text('terminado',
                                            style: TextStyle(fontSize: 11)),
                                      ],
                                    ),
                                    onTap: () => _ajustarStockPt(m),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
                Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(
                              value: 'MP',
                              icon: Icon(Icons.forest),
                              label: Text('Mov. Materia Prima')),
                          ButtonSegment(
                              value: 'PT',
                              icon: Icon(Icons.inventory),
                              label: Text('Mov. Prod. Terminado')),
                        ],
                        selected: {_filtroKardex},
                        onSelectionChanged: (sel) =>
                            setState(() => _filtroKardex = sel.first),
                      ),
                    ),
                    Expanded(
                      child: listaKardexActiva.isEmpty
                          ? const Center(
                              child: Text(
                                  'Aún no hay movimientos registrados en este inventario.'))
                          : ListView.builder(
                              padding: const EdgeInsets.only(bottom: 80),
                              itemCount: listaKardexActiva.length,
                              itemBuilder: (ctx, i) {
                                final mov = listaKardexActiva[i];
                                final esEntrada = txt(mov, 'tipo') == 'ENTRADA';
                                final cantTxt =
                                    numVal(mov, 'cantidad').toStringAsFixed(2);
                                return Card(
                                  margin: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 4),
                                  child: ListTile(
                                    dense: true,
                                    leading: CircleAvatar(
                                      backgroundColor: esEntrada
                                          ? Colors.green.shade100
                                          : Colors.red.shade100,
                                      child: Icon(
                                        esEntrada
                                            ? Icons.arrow_downward
                                            : Icons.arrow_upward,
                                        color: esEntrada
                                            ? const Color(0xFF1B5E20)
                                            : Colors.red,
                                        size: 20,
                                      ),
                                    ),
                                    title: Text(
                                      txt(mov, 'item'),
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13),
                                    ),
                                    subtitle: Text(
                                      '${txt(mov, 'fecha')} • ${txt(mov, 'referencia')}',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    trailing: Text(
                                      '${esEntrada ? '+' : '-'}$cantTxt',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                        color: esEntrada
                                            ? const Color(0xFF1B5E20)
                                            : Colors.red,
                                      ),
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
