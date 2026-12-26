import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/ticket.dart';
import '../../services/services.dart';
import '../design/app_icons.dart';
import '../widgets/buttons.dart';
import '../widgets/controls.dart';
import '../widgets/sheet.dart';
import '../widgets/stub_card.dart';
import '../widgets/text_field.dart';
import '../widgets/toast.dart';

/// 티켓북의 한 장을 크게 봅니다.
class StubSheet extends StatefulWidget {
  const StubSheet({super.key, required this.id});

  final String id;

  @override
  State<StubSheet> createState() => _StubSheetState();
}

class _StubSheetState extends State<StubSheet> {
  final _card = GlobalKey();
  late final AppServices _services = AppScope.of(context);
  late final TextEditingController _memo =
      TextEditingController(text: _stub?.memo);

  Stub? get _stub =>
      _services.store.stubs.where((s) => s.id == widget.id).firstOrNull;

  @override
  void dispose() {
    _memo.dispose();
    super.dispose();
  }

  Future<void> _share() async {
    try {
      final boundary = _card.currentContext!.findRenderObject()!
          as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 4);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final Uint8List bytes = data!.buffer.asUint8List();
      await SharePlus.instance.share(ShareParams(
        files: [XFile.fromData(bytes, mimeType: 'image/png')],
        fileNameOverrides: const ['ticket.png'],
      ));
    } catch (error) {
      debugPrint('share: $error');
      if (mounted) {
        showToast(context, '이미지를 만들지 못했어요',
            icon: AppIcons.warningCircleFill);
      }
    }
  }

  Future<void> _delete(Stub stub) async {
    final navigator = Navigator.of(context);
    final yes = await confirm(
      context,
      title: '이 티켓을 버릴까요?',
      message: '티켓북에서 사라지고 되돌릴 수 없어요.',
      action: '버리기',
    );
    if (!yes) return;
    navigator.pop();
    _services.store.removeStub(stub.id);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _services.store,
        builder: (context, _) {
          final stub = _stub;
          if (stub == null) return const SizedBox.shrink();
          return SheetScaffold(
            title: stub.success ? '잡은 표' : '놓친 표',
            leading: null,
            footer: Row(
              children: [
                Expanded(
                  child: AppButton('이미지로 공유',
                      icon: AppIcons.share, onTap: _share),
                ),
                const SizedBox(width: 10),
                AppButton('버리기',
                    kind: ButtonKind.danger,
                    expand: false,
                    onTap: () => _delete(stub)),
              ],
            ),
            children: [
              const SizedBox(height: 6),
              Center(
                child: RepaintBoundary(
                  key: _card,
                  child: StubCard(stub: stub, width: 232),
                ),
              ),
              const SizedBox(height: 26),
              Segmented<StubResult>(
                value: stub.result,
                items: const {
                  StubResult.success: '잡았어요',
                  StubResult.miss: '놓쳤어요',
                },
                onChanged: (r) =>
                    _services.store.saveStub(stub.copyWith(result: r)),
              ),
              const SizedBox(height: 12),
              AppTextField(
                controller: _memo,
                hint: '좌석, 함께 간 사람, 그날의 기분',
                icon: AppIcons.note,
                minLines: 1,
                maxLines: 4,
                maxLength: 200,
                onChanged: (text) =>
                    _services.store.saveStub(_stub!.copyWith(memo: text)),
              ),
            ],
          );
        },
      );
}
