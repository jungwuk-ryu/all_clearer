import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../data/ticket.dart';
import '../../live/live_session.dart';
import '../../services/services.dart';
import '../design/tokens.dart';
import '../routes.dart';
import 'live_view.dart';
import 'pip_view.dart';

/// 티켓 한 장의 카운트다운을 화면 가득 보여줍니다.
class LiveScreen extends StatefulWidget {
  const LiveScreen({super.key, required this.ticket, this.session});

  final Ticket ticket;

  /// 이미 돌고 있는 카운트다운을 이어받을 때. 닫아도 끝내지 않습니다.
  final LiveSession? session;

  static Future<void> open(BuildContext context, Ticket ticket) =>
      Navigator.of(context, rootNavigator: true)
          .push(SceneRoute<void>(builder: (_) => LiveScreen(ticket: ticket)));

  /// 한 칸에 있던 카운트다운을 화면 가득 키웁니다.
  static Future<void> expand(BuildContext context, LiveSession session) async {
    session.expanded = true;
    await Navigator.of(context, rootNavigator: true).push(SceneRoute<void>(
        builder: (_) =>
            LiveScreen(ticket: session.ticket, session: session)));
    session.expanded = false;
  }

  @override
  State<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends State<LiveScreen> {
  late final AppServices _services = AppScope.of(context);
  late final LiveSession _session =
      widget.session ?? LiveSession(_services, widget.ticket);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _session.start();
  }

  @override
  void dispose() {
    if (widget.session == null) _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pip = _services.pip;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ColoredBox(
        color: Beam.ink,
        child: ValueListenableBuilder(
          valueListenable: pip.active,
          builder: (context, active, _) => active && pip.showsApp
              ? PipView(session: _session)
              : LiveView(
                  session: _session,
                  onClose: () => Navigator.of(context).maybePop(),
                ),
        ),
      ),
    );
  }
}
