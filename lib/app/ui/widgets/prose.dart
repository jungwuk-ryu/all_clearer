import 'package:flutter/widgets.dart';

/// 어절 단위로 줄을 바꾸는 글.
///
/// 플러터는 한글을 글자마다 끊을 수 있다고 보고 "확인해 두세 / 요."처럼 낱말 가운데서
/// 줄을 바꿉니다. 두 줄이 넘을 수 있는 글은 모두 이것으로 적습니다.
class Prose extends StatelessWidget {
  const Prose(
    this.text, {
    super.key,
    required this.style,
    this.textAlign,
    this.maxLines,
  });

  final String text;
  final TextStyle style;
  final TextAlign? textAlign;
  final int? maxLines;

  @override
  Widget build(BuildContext context) => Text(
        keepWords(text),
        semanticsLabel: text,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
        style: style,
      );
}

/// 공연 이름.
///
/// '서울', '2일차'처럼 끝에 적힌 말이 중요해서 쉽게 자르지 않습니다. [maxLines]줄에
/// 다 들어가지 않으면 글자를 조금씩 줄여 보고, 그래도 넘칠 때만 줄임표를 답니다.
class TitleText extends StatelessWidget {
  const TitleText(
    this.text, {
    super.key,
    required this.style,
    this.maxLines = 2,
  });

  final String text;
  final TextStyle style;
  final int maxLines;

  /// 이보다 작게 줄이지는 않습니다.
  static const _least = .72;
  static const _step = .07;

  @override
  Widget build(BuildContext context) {
    final words = keepWords(text);
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(builder: (context, box) {
      final painter = TextPainter(
          textDirection: TextDirection.ltr,
          textScaler: scaler,
          maxLines: maxLines);
      var style = this.style;
      for (var size = 1.0; size >= _least; size -= _step) {
        style = this.style.copyWith(fontSize: this.style.fontSize! * size);
        painter
          ..text = TextSpan(text: words, style: style)
          ..layout(maxWidth: box.maxWidth);
        if (!painter.didExceedMaxLines) break;
      }
      painter.dispose();
      return Text(
        words,
        semanticsLabel: text,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    });
  }
}

/// 자리가 모자라면 줄임표 대신 글자를 줄여서 다 보이는 한 줄.
///
/// 버튼의 이름처럼 끝이 잘리면 뜻을 잃는 글에 씁니다. 기기에서 글자를 키웠을 때
/// "잡았…"이 되지 않게 합니다.
class OneLine extends StatelessWidget {
  const OneLine(
    this.text, {
    super.key,
    required this.style,
    this.alignment = Alignment.center,
  });

  final String text;
  final TextStyle style;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: alignment,
        child: Text(text, maxLines: 1, softWrap: false, style: style),
      );
}

/// 낱말 안쪽에 폭이 없는 이음표(U+2060)를 넣어 띄어쓰기에서만 끊기게 합니다.
String keepWords(String text) =>
    text.replaceAllMapped(_inside, (m) => '${m[0]}\u2060');

final _inside =
    RegExp(r'[가-힣](?=\S)|\S(?=[가-힣])', unicode: true);
