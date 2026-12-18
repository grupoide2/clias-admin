import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:telemedicina_web/config/env.dart';
import 'package:telemedicina_web/models/documento_conocimiento.dart';
import 'package:universal_html/html.dart' as html;

/// Base de conocimiento del chatbot: guías validadas que el equipo de salud sube y activa.
/// El backend las reenvía a n8n, que las fragmenta y vectoriza para el chat.
class BaseConocimientoService {
  final String _base = '${AppConfig.baseUrl}/admin/base-conocimiento';

  Map<String, String> get _authHeader {
    final token = html.window.localStorage['jwt'] ?? '';
    return token.isEmpty ? {} : {'Authorization': 'Bearer $token'};
  }

  Future<List<DocumentoConocimiento>> listar() async {
    final resp = await http.get(Uri.parse('$_base/documentos'), headers: _authHeader);
    if (resp.statusCode != 200) {
      throw Exception(_errMsg(resp.bodyBytes) ?? 'No se pudo cargar la lista (${resp.statusCode})');
    }
    return (jsonDecode(utf8.decode(resp.bodyBytes)) as List)
        .map((e) => DocumentoConocimiento.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Devuelve el mensaje del backend ("Documento recibido…").
  Future<String> subir({
    required Uint8List bytes,
    required String nombreArchivo,
    required String titulo,
    required String fuente,
    int? anio,
    String? tipo,
    required int nivelAutoridad,
    String? url,
    required bool confirmaValidacion,
  }) async {
    final req = http.MultipartRequest('POST', Uri.parse('$_base/documentos'))
      ..headers.addAll(_authHeader)
      ..fields['titulo'] = titulo
      ..fields['fuente'] = fuente
      ..fields['nivelAutoridad'] = '$nivelAutoridad'
      ..fields['confirmaValidacion'] = '$confirmaValidacion';
    if (anio != null) req.fields['anio'] = '$anio';
    if (tipo != null && tipo.isNotEmpty) req.fields['tipo'] = tipo;
    if (url != null && url.isNotEmpty) req.fields['url'] = url;
    req.files.add(http.MultipartFile.fromBytes('archivo', bytes,
        filename: nombreArchivo, contentType: MediaType('application', 'pdf')));

    final resp = await http.Response.fromStream(await req.send());
    if (resp.statusCode != 202 && resp.statusCode != 200) {
      throw Exception(_errMsg(resp.bodyBytes) ?? 'No se pudo subir el documento (${resp.statusCode})');
    }
    final cuerpo = jsonDecode(utf8.decode(resp.bodyBytes));
    return (cuerpo is Map && cuerpo['mensaje'] is String)
        ? cuerpo['mensaje'] as String
        : 'Documento recibido.';
  }

  Future<void> cambiarActivo(String archivo, bool activo) async {
    final resp = await http.post(
      Uri.parse('$_base/documentos/activo'),
      headers: {..._authHeader, 'Content-Type': 'application/json'},
      body: jsonEncode({'archivo': archivo, 'activo': activo}),
    );
    if (resp.statusCode != 200) {
      throw Exception(_errMsg(resp.bodyBytes) ?? 'No se pudo cambiar el documento (${resp.statusCode})');
    }
  }

  Future<List<AccionConocimiento>> historial() async {
    final resp = await http.get(Uri.parse('$_base/historial'), headers: _authHeader);
    if (resp.statusCode != 200) return const [];
    return (jsonDecode(utf8.decode(resp.bodyBytes)) as List)
        .map((e) => AccionConocimiento.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Selector de PDF (web); null si se cancela.
  static Future<({Uint8List bytes, String nombre})?> elegirPdf() async {
    final r = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
      withData: true,
    );
    final f = r?.files.firstOrNull;
    if (f == null || f.bytes == null) return null;
    return (bytes: f.bytes!, nombre: f.name);
  }
}

String? _errMsg(List<int> cuerpo) {
  try {
    final d = jsonDecode(utf8.decode(cuerpo));
    if (d is Map && d['mensaje'] is String) return d['mensaje'] as String;
  } catch (_) {}
  return null;
}
