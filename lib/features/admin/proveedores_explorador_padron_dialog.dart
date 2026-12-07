import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'proveedores_abm_dialog.dart';
import '../../theme/oqua_colors.dart';
import '../../theme/oqua_widgets.dart';

class ProveedoresExploradorPadronDialog extends StatefulWidget {
  const ProveedoresExploradorPadronDialog({super.key});

  @override
  State<ProveedoresExploradorPadronDialog> createState() =>
      _ProveedoresExploradorPadronDialogState();
}

class _ProveedoresExploradorPadronDialogState
    extends State<ProveedoresExploradorPadronDialog> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  String _busqueda = '';
  String _filtroCondicionIVA = 'TODOS';
  String _filtroEstado = 'TODOS'; // TODOS, ACTIVO, INACTIVO
  String _filtroProvincia = 'TODAS';

  final List<String> _provinciasArg = [
    'TODAS',
    'Buenos Aires',
    'CABA',
    'Catamarca',
    'Chaco',
    'Chubut',
    'Córdoba',
    'Corrientes',
    'Entre Ríos',
    'Formosa',
    'Jujuy',
    'La Pampa',
    'La Rioja',
    'Mendoza',
    'Misiones',
    'Neuquén',
    'Río Negro',
    'Salta',
    'San Juan',
    'San Luis',
    'Santa Cruz',
    'Santa Fe',
    'Santiago del Estero',
    'Tierra del Fuego',
    'Tucumán',
  ];

  @override
  Widget build(BuildContext context) {
    return OquaDialog(
      maxWidth: 1400,
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Row(
            children: [
              Icon(Icons.badge_rounded, color: OquaColors.aqua),
              SizedBox(width: 10),
              Text(
                'Padrón Central de Proveedores & Prestadores',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          OquaButton(
            label: 'Nuevo Proveedor',
            icon: Icons.person_add_rounded,
            expand: false,
            onPressed: () {
              showDialog(
                context: context,
                builder: (context) => const ProveedoresAbmDialog(),
              );
            },
          ),
        ],
      ),
      content: SizedBox(
        width:
            MediaQuery.of(context).size.width * 0.85, // Se adapta dinámicamente
        height: 600,
        child: Column(
          children: [
            // 🔍 BARRA DE FILTROS DEL PADRÓN
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: OquaColors.surfaceMuted,
                borderRadius: BorderRadius.circular(OquaRadius.sm),
              ),
              // 📱 Antes era un Row fijo de 4 Expanded — Wrap deja que cada
              // filtro baje de renglón cuando el diálogo se angosta.
              child: Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  SizedBox(
                    width: 260,
                    child: TextField(
                      decoration: const InputDecoration(
                        labelText: 'Buscar por Razón Social, CUIT o Fantasía',
                        prefixIcon: Icon(Icons.search),
                        isDense: true,
                        border: OutlineInputBorder(),
                        filled: true,
                        fillColor: Colors.white,
                      ),
                      onChanged: (v) =>
                          setState(() => _busqueda = v.trim().toLowerCase()),
                    ),
                  ),
                  SizedBox(
                    width: 200,
                    child: DropdownButtonFormField<String>(
                      value: _filtroCondicionIVA,
                      decoration: const InputDecoration(
                        labelText: 'Condición IVA',
                        isDense: true,
                        border: OutlineInputBorder(),
                        filled: true,
                        fillColor: Colors.white,
                      ),
                      items:
                          [
                                'TODOS',
                                'Responsable Inscripto',
                                'Monotributo',
                                'Exento',
                              ]
                              .map(
                                (e) =>
                                    DropdownMenuItem(value: e, child: Text(e)),
                              )
                              .toList(),
                      onChanged: (v) =>
                          setState(() => _filtroCondicionIVA = v!),
                    ),
                  ),
                  SizedBox(
                    width: 160,
                    child: DropdownButtonFormField<String>(
                      value: _filtroEstado,
                      decoration: const InputDecoration(
                        labelText: 'Estado',
                        isDense: true,
                        border: OutlineInputBorder(),
                        filled: true,
                        fillColor: Colors.white,
                      ),
                      items: ['TODOS', 'ACTIVO', 'INACTIVO']
                          .map(
                            (e) => DropdownMenuItem(value: e, child: Text(e)),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => _filtroEstado = v!),
                    ),
                  ),
                  SizedBox(
                    width: 200,
                    child: DropdownButtonFormField<String>(
                      value: _filtroProvincia,
                      decoration: const InputDecoration(
                        labelText: 'Provincia',
                        isDense: true,
                        border: OutlineInputBorder(),
                        filled: true,
                        fillColor: Colors.white,
                      ),
                      items: _provinciasArg
                          .map(
                            (p) => DropdownMenuItem(value: p, child: Text(p)),
                          )
                          .toList(),
                      onChanged: (v) => setState(() => _filtroProvincia = v!),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 📋 GRILLA CON SCROLL HORIZONTAL Y VERTICAL
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: _firestore
                    .collection('proveedores')
                    .orderBy('razonSocial')
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(child: Text('Error: ${snapshot.error}'));
                  }
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final docs = snapshot.data!.docs;

                  final filtrados = docs.where((doc) {
                    final d = doc.data() as Map<String, dynamic>;
                    final String rs = (d['razonSocial'] ?? '')
                        .toString()
                        .toLowerCase();
                    final String cuit = (d['cuit'] ?? '')
                        .toString()
                        .toLowerCase();
                    final String fan = (d['nombreFantasia'] ?? '')
                        .toString()
                        .toLowerCase();
                    final String condIVA = d['condicionIVA'] ?? '';
                    final String prov = d['provincia'] ?? '';
                    final bool activo = d['activo'] ?? true;
                    final String estadoStr = activo ? 'ACTIVO' : 'INACTIVO';

                    bool matchBusqueda =
                        _busqueda.isEmpty ||
                        rs.contains(_busqueda) ||
                        cuit.contains(_busqueda) ||
                        fan.contains(_busqueda);
                    bool matchIVA =
                        _filtroCondicionIVA == 'TODOS' ||
                        condIVA == _filtroCondicionIVA;
                    bool matchProv =
                        _filtroProvincia == 'TODAS' || prov == _filtroProvincia;
                    bool matchEstado =
                        _filtroEstado == 'TODOS' || estadoStr == _filtroEstado;

                    return matchBusqueda &&
                        matchIVA &&
                        matchProv &&
                        matchEstado;
                  }).toList();

                  if (filtrados.isEmpty) {
                    return const Center(
                      child: Text(
                        'No hay proveedores registrados que coincidan con la búsqueda.',
                      ),
                    );
                  }

                  return LayoutBuilder(
                    builder: (context, constraints) {
                      // 📱 Debajo de este ancho la tabla de 9 columnas sólo
                      // se veía vía scroll horizontal: se reemplaza por una
                      // lista de tarjetas con las mismas acciones.
                      if (constraints.maxWidth < 700) {
                        return _buildListaTarjetas(filtrados);
                      }
                      return Scrollbar(
                    thumbVisibility: true,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.vertical,
                      child: Scrollbar(
                        thumbVisibility: true,
                        notificationPredicate: (notif) => notif.depth == 1,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: DataTable(
                            headingRowColor: WidgetStateProperty.all(
                              OquaColors.petrol,
                            ),
                            headingTextStyle: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                            columns: const [
                              DataColumn(label: Text('Estado')),
                              DataColumn(
                                label: Text('Razón Social / Fantasía'),
                              ),
                              DataColumn(label: Text('CUIT')),
                              DataColumn(label: Text('Cond. IVA / IIBB')),
                              DataColumn(label: Text('Provincia / Loc.')),
                              DataColumn(label: Text('Días Crédito')),
                              DataColumn(label: Text('CBU / Alias')),
                              DataColumn(label: Text('Contacto')),
                              DataColumn(label: Text('Acciones')),
                            ],
                            rows: filtrados.map((doc) {
                              final data = doc.data() as Map<String, dynamic>;
                              final String id = doc.id;
                              final bool esActivo = data['activo'] ?? true;

                              return DataRow(
                                color: WidgetStateProperty.resolveWith<Color?>((
                                  Set<WidgetState> states,
                                ) {
                                  return esActivo ? null : OquaColors.dangerSoft;
                                }),
                                cells: [
                                  // Badge de Estado + Toggle Inactivar
                                  DataCell(
                                    Tooltip(
                                      message: esActivo
                                          ? 'Proveedor Activo'
                                          : 'Proveedor Inactivo (Deshabilitado)',
                                      child: Chip(
                                        label: Text(
                                          esActivo ? 'ACTIVO' : 'INACTIVO',
                                          style: TextStyle(
                                            color: esActivo
                                                ? OquaColors.success
                                                : OquaColors.danger,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 10,
                                          ),
                                        ),
                                        backgroundColor: esActivo
                                            ? OquaColors.successSoft
                                            : OquaColors.dangerSoft,
                                        visualDensity: VisualDensity.compact,
                                      ),
                                    ),
                                  ),
                                  DataCell(
                                    Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          data['razonSocial'] ?? '-',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        if (data['nombreFantasia'] != null &&
                                            data['nombreFantasia']
                                                .toString()
                                                .isNotEmpty)
                                          Text(
                                            data['nombreFantasia'],
                                            style: const TextStyle(
                                              fontSize: 11,
                                              color: OquaColors.textSecondary,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  DataCell(Text(data['cuit'] ?? '-')),
                                  DataCell(
                                    Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          data['condicionIVA'] ?? '-',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                        Text(
                                          data['jurisdiccionIIBB'] ?? '-',
                                          style: const TextStyle(
                                            fontSize: 10,
                                            color: OquaColors.aqua,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  DataCell(
                                    Text(
                                      '${data['provincia'] ?? ''} - ${data['localidad'] ?? ''}',
                                    ),
                                  ),
                                  DataCell(
                                    Center(
                                      child: Text(
                                        '${data['diasVencimientoFactura'] ?? 30}d',
                                      ),
                                    ),
                                  ),
                                  DataCell(
                                    Text(data['alias'] ?? data['cbu'] ?? '-'),
                                  ),
                                  DataCell(
                                    Text(
                                      data['telefono'] ?? data['email'] ?? '-',
                                    ),
                                  ),
                                  DataCell(
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        // ✏️ Botón Editar
                                        IconButton(
                                          icon: const Icon(
                                            Icons.edit_rounded,
                                            color: OquaColors.textSecondary,
                                          ),
                                          tooltip: 'Editar Proveedor',
                                          onPressed: () {
                                            showDialog(
                                              context: context,
                                              builder: (context) =>
                                                  ProveedoresAbmDialog(
                                                    proveedorExistente: data,
                                                    proveedorId: id,
                                                  ),
                                            );
                                          },
                                        ),
                                        // 🚫 / ✅ Botón Inactivar / Activar
                                        IconButton(
                                          icon: Icon(
                                            esActivo
                                                ? Icons.block_rounded
                                                : Icons.check_circle_rounded,
                                            color: esActivo
                                                ? OquaColors.warning
                                                : OquaColors.success,
                                          ),
                                          tooltip: esActivo
                                              ? 'Inactivar Proveedor'
                                              : 'Reactivar Proveedor',
                                          onPressed: () =>
                                              _toggleEstadoProveedor(
                                                id,
                                                esActivo,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                    ),
                  );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cerrar'),
        ),
      ],
    );
  }

  // 📱 Vista de tarjetas para pantallas angostas — reemplaza la tabla de 9
  // columnas que sólo se veía vía scroll horizontal, con las mismas
  // acciones (editar / activar-inactivar) que la fila de la tabla.
  Widget _buildListaTarjetas(List<QueryDocumentSnapshot> filtrados) {
    return ListView.separated(
      itemCount: filtrados.length,
      separatorBuilder: (_, __) => const Divider(height: 20),
      itemBuilder: (context, i) {
        final doc = filtrados[i];
        final data = doc.data() as Map<String, dynamic>;
        final String id = doc.id;
        final bool esActivo = data['activo'] ?? true;

        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: esActivo ? null : OquaColors.dangerSoft,
            borderRadius: BorderRadius.circular(OquaRadius.sm),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Chip(
                    label: Text(
                      esActivo ? 'ACTIVO' : 'INACTIVO',
                      style: TextStyle(
                        color: esActivo
                            ? OquaColors.success
                            : OquaColors.danger,
                        fontWeight: FontWeight.bold,
                        fontSize: 10,
                      ),
                    ),
                    backgroundColor: esActivo
                        ? OquaColors.successSoft
                        : OquaColors.dangerSoft,
                    visualDensity: VisualDensity.compact,
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.edit_rounded, color: OquaColors.textSecondary),
                    tooltip: 'Editar Proveedor',
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (context) => ProveedoresAbmDialog(
                          proveedorExistente: data,
                          proveedorId: id,
                        ),
                      );
                    },
                  ),
                  IconButton(
                    icon: Icon(
                      esActivo ? Icons.block_rounded : Icons.check_circle_rounded,
                      color: esActivo ? OquaColors.warning : OquaColors.success,
                    ),
                    tooltip: esActivo
                        ? 'Inactivar Proveedor'
                        : 'Reactivar Proveedor',
                    onPressed: () => _toggleEstadoProveedor(id, esActivo),
                  ),
                ],
              ),
              Text(
                data['razonSocial'] ?? '-',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              if ((data['nombreFantasia'] ?? '').toString().isNotEmpty)
                Text(
                  data['nombreFantasia'],
                  style: const TextStyle(fontSize: 12, color: OquaColors.textSecondary),
                ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text('CUIT: ${data['cuit'] ?? '-'}', style: const TextStyle(fontSize: 12)),
                  Text(
                    '${data['condicionIVA'] ?? '-'} • ${data['jurisdiccionIIBB'] ?? '-'}',
                    style: const TextStyle(fontSize: 12, color: OquaColors.aqua),
                  ),
                  Text(
                    '${data['provincia'] ?? ''} - ${data['localidad'] ?? ''}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  Text(
                    '${data['diasVencimientoFactura'] ?? 30}d crédito',
                    style: const TextStyle(fontSize: 12),
                  ),
                  Text(
                    data['telefono'] ?? data['email'] ?? '-',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  // 🔄 Cambiar Estado (Activo / Inactivo) en Firestore
  Future<void> _toggleEstadoProveedor(String id, bool estadoActual) async {
    final bool nuevoEstado = !estadoActual;

    await _firestore.collection('proveedores').doc(id).update({
      'activo': nuevoEstado,
      'actualizadoEl': FieldValue.serverTimestamp(),
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            nuevoEstado
                ? 'Proveedor reactivado con éxito.'
                : 'Proveedor marcado como inactivo.',
          ),
          backgroundColor: nuevoEstado ? Colors.green : Colors.orange,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }
}
