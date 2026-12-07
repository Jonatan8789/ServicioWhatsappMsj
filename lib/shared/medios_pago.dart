// Lista única de medios de pago usada en caja y en la reserva de cancha de
// pádel — antes cada pantalla tenía su propia lista (con etiquetas
// distintas), así que agregar o cambiar un medio de pago requería tocar
// varios archivos sueltos.
const String medioConsumoInterno = 'Consumo Interno (Sin Cobro)';

const List<String> mediosPagoCaja = [
  'Efectivo ARS',
  'Cuenta Corriente',
  'Efectivo USD',
  'Mercado Pago',
  'Tarjeta Débito',
  'Tarjeta Crédito',
  'Transferencia Bancaria',
  medioConsumoInterno,
];
