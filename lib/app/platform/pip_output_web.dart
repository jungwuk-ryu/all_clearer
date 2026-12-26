import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:web/web.dart' as web;

import '../core/cue/cue_plan.dart';
import '../core/time/monotonic_clock.dart';
import '../core/timing/countdown_text.dart';
import 'pip_output.dart';

PipOutput createPipOutput() => WebPip();

@JS('documentPictureInPicture')
external _DocumentPip? get _documentPip;

extension type _DocumentPip(JSObject _) implements JSObject {
  external JSPromise<web.Window> requestWindow(JSObject options);
}

/// 브라우저의 작은 창.
///
/// 크롬과 엣지에서는 문서를 담은 창(Document Picture-in-Picture)을 띄우고, 그 창의
/// 화면 주기에 맞춰 그립니다. 원래 탭이 가려져도 창은 보이는 상태라 끊기지 않습니다.
/// 사파리처럼 지원하지 않는 곳에서는 그림을 영상으로 바꿔 영상용 PiP에 넣습니다.
class WebPip implements PipOutput {
  final ValueNotifier<bool> _active = ValueNotifier(false);
  web.Window? _window;
  web.HTMLVideoElement? _video;
  web.HTMLCanvasElement? _canvas;
  Timer? _timer;
  PipScene? _scene;

  static const _width = 420;
  static const _height = 210;

  bool get _hasDocumentPip => web.window.has('documentPictureInPicture');

  bool get _hasVideoPip {
    try {
      return web.document.pictureInPictureEnabled &&
          web.document.createElement('canvas').has('captureStream');
    } catch (_) {
      return false;
    }
  }

  @override
  bool get isSupported => _hasDocumentPip || _hasVideoPip;

  @override
  bool get showsApp => false;

  @override
  ValueListenable<bool> get active => _active;

  @override
  Future<void> prepare() async {}

  @override
  Future<bool> enter(PipScene scene) async {
    _scene = scene;
    if (_active.value) return true;
    try {
      return _hasDocumentPip ? await _openWindow() : await _openVideo();
    } catch (error) {
      debugPrint('pip: $error');
      _closed();
      return false;
    }
  }

  web.HTMLCanvasElement _createCanvas(web.Document document) {
    final canvas = document.createElement('canvas') as web.HTMLCanvasElement
      ..width = _width * 2
      ..height = _height * 2;
    return _canvas = canvas;
  }

  Future<bool> _openWindow() async {
    final options = JSObject()
      ..['width'] = _width.toJS
      ..['height'] = _height.toJS;
    final window = await _documentPip!.requestWindow(options).toDart;
    _window = window;
    final document = window.document;
    document.title = '올클러';
    final canvas = _createCanvas(document);
    canvas.style.cssText = 'display:block;width:100vw;height:100vh';
    document.body!
      ..style.cssText = 'margin:0;background:#0b0c12;overflow:hidden'
      ..append(canvas);
    _loadFont(window);

    window.addEventListener(
        'pagehide', ((web.Event _) => _closed()).toJS);
    void frame(double _) {
      if (_window != window) return;
      final w = (window.innerWidth * window.devicePixelRatio).round();
      final h = (window.innerHeight * window.devicePixelRatio).round();
      if (w > 0 && h > 0 && (canvas.width != w || canvas.height != h)) {
        canvas
          ..width = w
          ..height = h;
      }
      _draw();
      window.requestAnimationFrame(frame.toJS);
    }

    window.requestAnimationFrame(frame.toJS);
    _active.value = true;
    return true;
  }

  Future<bool> _openVideo() async {
    final canvas = _createCanvas(web.document);
    _loadFont(web.window);
    _draw();
    final video = web.document.createElement('video') as web.HTMLVideoElement
      ..muted = true
      ..playsInline = true
      ..srcObject = canvas.captureStream(30);
    video.style.cssText =
        'position:fixed;width:2px;height:2px;opacity:.01;pointer-events:none';
    web.document.body!.append(video);
    _video = video;
    video.addEventListener(
        'leavepictureinpicture', ((web.Event _) => _closed()).toJS);
    _timer = Timer.periodic(const Duration(milliseconds: 33), (_) => _draw());
    await video.play().toDart;
    await video.requestPictureInPicture().toDart;
    _active.value = true;
    return true;
  }

  /// 작은 창은 별개의 문서라 글꼴을 따로 넣어야 합니다. 주소가 없는 문서여서 글꼴의
  /// 주소를 알려 주면 크롬이 끝내 불러오지 못하므로, 받아 둔 내용을 그대로 건넵니다.
  Future<void> _loadFont(web.Window window) async {
    final type = (window as JSObject)['FontFace'] as JSFunction?;
    if (type == null) return;
    try {
      final data = await rootBundle.load('assets/fonts/AllClearDigits.ttf');
      final font = type.callAsConstructor<web.FontFace>(
        'AllClearDigits'.toJS,
        data.toJS,
        web.FontFaceDescriptors(weight: '100 1000', stretch: '25% 151%'),
      );
      window.document.fonts.add(await font.load().toDart);
    } catch (error) {
      debugPrint('pip font: $error');
    }
  }

  static const _ink = (r: 11, g: 12, b: 18);
  static const _beam = [
    (r: 34, g: 211, b: 245),
    (r: 79, g: 107, b: 240),
    (r: 139, g: 108, b: 242),
    (r: 230, g: 163, b: 179),
  ];

  /// 선의 높이. 안드로이드와 iOS의 작은 창과 같습니다.
  static const _lineAt = .80;

  static JSString _css(({int r, int g, int b}) c, [double alpha = 1]) =>
      'rgba(${c.r},${c.g},${c.b},${alpha.toStringAsFixed(3)})'.toJS;

  static const _white = (r: 255, g: 255, b: 255);

  static ({int r, int g, int b}) _toward(({int r, int g, int b}) c, double t) =>
      (
        r: (c.r + (255 - c.r) * t).round(),
        g: (c.g + (255 - c.g) * t).round(),
        b: (c.b + (255 - c.b) * t).round(),
      );

  /// 앱 화면과 같은 글꼴, 같은 지평선, 같은 박자로 그립니다.
  void _draw() {
    final canvas = _canvas;
    final scene = _scene;
    if (canvas == null || scene == null) return;
    final context = canvas.getContext('2d')! as web.CanvasRenderingContext2D;
    final w = canvas.width.toDouble();
    final h = canvas.height.toDouble();
    // 지금 그린 그림은 다음 화면 주기에 켜집니다.
    final now = MonotonicClock.instance.nowUs() + 14000;
    final beat = scene.beatAtUs - now;
    final pulse = beat < 12000000 ? beatPulse(-beat) : 0.0;
    final flood = floodAt(-beat, flash: scene.flash);
    final line = h * _lineAt;
    final dark = flood > .6;

    context.imageSmoothingEnabled = true;
    context.drawImage(_skyFor(horizonEnergy(beat)), 0, 0, w, h);
    _drawLine(context, w, h, line, .6 + .4 * pulse);
    if (flood > 0) _drawFlood(context, w, h, flood);
    context
      ..textAlign = 'center'
      ..textBaseline = 'alphabetic'
      ..font = '600 ${h * .082}px system-ui, sans-serif'
      ..fillStyle = dark ? _css(_ink, .8) : _css(_white, .7)
      ..fillText(_caption(context, scene.title, w * .88), w / 2, h * .935);
    if (beat <= 11000000 && beat > -260000) {
      _drawSun(context, w, h, line, -beat);
    }
    _drawDigits(context, scene, now, w, h, line, pulse, dark);
  }

  web.HTMLCanvasElement? _sky;
  int _skyLevel = -1;

  /// 앱의 지평선 셰이더와 같은 식을 작은 그림에 계산해 두고 늘려 씁니다. 밝기가 눈에
  /// 띄게 달라질 때만 다시 계산합니다.
  web.HTMLCanvasElement _skyFor(double energy) {
    final level = (energy * 60).round();
    final old = _sky;
    if (old != null && level == _skyLevel) return old;
    _skyLevel = level;
    const cols = 160, rows = 80;
    final e = level / 60;
    final spread = .26 + .36 * e;
    final reach = .07 + .51 * e;
    final glow = .34 + .58 * e;
    final pixels = Uint8ClampedList(cols * rows * 4);
    for (var x = 0; x < cols; x++) {
      final px = (x + .5) / cols;
      final at = px * 3;
      final i = math.min(at.floor(), 2);
      final t = at - i;
      final s = t * t * (3 - 2 * t);
      final a = _beam[i], b = _beam[i + 1];
      final dome = math.exp(-math.pow(px - .5, 2) / (2 * spread * spread));
      final tall = reach * (.30 + .70 * dome);
      for (var y = 0; y < rows; y++) {
        final d = (y + .5) / rows - _lineAt;
        final fall = d < 0
            ? math.exp(-math.pow(-d / tall, 1.18))
            : math.exp(-d / (.045 + .10 * e)) * .5;
        final light = fall * (.30 + .70 * dome) * glow;
        final keep = 1 - .75 * light;
        final o = (y * cols + x) * 4;
        pixels[o] = (_ink.r * keep + (a.r + (b.r - a.r) * s) * light).round();
        pixels[o + 1] =
            (_ink.g * keep + (a.g + (b.g - a.g) * s) * light).round();
        pixels[o + 2] =
            (_ink.b * keep + (a.b + (b.b - a.b) * s) * light).round();
        pixels[o + 3] = 255;
      }
    }
    final sky = old ??
        (web.document.createElement('canvas') as web.HTMLCanvasElement
          ..width = cols
          ..height = rows);
    (sky.getContext('2d')! as web.CanvasRenderingContext2D)
        .putImageData(web.ImageData(pixels.toJS, cols, rows.toJS), 0, 0);
    return _sky = sky;
  }

  void _drawLine(web.CanvasRenderingContext2D context, double w, double h,
      double y, double strength) {
    const edge = [.15, 1.0, 1.0, .15];
    final gradient = context.createLinearGradient(0, 0, w, 0);
    for (final (i, c) in _beam.indexed) {
      gradient.addColorStop(
          i / 3, _css(_toward(c, .62), edge[i] * strength).toDart);
    }
    final thick = math.max(2, h * .007);
    context
      ..fillStyle = gradient
      ..fillRect(0, y - thick / 2, w, thick);
  }

  void _drawFlood(
      web.CanvasRenderingContext2D context, double w, double h, double amount) {
    final gradient = context.createLinearGradient(0, 0, w, 0);
    for (final (i, c) in _beam.indexed) {
      gradient.addColorStop(i / 3, _css(_toward(c, .24), .94 * amount).toDart);
    }
    context
      ..fillStyle = gradient
      ..fillRect(0, 0, w, h);
  }

  void _drawSun(web.CanvasRenderingContext2D context, double w, double h,
      double line, int offsetUs) {
    final r = h * .036;
    final height = ballHeight(offsetUs) * h * .15;
    // 첫 박이 울리기 1초 전, 선 아래에서 떠오릅니다.
    final rise = ((offsetUs + 11000000) / 260000).clamp(0.0, 1.0);
    final squash = 1 + .32 * (1 - height / (r * 1.6)).clamp(0.0, 1.0);
    final y = line - height - r / squash + (1 - rise) * r * 3;
    final halo = context.createRadialGradient(w / 2, y, 0, w / 2, y, r * 5)
      ..addColorStop(0, _css(_white, .55).toDart)
      ..addColorStop(.4, _css(_beam[1], .22).toDart)
      ..addColorStop(1, _css(_beam[1], 0).toDart);
    context
      ..save()
      ..beginPath()
      ..rect(0, 0, w, line)
      ..clip()
      ..fillStyle = halo
      ..fillRect(w / 2 - r * 5, y - r * 5, r * 10, r * 10)
      ..beginPath()
      ..ellipse(w / 2, y, r * squash, r / squash, 0, 0, math.pi * 2)
      ..fillStyle = _css(_white)
      ..fill()
      ..restore();
  }

  void _drawDigits(web.CanvasRenderingContext2D context, PipScene scene,
      int now, double w, double h, double line, double pulse, bool dark) {
    final beat = scene.beatAtUs - now;
    final view = countdownText(scene.openAtUs - now, beat,
        nowUs: now + scene.clockOffsetUs);
    final counting = beat > 0 && beat <= 10000000;
    // 해가 튀는 동안에는 지나갈 자리를 비워 둡니다.
    final make = ((12000000 - beat) / 1000000).clamp(0.0, 1.0);
    final ease = beat <= 0 ? 0.0 : make * make * (3 - 2 * make);
    final top = h * (.10 - .01 * ease);
    final bottom = h * .72 + (line - h * .225 - h * .72) * ease;
    final weight =
        counting ? math.min(1000, view.weight + 90 * pulse) : view.weight;
    context
      ..font = '${weight.round()} 100px AllClearDigits, system-ui, sans-serif'
      ..fillStyle = dark ? _css(_ink) : _css(_white);
    // 캔버스는 글자 폭을 이름으로만 고를 수 있습니다.
    context['fontStretch'] = switch (view.width) {
      > 145 => 'ultra-expanded',
      > 134 => 'extra-expanded',
      > 118 => 'expanded',
      > 106 => 'semi-expanded',
      > 92 => 'normal',
      > 80 => 'semi-condensed',
      _ => 'condensed',
    }
        .toJS;
    final box = context.measureText(view.text);
    final tall = box.actualBoundingBoxAscent + box.actualBoundingBoxDescent;
    if (tall <= 0) return;
    final scale = math.min((bottom - top) / tall, w * .88 / box.width) *
        (1 + .045 * pulse);
    context
      ..save()
      ..translate(w / 2, (top + bottom) / 2)
      ..scale(scale, scale)
      ..fillText(view.text, 0,
          (box.actualBoundingBoxAscent - box.actualBoundingBoxDescent) / 2)
      ..restore();
  }

  /// 한 줄에 들어가지 않는 제목은 줄여 씁니다.
  static String _caption(
      web.CanvasRenderingContext2D context, String text, double width) {
    if (context.measureText(text).width <= width) return text;
    final letters = text.characters;
    for (var n = letters.length - 1; n > 0; n--) {
      final cut = '${letters.take(n).toString().trimRight()}…';
      if (context.measureText(cut).width <= width) return cut;
    }
    return '';
  }

  void _closed() {
    _timer?.cancel();
    _timer = null;
    _video?.remove();
    _video = null;
    _window = null;
    _canvas = null;
    _active.value = false;
  }

  @override
  void update(PipScene scene) => _scene = scene;

  // 브라우저의 작은 창은 따로 그린 화면이라 줄어드는 자리가 없습니다.
  @override
  void setSource(Rect rect) {}

  // 브라우저는 사용자가 직접 누른 순간에만 작은 창을 허락합니다.
  @override
  void setAutoEnter(bool enabled, PipScene? scene) {
    if (scene != null) _scene = scene;
  }

  @override
  Future<void> exit() async {
    _window?.close();
    if (_video != null && web.document.pictureInPictureElement != null) {
      try {
        await web.document.exitPictureInPicture().toDart;
      } catch (_) {}
    }
    _closed();
  }
}
