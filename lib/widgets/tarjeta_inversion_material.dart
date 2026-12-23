import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../db/db_helper.dart';

class TarjetaInversionMaterial extends StatelessWidget {
  final double? totalMpExterno;
  final double? totalPtExterno;

  const TarjetaInversionMaterial({
    super.key,
    this.totalMpExterno,
    this.totalPtExterno,
  });

  void _mostrarDesglose(BuildContext context, NumberFormat formatoMoneda) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.65,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        expand: false,
        builder: (ctx, scrollController) => DefaultTabController(
          length: 2,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.pie_chart, color: Color(0xFF1B5E20)),
                        SizedBox(width: 8),
                        Text(
                          'Desglose de Capital en Material',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1B5E20),
                          ),
                        ),
                      ],
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              const TabBar(
                labelColor: Color(0xFF1B5E20),
                unselectedLabelColor: Colors.grey,
                indicatorColor: Color(0xFF1B5E20),
                tabs: [
                  Tab(text: 'Materia Prima'),
                  Tab(text: 'Prod. Terminado'),
                ],
              ),
              Expanded(
                child: FutureBuilder<Map<String, dynamic>>(
                  future: DBHelper.obtenerDesgloseInversionMaterial(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final listaMp = (snapshot.data?['materias_primas']
                            as List<Map<String, dynamic>>?) ??
                        [];
                    final listaPt = (snapshot.data?['productos_terminados']
                            as List<Map<String, dynamic>>?) ??
                        [];

                    return TabBarView(
                      children: [
                        _construirListaDesglose(
                          lista: listaMp,
                          scrollController: scrollController,
                          formatoMoneda: formatoMoneda,
                          esMp: true,
                          mensajeVacio: 'Sin existencia en materia prima.',
                        ),
                        _construirListaDesglose(
                          lista: listaPt,
                          scrollController: scrollController,
                          formatoMoneda: formatoMoneda,
                          esMp: false,
                          mensajeVacio: 'Sin producto terminado en patio.',
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _construirListaDesglose({
    required List<Map<String, dynamic>> lista,
    required ScrollController scrollController,
    required NumberFormat formatoMoneda,
    required bool esMp,
    required String mensajeVacio,
  }) {
    if (lista.isEmpty) {
      return Center(child: Text(mensajeVacio));
    }

    return ListView.separated(
      controller: scrollController,
      padding: const EdgeInsets.all(12),
      itemCount: lista.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (ctx, i) {
        final item = lista[i];
        final codigo = txt(item, 'codigo');
        final nombre = txt(item, 'nombre');
        final stock = numVal(item, 'stock');
        final unidad = esMp ? txt(item, 'unidad', def: 'pzas') : 'tarimas';
        final costoUnit = esMp
            ? numVal(item, 'costo_unitario')
            : numVal(item, 'costo_material_unitario');
        final inversion = numVal(item, 'inversion');

        return ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          title: Text(
            '$codigo - $nombre',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
          ),
          subtitle: Text(
            'Stock: ${stock.toStringAsFixed(esMp ? 1 : 0)} $unidad × ${formatoMoneda.format(costoUnit)}',
            style: const TextStyle(fontSize: 12),
          ),
          trailing: Text(
            formatoMoneda.format(inversion),
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 14.5,
              color: esMp ? Colors.orange.shade900 : Colors.blue.shade900,
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final formatoMoneda = NumberFormat.currency(locale: 'es_MX', symbol: '\$');

    if (totalMpExterno != null && totalPtExterno != null) {
      return _construirTarjeta(
        context,
        formatoMoneda,
        totalMpExterno!,
        totalPtExterno!,
      );
    }

    return FutureBuilder<Map<String, double>>(
      future: DBHelper.obtenerInversionMaterialActual(),
      builder: (context, snapshot) {
        final datos = snapshot.data ??
            {
              'materia_prima': 0.0,
              'producto_terminado': 0.0,
              'inversion_total': 0.0
            };
        return _construirTarjeta(
          context,
          formatoMoneda,
          datos['materia_prima']!,
          datos['producto_terminado']!,
        );
      },
    );
  }

  Widget _construirTarjeta(
    BuildContext context,
    NumberFormat formatoMoneda,
    double totalMP,
    double totalPT,
  ) {
    final inversionTotal = totalMP + totalPT;

    return Card(
      elevation: 2,
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.green.shade300, width: 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _mostrarDesglose(context, formatoMoneda),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(Icons.account_balance_wallet,
                          color: Colors.green.shade800, size: 20),
                      const SizedBox(width: 8),
                      const Text(
                        'Inversión en Material',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1B5E20),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Text(
                        formatoMoneda.format(inversionTotal),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.green.shade900,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(Icons.chevron_right,
                          size: 20, color: Colors.green.shade700),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                'Toca para ver desglose por artículo',
                style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
              ),
              const Divider(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _buildSubItem(
                      titulo: 'Materia Prima',
                      monto: formatoMoneda.format(totalMP),
                      color: Colors.orange.shade800,
                      icono: Icons.forest,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildSubItem(
                      titulo: 'Material en PT',
                      monto: formatoMoneda.format(totalPT),
                      color: Colors.blue.shade800,
                      icono: Icons.inventory_2,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSubItem({
    required String titulo,
    required String monto,
    required Color color,
    required IconData icono,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
borderRadius: BorderRadius.circular(8),
border: Border.all(color: color.withOpacity(0.3)),
),
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Row(
children: [
Icon(icono, size: 15, color: color),
const SizedBox(width: 4),
Expanded(
child: Text(
titulo,
style: TextStyle(
fontSize: 11.5,
fontWeight: FontWeight.w600,
color: color,
),
overflow: TextOverflow.ellipsis,
),
),
],
),
const SizedBox(height: 4),
Text(
monto,
style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
),
],
),
);
}
}
