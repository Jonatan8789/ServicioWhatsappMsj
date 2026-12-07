import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../socios/promocion_ingreso_model.dart';
import '../../theme/oqua_colors.dart';
import '../../theme/oqua_widgets.dart';

/// Catálogo de promociones de ingreso (ej. "25% + matrícula bonificada
/// para socios nuevos") que después se asignan puntualmente a un socio al
/// darlo de alta (ver alta_socio_page.dart). El descuento resultante
/// compite con el escolar/familiar por "el mayor de los tres" — ver
/// FamiliaService.calcularDescuentoCuota.
class PromocionesIngresoPage extends StatefulWidget {
  const PromocionesIngresoPage({super.key});

  @override
  State<PromocionesIngresoPage> createState() => _PromocionesIngresoPageState();
}

class _PromocionesIngresoPageState extends State<PromocionesIngresoPage> {
  final _firestore = FirebaseFirestore.instance;

  void _mostrarFormulario({PromocionIngresoModel? existente}) {
    final nombreCtrl = TextEditingController(text: existente?.nombre ?? '');
    final descuentoCtrl = TextEditingController(
      text: existente != null ? existente.descuentoPorcentaje.toStringAsFixed(0) : '',
    );
    bool sinVencimiento = existente?.duracionMeses == null;
    final duracionCtrl = TextEditingController(
      text: existente?.duracionMeses?.toString() ?? '3',
    );
    bool matriculaBonificada = existente?.matriculaBonificada ?? false;
    bool activa = existente?.activa ?? true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => OquaDialog(
          title: Text(existente == null ? 'Nueva Promoción de Ingreso' : 'Editar Promoción'),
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
                      labelText: 'Nombre de la promoción',
                      hintText: 'Ej: Promo Socio Nuevo 2026',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: descuentoCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '% Descuento en la cuota',
                      border: OutlineInputBorder(),
                      suffixText: '%',
                    ),
                  ),
                  const SizedBox(height: 16),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Sin vencimiento'),
                    subtitle: const Text('Se mantiene hasta que un admin lo quite a mano'),
                    value: sinVencimiento,
                    onChanged: (val) => setModalState(() => sinVencimiento = val),
                  ),
                  if (!sinVencimiento)
                    TextField(
                      controller: duracionCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Duración (meses desde el alta del socio)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Matrícula bonificada'),
                    subtitle: const Text('Al asignar la promo, la matrícula queda saldada sin cobrarla'),
                    value: matriculaBonificada,
                    onChanged: (val) => setModalState(() => matriculaBonificada = val),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Activa'),
                    subtitle: const Text('Disponible para asignar a nuevos socios en Alta'),
                    value: activa,
                    onChanged: (val) => setModalState(() => activa = val),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            ElevatedButton(
              onPressed: () async {
                final nombre = nombreCtrl.text.trim();
                final descuento = double.tryParse(descuentoCtrl.text.trim()) ?? 0.0;
                final duracion = sinVencimiento ? null : int.tryParse(duracionCtrl.text.trim());
                if (nombre.isEmpty || descuento <= 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      backgroundColor: Colors.red,
                      content: Text('❌ Completá un nombre y un % de descuento mayor a 0.'),
                    ),
                  );
                  return;
                }
                final promo = PromocionIngresoModel(
                  id: existente?.id ?? '',
                  nombre: nombre,
                  descuentoPorcentaje: descuento,
                  duracionMeses: duracion,
                  matriculaBonificada: matriculaBonificada,
                  activa: activa,
                );
                final ref = existente != null
                    ? _firestore.collection('promociones_ingreso').doc(existente.id)
                    : _firestore.collection('promociones_ingreso').doc();
                await ref.set(promo.toFirestore());
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OquaColors.background,
      appBar: AppBar(title: const Text('Promociones de Ingreso')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _mostrarFormulario(),
        icon: const Icon(Icons.add),
        label: const Text('Nueva Promoción'),
        backgroundColor: OquaColors.aqua,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _firestore.collection('promociones_ingreso').snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final promos = snapshot.data!.docs
              .map((d) => PromocionIngresoModel.fromFirestore(d))
              .toList();
          if (promos.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'No hay promociones de ingreso configuradas todavía.\n'
                  'Creá una para poder asignarla al dar de alta un socio nuevo.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: OquaColors.textSecondary),
                ),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: promos.length,
            separatorBuilder: (_, __) => const Divider(),
            itemBuilder: (context, i) {
              final p = promos[i];
              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: p.activa ? OquaColors.successSoft : OquaColors.surfaceMuted,
                  child: Icon(
                    Icons.celebration_rounded,
                    color: p.activa ? OquaColors.success : OquaColors.textSecondary,
                  ),
                ),
                title: Text(p.nombre, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(
                  '${p.descuentoPorcentaje.toStringAsFixed(0)}% de descuento · '
                  '${p.duracionMeses != null ? "${p.duracionMeses} meses desde el alta" : "sin vencimiento"}'
                  '${p.matriculaBonificada ? " · Matrícula bonificada" : ""}'
                  '${!p.activa ? " · INACTIVA" : ""}',
                ),
                onTap: () => _mostrarFormulario(existente: p),
                trailing: IconButton(
                  icon: const Icon(Icons.delete, color: OquaColors.danger),
                  onPressed: () => _firestore.collection('promociones_ingreso').doc(p.id).delete(),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
