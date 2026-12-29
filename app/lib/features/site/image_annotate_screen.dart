import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

import '../branding/brand.dart';

/// Lets the field user draw / mark on a freshly captured photo. Enabled per
/// image question via the JSON flag `"image_mark": 1`. The strokes are burned
/// into the JPEG at full resolution (so the mark survives upload and shows in
/// the portal / reports). Returns the path of the image to use (the same file,
/// overwritten with the marks, or the original if nothing was drawn).
class ImageAnnotateScreen extends StatefulWidget {
  final String imagePath;
  final String title;

  const ImageAnnotateScreen({
    super.key,
    required this.imagePath,
    this.title = 'Mark the photo',
  });

  @override
  State<ImageAnnotateScreen> createState() => _ImageAnnotateScreenState();
}

/// One freehand stroke, stored in DISPLAY coordinates (relative to the rendered
/// image rect). Converted to image pixels only when flattening.
class _Stroke {
  final List<Offset> points;
  final Color color;
  final double width; // display px
  _Stroke(this.points, this.color, this.width);
}

class _ImageAnnotateScreenState extends State<ImageAnnotateScreen> {
  int _imgW = 0;
  int _imgH = 0;
  bool _loading = true;
  bool _saving = false;

  // Rendered (contain-fit) image rect, set every build.
  double _dispW = 0, _dispH = 0;

  final List<_Stroke> _strokes = [];
  _Stroke? _active;

  Color _color = const Color(0xFFFF3B30); // red
  double _width = 5; // display px

  static const List<Color> _palette = [
    Color(0xFFFF3B30), // red
    Color(0xFFFFCC00), // yellow
    Color(0xFF34C759), // green
    Color(0xFF007AFF), // blue
    Color(0xFF000000), // black
    Color(0xFFFFFFFF), // white
  ];

  @override
  void initState() {
    super.initState();
    _loadDimensions();
  }

  Future<void> _loadDimensions() async {
    try {
      final bytes = await File(widget.imagePath).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      _imgW = frame.image.width;
      _imgH = frame.image.height;
      frame.image.dispose();
    } catch (_) {
      _imgW = 0;
      _imgH = 0;
    }
    if (mounted) setState(() => _loading = false);
  }

  void _undo() {
    if (_strokes.isNotEmpty) setState(() => _strokes.removeLast());
  }

  void _clear() {
    if (_strokes.isNotEmpty) setState(() => _strokes.clear());
  }

  Rect _imageRect(Size box) {
    if (_imgW <= 0 || _imgH <= 0) return Offset.zero & box;
    final scale =
        (box.width / _imgW) < (box.height / _imgH) ? box.width / _imgW : box.height / _imgH;
    final w = _imgW * scale;
    final h = _imgH * scale;
    return Rect.fromLTWH((box.width - w) / 2, (box.height - h) / 2, w, h);
  }

  Future<void> _done() async {
    // Nothing drawn (or dimensions unknown) -> keep the original untouched.
    if (_strokes.isEmpty || _imgW <= 0 || _imgH <= 0 || _dispW <= 0) {
      if (mounted) Navigator.of(context).pop(widget.imagePath);
      return;
    }
    setState(() => _saving = true);
    try {
      final bytes = await File(widget.imagePath).readAsBytes();
      final sx = _imgW / _dispW;
      final sy = _imgH / _dispH;
      final payload = <String, dynamic>{
        'bytes': bytes,
        'strokes': _strokes
            .map((s) => {
                  'r': s.color.red,
                  'g': s.color.green,
                  'b': s.color.blue,
                  'w': (s.width * sx),
                  'pts': <double>[
                    for (final p in s.points) ...[p.dx * sx, p.dy * sy]
                  ],
                })
            .toList(),
      };
      final out = await compute(_flattenAnnotations, payload);
      await File(widget.imagePath).writeAsBytes(out, flush: true);
      if (mounted) Navigator.of(context).pop(widget.imagePath);
    } catch (_) {
      // On any failure keep the original image rather than losing the capture.
      if (mounted) Navigator.of(context).pop(widget.imagePath);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text(widget.title, style: const TextStyle(fontSize: 15)),
        actions: [
          IconButton(
              tooltip: 'Undo',
              onPressed: _saving ? null : _undo,
              icon: const Icon(Icons.undo, color: Colors.white)),
          IconButton(
              tooltip: 'Clear',
              onPressed: _saving ? null : _clear,
              icon: const Icon(Icons.delete_outline, color: Colors.white)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (ctx, constraints) {
                      final box = Size(constraints.maxWidth, constraints.maxHeight);
                      final rect = _imageRect(box);
                      _dispW = rect.width;
                      _dispH = rect.height;
                      return Stack(
                        children: [
                          Positioned.fill(
                            child: Center(
                              child: Image.file(File(widget.imagePath),
                                  fit: BoxFit.contain),
                            ),
                          ),
                          Positioned.fromRect(
                            rect: rect,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onPanStart: (d) {
                                setState(() {
                                  _active = _Stroke([d.localPosition], _color, _width);
                                  _strokes.add(_active!);
                                });
                              },
                              onPanUpdate: (d) {
                                if (_active == null) return;
                                final x = d.localPosition.dx.clamp(0.0, _dispW);
                                final y = d.localPosition.dy.clamp(0.0, _dispH);
                                setState(() => _active!.points.add(Offset(x, y)));
                              },
                              onPanEnd: (_) => _active = null,
                              child: CustomPaint(
                                size: Size(rect.width, rect.height),
                                painter: _StrokePainter(_strokes),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                _toolbar(),
              ],
            ),
    );
  }

  Widget _toolbar() {
    return Container(
      color: Colors.black,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final c in _palette)
                GestureDetector(
                  onTap: () => setState(() => _color = c),
                  child: Container(
                    width: 30,
                    height: 30,
                    margin: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _color == c ? Colors.white : Colors.white24,
                        width: _color == c ? 3 : 1,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          Row(
            children: [
              const Icon(Icons.brush, color: Colors.white54, size: 18),
              Expanded(
                child: Slider(
                  min: 2,
                  max: 24,
                  value: _width,
                  onChanged: (v) => setState(() => _width = v),
                ),
              ),
              Text('${_width.round()}px',
                  style: const TextStyle(color: Colors.white54, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Brand.royalBlue,
                padding: const EdgeInsets.symmetric(vertical: 13),
              ),
              onPressed: _saving ? null : _done,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.check, color: Colors.white),
              label: Text(_saving ? 'Saving…' : 'Done',
                  style: const TextStyle(color: Colors.white)),
            ),
          ),
        ],
      ),
    );
  }
}

class _StrokePainter extends CustomPainter {
  final List<_Stroke> strokes;
  _StrokePainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in strokes) {
      final paint = Paint()
        ..color = s.color
        ..strokeWidth = s.width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      if (s.points.length == 1) {
        canvas.drawCircle(s.points.first, s.width / 2,
            Paint()..color = s.color);
        continue;
      }
      final path = Path()..moveTo(s.points.first.dx, s.points.first.dy);
      for (int i = 1; i < s.points.length; i++) {
        path.lineTo(s.points[i].dx, s.points[i].dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _StrokePainter old) => true;
}

/// Burns the strokes into the JPEG at full resolution (runs in a background
/// isolate via `compute`). Points are already in image-pixel coordinates.
Uint8List _flattenAnnotations(Map<String, dynamic> payload) {
  final bytes = payload['bytes'] as Uint8List;
  final src = img.decodeImage(bytes);
  if (src == null) return bytes;
  final strokes = (payload['strokes'] as List).cast<Map<String, dynamic>>();
  for (final s in strokes) {
    final color = img.ColorRgba8(
        (s['r'] as num).toInt(), (s['g'] as num).toInt(), (s['b'] as num).toInt(), 255);
    final th = (s['w'] as num).toDouble().clamp(1.0, 400.0);
    final r = (th / 2).round().clamp(1, 200);
    final flat = (s['pts'] as List).cast<num>();
    final pts = <List<int>>[];
    for (int i = 0; i + 1 < flat.length; i += 2) {
      pts.add([flat[i].round(), flat[i + 1].round()]);
    }
    if (pts.isEmpty) continue;
    if (pts.length == 1) {
      img.fillCircle(src, x: pts[0][0], y: pts[0][1], radius: r, color: color);
      continue;
    }
    for (int i = 0; i < pts.length - 1; i++) {
      img.drawLine(src,
          x1: pts[i][0],
          y1: pts[i][1],
          x2: pts[i + 1][0],
          y2: pts[i + 1][1],
          color: color,
          thickness: th,
          antialias: true);
      img.fillCircle(src, x: pts[i][0], y: pts[i][1], radius: r, color: color);
    }
    img.fillCircle(src, x: pts.last[0], y: pts.last[1], radius: r, color: color);
  }
  return img.encodeJpg(src, quality: 90);
}
