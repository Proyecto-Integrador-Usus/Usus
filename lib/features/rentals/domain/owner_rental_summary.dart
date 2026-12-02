class OwnerRentalSummary {
  const OwnerRentalSummary({
    required this.idRenta,
    required this.zona,
    required this.idArticulo,
    required this.articuloNombre,
    required this.cantidad,
    required this.folio,
    required this.clienteNombre,
    required this.fechaInicio,
    required this.fechaFin,
    required this.montoTotal,
    required this.rentaEstado,
    this.idEnvio,
    this.tipoEnvio = 'domicilio',
    this.direccion = '',
    this.envioEstado = 'preparando',
    this.fechaEnvio,
    this.fechaEntrega,
    this.fechaInicioDevolucion,
    this.guiaDevolucion = '',
    this.fechaDevolucionRecibida,
  });

  final int idRenta;
  final String zona;
  final int idArticulo;
  final String articuloNombre;
  final int cantidad;
  final String folio;
  final String clienteNombre;
  final DateTime fechaInicio;
  final DateTime fechaFin;
  final double montoTotal;
  final String rentaEstado;
  final int? idEnvio;
  final String tipoEnvio;
  final String direccion;
  final String envioEstado;
  final DateTime? fechaEnvio;
  final DateTime? fechaEntrega;
  final DateTime? fechaInicioDevolucion;
  final String guiaDevolucion;
  final DateTime? fechaDevolucionRecibida;

  factory OwnerRentalSummary.fromJson(Map<String, dynamic> json) {
    DateTime? parseOpt(dynamic v) =>
        v == null ? null : DateTime.tryParse('$v')?.toLocal();
    return OwnerRentalSummary(
      idRenta: (json['id_renta'] as num).toInt(),
      zona: json['zona'] as String? ?? 'Centro',
      idArticulo: (json['id_articulo'] as num).toInt(),
      articuloNombre: json['articulo_nombre'] as String? ?? 'Artículo',
      cantidad: (json['cantidad'] as num?)?.toInt() ?? 1,
      folio: json['folio'] as String? ?? 'USUS-${json['id_renta']}',
      clienteNombre: json['cliente_nombre'] as String? ?? 'Cliente',
      fechaInicio: DateTime.parse('${json['fecha_inicio']}'),
      fechaFin: DateTime.parse('${json['fecha_fin']}'),
      montoTotal: double.tryParse('${json['monto_total']}') ?? 0,
      rentaEstado: json['renta_estado'] as String? ?? 'pendiente',
      idEnvio: (json['id_envio'] as num?)?.toInt(),
      tipoEnvio: json['tipo_envio'] as String? ?? 'domicilio',
      direccion: json['direccion'] as String? ?? '',
      envioEstado: json['envio_estado'] as String? ?? 'preparando',
      fechaEnvio: parseOpt(json['fecha_envio']),
      fechaEntrega: parseOpt(json['fecha_entrega']),
      fechaInicioDevolucion: parseOpt(json['fecha_inicio_devolucion']),
      guiaDevolucion: json['guia_devolucion'] as String? ?? '',
      fechaDevolucionRecibida: parseOpt(json['fecha_devolucion_recibida']),
    );
  }
}
