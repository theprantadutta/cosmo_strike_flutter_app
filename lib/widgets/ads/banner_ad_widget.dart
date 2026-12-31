import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:get_it/get_it.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:cosmo_strike_flutter_app/presentation/bloc/premium/premium_cubit.dart';
import 'package:cosmo_strike_flutter_app/services/ads/ad_config.dart';
import 'package:cosmo_strike_flutter_app/services/ads/ad_service.dart';
import 'package:cosmo_strike_flutter_app/theme/cosmo_theme.dart';

/// An inline banner that lives INSIDE one column of a two-column layout
/// (typically the bottom of the left summary column) — never a full-width
/// strip. Full-width anchored banners were removed app-wide: on wide, short
/// landscape screens they ate a large slice of the viewport.
///
/// **Tablets only.** On a phone the summary column is too short to give a
/// strip away, so phones get no banner on any screen.
///
/// **Nothing may move when the ad arrives** (owner, Dec 2026): the slot keeps
/// its full height from the first frame, ad or no ad, and the ad appears inside
/// it. It is zero-size only where no banner can ever come: phones, All Access,
/// non-mobile platforms, columns too narrow. Failed loads retry with
/// exponential backoff while mounted, up to [_maxRetryAttempts] times (so a
/// screen left open with no fill doesn't request forever); a purchase drops the
/// slot immediately. Loads and paid events feed AdService's `ad_load` /
/// `ad_revenue` measurement.
class ColumnBannerAd extends StatefulWidget {
  const ColumnBannerAd({super.key, this.maxHeight = 100, this.minWidth = 240});

  /// Height of the slot and the tallest banner allowed (logical px).
  final double maxHeight;

  /// Below this column width no banner is requested.
  final double minWidth;

  @override
  State<ColumnBannerAd> createState() => _ColumnBannerAdState();
}

class _ColumnBannerAdState extends State<ColumnBannerAd> {
  BannerAd? _ad;
  AdSize? _size;
  bool _loaded = false;
  int? _requestedWidth;

  Timer? _retryTimer;
  int _retryAttempt = 0;
  static const _maxRetryDelay = Duration(seconds: 60);
  static const _maxRetryAttempts = 6;

  StreamSubscription<PremiumState>? _premiumSub;
  bool _wasPremium = false;

  AdService? get _ads => GetIt.I.isRegistered<AdService>() ? GetIt.I<AdService>() : null;

  @override
  void initState() {
    super.initState();
    if (GetIt.I.isRegistered<PremiumCubit>()) {
      final premium = GetIt.I<PremiumCubit>();
      _wasPremium = premium.state.hasPremium;
      _premiumSub = premium.stream.listen((s) {
        if (!mounted || s.hasPremium == _wasPremium) return;
        _wasPremium = s.hasPremium;
        setState(() {
          if (s.hasPremium) {
            _retryTimer?.cancel();
            _ad?.dispose();
            _ad = null;
            _loaded = false;
          } else if (_ad == null && _requestedWidth != null) {
            _retryAttempt = 0;
            _load(_requestedWidth!);
          }
        });
      });
    }
  }

  void _ensureLoaded(int width) {
    if (_requestedWidth == width) return;
    _requestedWidth = width;
    // Defer out of layout.
    scheduleMicrotask(() => _load(width));
  }

  void _load(int width) {
    if (!mounted) return;
    final ads = _ads;
    if (ads == null || !ads.adsEnabled) return;
    final size = AdSize.getInlineAdaptiveBannerAdSize(width, widget.maxHeight.truncate());
    ads.loadTally.requested(AdService.formatBanner);
    final ad = BannerAd(
      adUnitId: AdConfig.bannerUnitId,
      size: size,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (loaded) async {
          final banner = loaded as BannerAd;
          // Inline adaptive ads report their real height after load.
          final platform = await banner.getPlatformAdSize();
          if (!mounted) {
            banner.dispose();
            return;
          }
          _retryAttempt = 0;
          _ads?.loadTally.filled(AdService.formatBanner);
          setState(() {
            _ad?.dispose();
            _ad = banner;
            _size = platform ?? size;
            _loaded = true;
          });
        },
        onAdFailedToLoad: (failed, error) {
          failed.dispose();
          _ads?.loadTally.failed(AdService.formatBanner, error.code);
          _scheduleRetry(width);
        },
        onPaidEvent: (_, valueMicros, precision, currencyCode) =>
            _ads?.reportPaidEvent(
              format: AdService.formatBanner,
              valueMicros: valueMicros,
              precision: precision,
              currencyCode: currencyCode,
            ),
      ),
    );
    ad.load();
  }

  void _scheduleRetry(int width) {
    if (!mounted || _retryAttempt >= _maxRetryAttempts) return;
    final delay = Duration(
      milliseconds: math.min(
        (const Duration(seconds: 5).inMilliseconds) << _retryAttempt,
        _maxRetryDelay.inMilliseconds,
      ),
    );
    _retryAttempt++;
    _retryTimer?.cancel();
    _retryTimer = Timer(delay, () => _load(width));
  }

  @override
  void dispose() {
    _premiumSub?.cancel();
    _retryTimer?.cancel();
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ads = _ads;
    if (ads == null || !ads.shouldReserveBannerSpace || !context.cs.isTablet) return const SizedBox.shrink();
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth < widget.minWidth) return const SizedBox.shrink();
      _ensureLoaded(c.maxWidth.truncate());
      final ad = _ad;
      final size = _size;
      return Padding(
        padding: EdgeInsets.only(top: context.cs(12)),
        child: SizedBox(
          height: widget.maxHeight,
          child: !_loaded || ad == null || size == null
              ? null
              : Align(
                  alignment: Alignment.bottomLeft,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(CsRadius.tile),
                    child: SizedBox(
                      width: size.width.toDouble(),
                      height: math.min(size.height.toDouble(), widget.maxHeight),
                      child: AdWidget(ad: ad),
                    ),
                  ),
                ),
        ),
      );
    });
  }
}
