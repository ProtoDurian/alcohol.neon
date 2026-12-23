import 'dart:io';

import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart';
import 'package:in_app_purchase_storekit/store_kit_wrappers.dart';

import '../core/iso3166.dart';

/// The caller's app-store identity: which platform build this is and which
/// storefront country the store account belongs to. zinc's CTA matrix keys the
/// steering rules off this, so accuracy matters more than the device locale
/// (the store region is the legally relevant one).
class StorefrontInfo {
  /// 'ios' or 'android' — the values zinc's web-handoff validator accepts.
  final String platform;

  /// ISO 3166-1 alpha-2 storefront country, or null when the store didn't
  /// say. zinc treats null as "not the US": the app sells through the store.
  final String? countryCode;

  const StorefrontInfo({required this.platform, this.countryCode});
}

/// Seam for storefront resolution so screens/tests can fake it.
abstract class StorefrontService {
  Future<StorefrontInfo> resolve();
}

/// Real-store implementation: StoreKit storefront on iOS (alpha-3, mapped to
/// alpha-2), Play Billing config country on Android. A failure or timeout
/// gives null, never the phone's locale: only a store-confirmed US storefront
/// may see web checkout, and zinc sends everyone else to the store.
///
/// The store is asked once per app session, because StoreKit can take longer
/// than [_storeTimeout] and every billing screen asks. A caller waits at
/// most [_storeTimeout]; an answer that comes later is kept for the next
/// caller. An error is not kept, so the next caller asks the store again.
class StoreStorefrontService implements StorefrontService {
  static const _storeTimeout = Duration(seconds: 2);
  static bool _androidRegistered = false;
  static Future<String?>? _session;

  @override
  Future<StorefrontInfo> resolve() async {
    final platform = Platform.isIOS ? 'ios' : 'android';
    String? country;
    try {
      final raw =
          await (_session ??=
                  (Platform.isIOS ? _iosCountry() : _androidCountry())
                      .catchError((Object e) {
                        _session = null;
                        throw e;
                      }))
              .timeout(_storeTimeout);
      if (raw != null && raw.isNotEmpty) {
        // iOS answers alpha-3 (unmapped -> null), Android alpha-2.
        country = raw.length == 3
            ? iso3166Alpha3ToAlpha2[raw.toUpperCase()]
            : raw;
      }
    } catch (_) {
      country = null;
    }
    if (country != null && country.length != 2) country = null;
    return StorefrontInfo(
      platform: platform,
      countryCode: country?.toUpperCase(),
    );
  }

  /// StoreKit reports the storefront as ISO 3166-1 **alpha-3** ("USA");
  /// [resolve] maps it to alpha-2.
  Future<String?> _iosCountry() async {
    final storefront = await SKPaymentQueueWrapper().storefront();
    return storefront?.countryCode;
  }

  /// Play Billing's billing-config country (ISO 3166-1 alpha-2 already).
  Future<String?> _androidCountry() async {
    if (!_androidRegistered) {
      InAppPurchaseAndroidPlatform.registerPlatform();
      _androidRegistered = true;
    }
    return InAppPurchasePlatform.instance.countryCode();
  }
}
