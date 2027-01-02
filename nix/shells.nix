{
  env,
  packages,
  pkgs,
  shellHook,
}:
with env;
{
  expo = pkgs.mkShellNoCC {
    buildInputs = expo;
    inherit shellHook;
  };

  expo-android = pkgs.mkShellNoCC {
    buildInputs = expo ++ expo-android;
    inherit shellHook;
    ANDROID_HOME = "${packages.expo-androidsdk}/libexec/android-sdk";
    ANDROID_SDK_ROOT = "${packages.expo-androidsdk}/libexec/android-sdk";
    JAVA_HOME = "${packages.expo-jdk.home}";
  };

  expo-ios = pkgs.mkShellNoCC {
    buildInputs = expo ++ expo-ios;
    inherit shellHook;
  };

  expo-publish-ios = pkgs.mkShellNoCC {
    buildInputs = [
      packages.codemagic-cli-tools
      packages.ruby-xcodeproj
      pkgs.jq
    ];
  };

  cd = pkgs.mkShell {
    buildInputs = main ++ system;
    inherit shellHook;
  };

  # Mobile CD shells (used by .github/workflows/cd.yaml via AtomiCloud/actions.setup-nix
  # so the toolchain comes from the shared nix store cache). Split per platform so the
  # macOS iOS runner doesn't pull the Android SDK closure.
  cd-ios = pkgs.mkShell {
    # flutter + CocoaPods (darwin) + GNU rsync + pipx, plus a ruby carrying the xcodeproj
    # gem (codemagic's `xcode-project use-profiles` needs it; system ruby lacks it). iOS
    # builds go through scripts/flutter-ios.sh, which un-hijacks the nix C/C++ toolchain.
    # yq-go for lib-ios.sh instead of atomiutils (a 1.3 GB attic-only NAR whose cold
    # download failed three times and took 1.27.0's Build IPA to 109 minutes), and no
    # pre-commit shellHook. scripts/ci/check-ci-shells.sh keeps atomiutils out.
    buildInputs = mobile ++ [
      packages.yq-go
      packages.ruby-xcodeproj
    ];
  };

  cd-android = pkgs.mkShell {
    buildInputs = mobile ++ android ++ system;
    inherit shellHook;
    ANDROID_SDK_ROOT = "${packages.androidsdk}/libexec/android-sdk";
    ANDROID_HOME = "${packages.androidsdk}/libexec/android-sdk";
    JAVA_HOME = "${packages.jdk17.home}";
  };

  # Donor AAB build (⚡reusable-build-android.yaml → scripts/ci/cd-android.sh): only
  # `flutter pub get` + `flutter build appbundle`. Skips everything cd-android adds for
  # stamping/uploading (now the publish-android job's), atomiutils, rsync/resvg, the nix
  # C toolchain (the NDK brings its own clang) and the pre-commit shellHook — the cold
  # download of those from the cache was eating the job's timeout before Gradle started.
  build-android = pkgs.mkShellNoCC {
    buildInputs = [
      packages.flutter
      packages.androidsdk
      packages.jdk17
      packages.yq-go # the landscape list (lpsm.yaml) for each flavor's staged manifest
    ];
    ANDROID_SDK_ROOT = "${packages.androidsdk}/libexec/android-sdk";
    ANDROID_HOME = "${packages.androidsdk}/libexec/android-sdk";
    JAVA_HOME = "${packages.jdk17.home}";
  };

  # Store-upload shells (⚡reusable-publish-*.yaml). Those jobs only stamp and re-sign an
  # already-built donor, so they skip Flutter, the Android SDK/NDK, CocoaPods, atomiutils
  # (1.7 GiB, for yq alone), the C toolchain and the pre-commit shellHook. Downloading those
  # from the cache made every upload job hit its timeout before it reached the upload.
  # zip/unzip come from the runner, like in the cd-* shells.
  publish-ios = pkgs.mkShellNoCC {
    # keychain + app-store-connect (codemagic). PlistBuddy, codesign and security are macOS's.
    buildInputs = [
      packages.codemagic-cli-tools
      packages.yq-go
    ];
  };

  publish-android = pkgs.mkShellNoCC {
    # google-play (codemagic), protoc + bundletool (stamp-android.sh), jarsigner.
    buildInputs = [
      packages.codemagic-cli-tools
      packages.yq-go
      packages.protobuf
      packages.bundletool
      pkgs.jdk17_headless
    ];
    JAVA_HOME = "${pkgs.jdk17_headless.home}";
  };

  # Pre-Commit (⚡reusable-precommit.yaml): the lint tools and Flutter (dart format, flutter
  # analyze); coreutils, grep and sed come from the runner. No atomiutils (1.8 GiB, attic-only)
  # and no codemagic/rsync/resvg, whose cold download made lint and tests take 40-60 minutes.
  ci = pkgs.mkShellNoCC {
    buildInputs = lint ++ [ packages.flutter ];
    inherit shellHook;
  };

  # Test (⚡reusable-test.yaml → scripts/ci/test.sh): `flutter pub get` + `flutter test` only.
  test = pkgs.mkShellNoCC {
    buildInputs = [ packages.flutter ];
  };

  default = pkgs.mkShell {
    buildInputs = dev ++ lint ++ main ++ mobile ++ android ++ system;
    inherit shellHook;
    ANDROID_SDK_ROOT = "${packages.androidsdk}/libexec/android-sdk";
    ANDROID_HOME = "${packages.androidsdk}/libexec/android-sdk";
    JAVA_HOME = "${packages.jdk17.home}";
  };

  # Semantic release (⚡reusable-release.yaml → scripts/ci/release.sh) only runs `sg release`;
  # npm and git come from the runner. atomiutils (1.8 GiB, attic-only) and the pre-commit
  # shellHook (which pulls Flutter for its hooks) stalled the v1.16.0 release for an hour,
  # past the lifetime of the GitHub App token semantic-release pushes with.
  releaser = pkgs.mkShellNoCC {
    buildInputs = releaser;
  };
}
