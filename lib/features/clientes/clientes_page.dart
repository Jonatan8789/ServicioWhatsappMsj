import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'cliente_model.dart';
import '../cuentas_corrientes/cuenta_corriente_page.dart';
import '../../theme/oqua_colors.dart';
import '../../theme/oqua_widgets.dart';

/// Padrón de Clientes no-socios — alguien que alquila cancha de pádel o
/// compra en el buffet sin ser miembro del club. Permite buscar por
/// nombre/DNI/teléfono y dar de alta/editar, para poder vincularlos en vez
/// de tipear un nombre suelto cada vez (ver canchas_page.dart y
/// pos_caja_page.dart).
class ClientesPage extends StatefulWidget {
  const ClientesPage({super.key});

  @override
  State<ClientesPage> createState() => _ClientesPageState();
}

class _ClientesPageState extends State<ClientesPage> {
  final _firestore = FirebaseFirestore.instance;
  String _busqueda = '';

  void _mostrarFormulario({ClienteModel? existente}) {
    final nombreCtrl = TextEditingController(text: existente?.nombre ?? '');
    final dniCtrl = TextEditingController(text: existente?.dni ?? '');
    final telefonoCtrl = TextEditingController(text: existente?.telefono ?? '');
    final emailCtrl = TextEditingController(text: existente?.email ?? '');
    final notasCtrl = TextEditingController(text: existente?.notas ?? '');

    showDialog(
      context: context,
      builder: (ctx) => OquaDialog(
        title: Text(existente == null ? 'Nuevo Cliente' : 'Editar Cliente'),
        content: SizedBox(
          width: 380,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nombreCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nombre y Apellido',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: dniCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'DNI',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: telefonoCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Teléfono',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email (opcional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: notasCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Notas (opcional)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () async {
              final nombre = nombreCtrl.text.trim();
              if (nombre.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    backgroundColor: Colors.red,
                    content: Text('❌ Ingresá al menos el nombre.'),
                  ),
                );
                return;
              }
              final cliente = ClienteModel(
                id: existente?.id ?? '',
                nombre: nombre,
                dni: dniCtrl.text.trim(),
                telefono: telefonoCtrl.text.trim(),
                email: emailCtrl.text.trim().isEmpty
                    ? null
                    : emailCtrl.text.trim(),
                notas: notasCtrl.text.trim().isEmpty
                    ? null
                    : notasCtrl.text.trim(),
                fechaAlta: existente?.fechaAlta,
              );
              final ref = existente != null
                  ? _firestore.collection('clientes').doc(existente.id)
                  : _firestore.collection('clientes').doc();
              // merge:true — toFirestore() no incluye 'saldoCuentaCorriente'
              // a propósito (ver cliente_model.dart); sin merge, editar un
              // cliente desde este formulario pisaría el saldo real a 0.
              await ref.set(cliente.toFirestore(), SetOptions(merge: true));
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OquaColors.background,
      appBar: AppBar(title: const Text('Clientes (No Socios)')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _mostrarFormulario(),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Nuevo Cliente'),
        backgroundColor: OquaColors.aqua,
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Padrón de clientes que alquilan cancha o compran en el club sin ser socios.',
              style: TextStyle(color: OquaColors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 16),
            TextField(
              decoration: InputDecoration(
                hintText: 'Buscar por nombre, DNI o teléfono...',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: OquaColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: OquaColors.surfaceBorder),
                ),
              ),
              onChanged: (v) =>
                  setState(() => _busqueda = v.toLowerCase().trim()),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: _firestore.collection('clientes').snapshots(),
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  var clientes = snapshot.data!.docs
                      .map((d) => ClienteModel.fromFirestore(d))
                      .toList();
                  if (_busqueda.isNotEmpty) {
                    clientes = clientes
                        .where(
                          (c) =>
                              c.nombre.toLowerCase().contains(_busqueda) ||
                              c.dni.toLowerCase().contains(_busqueda) ||
                              c.telefono.toLowerCase().contains(_busqueda),
                        )
                        .toList();
                  }
                  clientes.sort(
                    (a, b) => a.nombre.toLowerCase().compareTo(
                      b.nombre.toLowerCase(),
                    ),
                  );

                  if (clientes.isEmpty) {
                    return const Center(
                      child: Text(
                        'No hay clientes que coincidan con la búsqueda.',
                      ),
                    );
                  }
                  return ListView.separated(
                    itemCount: clientes.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (context, i) {
                      final c = clientes[i];
                      return ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: OquaColors.infoSoft,
                          child: Icon(
                            Icons.person_outline_rounded,
                            color: OquaColors.info,
                          ),
                        ),
                        title: Text(
                          c.nombre,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          'DNI: ${c.dni.isEmpty ? '-' : c.dni} · Tel: ${c.telefono.isEmpty ? '-' : c.telefono}'
                          '${c.saldoCuentaCorriente != 0 ? ' · Cta. Cte: \$${c.saldoCuentaCorriente.toStringAsFixed(0)}' : ''}',
                        ),
                        onTap: () => _mostrarFormulario(existente: c),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(
                                Icons.account_balance_wallet_outlined,
                                color: OquaColors.aqua,
                              ),
                              tooltip: 'Cuenta Corriente',
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => CuentaCorrienteSocioPage(
                                    socioId: c.id,
                                    nombreSocio: c.nombre,
                                    coleccion: 'clientes',
                                  ),
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.delete,
                                color: OquaColors.danger,
                              ),
                              onPressed: () => _firestore
                                  .collection('clientes')
                                  .doc(c.id)
                                  .delete(),
                            ),
                          ],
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
    );
  }
}
