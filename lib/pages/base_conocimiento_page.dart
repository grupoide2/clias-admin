import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:telemedicina_web/models/documento_conocimiento.dart';
import 'package:telemedicina_web/services/base_conocimiento_service.dart';

const _azul = Color(0xFF002856);
const _rojo = Color(0xFFA51008);
const _verde = Color(0xFF1B7A3D);

const _organismos = ['OMS', 'OPS/OMS', 'MSP Ecuador', 'Universidad de Cuenca', 'Otro'];
const _tipos = ['Guía clínica', 'Manual / norma', 'Informe técnico', 'Comunicado oficial', 'Artículo científico'];
const _niveles = {
  1: '1 · Normativa nacional',
  2: '2 · Organismo internacional',
  3: '3 · Evidencia científica',
  4: '4 · Apoyo (no se cita a la usuaria)',
};

/// Panel "Base de conocimiento": el equipo de salud sube guías YA validadas (PDF con texto)
/// para que el chatbot las use, y puede desactivarlas sin borrarlas.
class BaseConocimientoPage extends StatefulWidget {
  const BaseConocimientoPage({super.key});

  @override
  State<BaseConocimientoPage> createState() => _BaseConocimientoPageState();
}

class _BaseConocimientoPageState extends State<BaseConocimientoPage> {
  final _service = BaseConocimientoService();
  final _form = GlobalKey<FormState>();
  final _titulo = TextEditingController();
  final _anio = TextEditingController();
  final _url = TextEditingController();

  String _organismo = _organismos.first;
  String? _tipo;
  int _nivel = 2;
  bool _confirma = false;
  ({Uint8List bytes, String nombre})? _pdf;
  bool _subiendo = false;

  List<DocumentoConocimiento> _docs = [];
  List<AccionConocimiento> _historial = [];
  bool _cargando = true;
  String? _error;
  final Set<String> _cambiando = {};
  Timer? _refresco;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _refresco?.cancel();
    _titulo.dispose();
    _anio.dispose();
    _url.dispose();
    super.dispose();
  }

  Future<void> _cargar({bool silencioso = false}) async {
    if (!silencioso) setState(() => _cargando = true);
    try {
      final docs = await _service.listar();
      final historial = await _service.historial();
      if (!mounted) return;
      setState(() {
        _docs = docs;
        _historial = historial;
        _error = null;
        _cargando = false;
      });
      // Mientras haya documentos procesándose, se refresca cada 5 s.
      _refresco?.cancel();
      if (docs.any((d) => d.procesando)) {
        _refresco = Timer(const Duration(seconds: 5), () => _cargar(silencioso: true));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _cargando = false;
      });
    }
  }

  void _avisar(String texto, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(texto),
      backgroundColor: error ? _rojo : _verde,
      duration: Duration(seconds: error ? 6 : 4),
    ));
  }

  Future<void> _elegirPdf() async {
    final pdf = await BaseConocimientoService.elegirPdf();
    if (pdf == null) return;
    setState(() {
      _pdf = pdf;
      if (_titulo.text.trim().isEmpty) {
        _titulo.text = pdf.nombre.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');
      }
    });
  }

  Future<void> _subir() async {
    if (_pdf == null) {
      _avisar('Elige el PDF de la guía.', error: true);
      return;
    }
    if (!_form.currentState!.validate()) return;
    if (!_confirma) {
      _avisar('Confirma que el equipo de salud validó el documento.', error: true);
      return;
    }
    setState(() => _subiendo = true);
    try {
      final mensaje = await _service.subir(
        bytes: _pdf!.bytes,
        nombreArchivo: _pdf!.nombre,
        titulo: _titulo.text.trim(),
        fuente: _organismo,
        anio: int.tryParse(_anio.text.trim()),
        tipo: _tipo,
        nivelAutoridad: _nivel,
        url: _url.text.trim(),
        confirmaValidacion: _confirma,
      );
      if (!mounted) return;
      _avisar(mensaje);
      setState(() {
        _pdf = null;
        _titulo.clear();
        _anio.clear();
        _url.clear();
        _confirma = false;
      });
      await _cargar(silencioso: true);
    } catch (e) {
      if (mounted) _avisar(e.toString().replaceFirst('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _subiendo = false);
    }
  }

  Future<void> _cambiarActivo(DocumentoConocimiento d, bool activo) async {
    if (!activo) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('¿Desactivar este documento?'),
          content: Text('"${d.titulo}" dejará de usarse en las respuestas del chatbot. '
              'Se conserva y puedes volver a activarlo cuando quieras.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Desactivar')),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() => _cambiando.add(d.archivo));
    try {
      await _service.cambiarActivo(d.archivo, activo);
      if (mounted) _avisar(activo ? 'Documento activado.' : 'Documento desactivado.');
      await _cargar(silencioso: true);
    } catch (e) {
      if (mounted) _avisar(e.toString().replaceFirst('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _cambiando.remove(d.archivo));
    }
  }

  // --------------------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: _azul,
        elevation: 0,
        leading: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Material(
            color: _rojo,
            shape: const CircleBorder(),
            child: IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.white),
              onPressed: () {
                if (Navigator.of(context).canPop()) {
                  Navigator.of(context).pop();
                } else {
                  Navigator.of(context).pushReplacementNamed('/home');
                }
              },
            ),
          ),
        ),
        title: const Text('Base de conocimiento del chatbot', style: TextStyle(color: Colors.white)),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _cargando ? null : _cargar,
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              _explicacion(),
              const SizedBox(height: 16),
              _formulario(),
              const Divider(height: 40),
              _lista(),
              const Divider(height: 40),
              _historialWidget(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _explicacion() => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFEAF1FB),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Text(
          'Sube aquí solo guías ya validadas por el equipo de salud (PDF con texto, no escaneado). '
          'El chatbot las usa para responder lo que no está en las preguntas frecuentes validadas, '
          'y cita el documento como fuente. Procesar un PDF toma de segundos a pocos minutos. '
          'Desactivar un documento lo saca de las respuestas sin borrarlo.',
          style: TextStyle(height: 1.4),
        ),
      );

  Widget _formulario() {
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Subir una guía validada', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Row(children: [
            OutlinedButton.icon(
              onPressed: _subiendo ? null : _elegirPdf,
              icon: const Icon(Icons.picture_as_pdf),
              label: Text(_pdf == null ? 'Elegir PDF' : 'Cambiar PDF'),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _pdf == null
                    ? 'Ningún archivo elegido (máximo 30 MB)'
                    : '${_pdf!.nombre} · ${(_pdf!.bytes.length / (1024 * 1024)).toStringAsFixed(1)} MB',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: _pdf == null ? Colors.grey : Colors.black87),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          TextFormField(
            controller: _titulo,
            decoration: const InputDecoration(labelText: 'Título *', border: OutlineInputBorder()),
            maxLength: 300,
            validator: (v) => (v == null || v.trim().isEmpty) ? 'Escribe el título' : null,
          ),
          Wrap(spacing: 12, runSpacing: 12, children: [
            SizedBox(
              width: 240,
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _organismo,
                decoration: const InputDecoration(labelText: 'Organismo *', border: OutlineInputBorder()),
                items: _organismos.map((o) => DropdownMenuItem(value: o, child: Text(o))).toList(),
                onChanged: (v) => setState(() => _organismo = v ?? _organismo),
              ),
            ),
            SizedBox(
              width: 120,
              child: TextFormField(
                controller: _anio,
                decoration: const InputDecoration(labelText: 'Año', border: OutlineInputBorder()),
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
                validator: (v) {
                  if (v == null || v.isEmpty) return null;
                  final n = int.tryParse(v);
                  return (n == null || n < 1950 || n > 2100) ? 'Año inválido' : null;
                },
              ),
            ),
            SizedBox(
              width: 220,
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _tipo,
                decoration: const InputDecoration(labelText: 'Tipo', border: OutlineInputBorder()),
                items: _tipos.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                onChanged: (v) => setState(() => _tipo = v),
              ),
            ),
            SizedBox(
              width: 300,
              child: DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue: _nivel,
                decoration: const InputDecoration(labelText: 'Nivel de autoridad *', border: OutlineInputBorder()),
                items: _niveles.entries
                    .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                    .toList(),
                onChanged: (v) => setState(() => _nivel = v ?? _nivel),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          TextFormField(
            controller: _url,
            decoration: const InputDecoration(
                labelText: 'Enlace a la fuente original (opcional)', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 8),
          CheckboxListTile(
            value: _confirma,
            onChanged: _subiendo ? null : (v) => setState(() => _confirma = v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: const Text('Confirmo que este documento fue validado por el equipo de salud de CLIAS'),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: _azul),
            onPressed: _subiendo ? null : _subir,
            icon: _subiendo
                ? const SizedBox(
                    width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.cloud_upload),
            label: Text(_subiendo ? 'Subiendo y leyendo el PDF…' : 'Subir guía'),
          ),
        ],
      ),
    );
  }

  Widget _lista() {
    final activos = _docs.where((d) => d.activo).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Guías cargadas (${_docs.length}, $activos activas)',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        if (_cargando)
          const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
        else if (_error != null)
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_error!, style: const TextStyle(color: _rojo)),
            const SizedBox(height: 8),
            ElevatedButton(onPressed: _cargar, child: const Text('Reintentar')),
          ])
        else if (_docs.isEmpty)
          const Text('Aún no hay guías cargadas.', style: TextStyle(color: Colors.grey))
        else
          ..._docs.map(_fila),
      ],
    );
  }

  Widget _fila(DocumentoConocimiento d) {
    final detalles = [
      if (d.fuente != null) d.fuente!,
      if (d.anio != null) '${d.anio}',
      if (d.nivelAutoridad != null) 'nivel ${d.nivelAutoridad}',
      if (d.paginas != null) '${d.paginas} págs.',
      '${d.fragmentos} fragmentos',
      if (d.subidoPor != null) 'subido por ${d.subidoPor}',
    ].join(' · ');
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: Colors.grey.shade300),
        borderRadius: BorderRadius.circular(8),
      ),
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d.titulo,
                  style: TextStyle(
                      fontWeight: FontWeight.w600, color: d.activo ? Colors.black87 : Colors.grey)),
              const SizedBox(height: 4),
              Text(detalles, style: const TextStyle(fontSize: 12, color: Colors.black54)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, children: [
                _chipEstado(d),
                if (!d.activo)
                  const Chip(
                    label: Text('Desactivado'),
                    visualDensity: VisualDensity.compact,
                    backgroundColor: Color(0xFFEEEEEE),
                  ),
              ]),
              if (d.estado == 'error' && d.error != null) ...[
                const SizedBox(height: 4),
                Text('Error al procesar: ${d.error}', style: const TextStyle(fontSize: 12, color: _rojo)),
              ],
            ]),
          ),
          Column(children: [
            _cambiando.contains(d.archivo)
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
                : Switch(
                    value: d.activo,
                    activeThumbColor: _verde,
                    onChanged: (v) => _cambiarActivo(d, v),
                  ),
            Text(d.activo ? 'Activo' : 'Inactivo', style: const TextStyle(fontSize: 11)),
          ]),
        ]),
      ),
    );
  }

  Widget _chipEstado(DocumentoConocimiento d) {
    final (texto, color, icono) = switch (d.estado) {
      'listo' => ('Listo para el chat', _verde, Icons.check_circle),
      'error' => ('Error', _rojo, Icons.error),
      _ => ('Procesando…', Colors.orange.shade800, Icons.hourglass_top),
    };
    return Chip(
      avatar: Icon(icono, size: 16, color: color),
      label: Text(texto, style: TextStyle(color: color)),
      visualDensity: VisualDensity.compact,
      backgroundColor: color.withValues(alpha: 0.08),
      side: BorderSide.none,
    );
  }

  Widget _historialWidget() {
    String verbo(String a) => switch (a) {
          'SUBIR' => 'subió',
          'ACTIVAR' => 'activó',
          'DESACTIVAR' => 'desactivó',
          _ => a.toLowerCase(),
        };
    String fecha(DateTime f) {
      final l = f.toLocal();
      String dos(int n) => n.toString().padLeft(2, '0');
      return '${dos(l.day)}/${dos(l.month)}/${l.year} ${dos(l.hour)}:${dos(l.minute)}';
    }

    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: const Text('Historial de cambios', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      subtitle: const Text('Quién subió, activó o desactivó cada guía'),
      children: _historial.isEmpty
          ? [const ListTile(title: Text('Sin cambios registrados.'))]
          : _historial
              .take(50)
              .map((h) => ListTile(
                    dense: true,
                    leading: Icon(
                      h.accion == 'SUBIR'
                          ? Icons.upload_file
                          : (h.accion == 'ACTIVAR' ? Icons.toggle_on : Icons.toggle_off),
                      color: _azul,
                    ),
                    title: Text('${h.usuario} ${verbo(h.accion)} "${h.titulo ?? h.archivo}"'),
                    subtitle: Text(fecha(h.fecha)),
                  ))
              .toList(),
    );
  }
}
