import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';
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
    _loadFont(document);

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
    _loadFont(web.document);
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

  void _loadFont(web.Document document) {
    // 작은 창은 별개의 문서라 글꼴을 따로 알려줘야 합니다.
    final base = web.document.baseURI;
    final font = web.FontFace(
      'AllClearDigits',
      'url(${base}assets/assets/fonts/AllClearDigits.ttf)'.toJS,
      web.FontFaceDescriptors(weight: '100 1000', stretch: '25% 151%'),
    );
    font.load().toDart.then<void>((loaded) {
      document.fonts.add(loaded);
    }, onError: (Object _) {});
  }

  void _draw() {
    final canvas = _canvas;
    final scene = _scene;
    if (canvas == null || scene == null) return;
    final context =
        canvas.getContext('2d')! as web.CanvasRenderingContext2D;
    final w = canvas.width.toDouble();
    final h = canvas.height.toDouble();
    final now = MonotonicClock.instance.nowUs() + 12000;
    final left = scene.openAtUs - now;
    final beat = now - scene.beatAtUs;
    final open = beat >= 0;
    final energy = open ? 1.0 : (1 - left / 60000000).clamp(0.0, 1.0);

    final flash = open && beat < 2600000;
    context
      ..fillStyle = '#0b0c12'.toJS
      ..fillRect(0, 0, w, h);
    final glow = context.createLinearGradient(0, 0, w, 0)
      ..addColorStop(0, '#22d3f5')
      ..addColorStop(.36, '#4f6bf0')
      ..addColorStop(.7, '#8b6cf2')
      ..addColorStop(1, '#e6a3b3');
    final line = h * .80;
    context
      ..globalAlpha = flash ? 1 : .10 + .34 * energy
      ..fillStyle = glow
      ..fillRect(0, flash ? 0 : line - h * (.1 + .5 * energy), w,
          flash ? h : h * (.1 + .5 * energy))
      ..globalAlpha = 1
      ..fillStyle = (flash ? '#0b0c12' : '#ffffff').toJS
      ..fillRect(w * .06, line, w * .88, h * .008);

    final view = countdownText(left, scene.beatAtUs - now,
        nowUs: now + scene.clockOffsetUs);
    final size = h * view.scale * .62;
    context
      ..textAlign = 'center'
      ..textBaseline = 'middle'
      ..font = '${view.weight} ${size}px AllClearDigits, system-ui, sans-serif';
    context['fontStretch'] = (view.width > 110
            ? 'expanded'
            : view.width > 90
                ? 'normal'
                : 'condensed')
        .toJS;
    context.fillText(view.text, w / 2, h * .42, w * .9);

    // 선 위에서 튀는 공.
    final r = h * .035;
    final height = beat > -10000000 && !open ? ballHeight(beat) : 0.0;
    context
      ..beginPath()
      ..arc(w / 2, line - r - height * h * .16, r, 0, 6.2832)
      ..fill()
      ..font = '600 ${h * .085}px system-ui, sans-serif'
      ..globalAlpha = .72
      ..fillText(scene.title, w / 2, h * .915, w * .88)
      ..globalAlpha = 1;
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
