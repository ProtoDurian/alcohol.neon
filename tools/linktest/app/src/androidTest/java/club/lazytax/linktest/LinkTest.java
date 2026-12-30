package club.lazytax.linktest;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

import android.os.Bundle;
import androidx.test.ext.junit.runners.AndroidJUnit4;
import androidx.test.platform.app.InstrumentationRegistry;
import androidx.test.uiautomator.UiDevice;
import java.io.File;
import org.junit.Test;
import org.junit.runner.RunWith;

/**
 * The release gate's phone check, run on Firebase Test Lab against the APK Play generated for a
 * release (scripts/ci/verify-play-apk.sh), which is what a Play install gets. Args:
 *
 * <ul>
 *   <li>pkg: the app's package.
 *   <li>hosts: its autoVerify link hosts, space separated. Each must verify against that host's
 *       assetlinks.json with Play's signing key.
 *   <li>urls: one link per path the app claims, space separated. Each, opened the way a chat app
 *       opens a shared link, must land in the app, not the browser.
 * </ul>
 *
 * Screenshots go to /sdcard/Download/linktest for the run's evidence.
 */
@RunWith(AndroidJUnit4.class)
public class LinkTest {
  private static final File SHOTS = new File("/sdcard/Download/linktest");

  private static String sh(UiDevice d, String cmd) throws Exception {
    String out = d.executeShellCommand(cmd);
    android.util.Log.i("LinkTest", "$ " + cmd + "\n" + out);
    return out;
  }

  private static String[] list(Bundle args, String key) {
    String v = args.getString(key, "").trim();
    return v.isEmpty() ? new String[0] : v.split(" +");
  }

  @Test
  public void playApk() throws Exception {
    Bundle args = InstrumentationRegistry.getArguments();
    String pkg = args.getString("pkg");
    UiDevice d = UiDevice.getInstance(InstrumentationRegistry.getInstrumentation());
    SHOTS.mkdirs();
    // Chrome without its first-run screens, so a link that wrongly opens Chrome shows the page.
    sh(d, "sh -c 'echo \"_ --disable-fre --no-default-browser-check --no-first-run\" > /data/local/tmp/chrome-command-line'");
    sh(d, "am set-debug-app --persistent com.android.chrome");
    sh(d, "pm grant " + pkg + " android.permission.POST_NOTIFICATIONS");

    // 1. It starts and stays up.
    sh(d, "logcat -c");
    sh(d, "monkey -p " + pkg + " -c android.intent.category.LAUNCHER 1");
    Thread.sleep(20000);
    d.takeScreenshot(new File(SHOTS, "launch.png"));
    assertEquals("the app is on screen after launch", pkg, d.getCurrentPackageName());
    String crash = sh(d, "logcat -d -b crash");
    assertFalse("the app crashed:\n" + crash, crash.contains("Process: " + pkg));

    // 2. Its links verify with Play's signing key.
    String[] hosts = list(args, "hosts");
    if (hosts.length > 0) {
      sh(d, "pm verify-app-links --re-verify " + pkg);
      String links = "";
      for (int i = 0; i < 20; i++) {
        Thread.sleep(3000);
        links = sh(d, "pm get-app-links " + pkg);
        boolean pending = false;
        for (String h : hosts) {
          if (!links.contains(h + ": verified")) pending = true;
        }
        if (!pending) break;
      }
      for (String h : hosts) {
        assertTrue(h + " is not verified:\n" + links, links.contains(h + ": verified"));
      }
    }

    // 3. A shared link opens the app.
    String[] urls = list(args, "urls");
    for (int i = 0; i < urls.length; i++) {
      sh(d, "am force-stop " + pkg);
      d.pressHome();
      sh(d, "am start -W -a android.intent.action.VIEW -c android.intent.category.BROWSABLE -d " + urls[i]);
      Thread.sleep(10000);
      d.takeScreenshot(new File(SHOTS, "link-" + i + ".png"));
      assertEquals(urls[i] + " opens the app", pkg, d.getCurrentPackageName());
    }
  }
}
