import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../theme/oqua_colors.dart';
import '../../theme/oqua_widgets.dart';

class ConfiguracionPage extends StatefulWidget {
  const ConfiguracionPage({super.key});

  @override
  State<ConfiguracionPage> createState() => _ConfiguracionPageState();
}

class _ConfiguracionPageState extends State<ConfiguracionPage> {
  final TextEditingController _itemController = TextEditingController();

  // Controladores exclusivos para el ABM de Horarios
  final TextEditingController _idHorarioController = TextEditingController();
  final TextEditingController _inicioHorarioController =
      TextEditingController();
  final TextEditingController _finHorarioController = TextEditingController();

  // Controladores exclusivos para el ABM de Actividades de Staff
  final TextEditingController _nombreActividadController =
      TextEditingController();
  final TextEditingController _comisionActividadController =
      TextEditingController();

  @override
  void dispose() {
    _itemController.dispose();
    _idHorarioController.dispose();
    _inicioHorarioController.dispose();
    _finHorarioController.dispose();
    _nombreActividadController.dispose();
    _comisionActividadController.dispose();
    super.dispose();
  }

  // --- MÉTODOS PARA DEPORTES Y FRECUENCIAS ---
  Future<void> _agregarItemLista(String documento, String valor) async {
    if (valor.isEmpty) return;
    try {
      final docRef = FirebaseFirestore.instance
          .collection('configuracion')
          .doc(documento);

      await docRef.set({
        'lista': FieldValue.arrayUnion([valor]),
      }, SetOptions(merge: true));

      _itemController.clear();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al guardar: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _borrarItemLista(String documento, String valor) async {
    try {
      final docRef = FirebaseFirestore.instance
          .collection('configuracion')
          .doc(documento);

      await docRef.set({
        'lista': FieldValue.arrayRemove([valor]),
      }, SetOptions(merge: true));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al borrar: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _modificarItemLista(
    String documento,
    String valorViejo,
    String valorNuevo,
  ) async {
    if (valorNuevo.isEmpty || valorViejo == valorNuevo) return;
    try {
      final docRef = FirebaseFirestore.instance
          .collection('configuracion')
          .doc(documento);

      // Modificación secuencial segura sin Batch para JS Web
      await docRef.set({
        'lista': FieldValue.arrayRemove([valorViejo]),
      }, SetOptions(merge: true));

      await docRef.set({
        'lista': FieldValue.arrayUnion([valorNuevo]),
      }, SetOptions(merge: true));

      _itemController.clear();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al modificar: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // --- MÉTODOS PARA BLOQUES HORARIOS (MAPAS) ---
  Future<void> _agregarBloqueHorario() async {
    final id = _idHorarioController.text.trim();
    final inicio = _inicioHorarioController.text.trim();
    final fin = _finHorarioController.text.trim();

    if (id.isEmpty || inicio.isEmpty || fin.isEmpty) return;

    try {
      final docRef = FirebaseFirestore.instance
          .collection('configuracion')
          .doc('horarios');

      Map<String, dynamic> nuevoBloque = {
        'id': id,
        'horaInicio': inicio,
        'horaFin': fin,
        'nombre': '',
      };

      await docRef.set({
        'bloques': FieldValue.arrayUnion([nuevoBloque]),
      }, SetOptions(merge: true));

      _idHorarioController.clear();
      _inicioHorarioController.clear();
      _finHorarioController.clear();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al crear bloque: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _modificarBloqueHorario(Map<String, dynamic> bloqueViejo) async {
    final id = _idHorarioController.text.trim();
    final inicio = _inicioHorarioController.text.trim();
    final fin = _finHorarioController.text.trim();

    if (inicio.isEmpty || fin.isEmpty) return;

    try {
      final docRef = FirebaseFirestore.instance
          .collection('configuracion')
          .doc('horarios');

      Map<String, dynamic> bloqueModificado = {
        'id': id,
        'horaInicio': inicio,
        'horaFin': fin,
        'nombre': bloqueViejo['nombre'] ?? '',
      };

      await docRef.set({
        'bloques': FieldValue.arrayRemove([bloqueViejo]),
      }, SetOptions(merge: true));

      await docRef.set({
        'bloques': FieldValue.arrayUnion([bloqueModificado]),
      }, SetOptions(merge: true));

      _idHorarioController.clear();
      _inicioHorarioController.clear();
      _finHorarioController.clear();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al modificar bloque: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _borrarBloqueHorario(Map<String, dynamic> bloque) async {
    try {
      final docRef = FirebaseFirestore.instance
          .collection('configuracion')
          .doc('horarios');

      await docRef.set({
        'bloques': FieldValue.arrayRemove([bloque]),
      }, SetOptions(merge: true));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al borrar bloque: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // --- MÉTODOS PARA ACTIVIDADES DE STAFF (MAPAS, con % de comisión) ---
  // 🎯 "Staff Club": una sola lista de actividades (deportes + roles como
  // Guardavidas/Maestranza/Administración/Coordinación), cada una con su
  // propio % de honorarios sobre la tarifa de esa actividad. Reemplaza al
  // viejo uso directo de 'configuracion/deportes' como fuente de
  // "especialidad" del profesor/staff.
  Future<void> _agregarActividadStaff() async {
    final nombre = _nombreActividadController.text.trim();
    final comision = double.tryParse(_comisionActividadController.text.trim());
    if (nombre.isEmpty || comision == null) return;

    try {
      final docRef = FirebaseFirestore.instance
          .collection('configuracion')
          .doc('actividades_staff');

      await docRef.set({
        'actividades': FieldValue.arrayUnion([
          {'id': nombre, 'nombre': nombre, 'porcentajeComision': comision},
        ]),
      }, SetOptions(merge: true));

      _nombreActividadController.clear();
      _comisionActividadController.clear();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al guardar: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _modificarActividadStaff(
    Map<String, dynamic> actividadVieja,
  ) async {
    final nombre = _nombreActividadController.text.trim();
    final comision = double.tryParse(_comisionActividadController.text.trim());
    if (nombre.isEmpty || comision == null) return;

    try {
      final docRef = FirebaseFirestore.instance
          .collection('configuracion')
          .doc('actividades_staff');

      await docRef.set({
        'actividades': FieldValue.arrayRemove([actividadVieja]),
      }, SetOptions(merge: true));

      await docRef.set({
        'actividades': FieldValue.arrayUnion([
          {
            'id': actividadVieja['id'] ?? nombre,
            'nombre': nombre,
            'porcentajeComision': comision,
          },
        ]),
      }, SetOptions(merge: true));

      _nombreActividadController.clear();
      _comisionActividadController.clear();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al modificar: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _borrarActividadStaff(Map<String, dynamic> actividad) async {
    try {
      final docRef = FirebaseFirestore.instance
          .collection('configuracion')
          .doc('actividades_staff');

      await docRef.set({
        'actividades': FieldValue.arrayRemove([actividad]),
      }, SetOptions(merge: true));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al borrar: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // Precarga sugerida (deportes existentes + los 4 roles nuevos) para no
  // tener que cargar todo a mano la primera vez — es un alta real en
  // Firestore (no sólo en la UI), pero el admin la dispara a mano y puede
  // seguir editando cada % después.
  Future<void> _cargarActividadesSugeridas() async {
    try {
      final deportesSnap = await FirebaseFirestore.instance
          .collection('configuracion')
          .doc('deportes')
          .get();
      final deportes = List<String>.from(
        (deportesSnap.data()?['lista'] ?? []) as List,
      );

      final sugeridas = <Map<String, dynamic>>[
        for (final d in deportes)
          {'id': d, 'nombre': d, 'porcentajeComision': 100.0},
        {'id': 'Guardavidas', 'nombre': 'Guardavidas', 'porcentajeComision': 50.0},
        {'id': 'Maestranza', 'nombre': 'Maestranza', 'porcentajeComision': 100.0},
        {
          'id': 'Administración',
          'nombre': 'Administración',
          'porcentajeComision': 100.0,
        },
        {
          'id': 'Coordinación',
          'nombre': 'Coordinación',
          'porcentajeComision': 100.0,
        },
      ];

      await FirebaseFirestore.instance
          .collection('configuracion')
          .doc('actividades_staff')
          .set({
            'actividades': FieldValue.arrayUnion(sugeridas),
          }, SetOptions(merge: true));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al cargar sugeridas: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // --- FORMULARIOS MODALES (DIALOGS) ---
  void _dialogoConstante(
    String titulo,
    String documento, {
    String? valorExistente,
  }) {
    final esEdicion = valorExistente != null;
    _itemController.text = valorExistente ?? '';

    showDialog(
      context: context,
      builder: (context) => OquaDialog(
        title: Text(esEdicion ? 'Modificar en $titulo' : 'Agregar a $titulo'),
        content: TextField(
          controller: _itemController,
          decoration: const InputDecoration(
            hintText: 'Ej: Pase Libre / Acuagym',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              _itemController.clear();
              Navigator.pop(context);
            },
            child: const Text('Cancelar'),
          ),
          OquaButton(
            label: esEdicion ? 'Actualizar' : 'Guardar',
            expand: false,
            onPressed: () {
              if (esEdicion) {
                _modificarItemLista(
                  documento,
                  valorExistente,
                  _itemController.text.trim(),
                );
              } else {
                _agregarItemLista(documento, _itemController.text.trim());
              }
              Navigator.pop(context);
            },
          ),
        ],
      ),
    );
  }

  void _dialogoHorario({Map<String, dynamic>? bloqueExistente}) {
    final esEdicion = bloqueExistente != null;

    if (esEdicion) {
      _idHorarioController.text = bloqueExistente['id'] ?? '';
      _inicioHorarioController.text = bloqueExistente['horaInicio'] ?? '';
      _finHorarioController.text = bloqueExistente['horaFin'] ?? '';
    } else {
      _idHorarioController.clear();
      _inicioHorarioController.clear();
      _finHorarioController.clear();
    }

    showDialog(
      context: context,
      builder: (context) => OquaDialog(
        title: Text(
          esEdicion ? 'Modificar Bloque Horario' : 'Nuevo Bloque Horario',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _idHorarioController,
              enabled: !esEdicion,
              decoration: InputDecoration(
                labelText: 'ID único (Ej: H15)',
                fillColor: esEdicion ? OquaColors.surfaceMuted : null,
                filled: esEdicion,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _inicioHorarioController,
              decoration: const InputDecoration(
                labelText: 'Hora Inicio (Ej: 08:00)',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _finHorarioController,
              decoration: const InputDecoration(
                labelText: 'Hora Fin (Ej: 09:00)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              _idHorarioController.clear();
              _inicioHorarioController.clear();
              _finHorarioController.clear();
              Navigator.pop(context);
            },
            child: const Text('Cancelar'),
          ),
          OquaButton(
            label: esEdicion ? 'Actualizar Bloque' : 'Crear Bloque',
            expand: false,
            onPressed: () {
              if (esEdicion) {
                _modificarBlockHorario(bloqueExistente);
              } else {
                _agregarBloqueHorario();
              }
              Navigator.pop(context);
            },
          ),
        ],
      ),
    );
  }

  void _modificarBlockHorario(Map<String, dynamic> b) {
    _modificarBloqueHorario(b);
  }

  void _dialogoActividadStaff({Map<String, dynamic>? actividadExistente}) {
    final esEdicion = actividadExistente != null;

    if (esEdicion) {
      _nombreActividadController.text = actividadExistente['nombre'] ?? '';
      _comisionActividadController.text =
          (actividadExistente['porcentajeComision'] ?? '').toString();
    } else {
      _nombreActividadController.clear();
      _comisionActividadController.clear();
    }

    showDialog(
      context: context,
      builder: (context) => OquaDialog(
        title: Text(
          esEdicion ? 'Modificar Actividad' : 'Nueva Actividad de Staff',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nombreActividadController,
              decoration: const InputDecoration(
                labelText: 'Nombre (Ej: Guardavidas)',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _comisionActividadController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: '% de comisión sobre la tarifa',
                suffixText: '%',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              _nombreActividadController.clear();
              _comisionActividadController.clear();
              Navigator.pop(context);
            },
            child: const Text('Cancelar'),
          ),
          OquaButton(
            label: esEdicion ? 'Actualizar' : 'Crear',
            expand: false,
            onPressed: () {
              if (esEdicion) {
                _modificarActividadStaff(actividadExistente);
              } else {
                _agregarActividadStaff();
              }
              Navigator.pop(context);
            },
          ),
        ],
      ),
    );
  }

  // --- CARDS RENDERIZADORES DE TABLAS ---
  Widget _buildListCard(String titulo, String documento) {
    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance
          .collection('configuracion')
          .doc(documento)
          .snapshots(),
      builder: (context, snapshot) {
        List<String> items = [];
        if (snapshot.hasData && snapshot.data!.exists) {
          var data = snapshot.data!.data() as Map<String, dynamic>?;
          if (data != null && data.containsKey('lista')) {
            items = List<String>.from(data['lista'] ?? []);
          }
        }
        return _cardEstructuraBase(
          titulo,
          () => _dialogoConstante(titulo, documento),
          ListView.builder(
            itemCount: items.length,
            itemBuilder: (context, i) => ListTile(
              title: Text(items[i]),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(
                      Icons.edit_note_rounded,
                      color: OquaColors.aqua,
                    ),
                    onPressed: () => _dialogoConstante(
                      titulo,
                      documento,
                      valorExistente: items[i],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: OquaColors.danger),
                    onPressed: () => _borrarItemLista(documento, items[i]),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHorariosCard() {
    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance
          .collection('configuracion')
          .doc('horarios')
          .snapshots(),
      builder: (context, snapshot) {
        List<dynamic> bloques = [];
        if (snapshot.hasData && snapshot.data!.exists) {
          var data = snapshot.data!.data() as Map<String, dynamic>?;
          if (data != null && data.containsKey('bloques')) {
            bloques = data['bloques'] ?? [];
          }
        }
        return _cardEstructuraBase(
          'Bloques Horarios Estructurados',
          _dialogoHorario,
          ListView.builder(
            itemCount: bloques.length,
            itemBuilder: (context, i) {
              final b = bloques[i] as Map<String, dynamic>;
              return ListTile(
                leading: Chip(label: Text(b['id'] ?? '')),
                title: Text('${b['horaInicio']} a ${b['horaFin']} hs'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(
                        Icons.edit_calendar_rounded,
                        color: OquaColors.aqua,
                      ),
                      onPressed: () => _dialogoHorario(bloqueExistente: b),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: OquaColors.danger),
                      onPressed: () => _borrarBloqueHorario(b),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildActividadesStaffCard() {
    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance
          .collection('configuracion')
          .doc('actividades_staff')
          .snapshots(),
      builder: (context, snapshot) {
        List<dynamic> actividades = [];
        if (snapshot.hasData && snapshot.data!.exists) {
          var data = snapshot.data!.data() as Map<String, dynamic>?;
          if (data != null && data.containsKey('actividades')) {
            actividades = data['actividades'] ?? [];
          }
        }
        return OquaCard(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Actividades de Staff Club (% comisión)',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: OquaColors.textPrimary,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (actividades.isEmpty)
                        TextButton(
                          onPressed: _cargarActividadesSugeridas,
                          child: const Text('Cargar sugeridas'),
                        ),
                      IconButton(
                        icon: const Icon(
                          Icons.add_circle,
                          color: OquaColors.aqua,
                          size: 28,
                        ),
                        onPressed: () => _dialogoActividadStaff(),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: OquaColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(OquaRadius.md),
                  ),
                  child: ListView.builder(
                    itemCount: actividades.length,
                    itemBuilder: (context, i) {
                      final a = actividades[i] as Map<String, dynamic>;
                      return ListTile(
                        title: Text(a['nombre'] ?? ''),
                        subtitle: Text('${a['porcentajeComision'] ?? 0}% de comisión'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(
                                Icons.edit_note_rounded,
                                color: OquaColors.aqua,
                              ),
                              onPressed: () =>
                                  _dialogoActividadStaff(actividadExistente: a),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.delete_outline,
                                color: OquaColors.danger,
                              ),
                              onPressed: () => _borrarActividadStaff(a),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _cardEstructuraBase(
    String titulo,
    VoidCallback accionAlta,
    Widget listado,
  ) {
    return OquaCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                titulo,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: OquaColors.textPrimary,
                ),
              ),
              IconButton(
                icon: const Icon(
                  Icons.add_circle,
                  color: OquaColors.aqua,
                  size: 28,
                ),
                onPressed: accionAlta,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: OquaColors.surfaceMuted,
                borderRadius: BorderRadius.circular(OquaRadius.md),
              ),
              child: listado,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(40.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Panel de Configuración',
            style: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.bold,
              color: OquaColors.textPrimary,
            ),
          ),
          const Text(
            'Gestioná constantes resguardando la integridad de las relaciones de los socios.',
            style: TextStyle(color: OquaColors.textSecondary),
          ),
          const SizedBox(height: 40),
          Expanded(
            child: GridView.count(
              crossAxisCount: 3,
              crossAxisSpacing: 24,
              mainAxisSpacing: 24,
              children: [
                _buildListCard('Deportes / Actividades', 'deportes'),
                _buildListCard('Frecuencias Permitidas', 'frecuencias'),
                _buildHorariosCard(),
                _buildActividadesStaffCard(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
