/// Convierte un nombre de deporte en un slug corto y estable para usar como
/// parte de un id de documento (sin tildes, espacios ni mayúsculas) — se
/// usa para separar los contadores de créditos de acceso por deporte en
/// `socios/{id}/creditos_mensuales/{periodo}_{slug}`.
String deporteSlug(String deporte) {
  const Map<String, String> reemplazos = {
    'á': 'a',
    'é': 'e',
    'í': 'i',
    'ó': 'o',
    'ú': 'u',
    'ñ': 'n',
    'Á': 'a',
    'É': 'e',
    'Í': 'i',
    'Ó': 'o',
    'Ú': 'u',
    'Ñ': 'n',
  };

  String resultado = deporte.trim().toLowerCase();
  reemplazos.forEach((acentuada, simple) {
    resultado = resultado.replaceAll(acentuada, simple);
  });

  resultado = resultado.replaceAll(RegExp(r'[^a-z0-9]+'), '-');
  resultado = resultado.replaceAll(RegExp(r'^-+|-+$'), '');

  return resultado.isEmpty ? 'sin-deporte' : resultado;
}
