import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/time/time_source.dart';
import '../../data/sites.dart';
import '../../services/services.dart';
import '../design/app_icons.dart';
import '../design/tokens.dart';
import '../widgets/pressable.dart';
import '../widgets/sheet.dart';
import '../widgets/site_mark.dart';
import '../widgets/surfaces.dart';
import '../widgets/text_field.dart';
import '../widgets/prose.dart';

/// 예매처를 찾거나 주소를 직접 넣습니다.
class SitePicker extends StatefulWidget {
  const SitePicker({super.key, required this.services, this.clocksToo = false});

  final AppServices services;

  /// 표준시와 기기 시계도 고를 수 있게 할지.
  final bool clocksToo;

  static Future<TimeSource?> open(BuildContext context,
          {bool clocksToo = false}) =>
      showAppSheet<TimeSource>(
        context,
        full: true,
        typing: true,
        builder: (_) => SitePicker(
            services: AppScope.of(context), clocksToo: clocksToo),
      );

  @override
  State<SitePicker> createState() => _SitePickerState();
}

class _SitePickerState extends State<SitePicker> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _pick(TimeSource source) {
    if (source is SiteSource) widget.services.store.touchSite(source);
    Navigator.pop(context, source);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final query = _query.text.trim();
    final found = searchSites(query);
    final typed = query.contains('.') ? SiteSource.tryParse(query) : null;
    final source = typed == null ? null : currentSource(typed);
    final custom = found.any((s) => s.source == source) ? null : source;
    final store = widget.services.store;
    return SheetScaffold(
      title: '어디서 예매하나요?',
      expand: true,
      children: [
        AppTextField(
          controller: _query,
          hint: '이름이나 주소로 찾기',
          icon: AppIcons.search,
          keyboardType: TextInputType.url,
          autocorrect: false,
          action: TextInputAction.done,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) {
            final first = custom ?? found.firstOrNull?.source;
            if (query.isNotEmpty && first != null) _pick(first);
          },
        ),
        const SizedBox(height: 18),
        if (custom != null) ...[
          RowGroup(children: [
            ListRow(
              leading: SiteMark(custom),
              title: custom.authority,
              subtitle: '이 주소의 서버 시계를 써요',
              showCaret: true,
              onTap: () => _pick(custom),
            ),
          ]),
          const SizedBox(height: 18),
        ],
        if (query.isEmpty) ...[
          if (store.recentSites.isNotEmpty) ...[
            _title(colors, '최근'),
            SiteGrid(
              sources: store.recentSites.take(8).toList(),
              onTap: _pick,
              onLongPress: (s) => setState(() => store.forgetSite(s)),
            ),
            const SizedBox(height: 22),
          ],
          for (final category in TicketCategory.values)
            if (sites.any((s) => s.category == category)) ...[
              _title(colors, category.label),
              SiteGrid(
                sources: [
                  for (final s in sites)
                    if (s.category == category) s.source,
                ],
                onTap: _pick,
              ),
              const SizedBox(height: 22),
            ],
          if (widget.clocksToo) ...[
            _title(colors, '시계'),
            RowGroup(
              children: [
                ListRow(
                  leading: const SiteMark(StandardSource()),
                  title: '한국 표준시',
                  subtitle: '여러 시간 서버의 합의로 구한 시각',
                  onTap: () => _pick(const StandardSource()),
                ),
                ListRow(
                  leading: const SiteMark(DeviceSource()),
                  title: '내 기기 시계',
                  subtitle: '설정에 맞춰진 시각',
                  onTap: () => _pick(const DeviceSource()),
                ),
              ],
            ),
          ],
          const SizedBox(height: 4),
          Prose(
            '목록에 없는 곳은 주소를 그대로 붙여넣으세요. 학교 수강신청 페이지도 돼요.',
            style: AppText.caption.copyWith(color: colors.textFaint),
          ),
        ] else if (found.isNotEmpty)
          SiteGrid(sources: [for (final s in found) s.source], onTap: _pick)
        else if (custom == null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: Column(
              children: [
                Text('찾는 곳이 없어요',
                    style: AppText.heading.copyWith(color: colors.text)),
                const SizedBox(height: 4),
                Prose(
                  '주소창의 주소를 붙여넣어 보세요.\n예: ticket.example.com',
                  textAlign: TextAlign.center,
                  style: AppText.body.copyWith(color: colors.textDim),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _title(AppColors colors, String text) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 12),
        child: Text(text, style: AppText.label.copyWith(color: colors.textDim)),
      );
}

/// 예매처 이름표를 줄 맞춰 늘어놓습니다.
class SiteGrid extends StatelessWidget {
  const SiteGrid({
    super.key,
    required this.sources,
    required this.onTap,
    this.onLongPress,
    this.trailing,
  });

  final List<TimeSource> sources;
  final ValueChanged<TimeSource> onTap;
  final ValueChanged<SiteSource>? onLongPress;

  /// 마지막 칸에 넣을 것.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final columns = (box.maxWidth / 86).floor().clamp(3, 10);
          final width = box.maxWidth / columns;
          return Wrap(
            runSpacing: 16,
            children: [
              for (final source in sources)
                SizedBox(
                  width: width,
                  child: SiteTile(
                    source: source,
                    onTap: () => onTap(source),
                    onLongPress: onLongPress != null && source is SiteSource
                        ? () => onLongPress!(source)
                        : null,
                  ),
                ),
              if (trailing != null) SizedBox(width: width, child: trailing),
            ],
          );
        },
      );
}

class SiteTile extends StatelessWidget {
  const SiteTile({
    super.key,
    required this.source,
    required this.onTap,
    this.onLongPress,
  });

  final TimeSource source;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        onLongPress: onLongPress,
        label: nameOfSource(source),
        scale: .92,
        child: TileLabel(
          mark: SiteMark(source, size: 54),
          text: nameOfSource(source),
        ),
      );
}

/// 이름표 밑에 이름.
class TileLabel extends StatelessWidget {
  const TileLabel({super.key, required this.mark, required this.text});

  final Widget mark;
  final String text;

  /// 이름이 칸보다 길면 글자를 줄이되, 기기에서 키우지 않은 크기까지만 줄입니다.
  static double _least(BuildContext context) =>
      .92 / math.max(.92, MediaQuery.textScalerOf(context).scale(1));

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          mark,
          const SizedBox(height: 7),
          Padding(
            // 이름끼리 붙으면 어디까지가 한 이름인지 알 수 없습니다.
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: LayoutBuilder(
              builder: (context, box) => FittedBox(
                fit: BoxFit.scaleDown,
                child: ConstrainedBox(
                  // 직접 지은 이름은 얼마나 길지 모르니, 그래도 모자라면 자릅니다.
                  constraints: BoxConstraints(
                      maxWidth: box.maxWidth / _least(context)),
                  child: Text(
                    // 좁은 칸에서는 학교 이름만으로도 충분합니다.
                    text.replaceFirst(RegExp(r' (수강신청|포털)$'), ''),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.tiny
                        .copyWith(color: AppColors.of(context).textDim),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
}

/// 목록에 더하기 칸.
class AddTile extends StatelessWidget {
  const AddTile({super.key, required this.text, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Pressable(
      onTap: onTap,
      label: text,
      scale: .92,
      child: TileLabel(
        text: text,
        mark: Container(
          width: 54,
          height: 54,
          decoration: ShapeDecoration(
            color: colors.fill,
            shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(54 * .36)),
          ),
          child: Icon(AppIcons.search, size: 22, color: colors.textDim),
        ),
      ),
    );
  }
}
