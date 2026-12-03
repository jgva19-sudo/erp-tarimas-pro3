import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../db/db_helper.dart';

class EstadisticasPage extends StatefulWidget {
  const EstadisticasPage({super.key});

  @override
  State<EstadisticasPage> createState() => _EstadisticasPageState();
}

class _EstadisticasPageState extends State<EstadisticasPage> {
  String _periodo = 'MES'; // HOY, SEMANA, MES, TODO
  bool _cargando = true;

  double _ventasTotal = 0;
  double _ventasSubtotal = 0;
  double _ventasIva = 0;
  double _ventasCobradas = 0;
  double _ventasPorCobrar = 0;
  int _numVentas = 0;

  double _comprasTotal = 0;
  double _comprasSubtotal = 0;
  double _comprasIva = 0;
  int _numCompras = 0;

  double _valorInventarioMp = 0;
  double _valorProductoTerminado = 0;
  List<Map<String, dynamic>> _topProductos = [];

  @override
  void initState() {
    super.initState();
    _calcularEstadisticas();
  }
  bool _entraEnPeriodo(String fechaStr) {
    if (_periodo == 'TODO') return true;
    final hoy = DateTime.now();
    final hoySoloFecha = DateTime(hoy.year, hoy.month, hoy.day);
    final f = DateTime.tryParse(fechaStr);
    if (f == null) return false;
    final fSoloFecha = DateTime(f.year, f.month, f.day);

    if (_periodo == 'HOY') {
      return fSoloFecha == hoySoloFecha;
    } else if (_periodo == 'SEMANA') {
      final hace7Dias = hoySoloFecha.subtract(const Duration(days: 7));
      return !fSoloFecha.isBefore(hace7Dias);
    } else if (_periodo == 'MES') {
      return f.year == hoy.year && f.month == hoy.month;
    }
    return true;
  }

  Future<void> _calcularEstadisticas() async {
    setState(() => _cargando = true);
    final db = await DBHelper.database;

    final ventas = await db.query('ventas');
    final compras = await db.query('compras');
    final materias = await db.query('materia_prima');
    final modelos = await db.query('modelos');
    final ventaItems = await db.rawQuery('''
      SELECT vi.descripcion, vi.cantidad, vi.subtotal, v.fecha
      FROM venta_items vi
      INNER JOIN ventas v ON vi.venta_id = v.id
    ''');

    double vTot = 0, vSub = 0, vIva = 0, vCob = 0, vPend = 0;
    int vCount = 0;
    for (final v in ventas) {
      if (!_entraEnPeriodo(txt(v, 'fecha'))) continue;
      vCount++;
      final tot = numVal(v, 'total');
      vTot += tot;
      vSub += numVal(v, 'subtotal');
      vIva += numVal(v, 'iva');
      if (txt(v, 'estatus') == 'PAGADA') {
        vCob += tot;
      } else {
        vPend += tot;
      }
    }

    double cTot = 0, cSub = 0, cIva = 0;
    int cCount = 0;
    for (final c in compras) {
      if (!_entraEnPeriodo(txt(c, 'fecha'))) continue;
      cCount++;
      cTot += numVal(c, 'total');
      cSub += numVal(c, 'subtotal');
      cIva += numVal(c, 'iva');
    }

    double valMp = 0;
    for (final m in materias) {
      valMp += numVal(m, 'stock') * numVal(m, 'costo_unitario');
    }

    double valPt = 0;
    for (final mod in modelos) {
      valPt += numVal(mod, 'stock_terminado') * numVal(mod, 'precio_sugerido');
    }

    final Map<String, Map<String, dynamic>> mapaTop = {};
    for (final it in ventaItems) {
      if (!_entraEnPeriodo(txt(it, 'fecha'))) continue;
      final desc = txt(it, 'descripcion');
      final cant = numVal(it, 'cantidad');
      final sub = numVal(it, 'subtotal');
      if (!mapaTop.containsKey(desc)) {
        mapaTop[desc] = {'descripcion': desc, 'cantidad': cant, 'importe': sub};
      } else {
        mapaTop[desc]!['cantidad'] = (mapaTop[desc]!['cantidad'] as double) + cant;
        mapaTop[desc]!['importe'] = (mapaTop[desc]!['importe'] as double) + sub;
      }
    }
    final listaTop = mapaTop.values.toList()
      ..sort((a, b) => numVal(b, 'importe').compareTo(numVal(a, 'importe')));

    setState(() {
      _ventasTotal = vTot;
      _ventasSubtotal = vSub;
      _ventasIva = vIva;
      _ventasCobradas = vCob;
      _ventasPorCobrar = vPend;
      _numVentas = vCount;

      _comprasTotal = cTot;
      _comprasSubtotal = cSub;
      _comprasIva = cIva;
      _numCompras = cCount;

      _valorInventarioMp = valMp;
      _valorProductoTerminado = valPt;
      _topProductos = listaTop.take(5).toList();
      _cargando = false;
    });
  }
  String _moneda(double valor) {
    return NumberFormat.currency(locale: 'es_MX', symbol: '\$').format(valor);
  }

  Widget _tarjetaKpi({
    required String titulo,
    required String valorPrincipal,
    required String subtitulo,
    required Color color,
    required IconData icono,
  }) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: color.withOpacity(0.15),
              child: Icon(icono, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titulo,
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.black54)),
                  Text(valorPrincipal,
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: color)),
                  Text(subtitulo, style: const TextStyle(fontSize: 11.5)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
  @override
  Widget build(BuildContext context) {
    final utilidadBrutaSinIva = _ventasSubtotal - _comprasSubtotal;
    final flujoNetoConIva = _ventasTotal - _comprasTotal;
    final margenPorcentaje = _ventasSubtotal > 0
        ? ((utilidadBrutaSinIva / _ventasSubtotal) * 100.0)
        : 0.0;
    final balanceIva = _ventasIva - _comprasIva;

    final maxBarra = (_ventasTotal > _comprasTotal ? _ventasTotal : _comprasTotal);
    final factorVentas = maxBarra > 0 ? (_ventasTotal / maxBarra) : 0.0;
    final factorCompras = maxBarra > 0 ? (_comprasTotal / maxBarra) : 0.0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Estadísticas Vivas y Utilidad'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualizar datos en vivo',
            onPressed: _calcularEstadisticas,
          ),
        ],
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _calcularEstadisticas,
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'HOY', label: Text('Hoy')),
                      ButtonSegment(value: 'SEMANA', label: Text('7 Días')),
                      ButtonSegment(value: 'MES', label: Text('Este Mes')),
                      ButtonSegment(value: 'TODO', label: Text('Todo')),
                    ],
                    selected: {_periodo},
                    onSelectionChanged: (sel) {
                      setState(() => _periodo = sel.first);
                      _calcularEstadisticas();
                    },
                  ),
                  const SizedBox(height: 12),
                  _tarjetaKpi(
                    titulo: 'UTILIDAD OPERATIVA (ANTES DE IVA)',
                    valorPrincipal: _moneda(utilidadBrutaSinIva),
                    subtitulo:
                        'Margen real: ${margenPorcentaje.toStringAsFixed(1)}% | Flujo c/IVA: ${_moneda(flujoNetoConIva)}',
                    color: utilidadBrutaSinIva >= 0
                        ? const Color(0xFF1B5E20)
                        : Colors.red,
                    icono: utilidadBrutaSinIva >= 0
                        ? Icons.trending_up
                        : Icons.trending_down,
                  ),
                  _tarjetaKpi(
                    titulo: 'VENTAS TOTALES ($_numVentas notas)',
                    valorPrincipal: _moneda(_ventasTotal),
                    subtitulo:
                        'Cobrado: ${_moneda(_ventasCobradas)} | Por cobrar: ${_moneda(_ventasPorCobrar)}',
                    color: Colors.blue.shade800,
                    icono: Icons.point_of_sale,
                  ),
                  _tarjetaKpi(
                    titulo: 'COMPRAS MATERIA PRIMA ($_numCompras órdenes)',
                    valorPrincipal: _moneda(_comprasTotal),
                    subtitulo:
                        'Subtotal s/IVA: ${_moneda(_comprasSubtotal)} | IVA Acreditable: ${_moneda(_comprasIva)}',
                    color: Colors.orange.shade800,
                    icono: Icons.shopping_cart,
                  ),
                  const SizedBox(height: 8),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('COMPARATIVA VISUAL COMPRAS VS. VENTAS',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 13)),
                          const SizedBox(height: 12),
                          Text('Ventas (c/IVA): ${_moneda(_ventasTotal)}',
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          LinearProgressIndicator(
                            value: factorVentas,
                            minHeight: 16,
                            backgroundColor: Colors.grey.shade200,
                            color: const Color(0xFF1B5E20),
                          ),
                          const SizedBox(height: 12),
                          Text('Compras (c/IVA): ${_moneda(_comprasTotal)}',
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          LinearProgressIndicator(
                            value: factorCompras,
                            minHeight: 16,
                            backgroundColor: Colors.grey.shade200,
                            color: Colors.orange.shade700,
                          ),
                          const Divider(height: 20),
                          Text(
                            'Estimación Balance IVA SAT: ${_moneda(balanceIva)} '
                            '(${balanceIva >= 0 ? 'IVA por pagar' : 'IVA a favor'})',
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('VALOR DE INVENTARIO ACTUAL EN PLANTA',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 13)),
                          const SizedBox(height: 8),
                          Text(
                              '• Materia Prima en Almacén: ${_moneda(_valorInventarioMp)}'),
                          Text(
                              '• Producto Terminado Listo: ${_moneda(_valorProductoTerminado)}'),
                          const Divider(),
                          Text(
                            'Capital Total en Inventario: ${_moneda(_valorInventarioMp + _valorProductoTerminado)}',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF1B5E20)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_topProductos.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('TOP PRODUCTOS / SERVICIOS VENDIDOS',
                                style: TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 13)),
                            const Divider(),
                            ..._topProductos.map((tp) => ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(txt(tp, 'descripcion'),
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12.5)),
                                  subtitle: Text(
                                      'Cantidad vendida: ${numVal(tp, 'cantidad').toStringAsFixed(0)}'),
                                  trailing: Text(
                                    _moneda(numVal(tp, 'importe')),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF1B5E20)),
                                  ),
                                )),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}
