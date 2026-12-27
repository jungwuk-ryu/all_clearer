import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../data/ticket.dart';
import '../../services/services.dart';
import '../design/layout.dart';
import '../design/tokens.dart';
import '../page_frame.dart';
import '../widgets/pressable.dart';
import '../widgets/sheet.dart';
import '../widgets/stub_card.dart';
import 'stub_sheet.dart';
import '../widgets/prose.dart';

/// 티켓북 탭. 잡은 표와 놓친 표가 함께 쌓입니다.
class BookView extends StatelessWidget {
  const BookView({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context).store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final stubs = store.stubs;
        return PageFrame(
          title: '티켓북',
          subtitle: stubs.isEmpty ? null : '뜯은 티켓이 차곡차곡 쌓여요.',
          maxWidth:
              AppLayout.of(context).isBook ? double.infinity : PageFrame.tab,
          children: [
            if (stubs.isEmpty) const _Empty() else ...[
              _Stats(stubs: stubs),
              const SizedBox(height: 20),
              _Grid(stubs: stubs),
            ],
          ],
        );
      },
    );
  }
}

class _Stats extends StatelessWidget {
  const _Stats({required this.stubs});

  final List<Stub> stubs;

  @override
  Widget build(BuildContext context) {
    final won = stubs.where((s) => s.success).length;
    final rate = (won / stubs.length * 100).round();
    return Row(
      children: [
        _stat(context, '$won', '잡은 표'),
        _stat(context, '${stubs.length}', '도전'),
        _stat(context, '$rate%', '성공률'),
      ],
    );
  }

  Widget _stat(BuildContext context, String value, String label) {
    final colors = AppColors.of(context);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OneLine(value,
              alignment: Alignment.centerLeft,
              style: AppText.digits(38,
                  weight: 740, width: 104, color: colors.text)),
          Text(label, style: AppText.caption.copyWith(color: colors.textDim)),
        ],
      ),
    );
  }
}

class _Grid extends StatelessWidget {
  const _Grid({required this.stubs});

  final List<Stub> stubs;

  static const _gap = 14.0;

  /// 표 한 장이 읽기 좋은 가장 작은 폭.
  static const _narrow = 128.0;

  static int _fit(double width) =>
      math.max(1, ((width + _gap) / (_narrow + _gap)).floor());

  static double _share(double width, int columns) =>
      (width - _gap * (columns - 1)) / columns;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        if (!AppLayout.of(context).isBook) {
          return _cards(
              context, stubs, _share(box.maxWidth, box.maxWidth < 560 ? 2 : 4));
        }
        // 접힌 자리에 표가 걸리지 않게 양쪽 면에 나눠 놓습니다. 줄은 그대로 이어집니다.
        final sizes = FoldSpread.sizes(context);
        final right = box.maxWidth - sizes.left - sizes.gutter;
        final a = _fit(sizes.left), b = _fit(right);
        final width = math.min(_share(sizes.left, a), _share(right, b));
        List<Stub> side(bool Function(int column) mine) => [
              for (final (i, stub) in stubs.indexed)
                if (mine(i % (a + b))) stub,
            ];
        return FoldSpread(
          left: _cards(context, side((c) => c < a), width),
          right: _cards(context, side((c) => c >= a), width),
        );
      });

  Widget _cards(BuildContext context, List<Stub> stubs, double width) => Wrap(
        spacing: _gap,
        runSpacing: _gap + 4,
        children: [
          for (final stub in stubs)
            Pressable(
              label: '${stub.title} 자세히 보기',
              onTap: () => showAppSheet<void>(context,
                  typing: true, builder: (_) => StubSheet(id: stub.id)),
              child: StubCard(stub: stub, width: width, compact: true),
            ),
        ],
      );
}

class _Empty extends StatelessWidget {
  const _Empty();

  static final _samples = [
    Stub(
      id: 'sample-a',
      title: '첫 번째 성공',
      place: '올클러',
      openedAtUs: DateTime.utc(2027, 1, 8, 11).microsecondsSinceEpoch,
      result: StubResult.success,
      color: 0xFF4F6BF0,
    ),
    Stub(
      id: 'sample-c',
      title: '아쉬웠던 날',
      place: '올클러',
      openedAtUs: DateTime.utc(2027, 1, 8, 11).microsecondsSinceEpoch,
      result: StubResult.miss,
      color: 0xFF8B6CF2,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final art = ExcludeSemantics(
      child: SizedBox(
        height: 236,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Transform.translate(
              offset: const Offset(52, 8),
              child: Transform.rotate(
                angle: .12,
                child: StubCard(stub: _samples[1], width: 138, compact: true),
              ),
            ),
            Transform.translate(
              offset: const Offset(-38, 0),
              child: Transform.rotate(
                angle: -.07,
                child: StubCard(stub: _samples[0], width: 146, compact: true),
              ),
            ),
          ],
        ),
      ),
    );
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('첫 표를 기다리고 있어요',
            style: AppText.title.copyWith(color: colors.text)),
        const SizedBox(height: 4),
        Prose(
          '오픈이 끝나면 티켓을 뜯어 여기에 모아요.\n잡은 표에는 해가 뜨고, 놓친 표에는 별이 떠요.',
          textAlign: TextAlign.center,
          style: AppText.body.copyWith(color: colors.textDim),
        ),
      ],
    );
    if (AppLayout.of(context).isBook) {
      return Padding(
        padding: const EdgeInsets.only(top: 26),
        child: FoldSpread(height: 236, left: art, right: Center(child: words)),
      );
    }
    return Column(
      children: [
        const SizedBox(height: 26),
        art,
        const SizedBox(height: 26),
        words,
      ],
    );
  }
}
