/// 신호와 작은 창을 쓰는 화면.
abstract interface class Performer {
  /// 위에 있던 화면이 내려가서 다시 맨 앞에 섰습니다.
  void onSpotlight();
}

/// 신호와 작은 창은 하나뿐이라 한 번에 한 화면만 쓸 수 있습니다.
///
/// 넓은 화면에서는 카운트다운을 켜 둔 채로 연습이나 다른 시계를 열 수 있습니다. 새로
/// 열린 화면이 신호를 가져가고, 닫히면 그 아래 화면이 이어받습니다.
class Spotlight {
  final List<Performer> _stack = [];

  /// 카운트다운이나 연습이 하나라도 돌고 있는지.
  bool get isBusy => _stack.isNotEmpty;

  bool has(Performer performer) =>
      _stack.isNotEmpty && identical(_stack.last, performer);

  void take(Performer performer) => _stack
    ..remove(performer)
    ..add(performer);

  void leave(Performer performer) {
    final front = has(performer);
    _stack.remove(performer);
    if (front && _stack.isNotEmpty) _stack.last.onSpotlight();
  }
}
