const { AndroidConfig, withAndroidManifest } = require('expo/config-plugins');

const source = 'cloud.atomi.alcohol_neon';
const widget = (name, label, info) => ({
  $: { 'android:name': `${source}.${name}`, 'android:exported': 'false', 'android:label': `@string/${label}` },
  'intent-filter': [{ action: [{ $: { 'android:name': 'android.appwidget.action.APPWIDGET_UPDATE' } }] }],
  'meta-data': [{ $: { 'android:name': 'android.appwidget.provider', 'android:resource': `@xml/${info}` } }],
});
const plain = name => ({ $: { 'android:name': `${source}.${name}`, 'android:exported': 'false' } });
const receivers = [
  plain('CompleteHabitReceiver'),
  widget('NextUpWidget', 'widget_next_up_label', 'widget_next_up_info'),
  widget('TodayWidget', 'widget_today_label', 'widget_today_info'),
  plain('WidgetActionReceiver'),
];

module.exports = function withWidgets(config) {
  return withAndroidManifest(config, result => {
    AndroidConfig.Permissions.ensurePermission(result.modResults, 'android.permission.POST_PROMOTED_NOTIFICATIONS');
    const application = AndroidConfig.Manifest.getMainApplicationOrThrow(result.modResults);
    const names = new Set(receivers.map(receiver => receiver.$['android:name']));
    const others = (application.receiver ?? []).filter(receiver => !names.has(receiver.$['android:name']));
    application.receiver = [...others, ...receivers];
    return result;
  });
};
