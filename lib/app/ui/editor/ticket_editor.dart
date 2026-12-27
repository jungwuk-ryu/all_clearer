import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/parse/notice_parser.dart';
import '../../core/time/time_source.dart';
import '../../core/timing/golden_timing.dart';
import '../../core/timing/kst.dart';
import '../../core/timing/opening.dart';
import '../../data/sites.dart';
import '../../data/ticket.dart';
import '../../services/reminders.dart';
import '../../services/services.dart';
import '../design/app_icons.dart';
import '../design/tokens.dart';
import '../live/golden_sheet.dart';
import '../widgets/buttons.dart';
import '../widgets/controls.dart';
import '../widgets/pressable.dart';
import '../widgets/sheet.dart';
import '../widgets/site_mark.dart';
import '../widgets/surfaces.dart';
import '../widgets/text_field.dart';
import '../widgets/toast.dart';
import 'date_strip.dart';
import 'site_picker.dart';
import 'time_wheel.dart';
import '../widgets/prose.dart';

/// 티켓을 만들거나 고칩니다.
class TicketEditor extends StatefulWidget {
  const TicketEditor({
    super.key,
    required this.services,
    this.ticket,
    this.draft,
    this.source,
    this.pasted,
    this.pasteNow = false,
  });

  final AppServices services;

  /// 고칠 티켓. 비어 있으면 새로 만듭니다.
  final Ticket? ticket;

  /// 미리 채워 둘 내용. 저장하기 전까지는 어디에도 남지 않습니다.
  final Ticket? draft;
  final TimeSource? source;

  /// 미리 붙여넣은 공지.
  final String? pasted;

  /// 열리자마자 클립보드를 읽습니다.
  final bool pasteNow;

  static Future<Ticket?> open(
    BuildContext context, {
    Ticket? ticket,
    Ticket? draft,
    TimeSource? source,
    String? pasted,
    bool pasteNow = false,
  }) =>
      showAppSheet<Ticket>(
        context,
        full: true,
        typing: true,
        builder: (_) => TicketEditor(
          services: AppScope.of(context),
          ticket: ticket,
          draft: draft,
          source: source,
          pasted: pasted,
          pasteNow: pasteNow,
        ),
      );

  @override
  State<TicketEditor> createState() => _TicketEditorState();
}

/// 얼마나 자주 열리는지. null이면 한 번.
typedef _Every = RepeatUnit?;

class _TicketEditorState extends State<TicketEditor> {
  late final _nowUs = widget.services.nowUs();
  late final DateTime _today = () {
    final t = instantOf(_nowUs).inKst;
    return kst(t.year, t.month, t.day);
  }();

  final _title = TextEditingController();
  final _notice = TextEditingController();
  TimeSource? _source;
  _Every _every;
  late DateTime _date = _today.add(const Duration(days: 1));

  /// 0시부터 센 초.
  int _time = 20 * 3600;
  OpenStyle? _style;
  TicketCategory? _category;
  String? _url;
  late Set<int> _reminders = widget.services.store.settings.reminders;

  List<NoticeOpening> _found = const [];
  bool _guessed = false;
  bool _captcha = false;
  bool _typing = false;

  bool get _isNew => widget.ticket == null;

  @override
  void initState() {
    super.initState();
    final ticket = widget.ticket ?? widget.draft;
    _source = ticket?.source ?? widget.source;
    if (ticket != null) {
      _title.text = ticket.title;
      _style = ticket.style;
      _category = ticket.category;
      _url = ticket.url;
      _reminders = ticket.reminders;
      _captcha = ticket.captcha;
      switch (ticket.opening) {
        case final OnceOpening o:
          _setInstant(instantOf(o.atUs));
        case final RepeatOpening r:
          _every = r.unit;
          _time = r.second;
      }
    }
    if (widget.pasted != null) _read(widget.pasted!);
    if (widget.pasteNow) _paste();
  }

  @override
  void dispose() {
    _title.dispose();
    _notice.dispose();
    super.dispose();
  }

  void _setInstant(DateTime at) {
    final t = at.inKst;
    _date = kst(t.year, t.month, t.day);
    _time = t.hour * 3600 + t.minute * 60 + t.second;
    _every = null;
  }

  DateTime get _instant => _date.add(Duration(seconds: _time));

  bool get _past => _every == null && _instant.epochUs <= _nowUs;

  Site? get _site {
    final s = _source;
    return s is SiteSource ? siteForHost(s.host) : null;
  }

  // ── 붙여넣기 ──

  Future<void> _paste() async {
    String? text;
    try {
      text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } catch (_) {
      // 브라우저가 클립보드를 막으면 직접 붙여넣을 칸을 엽니다.
    }
    if (!mounted) return;
    if (text == null || text.trim().isEmpty) {
      setState(() => _typing = true);
      return;
    }
    _apply(text);
  }

  void _apply(String text) {
    var ok = false;
    setState(() => ok = _read(text));
    if (ok) {
      HapticFeedback.lightImpact();
      return;
    }
    setState(() => _typing = true);
    showToast(context, '글에서 오픈 시각을 찾지 못했어요',
        icon: AppIcons.warningCircleFill);
  }

  /// 공지를 읽어 칸을 채웁니다. 하나도 찾지 못하면 false.
  bool _read(String text) {
    final notice = parseNotice(text, now: instantOf(_nowUs));
    if (notice.isEmpty) return false;
    if (notice.title != null) _title.text = notice.title!;
    if (notice.source != null) {
      _source = notice.source;
      _style = notice.site?.style ?? _style;
    }
    _category = notice.category ?? _category;
    if (notice.url != null) _url = '${notice.url}';
    _captcha = notice.captcha;
    _found = notice.openings.take(4).toList();
    if (_found.isNotEmpty) _choose(_found.first);
    _typing = false;
    return true;
  }

  void _choose(NoticeOpening opening) {
    _setInstant(opening.at);
    _guessed = opening.guessed;
  }

  // ── 저장 ──

  Future<void> _save() async {
    final source = _source;
    if (source == null) return;
    final services = widget.services;
    final every = _every;
    final opening = every == null
        ? OnceOpening.at(_instant)
        : RepeatOpening(every, _time % every.seconds);
    final base = widget.ticket ??
        widget.draft ??
        Ticket(
          id: 't${DateTime.now().microsecondsSinceEpoch}',
          title: '',
          source: source,
          opening: opening,
          createdAtUs: _nowUs,
        );
    final ticket = base.copyWith(
      title: _title.text.trim(),
      source: source,
      opening: opening,
      style: _style ?? _site?.style,
      category: _category ?? _site?.category ?? TicketCategory.etc,
      url: _url,
      clearUrl: _url == null || _url!.trim().isEmpty,
      reminders: _reminders,
      captcha: _captcha,
    );
    services.store.saveTicket(ticket);
    if (source is SiteSource) services.store.touchSite(source);
    Navigator.pop(context, ticket);
    if (_isNew && _reminders.isNotEmpty) {
      await services.reminders.requestPermission();
      services.reminders.sync(services.store.tickets);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return SheetScaffold(
      title: _isNew ? '새 티켓' : '티켓 고치기',
      expand: true,
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_past)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Prose('이미 지난 시각이에요. 날짜와 시각을 확인해 주세요.',
                  style: AppText.caption.copyWith(color: colors.warn)),
            ),
          AppButton(
            _source == null
                ? '예매처를 골라 주세요'
                : _isNew
                    ? '티켓 만들기'
                    : '고친 내용 저장',
            onTap: _source == null || _past ? null : _save,
          ),
        ],
      ),
      children: [
        if (_isNew && widget.draft == null) ...[
          _pasteBox(colors),
          const SizedBox(height: 26),
        ],
        const SectionTitle('어디서'),
        _sites(colors),
        const SizedBox(height: 26),
        const SectionTitle('언제'),
        Segmented<_Every>(
          value: _every,
          items: const {
            null: '한 번',
            RepeatUnit.day: '매일',
            RepeatUnit.hour: '매시',
            RepeatUnit.minute: '매분',
          },
          onChanged: (v) => setState(() {
            _every = v;
            if (v != null && v != RepeatUnit.day) _time %= v.seconds;
          }),
        ),
        const SizedBox(height: 14),
        if (_every == null) ...[
          DateStrip(
            today: _today,
            selected: _date,
            onChanged: (d) => setState(() {
              _date = d;
              _guessed = false;
            }),
          ),
          const SizedBox(height: 12),
        ],
        if (_every == null || _every == RepeatUnit.day) ...[
          SizedBox(
            height: 42 *
                MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.4),
            child: ListView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              children: [
                for (final hour in const [20, 10, 12, 14, 18, 19, 11, 9])
                  Padding(
                    padding: const EdgeInsets.only(right: 7),
                    child: ChoicePill(
                      '${two(hour)}:00',
                      digits: true,
                      selected: _time == hour * 3600,
                      onTap: () => setState(() {
                        _time = hour * 3600;
                        _guessed = false;
                      }),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        TimeWheel(
          seconds: _time,
          parts: switch (_every) {
            RepeatUnit.hour => const [WheelPart.minute, WheelPart.second],
            RepeatUnit.minute => const [WheelPart.second],
            _ => WheelPart.values,
          },
          onChanged: (s) => setState(() {
            _time = s;
            _guessed = false;
          }),
        ),
        if (_guessed)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Prose(
              '공지에 오전·오후나 연도가 없어 짐작했어요. 맞는지 확인해 주세요.',
              textAlign: TextAlign.center,
              style: AppText.caption.copyWith(color: colors.warn),
            ),
          ),
        const SizedBox(height: 26),
        const SectionTitle('무엇을'),
        AppTextField(
          controller: _title,
          hint: _hint,
          maxLength: 60,
          action: TextInputAction.done,
        ),
        const SizedBox(height: 26),
        const SectionTitle('더 자세히'),
        _details(colors),
        const SizedBox(height: 12),
      ],
    );
  }

  String get _hint => switch (_category ?? _site?.category) {
        TicketCategory.school => '예: 2학기 수강신청',
        TicketCategory.sports => '예: 한국시리즈 1차전',
        TicketCategory.booking => '예: 주말 예약',
        TicketCategory.shopping => '예: 한정판 발매',
        _ => '예: 콘서트 일반예매',
      };

  Widget _captchaNote(AppColors colors) =>
      Prose('보안문자가 나오는 예매예요. 준비물에 넣어 둘게요.',
          style: AppText.caption.copyWith(color: colors.textDim));

  Widget _pasteBox(AppColors colors) {
    if (_found.length > 1) {
      return Panel(
        color: colors.fill,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Prose('오픈이 여러 번이에요. 어느 쪽을 노리나요?',
                style: AppText.label.copyWith(color: colors.textDim)),
            const SizedBox(height: 10),
            for (final opening in _found) _choice(colors, opening),
            if (_captcha) ...[
              const SizedBox(height: 4),
              _captchaNote(colors),
            ],
          ],
        ),
      );
    }
    if (_found.length == 1) {
      return Panel(
        color: colors.ready.withValues(alpha: .12),
        padding: const EdgeInsets.fromLTRB(16, 13, 10, 13),
        child: Row(
          children: [
            Icon(AppIcons.checkCircleFill, size: 20, color: colors.ready),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Prose('공지에서 찾은 내용으로 채웠어요',
                      style: AppText.label.copyWith(color: colors.text)),
                  if (_captcha) ...[
                    const SizedBox(height: 2),
                    _captchaNote(colors),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    }
    return Panel(
      color: colors.fill,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('예매 공지가 있나요?',
              style: AppText.bodyStrong.copyWith(color: colors.text)),
          const SizedBox(height: 2),
          Prose('글을 통째로 복사해 붙여넣으면 제목, 예매처, 시각을 알아서 채워요.',
              style: AppText.caption.copyWith(color: colors.textDim)),
          const SizedBox(height: 12),
          if (_typing) ...[
            AppTextField(
              controller: _notice,
              hint: '여기에 공지를 붙여넣으세요',
              minLines: 3,
              maxLines: 6,
              keyboardType: TextInputType.multiline,
            ),
            const SizedBox(height: 10),
            AppButton('이 글로 채우기', compact: true, onTap: () {
              if (_notice.text.trim().isNotEmpty) _apply(_notice.text);
            }),
          ] else
            AppButton('공지 붙여넣기',
                compact: true, icon: AppIcons.clipboard, onTap: _paste),
        ],
      ),
    );
  }

  Widget _choice(AppColors colors, NoticeOpening opening) {
    final selected = opening.at == _instant && _every == null;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Pressable(
        haptic: true,
        selected: selected,
        onTap: () => setState(() => _choose(opening)),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: ShapeDecoration(
            color: selected ? colors.text : colors.surface,
            shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(16)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Prose(
                  opening.label ?? '예매 오픈',
                  style: AppText.bodyStrong.copyWith(
                      color: selected ? colors.background : colors.text),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${friendlyDate(opening.at, now: instantOf(_nowUs))} '
                '${clockLabel(opening.at)}',
                style: AppText.caption.copyWith(
                  color: selected
                      ? colors.background.withValues(alpha: .72)
                      : colors.textDim,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sites(AppColors colors) {
    final store = widget.services.store;
    final selected = _source;
    final featured = <TimeSource>{
      ?selected,
      ...store.recentSites.take(3),
      for (final s in sites)
        if (s.featured) s.source,
    }.take(8).toList();
    return LayoutBuilder(builder: (context, box) {
      // 날짜까지 한눈에 들어오도록 한 줄만 씁니다.
      final columns = math.max(5, (box.maxWidth / 86).floor());
      final width = box.maxWidth / columns;
      final shown = featured.take(columns - 1);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final source in shown)
            SizedBox(
              width: width,
              child: Pressable(
                haptic: true,
                scale: .92,
                selected: source == selected,
                label: nameOfSource(source),
                onTap: () => setState(() => _pick(source)),
                child: TileLabel(
                  text: nameOfSource(source),
                  mark: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      AnimatedOpacity(
                        duration: Motion.quick,
                        opacity:
                            selected == null || source == selected ? 1 : .38,
                        child: SiteMark(source, size: 54),
                      ),
                      if (source == selected)
                        Positioned(
                          right: -5,
                          bottom: -5,
                          child: Container(
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: colors.raised,
                            ),
                            child: Icon(AppIcons.checkCircleFill,
                                size: 21, color: colors.accent),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          SizedBox(
            width: width,
            child: AddTile(
              text: '더 찾기',
              onTap: () async {
                final source = await SitePicker.open(context, clocksToo: true);
                if (source != null && mounted) setState(() => _pick(source));
              },
            ),
          ),
        ],
      );
    });
  }

  void _pick(TimeSource source) {
    if (source == _source) return;
    _source = source;
    // 여는 방식과 종류는 예매처를 따라갑니다. 주소는 다른 곳의 것이면 버립니다.
    _style = _site?.style;
    _category = _site?.category;
    final host = Uri.tryParse(_url ?? '')?.host ?? '';
    if (source is SiteSource && !(_site?.matchesHost(host) ?? false)) {
      _url = null;
    }
  }

  Widget _details(AppColors colors) {
    final style = _style ?? _site?.style ?? Ticket.defaultStyle;
    String remind() => _reminders.isEmpty
        ? '받지 않음'
        : ([..._reminders]..sort((a, b) => b.compareTo(a)))
            .map((m) => '${reminderLabel(m)} 전')
            .join(', ');
    return RowGroup(
      children: [
        ListRow(
          title: '여는 방식',
          subtitle: style.label,
          showCaret: true,
          onTap: () => showAppSheet<void>(
            context,
            builder: (context) => SheetScaffold(
              title: '어떻게 열리나요?',
              children: [
                for (final option in OpenStyle.values) ...[
                  StyleOption(
                    style: option,
                    selected: option == style,
                    onTap: () {
                      setState(() => _style = option);
                      Navigator.pop(context);
                    },
                  ),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 4),
                Prose(
                  '일찍 눌렀을 때 잃는 시간이 달라서, 신호가 울리는 순간을 여기에 맞춰 옮겨요. '
                  '잘 모르겠으면 그대로 두세요.',
                  style: AppText.caption.copyWith(color: colors.textDim),
                ),
              ],
            ),
          ),
        ),
        if (Reminders.isSupported)
          ListRow(
            title: '알림',
            subtitle: remind(),
            showCaret: true,
            onTap: () => showAppSheet<void>(
              context,
              builder: (_) => ReminderSheet(
                value: _reminders,
                onChanged: (v) => setState(() => _reminders = v),
              ),
            ),
          ),
        ListRow(
          title: '예매 페이지',
          subtitle: _url ?? _site?.link.host ?? '예매처 첫 화면',
          showCaret: true,
          onTap: () async {
            final next = await showAppSheet<String>(
              context,
              typing: true,
              builder: (_) => _UrlSheet(initial: _url ?? ''),
            );
            if (next != null) {
              setState(() => _url = next.isEmpty ? null : next);
            }
          },
        ),
      ],
    );
  }
}

/// 몇 분 전에 알릴지 고릅니다.
class ReminderSheet extends StatefulWidget {
  const ReminderSheet(
      {super.key, required this.value, required this.onChanged});

  final Set<int> value;
  final ValueChanged<Set<int>> onChanged;

  @override
  State<ReminderSheet> createState() => _ReminderSheetState();
}

class _ReminderSheetState extends State<ReminderSheet> {
  late Set<int> _value = widget.value;

  @override
  Widget build(BuildContext context) => SheetScaffold(
        title: '알림',
        children: [
          Prose(
            '여러 개를 골라도 돼요. 알림을 누르면 바로 라이브 화면이 열려요.',
            style: AppText.body.copyWith(color: AppColors.of(context).textDim),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final minutes in const [3, 5, 10, 30, 60, 1440])
                ChoicePill(
                  '${reminderLabel(minutes)} 전',
                  selected: _value.contains(minutes),
                  onTap: () {
                    setState(() => _value = _value.contains(minutes)
                        ? ({..._value}..remove(minutes))
                        : {..._value, minutes});
                    widget.onChanged(_value);
                  },
                ),
            ],
          ),
        ],
      );
}

class _UrlSheet extends StatefulWidget {
  const _UrlSheet({required this.initial});

  final String initial;

  @override
  State<_UrlSheet> createState() => _UrlSheetState();
}

class _UrlSheetState extends State<_UrlSheet> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _done() {
    final raw = _text.text.trim();
    final url = raw.isEmpty || raw.contains('://') ? raw : 'https://$raw';
    Navigator.pop(context, url);
  }

  @override
  Widget build(BuildContext context) => SheetScaffold(
        title: '예매 페이지',
        footer: AppButton('완료', onTap: _done),
        children: [
          Prose(
            '공연 상세 페이지 주소를 넣어 두면 라이브 화면에서 바로 열 수 있어요.',
            style: AppText.body.copyWith(color: AppColors.of(context).textDim),
          ),
          const SizedBox(height: 14),
          AppTextField(
            controller: _text,
            hint: 'https://',
            icon: AppIcons.link,
            autofocus: true,
            autocorrect: false,
            keyboardType: TextInputType.url,
            action: TextInputAction.done,
            onSubmitted: (_) => _done(),
          ),
        ],
      );
}
