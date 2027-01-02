const { AndroidConfig, withAndroidManifest, withProjectBuildGradle } = require('expo/config-plugins');

// Expo prefixes app.json actions with android.intent.action, including custom actions.
module.exports = config => {
  // NFC manager reads compileSdk, while Expo exposes compileSdkVersion.
  config = withProjectBuildGradle(config, project => {
    const alias = 'ext.compileSdk = ext.compileSdkVersion';
    if (!project.modResults.contents.includes(alias)) {
      project.modResults.contents += `\n${alias}\n`;
    }
    return project;
  });
  return withAndroidManifest(config, config => {
    const activity = AndroidConfig.Manifest.getMainActivityOrThrow(config.modResults);
    activity['intent-filter'] ??= [];
    const filters = activity['intent-filter'];
    const action = 'android.nfc.action.NDEF_DISCOVERED';
    if (!filters.some(filter => filter.action?.some(item => item.$['android:name'] === action))) {
      filters.push({
        action: [{ $: { 'android:name': action } }],
        category: [{ $: { 'android:name': 'android.intent.category.DEFAULT' } }],
        data: [{ $: { 'android:scheme': 'https', 'android:host': 't.lazytax.club', 'android:pathPrefix': '/t/' } }],
      });
    }
    return config;
  });
};
