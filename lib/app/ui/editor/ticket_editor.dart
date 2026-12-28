import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/parse/notice_parser.dart';
import '../../core/parse/notice_seller.dart';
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
import '../settings/reminder_rows.dart';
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
    this.notice,
    this.pasteNow = false,
  });

  final AppServices services;

  /// 고칠 티켓. 비어 있으면 새로 만듭니다.
  final Ticket? ticket;

  /// 미리 채워 둘 내용. 저장하기 전까지는 어디에도 남지 않습니다.
  final Ticket? draft;
  final TimeSource? source;

  /// 다른 앱에서 보내온 글.
  final String? notice;

  /// 열리자마자 클립보드를 읽습니다.
  final bool pasteNow;

  static Future<Ticket?> open(
    BuildContext context, {
    Ticket? ticket,
    Ticket? draft,
    TimeSource? source,
    String? notice,
    bool pasteNow = false,
  }) async {
    final services = AppScope.of(context);
    final saved = await showAppSheet<Ticket>(
      context,
      full: true,
      typing: true,
      builder: (_) => TicketEditor(
        services: services,
        ticket: ticket,
        draft: draft,
        source: source,
        notice: notice,
        pasteNow: pasteNow,
      ),
    );
    if (saved != null &&
        saved.reminders.isNotEmpty &&
        saved.opening.remindable &&
        context.mounted) {
      unawaited(askForReminders(context, services));
    }
    return saved;
  }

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

  /// 붙여넣은 글에서 읽은 예매처와 주소. 손으로 다르게 고르면 그쪽을 따릅니다.
  TimeSource? _readSource;
  String? _readUrl;

  /// 붙여넣은 글에서 오픈 시각까지 찾았는지.
  bool _filled = false;

  /// 시각을 믿기 어려운 까닭. 손으로 고르면 사라집니다.
  String? _doubt;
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
    if (widget.pasteNow) _paste();
    if (widget.notice case final text?) {
      _notice.text = text;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _apply(text);
      });
    }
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

  Opening get _opening {
    final every = _every;
    return every == null
        ? OnceOpening.at(_instant)
        : RepeatOpening(every, _time % every.seconds);
  }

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
    final notice = parseNotice(text, now: instantOf(_nowUs));
    // 시각도 예매처도 없으면 공지가 아닙니다. 엉뚱한 글로 칸을 채우지 않습니다.
    final useful = notice.hasTime || notice.source != null;
    setState(() {
      _typing = !useful;
      if (useful) _fill(notice);
    });
    if (notice.hasTime) {
      HapticFeedback.lightImpact();
      return;
    }
    showToast(
      context,
      useful ? '오픈 시각은 글에 없어요. 직접 골라 주세요.' : '글에서 오픈 시각을 찾지 못했어요',
      icon: AppIcons.warningCircleFill,
    );
  }

  /// 공지에서 읽은 것으로 칸을 채웁니다.
  void _fill(Notice notice) {
    if (notice.title != null) _title.text = notice.title!;
    if (notice.seller case final seller?) _sellAt(seller);
    _category = notice.category ?? _category;
    _captcha = notice.captcha;
    _filled = notice.hasTime;
    _found = notice.openings.take(4).toList();
    if (_found.isNotEmpty) {
      _choose(_found.first);
    } else if (notice.repeat case final repeat?) {
      _every = repeat.unit;
      _time = repeat.second;
      _doubt = notice.repeatGuessed ? _guessed : null;
    }
  }

  static const _guessed = '글만으로는 분명하지 않아 짐작한 시각이에요. 맞는지 확인해 주세요.';

  void _sellAt(NoticeSeller seller) {
    final typed = _url != _readUrl;
    final moves = seller.source != _source;
    if (moves) _moveTo(seller.source);
    _readSource = _source;
    _readUrl = seller.url?.toString();
    // 손으로 적은 주소는 파는 곳이 바뀌지 않는 한 그대로 둡니다.
    if (!typed || moves && _url == null) _url = _readUrl;
  }

  /// 여는 방식은 예매처를 따라갑니다. 주소는 다른 곳의 것이면 버립니다.
  void _moveTo(TimeSource source) {
    _source = source;
    _style = _site?.style;
    if (source is! SiteSource) return;
    final host = Uri.tryParse(_url ?? '')?.host ?? '';
    if (host != source.host && !(_site?.matchesHost(host) ?? false)) {
      _url = null;
    }
  }

  void _choose(NoticeOpening opening) {
    _setInstant(opening.at);
    // 선예매와 일반예매를 다른 곳에서 팔기도 합니다.
    if (opening.seller case final seller? when _source == _readSource) {
      _sellAt(seller);
    }
    _doubt = opening.doubtful
        ? '오픈이 아니라 공연이나 마감 시각 같아요. 맞는지 확인해 주세요.'
        : opening.guessed
            ? _guessed
            : null;
  }

  /// 손으로 고른 시각은 의심하지 않습니다.
  void _pickTime(VoidCallback change) => setState(() {
        change();
        _doubt = null;
      });

  // ── 저장 ──

  void _save() {
    final source = _source;
    if (source == null) return;
    final services = widget.services;
    final opening = _opening;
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
      style: _style ?? _site?.style ?? Ticket.defaultStyle,
      category: _category ?? _site?.category ?? TicketCategory.etc,
      url: _url,
      clearUrl: _url == null || _url!.trim().isEmpty,
      reminders: _reminders,
      captcha: _captcha,
    );
    services.store.saveTicket(ticket);
    if (source is SiteSource) services.store.touchSite(source);
    Navigator.pop(context, ticket);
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
          // 고른 시각은 그대로 둡니다. 되풀이될 때 필요 없는 부분은 저장할 때 뗍니다.
          onChanged: (v) => setState(() => _every = v),
        ),
        const SizedBox(height: 14),
        if (_every == null) ...[
          DateStrip(
            today: _today,
            selected: _date,
            onChanged: (d) => _pickTime(() => _date = d),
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
                      onTap: () => _pickTime(() => _time = hour * 3600),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        TimeWheel(
          key: ValueKey(_every),
          seconds: _time,
          parts: switch (_every) {
            RepeatUnit.hour => const [WheelPart.minute, WheelPart.second],
            RepeatUnit.minute => const [WheelPart.second],
            _ => WheelPart.values,
          },
          onChanged: (s) => _pickTime(() => _time = s),
        ),
        if (_doubt case final doubt?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Prose(
              doubt,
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
    if (_filled) {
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
          Prose(
              '글을 통째로 복사해 붙여넣으면 제목, 예매처, 시각을 알아서 채워요.'
              '${widget.services.inbox.isSupported ? ' 브라우저에서 글을 골라 올클러로 공유해도 돼요.' : ''}',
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
    final dim =
        selected ? colors.background.withValues(alpha: .72) : colors.textDim;
    // 파는 곳이 저마다 다를 때만 어디인지 함께 적습니다.
    final shops = {for (final o in _found) ?o.seller?.source};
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Prose(
                      opening.label ?? '예매 오픈',
                      style: AppText.bodyStrong.copyWith(
                          color: selected ? colors.background : colors.text),
                    ),
                    if (opening.seller case final seller? when shops.length > 1)
                      Prose(nameOfSource(seller.source),
                          style: AppText.caption.copyWith(color: dim)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${friendlyDate(opening.at, now: instantOf(_nowUs))} '
                '${clockLabel(opening.at)}',
                style: AppText.caption.copyWith(color: dim),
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
    _moveTo(source);
    _category = _site?.category;
  }

  Widget _details(AppColors colors) {
    final style = _style ?? _site?.style ?? Ticket.defaultStyle;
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
        if (Reminders.isSupported && _opening.remindable)
          ListRow(
            title: '알림',
            subtitle: remindersText(_reminders),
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
