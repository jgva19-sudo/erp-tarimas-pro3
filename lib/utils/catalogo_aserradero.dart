import 'package:flutter/material.dart';
import '../db/db_helper.dart';
import 'calculos_madera.dart';
import 'nube_sync.dart';

class CatalogoAserradero {
  static const List<Map<String, dynamic>> gruesosTabla = [
    {'label': '1/2"', 'val': 0.5, 'cod': '12'},
    {'label': '5/8"', 'val': 0.625, 'cod': '58'},
    {'label': '3/4"', 'val': 0.75, 'cod': '34'},
    {'label': '1"', 'val': 1.0, 'cod': '10'},
  ];
  static const List<double> anchosTabla = [2.5, 3.0, 3.5, 4.0];
  static const List<double> largosTabla = [26.0, 32.0, 48.0, 72.0, 96.0];

  static const List<Map<String, dynamic>> gruesosBarrote = [
    {'label': '1 1/4"', 'val': 1.25, 'cod': '125'},
    {'label': '1 1/2"', 'val': 1.5, 'cod': '150'},
    {'label': '2"', 'val': 2.0, 'cod': '200'},
  ];
  static const List<double> anchosBarrote = [3.0, 3.5, 4.0];
  static const List<double> largosBarrote = [48.0, 52.0, 96.0];

  static const List<Map<String, dynamic>> seccionesPolin = [
    {'label': '3" x 3"', 'g': 3.0, 'a': 3.0, 'cod': '30x30'},
    {'label': '3.5" x 3"', 'g': 3.5, 'a': 3.0, 'cod': '35x30'},
    {'label': '3.5" x 3.5"', 'g': 3.5, 'a': 3.5, 'cod': '35x35'},
    {'label': '4" x 4"', 'g': 4.0, 'a': 4.0, 'cod': '40x40'},
  ];
  static const List<double> largosPolin = [48.0, 96.0];

  static const List<Map<String, dynamic>> insumosFijacionStd = [
    {'cod': 'CLA-134', 'nombre': 'Clavo Rolado Espiral 1 3/4"', 'pzas': 9000.0, 'costo': 850.0},
    {'cod': 'CLA-200', 'nombre': 'Clavo Rolado Espiral 2"', 'pzas': 9000.0, 'costo': 890.0},
    {'cod': 'CLA-214', 'nombre': 'Clavo Rolado Espiral 2 1/4"', 'pzas': 9000.0, 'costo': 920.0},
    {'cod': 'CLA-212', 'nombre': 'Clavo Rolado Espiral 2 1/2"', 'pzas': 6000.0, 'costo': 880.0},
    {'cod': 'CLA-234', 'nombre': 'Clavo Rolado Espiral 2 3/4"', 'pzas': 5000.0, 'costo': 860.0},
    {'cod': 'CLA-300', 'nombre': 'Clavo Rolado Anillado 3"', 'pzas': 4500.0, 'costo': 890.0},
    {'cod': 'PI-8-034', 'nombre': 'Pija Negra Madera #8 x 3/4"', 'pzas': 1000.0, 'costo': 180.0},
    {'cod': 'PI-8-100', 'nombre': 'Pija Negra Madera #8 x 1"', 'pzas': 1000.0, 'costo': 210.0},
    {'cod': 'PI-8-114', 'nombre': 'Pija Negra Madera #8 x 1 1/4"', 'pzas': 1000.0, 'costo': 245.0},
    {'cod': 'PI-8-112', 'nombre': 'Pija Negra Madera #8 x 1 1/2"', 'pzas': 1000.0, 'costo': 285.0},
    {'cod': 'PI-8-200', 'nombre': 'Pija Negra Madera #8 x 2"', 'pzas': 1000.0, 'costo': 360.0},
    {'cod': 'PI-8-212', 'nombre': 'Pija Negra Madera #8 x 2 1/2"', 'pzas': 500.0, 'costo': 240.0},
    {'cod': 'PI-8-300', 'nombre': 'Pija Negra Madera #8 x 3"', 'pzas': 500.0, 'costo': 290.0},
    {'cod': 'GRA-112', 'nombre': 'Grapa Industrial 1 1/2" Corona 7/16"', 'pzas': 10000.0, 'costo': 680.0},
    {'cod': 'GRA-134', 'nombre': 'Grapa Industrial 1 3/4" Corona 7/16"', 'pzas': 10000.0, 'costo': 740.0},
    {'cod': 'GRA-200', 'nombre': 'Grapa Industrial 2" Corona 7/16"', 'pzas': 10000.0, 'costo': 810.0},
    {'cod': 'GRA-200-1', 'nombre': 'Grapa Pesada 2" Corona 1" (Huacal)', 'pzas': 10000.0, 'costo': 950.0},
  ];

  static Future<void> abrirAsistenteAserradero(
    BuildContext context, {
    required VoidCallback onActualizado,
  }) async {
    final costoPtCtrl = TextEditingController(text: '15.00');
    String tipoCorte = 'TABLA';

    double anchoSel = 3.5;
    bool todosLosAnchos = false;
    Set<int> gruesosSel = {0, 1, 2, 3};
    Set<double> largosSel = {26.0, 32.0, 48.0, 72.0, 96.0};
    final Set<int> fijacionSel =
        Set<int>.from(List.generate(insumosFijacionStd.length, (i) => i));
    bool procesando = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateSheet) {
          final esTabla = tipoCorte == 'TABLA';
          final esBarrote = tipoCorte == 'BARROTE';
          final esPolin = tipoCorte == 'POLIN';
          final esFijacion = tipoCorte == 'FIJACION';

          final listaGruesos = esTabla
              ? gruesosTabla
              : (esBarrote ? gruesosBarrote : seccionesPolin);
          final listaAnchos = esTabla ? anchosTabla : anchosBarrote;
          final listaLargos =
              esTabla ? largosTabla : (esBarrote ? largosBarrote : largosPolin);

          final cPt = CalculosMadera.parsearFraccion(costoPtCtrl.text);
          final anchosAplicar =
              esPolin ? [0.0] : (todosLosAnchos ? listaAnchos : [anchoSel]);
          final totalCombinaciones = esFijacion
              ? fijacionSel.length
              : (gruesosSel.length * anchosAplicar.length * largosSel.length);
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
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Catálogo Estándar del Mercado',
                        style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1B5E20)),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'TABLA', label: Text('Tablas')),
                      ButtonSegment(value: 'BARROTE', label: Text('Barrotes')),
                      ButtonSegment(value: 'POLIN', label: Text('Polines')),
                      ButtonSegment(value: 'FIJACION', label: Text('Fijación')),
                    ],
                    selected: {tipoCorte},
                    onSelectionChanged: (sel) {
                      setStateSheet(() {
                        tipoCorte = sel.first;
                        anchoSel = 3.5;
                        if (tipoCorte == 'TABLA') {
                          gruesosSel = {0, 1, 2, 3};
                          largosSel = {26.0, 32.0, 48.0, 72.0, 96.0};
                        } else if (tipoCorte == 'BARROTE') {
                          gruesosSel = {0, 1, 2};
                          largosSel = {48.0, 52.0, 96.0};
                        } else if (tipoCorte == 'POLIN') {
                          gruesosSel = {0, 1, 2, 3};
                          largosSel = {48.0, 96.0};
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 10),
                  if (esFijacion) ...[
                    const Text(
                      'Selecciona los clavos, pijas #8 y grapas a cargar (puedes ajustar el precio por caja después en cada pieza):',
                      style: TextStyle(fontSize: 12, color: Colors.black87),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 250,
                      child: ListView.builder(
                        itemCount: insumosFijacionStd.length,
                        itemBuilder: (_, i) {
                          final item = insumosFijacionStd[i];
                          final activo = fijacionSel.contains(i);
                          final pzas = item['pzas'] as double;
                          final costoCaja = item['costo'] as double;
                          return CheckboxListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            value: activo,
                            title: Text(
                              '${item['cod']} - ${item['nombre']}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 12.5),
                            ),
                            subtitle: Text(
                              'Caja: ${pzas.toStringAsFixed(0)} pzas | Ref: \$${costoCaja.toStringAsFixed(0)} (\$${(costoCaja / pzas).toStringAsFixed(4)}/pz)',
                              style: const TextStyle(fontSize: 11),
                            ),
                            onChanged: (v) => setStateSheet(() {
                              if (v == true) {
                                fijacionSel.add(i);
                              } else {
                                fijacionSel.remove(i);
                              }
                            }),
                          );
                        },
                      ),
                    ),
                  ] else ...[
                    TextField(
                      controller: costoPtCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setStateSheet(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Precio de Compra por Pie Tablar (\$ c/IVA)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                        esPolin
                            ? 'Secciones de Polín (Grueso x Ancho):'
                            : 'Gruesos (pulgadas):',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12)),
                    Wrap(
                      spacing: 6,
                      children: List.generate(listaGruesos.length, (i) {
                        final g = listaGruesos[i];
                        final activo = gruesosSel.contains(i);
                        return FilterChip(
                          label: Text(g['label'].toString()),
                          selected: activo,
                          onSelected: (v) => setStateSheet(() {
                            if (v) {
                              gruesosSel.add(i);
                            } else if (gruesosSel.length > 1) {
                              gruesosSel.remove(i);
                            }
                          }),
                        );
                      }),
                    ),
                    if (!esPolin) ...[
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                              esTabla
                                  ? 'Ancho Tabla (2.5" a 4.0"):'
                                  : 'Ancho Barrote (3.0" a 4.0"):',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 12)),
                          Row(
                            children: [
                              const Text('Todos los anchos',
                                  style: TextStyle(fontSize: 11.5)),
                              Switch(
                                value: todosLosAnchos,
                                onChanged: (v) =>
                                    setStateSheet(() => todosLosAnchos = v),
                              ),
                            ],
                          ),
                        ],
                      ),
                      if (!todosLosAnchos)
                        Wrap(
                          spacing: 6,
                          children: listaAnchos.map((a) {
                            return ChoiceChip(
                              label: Text('${a.toStringAsFixed(1)}"'),
                              selected: anchoSel == a,
                              onSelected: (_) =>
                                  setStateSheet(() => anchoSel = a),
                            );
                          }).toList(),
                        ),
                    ],
                    const SizedBox(height: 8),
                    const Text('Largos de Aserradero (pulgadas):',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12)),
                    Wrap(
                      spacing: 6,
                      children: listaLargos.map((l) {
                        final activo = largosSel.contains(l);
                        return FilterChip(
                          label: Text('${l.toStringAsFixed(0)}"'),
                          selected: activo,
                          onSelected: (v) => setStateSheet(() {
                            if (v) {
                              largosSel.add(l);
                            } else if (largosSel.length > 1) {
                              largosSel.remove(l);
                            }
                          }),
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1B5E20),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      icon: const Icon(Icons.playlist_add_check),
                      label: Text(procesando
                          ? 'PROCESANDO...'
                          : (esFijacion
                              ? 'Cargar $totalCombinaciones Insumos de Fijación'
                              : 'Generar / Actualizar $totalCombinaciones ${esTabla ? 'Tablas' : (esBarrote ? 'Barrotes' : 'Polines')}')),
                      onPressed: procesando ||
                              (!esFijacion && cPt <= 0) ||
                              totalCombinaciones == 0
                          ? null
                          : () async {
                              setStateSheet(() => procesando = true);
                              final db = await DBHelper.database;

                              Future<String> siguienteCodigo(
                                  String prefijo) async {
                                final res = await db.rawQuery(
                                  "SELECT codigo FROM materia_prima WHERE UPPER(codigo) LIKE ?",
                                  ['$prefijo-%'],
                                );
                                int maxNum = 0;
                                for (final r in res) {
                                  final partes =
                                      txt(r, 'codigo').toUpperCase().split('-');
                                  if (partes.length == 2) {
                                    final n = int.tryParse(partes.last) ?? 0;
                                    if (n > maxNum) maxNum = n;
                                  }
                                }
                                return '$prefijo-${(maxNum + 1).toString().padLeft(4, '0')}';
                              }

                              if (esFijacion) {
                                for (final idx in fijacionSel) {
                                  final ins = insumosFijacionStd[idx];
                                  final nomIns = ins['nombre'].toString();
                                  final pzas = ins['pzas'] as double;
                                  final costoCaja = ins['costo'] as double;
                                  final codOrig = ins['cod'].toString();
                                  final pref = codOrig.startsWith('PI')
                                      ? 'PI'
                                      : (codOrig.startsWith('GRA')
                                          ? 'GRA'
                                          : 'CLA');

                                  final existe = await db.query(
                                    'materia_prima',
                                    where: 'UPPER(nombre) = ?',
                                    whereArgs: [nomIns.toUpperCase()],
                                  );
                                  if (existe.isEmpty) {
                                    final codAsc = await siguienteCodigo(pref);
                                    await db.insert('materia_prima', {
                                      'codigo': codAsc,
                                      'nombre': nomIns,
                                      'categoria': 'Insumo',
                                      'grueso_in': 0.0,
                                      'ancho_in': 0.0,
                                      'largo_in': 0.0,
                                      'pies_tablares_unidad': pzas,
                                      'costo_pie_tablar': costoCaja,
                                      'costo_unitario': costoCaja / pzas,
                                      'stock': 0.0,
                                      'unidad': 'Pieza',
                                    });
                                  }
                                }
                              } else {
                                final prefijo = esTabla
                                    ? 'TA'
                                    : (esBarrote ? 'BALI' : 'PO');
                                final tituloPieza = esTabla
                                    ? 'Tabla Pino'
                                    : (esBarrote
                                        ? 'Barrote Pino'
                                        : 'Polín Pino');

                                for (final idxG in gruesosSel) {
                                  final gMap = listaGruesos[idxG];

                                  for (final aItem in anchosAplicar) {
                                    final double gVal = esPolin
                                        ? (gMap['g'] as double)
                                        : (gMap['val'] as double);
                                    final double aVal = esPolin
                                        ? (gMap['a'] as double)
                                        : aItem;

                                    for (final lVal in largosSel) {
                                      final lCod = lVal.toStringAsFixed(0);
                                      final pt =
                                          CalculosMadera.calcularPiesTablares(
                                        gruesoIn: gVal,
                                        anchoIn: aVal,
                                        largoIn: lVal,
                                      );
                                      final cUnit = pt * cPt;
                                      final nombre = esPolin
                                          ? '$tituloPieza ${gMap['label']} x $lCod"'
                                          : '$tituloPieza ${gMap['label']} x ${aVal.toStringAsFixed(1)}" x $lCod"';

                                      final existe = await db.query(
                                        'materia_prima',
                                        where: 'UPPER(nombre) = ?',
                                        whereArgs: [nombre.toUpperCase()],
                                      );

                                      if (existe.isNotEmpty) {
                                        await db.update(
                                          'materia_prima',
                                          {
                                            'pies_tablares_unidad': pt,
                                            'costo_pie_tablar': cPt,
                                            'costo_unitario': cUnit,
                                          },
                                          where: 'id = ?',
                                          whereArgs: [existe.first['id']],
                                        );
                                      } else {
                                        final codAsc =
                                            await siguienteCodigo(prefijo);
                                        await db.insert('materia_prima', {
                                          'codigo': codAsc,
                                          'nombre': nombre,
                                          'categoria': 'Madera',
                                          'grueso_in': gVal,
                                          'ancho_in': aVal,
                                          'largo_in': lVal,
                                          'pies_tablares_unidad': pt,
                                          'costo_pie_tablar': cPt,
                                          'costo_unitario': cUnit,
                                          'stock': 0.0,
                                          'unidad': 'Pieza',
                                        });
                                      }
                                    }
                                  }
                                }
                              }

                              await NubeSync.sincronizarAhora();
                              if (ctx.mounted) Navigator.pop(ctx);
                              onActualizado();
                            },
                    ),
                  ),
                  if (!esFijacion) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.price_change),
                        label: Text(
                            'Aplicar \$${cPt.toStringAsFixed(2)}/PT a TODAS las maderas'),
                        onPressed: procesando || cPt <= 0
                            ? null
                            : () async {
                                setStateSheet(() => procesando = true);
                                final db = await DBHelper.database;
                                final maderas = await db.query(
                                  'materia_prima',
                                  where: "categoria = 'Madera'",
                                );
                                for (final m in maderas) {
                                  final pt = numVal(m, 'pies_tablares_unidad');
                                  await db.update(
                                    'materia_prima',
                                    {
                                      'costo_pie_tablar': cPt,
                                      'costo_unitario': pt * cPt,
                                    },
                                    where: 'id = ?',
                                    whereArgs: [m['id']],
                                  );
}
await NubeSync.sincronizarAhora();
if (ctx.mounted) Navigator.pop(ctx);
onActualizado();
},
),
),
],
],
),
),
);
},
),
);
}
}
