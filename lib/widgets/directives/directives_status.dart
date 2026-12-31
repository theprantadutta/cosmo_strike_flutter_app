import 'package:material_ui/material_ui.dart';
import 'package:cosmo_strike_flutter_app/l10n/tr.dart';
import 'package:cosmo_strike_flutter_app/services/connectivity_service.dart';
import 'package:cosmo_strike_flutter_app/ui/cs.dart';

/// One quiet line under the directives / ops while the server can't be reached.
/// The set itself always comes from this device, so nothing is blocked.
class DirectivesOfflineNote extends StatelessWidget {
  const DirectivesOfflineNote({super.key, this.online, this.topGap = 8});

  /// Overrides [ConnectivityService] (tests).
  final bool? online;

  /// Space above the line, only taken while it shows (design px).
  final double topGap;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ConnectivityService(),
      builder: (context, _) {
        if (online ?? ConnectivityService().isOnline) return const SizedBox.shrink();
        final cs = context.cs;
        return Padding(
          padding: EdgeInsets.only(top: cs(topGap)),
          child: Row(
            children: [
              Icon(Symbols.cloud_off_rounded, size: cs(14), color: CsColors.ink45),
              SizedBox(width: cs(8)),
              Expanded(
                child: Text(
                  'Not connected to the server. Progress is saved on this device.'.tr,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: cs.type.mono(9.5, color: CsColors.ink45, em: 0.04, height: 1.3),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Outlines of the cards to come, for the moment Drift needs to answer.
/// [fill] shares the height like the directives board; otherwise the rows
/// shrink-wrap (pause and game over).
class DirectivesSkeleton extends StatelessWidget {
  const DirectivesSkeleton({super.key, this.count = 3, this.fill = true});

  final int count;
  final bool fill;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    Widget bar(double widthFactor, double height) => FractionallySizedBox(
          widthFactor: widthFactor,
          child: SizedBox(height: height, child: const ColoredBox(color: CsColors.track)),
        );
    final card = Container(
      padding: EdgeInsets.symmetric(horizontal: cs(16), vertical: cs(10)),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(cs(CsRadius.tile)),
        border: Border.all(color: CsColors.hairline),
      ),
      child: Row(
        children: [
          SizedBox.square(dimension: cs(28), child: const ColoredBox(color: CsColors.track)),
          SizedBox(width: cs(14)),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [bar(0.4, cs(10)), SizedBox(height: cs(10)), bar(1, cs(4))],
            ),
          ),
        ],
      ),
    );
    return Semantics(
      label: 'Loading'.tr,
      child: Column(
        mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < count; i++) ...[
            if (i > 0) SizedBox(height: cs(8)),
            fill ? Expanded(child: card) : card,
          ],
        ],
      ),
    );
  }
}

/// The only way to have no directives: this device's database can't be read.
class DirectivesLoadError extends StatelessWidget {
  const DirectivesLoadError({super.key, required this.onRetry, this.compact = false});

  final VoidCallback onRetry;
  final bool compact;

  @override
  Widget build(BuildContext context) => CsEmptyState.error(
        compact: compact,
        message: 'Your saved data could not be opened on this device.',
        action: CsButton.secondary(
          label: 'Retry',
          icon: Symbols.refresh_rounded,
          onPressed: onRetry,
        ),
      );
}
