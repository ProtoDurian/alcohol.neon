import 'package:airwallex_payment_flutter/types/environment.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:yaml/yaml.dart';

import 'dev_overrides.dart';
import 'landscape.dart';

/// Per-landscape configuration, loaded from layered YAML at startup:
///
///   `config/base.yaml`         defaults (also the effective config for `lapras`/local)
///   `config/<landscape>.yaml`  overrides base for pichu / pikachu / raichu
///   `--dart-define=NEON_*`     overrides everything (local dev / CI)
///
/// The landscape is chosen from the app's **own bundle id** (bundle-id-as-marker):
/// LPSM ids put it in segment 3 — `cloud.durian.pichu.alcohol.neon.app` → pichu, etc.
/// An unrecognized id falls back to raichu (release) / pichu (debug).
/// `--dart-define=NEON_LANDSCAPE=…` forces a landscape (e.g. `lapras` for local).
///
/// dart-define keys: NEON_LANDSCAPE, NEON_LOGTO_ENDPOINT, NEON_LOGTO_APP_ID,
/// NEON_ZINC_URL, NEON_ZINC_RESOURCE ("" → request no resource), NEON_AIRWALLEX_ENV.
class AppConfig {
  final Landscape landscape;
  final Uri zincBaseUrl;
  final String logtoEndpoint;
  final String logtoAppId;

  /// zinc API resource indicator. Empty string means "request no resource"
  /// (requesting one a Logto tenant lacks breaks the authorize request).
  final String zincResource;

  /// Airwallex native SDK environment (`demo` for dev, `production` for stage/prod).
  final Environment airwallexEnv;

  /// Base URL written onto physical NFC habit tags (`<base><tagId>`), and the
  /// URL shape the deep-link handler recognizes. Always the frozen tag domain
  /// (alcohol.helium) — its AASA/assetlinks list every flavor, so any
  /// landscape's app opens tags.
  final Uri nfcTagBaseUrl;

  /// Host that friend (`<base>f/{code}`) and quest (`<base>c/{code}`) invite
  /// links use: the landscape's own argon, which serves the page and the
  /// app-link files. zinc builds quest links from its own matching config.
  final Uri inviteLinkBaseUrl;

  final String redirectUri;
  final List<String> scopes;

  /// RevenueCat's public SDK keys (`appl_…`, `goog_…`) for Apple In-App
  /// Purchase and Google Play Billing. Empty where the landscape has no
  /// RevenueCat project: the app then can't sell in the store and says so.
  final String revenueCatAppleKey;
  final String revenueCatGoogleKey;

  /// The Google web client ID in Logto's Google connector. Android's Google
  /// sheet makes its ID token for this ID. Empty: Google opens in Logto's
  /// browser page instead.
  final String googleServerClientId;

  /// Logto's social connector IDs by target (`apple`, `google`). Needed for
  /// a connector the sign-in experience doesn't list, such as Apple, which
  /// only the app uses. Missing ones are looked up in the sign-in experience.
  final Map<String, String> socialConnectorIds;

  /// Firebase client settings for phone pushes, from the
  /// landscape's `firebase:` block; null where push isn't set up.
  final FirebaseConfig? firebase;

  AppConfig({
    required this.landscape,
    required this.zincBaseUrl,
    required this.logtoEndpoint,
    required this.logtoAppId,
    required this.zincResource,
    required this.airwallexEnv,
    required this.nfcTagBaseUrl,
    Uri? inviteLinkBaseUrl,
    this.revenueCatAppleKey = '',
    this.revenueCatGoogleKey = '',
    this.redirectUri = 'cloud.durian.lapras.alcohol.neon.app://callback',
    this.scopes = const [
      'openid',
      'profile',
      'offline_access',
      'email',
      'admin',
      'active',
    ],
    this.googleServerClientId = '',
    this.socialConnectorIds = const {},
    this.firebase,
  }) : inviteLinkBaseUrl = inviteLinkBaseUrl ?? defaultInviteLinkBase;

  static final defaultInviteLinkBase = Uri.parse('https://t.lazytax.club/');

  /// Whether sign-in offers Continue with Apple (iPhone) or Google (Android)
  /// in the phone's own sheet, beside email. On only for pichu while the
  /// spike runs; other landscapes keep the single browser "Sign in" button.
  /// The iOS side is RunnerPichu.entitlements (Sign in with Apple).
  bool get socialSignIn => landscape == Landscape.pichu;

  /// Whether friend quests show: the Friends tab as quest home, quest cards
  /// on Today and quest links. On only for pichu: prod zinc has no quest
  /// endpoints yet, so other landscapes keep the old Friends tab. The home
  /// screen widgets are gated the same way in the native builds.
  bool get friendQuests => landscape == Landscape.pichu;

  /// Whether a new install opens the invite its user tapped before
  /// installing (Play install referrer, or the link argon's page copied on
  /// iPhone). On only for pichu, whose argon sends it (InviteHandoff).
  bool get inviteHandoff => landscape == Landscape.pichu;

  /// Resources to request at sign-in — empty when no zinc resource is configured.
  List<String> get apiResources =>
      zincResource.isEmpty ? const [] : [zincResource];

  /// The active config. Set once by [load] in `main()` before `runApp`.
  static late final AppConfig current;

  /// Loads [current]: picks the landscape from the app's own bundle id, layers
  /// `config/base.yaml` ← `config/<landscape>.yaml`, then applies `--dart-define`
  /// overrides. Await in `main()` before `runApp`.
  static Future<void> load() async {
    current = await resolveForPackage(
      (await PackageInfo.fromPlatform()).packageName,
      await DevOverrides.load(),
    );
  }

  /// Resolves the config for a given bundle id, layering optional dev-menu
  /// [overrides] (forced landscape + per-field overrides) on top of the YAML.
  /// Exposed for tests.
  @visibleForTesting
  static Future<AppConfig> resolveForPackage(
    String packageName, [
    DevOverrides overrides = const DevOverrides(),
  ]) async {
    final landscape = _resolveLandscape(packageName, overrides.landscape);
    final values = await _loadLayered(landscape);
    values.addAll(overrides.fields); // dev-menu field overrides beat YAML
    return _fromMap(landscape, values);
  }

  /// `config/base.yaml` ← `config/<landscape>.yaml` (lapras has no file → base only).
  static Future<Map<String, dynamic>> _loadLayered(Landscape l) async {
    final merged = _readYaml(await rootBundle.loadString('config/base.yaml'));
    if (l != Landscape.lapras) {
      merged.addAll(
        _readYaml(await rootBundle.loadString('config/${l.name}.yaml')),
      );
    }
    return merged;
  }

  static Map<String, dynamic> _readYaml(String src) {
    final doc = loadYaml(src);
    return doc is YamlMap
        ? Map<String, dynamic>.from(doc)
        : <String, dynamic>{};
  }

  static const _unset = '__neon_unset__';

  /// Builds an [AppConfig] from merged YAML [m], applying `--dart-define`
  /// overrides (an empty/unset define keeps the YAML value).
  static AppConfig _fromMap(Landscape landscape, Map<String, dynamic> m) {
    const dEndpoint = String.fromEnvironment('NEON_LOGTO_ENDPOINT');
    const dAppId = String.fromEnvironment('NEON_LOGTO_APP_ID');
    const dZincUrl = String.fromEnvironment('NEON_ZINC_URL');
    const dResource = String.fromEnvironment(
      'NEON_ZINC_RESOURCE',
      defaultValue: _unset,
    );
    const dAirwallex = String.fromEnvironment('NEON_AIRWALLEX_ENV');

    final zincUrl = dZincUrl.isEmpty ? '${m['zincBaseUrl']}' : dZincUrl;
    final endpoint = dEndpoint.isEmpty ? '${m['logtoEndpoint']}' : dEndpoint;
    final appId = dAppId.isEmpty ? '${m['logtoAppId']}' : dAppId;
    final resource = dResource == _unset ? '${m['zincResource']}' : dResource;
    final airwallex = dAirwallex.isEmpty ? '${m['airwallexEnv']}' : dAirwallex;
    const dNfcBase = String.fromEnvironment('NEON_NFC_TAG_BASE_URL');
    final nfcBase = dNfcBase.isEmpty
        ? '${m['nfcTagBaseUrl'] ?? 'https://t.lazytax.club/t/'}'
        : dNfcBase;
    final scopes =
        (m['scopes'] as List?)?.map((e) => '$e').toList() ?? const <String>[];

    return AppConfig(
      landscape: landscape,
      zincBaseUrl: Uri.parse(zincUrl),
      logtoEndpoint: endpoint,
      logtoAppId: appId,
      zincResource: resource,
      airwallexEnv: _parseAirwallexEnv(airwallex),
      nfcTagBaseUrl: Uri.parse(nfcBase),
      inviteLinkBaseUrl: m['inviteLinkBaseUrl'] == null
          ? null
          : Uri.parse('${m['inviteLinkBaseUrl']}'),
      redirectUri: '${m['redirectUri']}',
      scopes: scopes,
      revenueCatAppleKey: '${m['revenueCatAppleKey'] ?? ''}',
      revenueCatGoogleKey: '${m['revenueCatGoogleKey'] ?? ''}',
      googleServerClientId: '${m['googleServerClientId'] ?? ''}',
      socialConnectorIds: {
        for (final e in (m['socialConnectorIds'] as Map? ?? const {}).entries)
          '${e.key}': '${e.value}',
      },
      firebase: FirebaseConfig.fromYaml(m['firebase']),
    );
  }

  /// Picks the [Landscape] from a `--dart-define=NEON_LANDSCAPE` override if set,
  /// else from the landscape segment of the LPSM bundle id, else prod (raichu) for release builds
  /// and dev (pichu) for debug.
  static Landscape _resolveLandscape(
    String packageName, [
    String? devLandscape,
  ]) {
    const override = String.fromEnvironment('NEON_LANDSCAPE');
    final name = override.isNotEmpty ? override : devLandscape;
    if (name != null && name.isNotEmpty) {
      for (final l in Landscape.values) {
        if (l.name == name) return l;
      }
    }
    // LPSM bundle id: cloud.durian.<landscape>.<platform>.<service>[.<module>] —
    // the landscape is the segment right after the reversed domain.
    final parts = packageName.split('.');
    if (parts.length >= 3) {
      for (final l in Landscape.values) {
        if (parts[2] == l.name) return l;
      }
    }
    return kReleaseMode ? Landscape.raichu : Landscape.pichu;
  }

  /// Maps an Airwallex env string to an [Environment] (defaults to demo).
  static Environment _parseAirwallexEnv(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'production':
      case 'prod':
        return Environment.production;
      case 'staging':
        return Environment.staging;
      case 'preview':
        return Environment.preview;
      case 'demo':
      default:
        return Environment.demo;
    }
  }
}

/// One landscape's Firebase project, with each platform's app.
class FirebaseConfig {
  final String projectId;
  final String senderId;
  final String? storageBucket;
  final ({String appId, String apiKey}) ios;
  final ({String appId, String apiKey}) android;
  const FirebaseConfig({
    required this.projectId,
    required this.senderId,
    this.storageBucket,
    required this.ios,
    required this.android,
  });

  static FirebaseConfig? fromYaml(Object? raw) {
    if (raw is! Map) return null;
    ({String appId, String apiKey})? app(Object? a) =>
        a is Map ? (appId: '${a['appId']}', apiKey: '${a['apiKey']}') : null;
    final ios = app(raw['ios']), android = app(raw['android']);
    if (ios == null || android == null) return null;
    return FirebaseConfig(
      projectId: '${raw['projectId']}',
      senderId: '${raw['senderId']}',
      storageBucket: raw['storageBucket'] as String?,
      ios: ios,
      android: android,
    );
  }
}
