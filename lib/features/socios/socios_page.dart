import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'socio_model.dart';
import '../cuentas_corrientes/cuenta_corriente_page.dart';
import '../../pages/plan_pago_dialog.dart';
import '../../shared/csv_utils.dart';
import '../../shared/csv_download.dart';
import '../../theme/oqua_colors.dart';
import '../../theme/oqua_widgets.dart';

enum _FiltroSocio { todos, conDeuda, aptoVencido }

class SociosPage extends StatefulWidget {
  final String rolUsuario;
  final VoidCallback onNuevoSocio;
  final Function(SocioModel) onVerSocio;
  final Function(SocioModel) onEditarSocio;

  const SociosPage({
    super.key,
    required this.rolUsuario,
    required this.onNuevoSocio,
    required this.onVerSocio,
    required this.onEditarSocio,
  });

  @override
  State<SociosPage> createState() => _SociosPageState();
}

class _SociosPageState extends State<SociosPage> {
  String _terminoBusqueda = "";
  _FiltroSocio _filtro = _FiltroSocio.todos;

  // 💸 Antes esta pantalla streameaba en vivo TODA la colección de socios
  // — cualquier pago, check-in o cambio de saldo de CUALQUIER socio
  // recargaba la lectura completa acá mientras el padrón estuviera abierto.
  // Ahora se trae una vez al entrar (cada alta/edición vuelve por
  // 'onVolver' y recrea esta pantalla desde cero, así que siempre refleja
  // lo último) y "Actualizar" permite forzarlo sin salir y volver a entrar.
  List<QueryDocumentSnapshot>? _sociosDocs;

  Future<void> _cargarSocios() async {
    setState(() => _sociosDocs = null);
    final snap = await FirebaseFirestore.instance.collection('socios').get();
    if (mounted) setState(() => _sociosDocs = snap.docs);
  }

  @override
  void initState() {
    super.initState();
    _cargarSocios();
  }

  void _abrirRefinanciacionSocio(SocioModel socio) async {
    final res = await showDialog(
      context: context,
      builder: (context) => PlanPagoDialog(socio: socio),
    );
    if (res == true) {
      _cargarSocios();
    }
  }

  Future<void> _exportarCsv() async {
    final snap = await FirebaseFirestore.instance.collection('socios').get();
    final socios = snap.docs
        .map((doc) => SocioModel.fromFirestore(doc))
        .where((socio) {
          if (_terminoBusqueda.isEmpty) return true;
          return socio.nombre.toLowerCase().contains(_terminoBusqueda) ||
              socio.dni.toLowerCase().contains(_terminoBusqueda) ||
              socio.numeroSocio.toLowerCase().contains(_terminoBusqueda);
        })
        .toList();

    final csv = generarCsv(
      ['N° Socio', 'Nombre', 'DNI', 'Deporte', 'Frecuencia', 'Saldo Cta. Cte.', 'Activo'],
      socios
          .map(
            (s) => [
              s.numeroSocio,
              s.nombre,
              s.dni,
              s.deporte,
              s.frecuencia,
              s.saldoCuentaCorriente.toStringAsFixed(2),
              s.activo ? 'Sí' : 'No',
            ],
          )
          .toList(),
    );

    try {
      descargarCsv(
        'socios_${DateFormat('yyyy-MM-dd').format(DateTime.now())}.csv',
        csv,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('No se pudo exportar: $e')));
      }
    }
  }

  List<SocioModel> _aplicarFiltros(List<QueryDocumentSnapshot> docs) {
    return docs
        .map((doc) => SocioModel.fromFirestore(doc))
        .where((socio) {
          // 🚨 Compara también sin ceros a la izquierda: los ~609 socios
          // migrados tienen numeroSocio SIN padding ("4"), mientras que el
          // alta nueva lo guarda con padding ("0004") — sin esto, buscar
          // "0004" no encontraba al socio migrado con el mismo número.
          final numeroSinCeros = socio.numeroSocio.replaceFirst(
            RegExp(r'^0+(?=\d)'),
            '',
          );
          final busquedaSinCeros = _terminoBusqueda.replaceFirst(
            RegExp(r'^0+(?=\d)'),
            '',
          );
          final coincideBusqueda =
              socio.nombre.toLowerCase().contains(_terminoBusqueda) ||
              socio.dni.toLowerCase().contains(_terminoBusqueda) ||
              socio.numeroSocio.toLowerCase().contains(_terminoBusqueda) ||
              numeroSinCeros.contains(busquedaSinCeros);
          if (!coincideBusqueda) return false;

          switch (_filtro) {
            case _FiltroSocio.todos:
              return true;
            case _FiltroSocio.conDeuda:
              return socio.saldoCuentaCorriente != 0;
            case _FiltroSocio.aptoVencido:
              return !vencimientoVigente(socio.vencimientoAptoMedico);
          }
        })
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final bool esAdmin = widget.rolUsuario == 'admin';

    return Padding(
      padding: const EdgeInsets.all(40.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Gestión de Socios',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Buscá, administrá y revisá las cuentas de tus clientes.',
                    style: TextStyle(color: OquaColors.textSecondary),
                  ),
                ],
              ),
              Row(
                children: [
                  OquaButton(
                    label: 'Exportar CSV',
                    icon: Icons.download_rounded,
                    outlined: true,
                    expand: false,
                    onPressed: _exportarCsv,
                  ),
                  if (esAdmin) ...[
                    const SizedBox(width: 12),
                    OquaButton(
                      label: 'Nuevo Socio',
                      icon: Icons.add_rounded,
                      expand: false,
                      onPressed: widget.onNuevoSocio,
                    ),
                  ],
                ],
              ),
            ],
          ),
          const SizedBox(height: 24),

          Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Buscar por Nombre, DNI o Número de Socio...',
                    prefixIcon: Icon(Icons.search, color: OquaColors.textSecondary),
                  ),
                  onChanged: (valor) {
                    setState(() {
                      _terminoBusqueda = valor.toLowerCase();
                    });
                  },
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Actualizar padrón',
                icon: const Icon(Icons.refresh_rounded, color: OquaColors.petrol),
                onPressed: _cargarSocios,
              ),
            ],
          ),
          const SizedBox(height: 12),

          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Todos'),
                selected: _filtro == _FiltroSocio.todos,
                onSelected: (_) => setState(() => _filtro = _FiltroSocio.todos),
              ),
              ChoiceChip(
                label: const Text('Con deuda'),
                selected: _filtro == _FiltroSocio.conDeuda,
                onSelected: (_) =>
                    setState(() => _filtro = _FiltroSocio.conDeuda),
              ),
              ChoiceChip(
                label: const Text('Apto médico vencido'),
                selected: _filtro == _FiltroSocio.aptoVencido,
                onSelected: (_) =>
                    setState(() => _filtro = _FiltroSocio.aptoVencido),
              ),
            ],
          ),
          const SizedBox(height: 16),

          Expanded(
            child: Builder(
              builder: (context) {
                if (_sociosDocs == null) {
                  return _buildSkeletonList();
                }

                if (_sociosDocs!.isEmpty) {
                  return _buildEstadoVacio(
                    icon: Icons.groups_outlined,
                    texto: 'Aún no hay socios registrados.',
                  );
                }

                final sociosFiltrados = _aplicarFiltros(_sociosDocs!);

                if (sociosFiltrados.isEmpty) {
                  return _buildEstadoVacio(
                    icon: Icons.search_off_rounded,
                    texto: 'No se encontraron socios con esa búsqueda.',
                  );
                }

                return ListView.builder(
                  itemCount: sociosFiltrados.length,
                  itemBuilder: (context, index) =>
                      _buildSocioCard(sociosFiltrados[index]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEstadoVacio({required IconData icon, required String texto}) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 40, color: OquaColors.textSecondary),
          const SizedBox(height: 12),
          Text(texto, style: const TextStyle(color: OquaColors.textSecondary)),
        ],
      ),
    );
  }

  Widget _buildSkeletonList() {
    Widget barra(double width, {double height = 12}) => Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: OquaColors.surfaceBorder,
            borderRadius: BorderRadius.circular(4),
          ),
        );

    return ListView.builder(
      itemCount: 6,
      itemBuilder: (context, index) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: OquaCard(
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: OquaColors.surfaceBorder,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    barra(160),
                    const SizedBox(height: 8),
                    barra(220, height: 10),
                  ],
                ),
              ),
              barra(80, height: 28),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSocioCard(SocioModel socio) {
    final bool aptoValido = vencimientoVigente(socio.vencimientoAptoMedico);
    final bool tieneDeuda = socio.saldoCuentaCorriente != 0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: OquaCard(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: OquaColors.aqua.withValues(alpha: 0.12),
              child: socio.fotoUrl.isNotEmpty
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: CachedNetworkImage(
                        imageUrl: socio.fotoUrl,
                        width: 48,
                        height: 48,
                        fit: BoxFit.cover,
                        placeholder: (context, url) =>
                            const CircularProgressIndicator(
                              color: OquaColors.aqua,
                              strokeWidth: 2,
                            ),
                        errorWidget: (context, url, error) =>
                            const Icon(Icons.person, color: OquaColors.aqua),
                      ),
                    )
                  : const Icon(Icons.person, color: OquaColors.aqua),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 6,
                    children: [
                      Text(
                        socio.nombre,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: OquaColors.textPrimary,
                        ),
                      ),
                      OquaBadge(label: 'N° ${socio.numeroSocio}'),
                      if (socio.esEstudianteEscuela)
                        OquaBadge(
                          label:
                              '🏫 Dto. Escolar ${socio.descuentoEscolarPorcentaje.toStringAsFixed(0)}%',
                          color: OquaColors.warning,
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${socio.deporte} • DNI: ${socio.dni}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: OquaColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 14,
                    runSpacing: 4,
                    children: [
                      _buildEstadoInline(
                        icon: Icons.favorite,
                        texto: aptoValido
                            ? 'Apto Médico al día'
                            : 'APTO VENCIDO',
                        color: aptoValido
                            ? OquaColors.success
                            : OquaColors.danger,
                        destacar: !aptoValido,
                      ),
                      _buildEstadoInline(
                        icon: Icons.badge_outlined,
                        texto: socio.matriculaAlDia
                            ? 'Matrícula Al Día (${socio.fechaPagoMatricula != null ? DateFormat('dd/MM/yy').format(socio.fechaPagoMatricula!) : 'OK'})'
                            : 'MATRÍCULA PENDIENTE',
                        color: socio.matriculaAlDia
                            ? OquaColors.success
                            : OquaColors.warning,
                        destacar: !socio.matriculaAlDia,
                      ),
                      _buildEstadoInline(
                        icon: Icons.event_available,
                        texto: 'Último pago: ${socio.ultimoMesPago}',
                        color: OquaColors.aqua,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                OquaBadge(
                  label: tieneDeuda
                      ? 'Debe \$${socio.saldoCuentaCorriente.abs().toStringAsFixed(0)}'
                      : 'Al día',
                  color: tieneDeuda ? OquaColors.danger : OquaColors.success,
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (tieneDeuda)
                      IconButton(
                        icon: const Icon(
                          Icons.handshake_outlined,
                          color: OquaColors.warning,
                        ),
                        tooltip: 'Refinanciar Deuda (Plan de Pagos)',
                        onPressed: () => _abrirRefinanciacionSocio(socio),
                      ),
                    IconButton(
                      icon: const Icon(
                        Icons.visibility_rounded,
                        color: OquaColors.aqua,
                      ),
                      tooltip: 'Ver Ficha',
                      onPressed: () => widget.onVerSocio(socio),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.attach_money_rounded,
                        color: OquaColors.success,
                      ),
                      tooltip: 'Cuenta Corriente',
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => CuentaCorrienteSocioPage(
                              socioId: socio.id,
                              nombreSocio: socio.nombre,
                            ),
                          ),
                        );
                      },
                    ),
                    if (widget.rolUsuario == 'admin')
                      IconButton(
                        icon: const Icon(
                          Icons.edit_note_rounded,
                          color: OquaColors.textSecondary,
                        ),
                        tooltip: 'Editar Socio',
                        onPressed: () => widget.onEditarSocio(socio),
                      ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEstadoInline({
    required IconData icon,
    required String texto,
    required Color color,
    bool destacar = false,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Text(
          texto,
          style: TextStyle(
            fontSize: 11,
            color: color,
            fontWeight: destacar ? FontWeight.bold : FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
