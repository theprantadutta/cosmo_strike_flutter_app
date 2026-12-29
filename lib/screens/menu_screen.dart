import 'package:cosmo_strike_flutter_app/l10n/tr.dart';
import 'package:cosmo_strike_flutter_app/presentation/bloc/auth/auth_cubit.dart';
import 'package:cosmo_strike_flutter_app/presentation/bloc/theme/theme_cubit.dart';
import 'package:cosmo_strike_flutter_app/router/routes.dart';
import 'package:cosmo_strike_flutter_app/services/share_service.dart';
import 'package:cosmo_strike_flutter_app/ui/cs.dart';
import 'package:cosmo_strike_flutter_app/utils/logger.dart';
import 'package:cosmo_strike_flutter_app/widgets/credits_dialog.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:talker_flutter/talker_flutter.dart' show TalkerScreen;

/// The phone menu: nine numbered keys to everything that isn't on Home.
class MenuScreen extends StatelessWidget {
  const MenuScreen({super.key});

  static const _items = [
    ('Pilot file', AppRoutes.profile),
    ('Standings', AppRoutes.leaderboard),
    ('Squadron', AppRoutes.friends),
    ('Statistics', AppRoutes.statistics),
    ('Replays', AppRoutes.replays),
    ('Commendations', AppRoutes.achievements),
    ('Settings', AppRoutes.settings),
    ('Flight guide', AppRoutes.instructions),
    ('Privacy', AppRoutes.privacyPolicy),
  ];

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return CsScaffold(
      title: 'Menu',
      trailing: [
        CsMeta(context.watch<AuthCubit>().state.publicLabel),
        CsIconButton(
          icon: Symbols.share_rounded,
          bordered: false,
          tooltip: 'Share the game'.tr,
          onPressed: () => ShareService().shareApp(),
        ),
        CsIconButton(
          icon: Symbols.info_rounded,
          bordered: false,
          tooltip: 'About'.tr,
          onPressed: () =>
              showCreditsDialog(context, context.read<ThemeCubit>().state.currentTheme),
        ),
        if (kDebugMode)
          CsIconButton(
            icon: Symbols.bug_report_rounded,
            bordered: false,
            tooltip: 'Debug logs',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => TalkerScreen(talker: AppLogger.instance))),
          ),
      ],
      body: Column(
        children: [
          for (var row = 0; row < 3; row++) ...[
            if (row > 0) SizedBox(height: cs(12)),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var col = 0; col < 3; col++) ...[
                    if (col > 0) SizedBox(width: cs(12)),
                    Expanded(child: _MenuKey(index: row * 3 + col, item: _items[row * 3 + col])),
                  ],
                ],
              ),
            ),
          ],
          SizedBox(height: cs(14)),
        ],
      ),
    );
  }
}

class _MenuKey extends StatefulWidget {
  const _MenuKey({required this.index, required this.item});
  final int index;
  final (String, String) item;

  @override
  State<_MenuKey> createState() => _MenuKeyState();
}

class _MenuKeyState extends State<_MenuKey> {
  /// The key inverts while pressed, like a selected line on an old phone.
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs, t = cs.type;
    final (label, route) = widget.item;
    final on = _down;
    final ink = on ? CsColors.onLight : CsColors.ink;
    return Listener(
      onPointerDown: (_) => setState(() => _down = true),
      onPointerUp: (_) => setState(() => _down = false),
      onPointerCancel: (_) => setState(() => _down = false),
      child: CsTile(
        state: on ? CsTileState.solid : CsTileState.done,
        padding: EdgeInsets.all(cs(12)),
        onTap: () => context.push(route),
        child: Stack(children: [
          Align(
            alignment: Alignment.topLeft,
            child: ExcludeSemantics(
              child: Text('${widget.index + 1}'.padLeft(2, '0'), style: t.mono(11, color: ink)),
            ),
          ),
          Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label.tr, maxLines: 1, style: t.display(20, em: -.01, color: ink)),
            ),
          ),
        ]),
      ),
    );
  }
}
