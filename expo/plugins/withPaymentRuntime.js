const { withAppBuildGradle } = require('expo/config-plugins');

// Airwallex 6.11 brings in both runtimes. Keep Parcelize as the sole provider of kotlinx.android.parcel.
module.exports = config =>
  withAppBuildGradle(config, project => {
    const rule = `configurations.configureEach {
    exclude group: 'org.jetbrains.kotlin', module: 'kotlin-android-extensions-runtime'
}`;
    if (!project.modResults.contents.includes(rule)) {
      project.modResults.contents += `\n${rule}\n`;
    }
    return project;
  });
