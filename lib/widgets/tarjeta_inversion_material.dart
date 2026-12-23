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

  @override
  Widget build(BuildContext context) {
    final formatoMoneda = NumberFormat.currency(locale: 'es_MX', symbol: '\$');

    // Si la pantalla ya calculó los datos (ej. InventariosPage), los muestra directo
    if (totalMpExterno != null && totalPtExterno != null) {
      return _construirTarjeta(
        formatoMoneda,
        totalMpExterno!,
        totalPtExterno!,
      );
    }

    // Si se usa de forma independiente en otra pantalla, consulta a la BD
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
          formatoMoneda,
          datos['materia_prima']!,
          datos['producto_terminado']!,
        );
      },
    );
  }

  Widget _construirTarjeta(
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
                      'Inversión Actual en Material',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1B5E20),
                      ),
                    ),
                  ],
                ),
                Text(
                  formatoMoneda.format(inversionTotal),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.green.shade900,
                  ),
                ),
              ],
            ),
            const Divider(height: 16),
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

