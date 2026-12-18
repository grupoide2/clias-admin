/// Guía de la base de conocimiento del chatbot (GET /admin/base-conocimiento/documentos).
class DocumentoConocimiento {
  final String archivo;
  final String titulo;
  final String? fuente;
  final int? anio;
  final String? tipo;
  final int? nivelAutoridad;
  final String? url;
  final bool activo;

  /// procesando | listo | error
  final String estado;
  final String? error;
  final int fragmentos;
  final int? paginas;
  final String? subidoPor;
  final DateTime? actualizadoEn;

  const DocumentoConocimiento({
    required this.archivo,
    required this.titulo,
    this.fuente,
    this.anio,
    this.tipo,
    this.nivelAutoridad,
    this.url,
    required this.activo,
    required this.estado,
    this.error,
    required this.fragmentos,
    this.paginas,
    this.subidoPor,
    this.actualizadoEn,
  });

  bool get procesando => estado == 'procesando';

  factory DocumentoConocimiento.fromJson(Map<String, dynamic> j) => DocumentoConocimiento(
        archivo: j['archivo'] as String,
        titulo: (j['titulo'] as String?) ?? j['archivo'] as String,
        fuente: j['fuente'] as String?,
        anio: j['anio'] as int?,
        tipo: j['tipo'] as String?,
        nivelAutoridad: j['nivelAutoridad'] as int?,
        url: j['url'] as String?,
        activo: (j['activo'] as bool?) ?? true,
        estado: (j['estado'] as String?) ?? 'procesando',
        error: j['error'] as String?,
        fragmentos: (j['fragmentos'] as int?) ?? 0,
        paginas: j['paginas'] as int?,
        subidoPor: j['subidoPor'] as String?,
        actualizadoEn: DateTime.tryParse((j['actualizadoEn'] as String?) ?? '')?.toLocal(),
      );
}

/// Una acción del panel (GET /admin/base-conocimiento/historial).
class AccionConocimiento {
  final DateTime fecha;
  final String usuario;

  /// SUBIR | ACTIVAR | DESACTIVAR
  final String accion;
  final String archivo;
  final String? titulo;

  const AccionConocimiento({
    required this.fecha,
    required this.usuario,
    required this.accion,
    required this.archivo,
    this.titulo,
  });

  factory AccionConocimiento.fromJson(Map<String, dynamic> j) => AccionConocimiento(
        fecha: DateTime.tryParse(j['fecha'] as String? ?? '') ?? DateTime.now(),
        usuario: j['usuario'] as String? ?? '',
        accion: j['accion'] as String? ?? '',
        archivo: j['archivo'] as String? ?? '',
        titulo: j['titulo'] as String?,
      );
}
