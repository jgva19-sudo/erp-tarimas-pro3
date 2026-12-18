import 'dart:convert';
import 'package:flutter/material.dart';
import '../db/db_helper.dart';
import '../theme/app_theme.dart';
import '../utils/calculos_madera.dart';
import '../utils/generador_pdf.dart';

class EstadisticasPage extends StatefulWidget {
  final int tabInicial;
  const EstadisticasPage({super.key, this.tabInicial = 0});

  @override
  State<EstadisticasPage> createState() => _EstadisticasPageState();
}

class _EstadisticasPageState extends State<EstadisticasPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  bool _cargando = true;

  List<Map<String, dynamic>> _ventas = [];
  List<Map<String, dynamic>> _ventaItems = [];
  List<Map<String, dynamic>> _notasEmbalaje = [];
  List<Map<String, dynamic>> _modelos = [];
  List<Map<String, dynamic>> _modeloItems = [];
  List<Map<String, dynamic>> _materias = [];
  List<Map<String, dynamic>> _clientes = [];

  String _periodoSel = 'MES';
  String _clienteSel = 'TODOS';

  final Map<int, double> _pedidoSimulado = {};

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.tabInicial,
    );
    _cargarDatos();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargarDatos() async {
    setState(() => _cargando = true);
    final db = await DBHelper.database;

    Future<List<Map<String, dynamic>>> safeQuery(String table,
        {String? orderBy}) async {
      try {
        return await db.query(table, orderBy: orderBy);
      } catch (_) {
        return [];
      }
    }

    final v = await safeQuery('ventas', orderBy: 'fecha DESC');
    final vi = await safeQuery('venta_items');
    final ne = await safeQuery('notas_embalaje', orderBy: 'fecha DESC');
    final mods = await safeQuery('modelos', orderBy: 'codigo ASC');
    final modItems = await safeQuery('modelo_items');
    final mps = await safeQuery('materia_prima', orderBy: 'codigo ASC');
    final clis = await safeQuery('clientes', orderBy: 'nombre ASC');

    if (mounted) {
      setState(() {
        _ventas = v;
        _ventaItems = vi;
        _notasEmbalaje = ne;
        _modelos = mods;
        _modeloItems = modItems;
        _materias = mps;
        _clientes = clis;
        _cargando = false;
      });
    }
  }

  bool _entraEnPeriodo(String fechaStr) {
    if (_periodoSel == 'TODO' || fechaStr.isEmpty) return true;
    final fecha = DateTime.tryParse(fechaStr);
    if (fecha == null) return true;
    final ahora = DateTime.now();
    final hoy = DateTime(ahora.year, ahora.month, ahora.day);

    if (_periodoSel == 'SEMANA') {
      final inicioSemana = hoy.subtract(Duration(days: hoy.weekday - 1));
      return !fecha.isBefore(inicioSemana);
    }
    if (_periodoSel == 'MES') {
      final inicioMes = DateTime(hoy.year, hoy.month, 1);
      return !fecha.isBefore(inicioMes);
    }
    if (_periodoSel == 'TRIMESTRE') {
      final hace90 = hoy.subtract(const Duration(days: 90));
      return !fecha.isBefore(hace90);
    }
    return true;
  }

  String _extraerCodigoModelo(String texto) {
    final match = RegExp(r'\b([A-Z]{2,4}-\d{4,8})\b')
        .firstMatch(texto.toUpperCase());
    if (match != null) return match.group(1)!;
    for (final m in _modelos) {
      final cod = txt(m, 'codigo').toUpperCase();
      if (cod.isNotEmpty && texto.toUpperCase().contains(cod)) {
        return cod;
      }
    }
    return '';
  }

  double _extraerLargoCorteIn(String detalleCorte) {
    final match =
        RegExp(r'(?:Corte|x)\s*([0-9\s/\.]+)').firstMatch(detalleCorte);
    if (match == null) return 0.0;
    return CalculosMadera.parsearFraccion(match.group(1) ?? '');
  }

  List<Map<String, dynamic>> _consumoUnitarioModelo(int modeloId) {
    final items =
        _modeloItems.where((it) => it['modelo_id'] == modeloId).toList();
    final Map<int, Map<String, dynamic>> agrupado = {};

    for (final it in items) {
      final mpId = (it['materia_prima_id'] as int?) ?? 0;
      if (mpId == 0) continue;
      final mpList = _materias.where((m) => m['id'] == mpId).toList();
      if (mpList.isEmpty) continue;
      final mp = mpList.first;

      final pzasPorTarima = numVal(it, 'cantidad');
      if (pzasPorTarima <= 0) continue;

      final cat = txt(mp, 'categoria').toLowerCase();
      final codMp = txt(mp, 'codigo').toUpperCase();
      final esMadera = cat == 'madera' ||
          codMp.startsWith('TA') ||
          codMp.startsWith('PO') ||
          codMp.startsWith('BA');
      final largoTabla = numVal(mp, 'largo_in');
      final largoCorte = _extraerLargoCorteIn(txt(it, 'detalle_corte'));

      int cortesPorTabla = 1;
      if (esMadera &&
          largoTabla > 0 &&
          largoCorte > 0 &&
          largoCorte <= largoTabla) {
        cortesPorTabla = (largoTabla / largoCorte).floor();
        if (cortesPorTabla < 1) cortesPorTabla = 1;
      }

      final consumoUnidadAlmacen = pzasPorTarima / cortesPorTabla;

      if (!agrupado.containsKey(mpId)) {
        agrupado[mpId] = {
          'materia_prima_id': mpId,
          'codigo': txt(mp, 'codigo'),
          'nombre': txt(mp, 'nombre'),
          'stock': numVal(mp, 'stock'),
          'unidad': txt(mp, 'unidad', def: 'pza'),
          'consumo_por_modelo': consumoUnidadAlmacen,
        };
      } else {
        agrupado[mpId]!['consumo_por_modelo'] =
            (agrupado[mpId]!['consumo_por_modelo'] as double) +
                consumoUnidadAlmacen;
      }
    }

    return agrupado.values.toList();
  }

  Map<String, dynamic> _calcularCapacidadModelo(Map<String, dynamic> mod) {
    final mId = mod['id'] as int;
    final consumos = _consumoUnitarioModelo(mId);
    if (consumos.isEmpty) {
      return {
        'max_piezas': 0,
        'limitante': 'Sin despiece de materiales',
        'consumos': consumos,
      };
    }

    int maxPiezas = 999999;
    String limitante = 'Stock completo';

    for (final c in consumos) {
      final stock = numVal(c, 'stock');
      final req = numVal(c, 'consumo_por_modelo');
      if (req <= 0) continue;
      final posibles = (stock / req).floor();
      if (posibles < maxPiezas) {
        maxPiezas = posibles;
        limitante =
            '${txt(c, 'codigo')} (${txt(c, 'nombre')}) — Disp: ${stock.toStringAsFixed(1)}';
      }
    }

    if (maxPiezas == 999999) maxPiezas = 0;

    return {
      'max_piezas': maxPiezas,
      'limitante': limitante,
      'consumos': consumos,
    };
  }

  Future<void> _abrirPdfDocumento(Map<String, dynamic> doc) async {
    final tipo = txt(doc, 'tipo_doc');
    final registro = doc['registro'] as Map<String, dynamic>;

    if (tipo == 'VENTA') {
      final db = await DBHelper.database;
      final items = await db.query(
        'venta_items',
        where: 'venta_id = ?',
        whereArgs: [registro['id']],
      );
      await GeneradorPdf.imprimirNotaVenta(
        registro,
        items,
        compartirDirecto: false,
      );
    } else {
      final rawItems = txt(registro, 'items_json');
      final List<Map<String, dynamic>> partidas = rawItems.startsWith('[')
          ? (jsonDecode(rawItems) as List)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList()
          : List.empty();
      final modo = txt(registro, 'modo_encabezado', def: 'VF EMPAQUES');
      await GeneradorPdf.imprimirNotaEmbalaje(
        nota: registro,
        partidas: partidas,
        compartirDirecto: false,
        membrete: modo,
      );
    }
  }
  Widget _construirTabClientesModelos() {
    final Set<String> nombresClientes = {'TODOS'};
    for (final c in _clientes) {
      final nom = txt(c, 'nombre');
      if (nom.isNotEmpty) nombresClientes.add(nom);
    }
    for (final v in _ventas) {
      final nom = txt(v, 'cliente_nombre');
      if (nom.isNotEmpty) nombresClientes.add(nom);
    }
    for (final n in _notasEmbalaje) {
      final nom = txt(n, 'receptor_nombre');
      if (nom.isNotEmpty) nombresClientes.add(nom);
    }

    if (!nombresClientes.contains(_clienteSel)) {
      _clienteSel = 'TODOS';
    }

    final Map<String, Map<String, dynamic>> porCliente = {};
    final Map<String, Map<String, dynamic>> porModeloGlobal = {};
    double totalPiezasPeriodo = 0;
    double totalMontoVentas = 0;

    void registrarMovimiento({
      required String cliente,
      required String fecha,
      required String codigoMod,
      required String descMod,
      required double piezas,
      required double monto,
    }) {
      if (!_entraEnPeriodo(fecha)) return;
      final cliClean = cliente.isEmpty ? 'CLIENTE GENERAL' : cliente.trim();
      if (_clienteSel != 'TODOS' &&
          cliClean.toUpperCase() != _clienteSel.toUpperCase()) {
        return;
      }

      totalPiezasPeriodo += piezas;
      totalMontoVentas += monto;

      final claveMod = codigoMod.isNotEmpty ? codigoMod : descMod;

      porCliente.putIfAbsent(cliClean, () => {
            'cliente': cliClean,
            'piezas': 0.0,
            'monto': 0.0,
            'ultima_fecha': fecha,
            'modelos': <String, Map<String, dynamic>>{},
            'documentos': <Map<String, dynamic>>[],
          });

      final cMap = porCliente[cliClean]!;
      cMap['piezas'] = (cMap['piezas'] as double) + piezas;
      cMap['monto'] = (cMap['monto'] as double) + monto;
      if (fecha.compareTo(cMap['ultima_fecha'] as String) > 0) {
        cMap['ultima_fecha'] = fecha;
      }

      final modsCli = cMap['modelos'] as Map<String, Map<String, dynamic>>;
      modsCli.putIfAbsent(claveMod, () => {
            'codigo': codigoMod,
            'descripcion': descMod,
            'piezas': 0.0,
            'monto': 0.0,
          });
      modsCli[claveMod]!['piezas'] =
          (modsCli[claveMod]!['piezas'] as double) + piezas;
      modsCli[claveMod]!['monto'] =
          (modsCli[claveMod]!['monto'] as double) + monto;

      porModeloGlobal.putIfAbsent(claveMod, () => {
            'codigo': codigoMod,
            'descripcion': descMod,
            'piezas': 0.0,
            'monto': 0.0,
          });
      porModeloGlobal[claveMod]!['piezas'] =
          (porModeloGlobal[claveMod]!['piezas'] as double) + piezas;
      porModeloGlobal[claveMod]!['monto'] =
          (porModeloGlobal[claveMod]!['monto'] as double) + monto;
    }

    final Map<int, Map<String, dynamic>> mapaVentas = {
      for (final v in _ventas)
        if (v['id'] != null) (v['id'] as int): v
    };

    for (final vi in _ventaItems) {
      final vId = (vi['venta_id'] as int?) ?? 0;
      final v = mapaVentas[vId];
      if (v == null) continue;
      final desc = txt(vi, 'descripcion');
      final cod = _extraerCodigoModelo(desc);
      final cliClean = txt(v, 'cliente_nombre').isEmpty
          ? 'CLIENTE GENERAL'
          : txt(v, 'cliente_nombre').trim();

      registrarMovimiento(
        cliente: cliClean,
        fecha: txt(v, 'fecha'),
        codigoMod: cod,
        descMod: desc,
        piezas: numVal(vi, 'cantidad'),
        monto: numVal(vi, 'subtotal'),
      );

      if (porCliente.containsKey(cliClean)) {
        final docsCli =
            porCliente[cliClean]!['documentos'] as List<Map<String, dynamic>>;
        final folVenta = txt(v, 'folio');
        if (!docsCli
            .any((d) => d['folio'] == folVenta && d['tipo_doc'] == 'VENTA')) {
          docsCli.add({
            'tipo_doc': 'VENTA',
            'folio': folVenta,
            'fecha': txt(v, 'fecha'),
            'total': numVal(v, 'total'),
            'registro': v,
          });
        }
      }
    }

    for (final ne in _notasEmbalaje) {
      final raw = txt(ne, 'items_json');
      if (!raw.startsWith('[')) continue;
      final cliClean = txt(ne, 'receptor_nombre').isEmpty
          ? 'CLIENTE GENERAL'
          : txt(ne, 'receptor_nombre').trim();
      try {
        final lista = jsonDecode(raw) as List;
        for (final item in lista) {
          final m = Map<String, dynamic>.from(item as Map);
          final cod = txt(m, 'codigo');
          final desc = txt(m, 'descripcion');
          registrarMovimiento(
            cliente: cliClean,
            fecha: txt(ne, 'fecha'),
            codigoMod: cod,
            descMod: '$cod - $desc',
            piezas: numVal(m, 'cantidad'),
            monto: 0.0,
          );
        }
        if (porCliente.containsKey(cliClean)) {
          final docsCli = porCliente[cliClean]!['documentos']
              as List<Map<String, dynamic>>;
          final folNe = txt(ne, 'folio');
          if (!docsCli
              .any((d) => d['folio'] == folNe && d['tipo_doc'] == 'ENTREGA')) {
            docsCli.add({
              'tipo_doc': 'ENTREGA',
              'folio': folNe,
              'fecha': txt(ne, 'fecha'),
              'total': 0.0,
              'registro': ne,
            });
          }
        }
      } catch (_) {}
    }

    final listaClientesOrdenada = porCliente.values.toList()
      ..sort((a, b) =>
          (b['piezas'] as double).compareTo(a['piezas'] as double));

    final listaModelosRanking = porModeloGlobal.values.toList()
      ..sort((a, b) =>
          (b['piezas'] as double).compareTo(a['piezas'] as double));

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                    value: 'SEMANA',
                    label: Text('Semana', style: TextStyle(fontSize: 11.5))),
                ButtonSegment(
                    value: 'MES',
                    label: Text('Mes', style: TextStyle(fontSize: 11.5))),
                ButtonSegment(
                    value: 'TRIMESTRE',
                    label: Text('3 Meses', style: TextStyle(fontSize: 11.5))),
                ButtonSegment(
                    value: 'TODO',
                    label: Text('Todo', style: TextStyle(fontSize: 11.5))),
              ],
              selected: {_periodoSel},
              onSelectionChanged: (s) =>
                  setState(() => _periodoSel = s.first),
            ),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            value: _clienteSel,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Filtrar por Cliente Específico',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            items: nombresClientes.map((nom) {
              return DropdownMenuItem<String>(
                value: nom,
                child: Text(
                  nom == 'TODOS' ? 'Todos los Clientes (Resumen General)' : nom,
                  overflow: TextOverflow.ellipsis,
                ),
              );
            }).toList(),
            onChanged: (v) {
              if (v != null) setState(() => _clienteSel = v);
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.verdeMentaSuave,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.green.shade300),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Piezas Movidas',
                          style: TextStyle(fontSize: 11.5)),
                      Text(
                        '${totalPiezasPeriodo.toStringAsFixed(0)} pzas',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.verdeBosque,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.blue.shade200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Facturación s/IVA',
                          style: TextStyle(fontSize: 11.5)),
                      Text(
                        '${totalMontoVentas.toStringAsFixed(2)} MXN',
                        style: TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.bold,
                          color: Colors.blue.shade900,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Text(
            'Ranking de Modelos más Solicitados',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
const SizedBox(height: 6),
if (listaModelosRanking.isEmpty)
const Card(
child: Padding(
padding: EdgeInsets.all(14),
child: Text(
'Sin movimientos registrados en este periodo para el filtro seleccionado.'),
),
)
else
...listaModelosRanking.take(8).map((mod) {
final pzas = mod['piezas'] as double;
final monto = mod['monto'] as double;
final pct =
totalPiezasPeriodo > 0 ? (pzas / totalPiezasPeriodo) : 0.0;
return Card(
margin: const EdgeInsets.only(bottom: 6),
child: Padding(
padding: const EdgeInsets.all(10),
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Row(
children: [
Expanded(
child: Text(
txt(mod, 'descripcion'),
style: const TextStyle(
fontWeight: FontWeight.bold, fontSize: 13),
),
),
Text(
'${pzas.toStringAsFixed(0)} pzas (${(pct * 100).toStringAsFixed(1)}%)',
style: const TextStyle(
fontWeight: FontWeight.bold,
color: AppTheme.verdeBosque,
fontSize: 12.5,
),
),
],
),
const SizedBox(height: 4),
LinearProgressIndicator(
value: pct.clamp(0.0, 1.0),
backgroundColor: Colors.grey.shade200,
color: AppTheme.verdeBosque,
minHeight: 6,
),
if (monto > 0)
Padding(
padding: const EdgeInsets.only(top: 4),
child: Text(
'Ingreso acumulado s/IVA: ${monto.toStringAsFixed(2)} MXN',
style: const TextStyle(
fontSize: 11.5, color: Colors.grey),
),
),
],
),
),
);
}),
const SizedBox(height: 14),
const Text(
'Detalle por Cliente, Modelos y Documentos PDF',
style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
),
const SizedBox(height: 6),
...listaClientesOrdenada.map((cli) {
final modsMap =
cli['modelos'] as Map<String, Map<String, dynamic>>;
final modsList = modsMap.values.toList()
..sort((a, b) =>
(b['piezas'] as double).compareTo(a['piezas'] as double));
final docsList =
(cli['documentos'] as List<Map<String, dynamic>>);
return Card(
margin: const EdgeInsets.only(bottom: 8),
child: ExpansionTile(
initiallyExpanded: _clienteSel != 'TODOS',
title: Text(
txt(cli, 'cliente'),
style: const TextStyle(
fontWeight: FontWeight.bold, fontSize: 14),
),
subtitle: Text(
'Total: ${(cli['piezas'] as double).toStringAsFixed(0)} pzas | Docs: ${docsList.length} | Último: ${txt(cli, 'ultima_fecha')}',
style: const TextStyle(fontSize: 12),
),
children: [
...modsList.map((m) {
return ListTile(
dense: true,
leading: const Icon(Icons.pallet,
color: AppTheme.verdeBosque, size: 18),
title: Text(txt(m, 'descripcion'),
style: const TextStyle(fontSize: 12.5)),
trailing: Text(
'${(m['piezas'] as double).toStringAsFixed(0)} pzas',
style: const TextStyle(
fontWeight: FontWeight.bold, fontSize: 13),
),
);
}),
if (docsList.isNotEmpty) ...[
const Divider(height: 8),
const Padding(
padding:
EdgeInsets.symmetric(horizontal: 16, vertical: 4),
child: Align(
alignment: Alignment.centerLeft,
child: Text(
'Documentos Emitidos en el Periodo:',
style: TextStyle(
fontSize: 11.5,
fontWeight: FontWeight.bold,
color: Colors.grey),
),
),
),
...docsList.map((doc) {
final esVenta = doc['tipo_doc'] == 'VENTA';
return ListTile(
dense: true,
leading: Icon(
esVenta
? Icons.point_of_sale
: Icons.local_shipping,
color:
esVenta ? Colors.blue.shade800 : Colors.black87,
size: 18,
),
title: Text(
'${esVenta ? 'Nota Venta' : 'Nota Embalaje'} #${doc['folio']}',
style: const TextStyle(
fontWeight: FontWeight.w600, fontSize: 12.5),
),
subtitle: Text(
'Fecha: ${doc['fecha']}${esVenta ? ' | Total: ${(doc['total'] as double).toStringAsFixed(2)} MXN' : ''}',
style: const TextStyle(fontSize: 11),
),
trailing: OutlinedButton.icon(
onPressed: () => _abrirPdfDocumento(doc),
icon: const Icon(Icons.picture_as_pdf,
size: 15, color: Colors.red),
label:
const Text('PDF', style: TextStyle(fontSize: 11)),
),
);
}),
],
],
),
);
}),
],
),
);
}
Widget _construirTabCapacidadStock() {
if (_modelos.isEmpty) {
return const Center(
child: Text(
'Aún no hay modelos en el catálogo para calcular capacidad de fabricación.'),
);
}
final capacidades = _modelos.map((m) {
final cap = _calcularCapacidadModelo(m);
return {
'modelo': m,
'max_piezas': cap['max_piezas'] as int,
'limitante': cap['limitante'] as String,
};
}).toList()
..sort(
(a, b) => (b['max_piezas'] as int).compareTo(a['max_piezas'] as int));
final Map<int, Map<String, dynamic>> consumoCombinado = {};
_pedidoSimulado.forEach((modId, cantPedida) {
if (cantPedida <= 0) return;
final consumos = _consumoUnitarioModelo(modId);
for (final c in consumos) {
final mpId = c['materia_prima_id'] as int;
final req = numVal(c, 'consumo_por_modelo') * cantPedida;
if (!consumoCombinado.containsKey(mpId)) {
consumoCombinado[mpId] = {
'codigo': txt(c, 'codigo'),
'nombre': txt(c, 'nombre'),
'stock': numVal(c, 'stock'),
'unidad': txt(c, 'unidad'),
'requerido': req,
};
} else {
consumoCombinado[mpId]!['requerido'] =
(consumoCombinado[mpId]!['requerido'] as double) + req;
}
}
});
bool combinacionViable = true;
for (final item in consumoCombinado.values) {
if (numVal(item, 'stock') < numVal(item, 'requerido')) {
combinacionViable = false;
}
}
return SingleChildScrollView(
padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Container(
padding: const EdgeInsets.all(12),
decoration: BoxDecoration(
color: Colors.amber.shade50,
borderRadius: BorderRadius.circular(12),
border: Border.all(color: Colors.amber.shade300),
),
child: const Row(
children: [
Icon(Icons.lightbulb, color: Colors.amber),
SizedBox(width: 10),
Expanded(
child: Text(
'Capacidad calculada automáticamente cruzando tu inventario actual en Almacén contra el despiece y cortes de cada modelo.',
style: TextStyle(fontSize: 12),
),
),
],
),
),
const SizedBox(height: 12),
if (consumoCombinado.isNotEmpty) ...[
Container(
padding: const EdgeInsets.all(12),
decoration: BoxDecoration(
color: combinacionViable
? Colors.green.shade50
: Colors.red.shade50,
borderRadius: BorderRadius.circular(12),
border: Border.all(
color: combinacionViable
? Colors.green.shade400
: Colors.red.shade400,
),
),
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Row(
mainAxisAlignment: MainAxisAlignment.spaceBetween,
children: [
Text(
combinacionViable
? '✔ COMBINACIÓN VIABLE CON STOCK ACTUAL'
: '✖ STOCK INSUFICIENTE PARA COMBINACIÓN',
style: TextStyle(
fontWeight: FontWeight.bold,
fontSize: 12.5,
color: combinacionViable
? Colors.green.shade900
: Colors.red.shade900,
),
),
TextButton(
onPressed: () =>
setState(() => _pedidoSimulado.clear()),
child: const Text('Limpiar'),
),
],
),
const Divider(),
...consumoCombinado.values.map((mp) {
final stk = numVal(mp, 'stock');
final req = numVal(mp, 'requerido');
final ok = stk >= req;
return Padding(
padding: const EdgeInsets.symmetric(vertical: 2),
child: Text(
'${ok ? '✔' : '✖'} ${txt(mp, 'codigo')} ${txt(mp, 'nombre')}: Req ${req.toStringAsFixed(1)} / Disp ${stk.toStringAsFixed(1)} ${txt(mp, 'unidad')}',
style: TextStyle(
fontSize: 12,
fontWeight: ok ? FontWeight.normal : FontWeight.bold,
color: ok ? Colors.black87 : Colors.red.shade900,
),
),
);
}),
],
),
),
const SizedBox(height: 12),
],
const Text(
'¿Cuántas piezas puedes fabricar hoy por modelo?',
style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
),
const Text(
'Usa los botones + / - para simular un lote combinado de varios modelos:',
style: TextStyle(fontSize: 12, color: Colors.grey),
),
const SizedBox(height: 8),
...capacidades.map((item) {
final m = item['modelo'] as Map<String, dynamic>;
final mId = m['id'] as int;
final maxPzas = item['max_piezas'] as int;
final limitante = item['limitante'] as String;
final cantSim = _pedidoSimulado[mId] ?? 0.0;
return Card(
margin: const EdgeInsets.only(bottom: 8),
child: Padding(
padding: const EdgeInsets.all(10),
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Row(
children: [
Expanded(
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Text(
'${txt(m, 'codigo')} - ${txt(m, 'nombre')}',
style: const TextStyle(
fontWeight: FontWeight.bold, fontSize: 14),
),
Text(
'${txt(m, 'tipo')} (${numVal(m, 'largo_in')}" × ${numVal(m, 'ancho_in')}")',
style: const TextStyle(
fontSize: 12, color: Colors.grey),
),
],
),
),
Container(
padding: const EdgeInsets.symmetric(
horizontal: 10, vertical: 5),
decoration: BoxDecoration(
color: maxPzas > 0
? AppTheme.verdeMentaSuave
: Colors.red.shade50,
borderRadius: BorderRadius.circular(8),
),
child: Text(
'Hasta $maxPzas pzas',
style: TextStyle(
fontWeight: FontWeight.bold,
fontSize: 13,
color: maxPzas > 0
? AppTheme.verdeBosque
: Colors.red.shade800,
),
),
),
],
),
const SizedBox(height: 4),
Text(
'Cuello de botella: $limitante',
style:
const TextStyle(fontSize: 11.5, color: Colors.black87),
),
const Divider(height: 12),
Row(
mainAxisAlignment: MainAxisAlignment.spaceBetween,
children: [
const Text('Simular en lote combinado:',
style: TextStyle(fontSize: 12)),
Row(
children: [
IconButton(
icon: const Icon(Icons.remove_circle_outline,
color: Colors.red),
onPressed: cantSim <= 0
? null
: () => setState(() {
final nueva =
(cantSim - 10).clamp(0.0, 99999.0);
if (nueva == 0) {
_pedidoSimulado.remove(mId);
} else {
_pedidoSimulado[mId] = nueva;
}
}),
),
Text(
'${cantSim.toStringAsFixed(0)} pzas',
style: const TextStyle(
fontWeight: FontWeight.bold, fontSize: 13),
),
IconButton(
icon: const Icon(Icons.add_circle_outline,
color: AppTheme.verdeBosque),
onPressed: () => setState(() {
_pedidoSimulado[mId] = cantSim + 10;
}),
),
],
),
],
),
],
),
),
);
}),
],
),
);
}
@override
Widget build(BuildContext context) {
return Scaffold(
appBar: AppBar(
title: const Text('Estadísticas y Capacidad'),
bottom: TabBar(
controller: _tabCtrl,
labelColor: Colors.white,
unselectedLabelColor: Colors.white70,
indicatorColor: Colors.amberAccent,
tabs: const [
Tab(icon: Icon(Icons.bar_chart), text: 'Clientes y Modelos'),
Tab(icon: Icon(Icons.inventory), text: '¿Qué puedo fabricar?'),
],
),
),
body: _cargando
? const Center(child: CircularProgressIndicator())
: TabBarView(
controller: _tabCtrl,
children: [
_construirTabClientesModelos(),
_construirTabCapacidadStock(),
],
),
);
}
}
