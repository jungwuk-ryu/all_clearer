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

/// 낱말 안쪽에 폭이 없는 이음표(U+2060)를 넣어 띄어쓰기에서만 끊기게 합니다.
String keepWords(String text) =>
    text.replaceAllMapped(_inside, (m) => '${m[0]}\u2060');

final _inside =
    RegExp(r'[가-힣](?=\S)|\S(?=[가-힣])', unicode: true);
