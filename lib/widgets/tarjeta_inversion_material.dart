import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
// Asegúrate de importar aquí tu archivo donde está DBHelper

class TarjetaInversionMaterial extends StatelessWidget {
  const TarjetaInversionMaterial({super.key});

  @override
  Widget build(BuildContext context) {
    final formatoMoneda = NumberFormat.currency(locale: 'es_MX', symbol: '\$');

    return FutureBuilder<Map<String, double>>(
      future: DBHelper.obtenerInversionMaterialActual(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }

        final datos = snapshot.data ??
            {'materia_prima': 0.0, 'producto_terminado': 0.0, 'inversion_total': 0.0};

        final totalMP = datos['materia_prima']!;
        final totalPT = datos['producto_terminado']!;
        final inversionTotal = datos['inversion_total']!;

        return Card(
          elevation: 3,
          margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.account_balance_wallet, color: Colors.green[700]),
                    const SizedBox(width: 8),
                    const Text(
                      'Capital Invertido en Material',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const Divider(height: 20),
                Text(
                  formatoMoneda.format(inversionTotal),
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    color: Colors.green[800],
                  ),
                ),
                const Text(
                  'Total actual entre almacén y patio',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _buildSubItem(
                        titulo: 'Materia Prima',
                        monto: formatoMoneda.format(totalMP),
                        color: Colors.orange[700]!,
                        icono: Icons.carpenter,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildSubItem(
                        titulo: 'Producto Terminado',
                        monto: formatoMoneda.format(totalPT),
                        color: Colors.blue[700]!,
                        icono: Icons.pallet,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSubItem({
    required String titulo,
    required String monto,
    required Color color,
    required IconData icono,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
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
              Icon(icono, size: 16, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  titulo,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            monto,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}
