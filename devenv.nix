# The development environment: `devenv shell` gives the pinned Flutter, every
# tool the scripts below use, and git hooks that keep commits formatted,
# conventional and free of secrets. `devenv test` runs what CI runs.
{
  pkgs,
  lib,
  config,
  inputs,
  ...
}:
let
  # The exact Flutter release this repository's tools use, set in one place:
  # .flutter-version. CI jobs that cannot use devenv read the same file
  # (.github/actions/flutter-pinned). pubspec.yaml only asks users for a
  # minimum, so it is not the pin.
  flutterVersion =
    let
      pinned = builtins.match "[[:space:]]*([0-9]+\\.[0-9]+\\.[0-9]+)[[:space:]]*" (
        builtins.readFile ./.flutter-version
      );
    in
    if pinned == null then
      throw ".flutter-version needs one exact Flutter version on its own line, for example `3.50.0`."
    else
      builtins.head pinned;
  flutter =
    inputs.flutter-overlay.legacyPackages.${pkgs.stdenv.hostPlatform.system}.versions.${flutterVersion}
      or (throw "flutter-overlay has no Flutter ${flutterVersion}; update it with `devenv update flutter-overlay`.");
  dartFiles = "$(git ls-files '*.dart')";
in
{
  packages = [
    flutter
    pkgs.git
    pkgs.gh # `goldens`
    pkgs.jq # `tests` lists the workspace with it
    pkgs.libwebp # the README banner's looping webp files
    pkgs.ffmpeg # the studio's voice and sound clips, and a film's audio
    pkgs.git-lfs # the setup of a talks folder's audio, which the command line tests
  ]
  ++ lib.optionals pkgs.stdenv.hostPlatform.isDarwin [
    # The iOS builds' plugins: apps/launcher/ios and the example's ios keep
    # their Podfiles; the macOS apps no longer use CocoaPods.
    pkgs.cocoapods
  ]
  ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
    # What `flutter build linux` links against.
    pkgs.clang
    pkgs.cmake
    pkgs.ninja
    pkgs.pkg-config
    pkgs.gtk3
  ];

  # On macOS, Xcode builds everything native: its SDK, compiler and linker.
  # Nix's (from the default stdenv) would win on PATH and in CC, LD and
  # NIX_LDFLAGS, and Xcode's link step fails with them ("ld: unknown options").
  apple.sdk = null;
  stdenv = if pkgs.stdenv.hostPlatform.isDarwin then pkgs.stdenvNoCC else pkgs.stdenv;

  # Prebuilt Flutter releases from flutter-overlay's CI.
  cachix.pull = [ "gabber235" ];

  enterShell = ''
    # Unpacks the pinned SDK on first use and exports FLUTTER_ROOT, which tools
    # started outside the flutter command (dart, editors) use to find it.
    ${flutter.shellHook}
    # The Xcode project sets its own minimum macOS; Nix's would override it.
    unset MACOSX_DEPLOYMENT_TARGET
    # A fixed path for editors: point the Flutter SDK setting at .devenv/flutter.
    ln -sfn "$FLUTTER_ROOT" "$DEVENV_ROOT/.devenv/flutter"
    if [[ $(uname) == Darwin ]] && ! xcode-select -p >/dev/null 2>&1; then
      echo "Xcode is not set up; macOS builds need it (xcode-select --install, or Xcode from the App Store)." >&2
    fi
    echo "Presentor, Flutter ${flutterVersion}. Commands:"
    ${lib.concatStringsSep "\n" (
      lib.mapAttrsToList (
        name: script:
        ''printf '  %-10s %s\n' ${lib.escapeShellArg name} ${lib.escapeShellArg script.description}''
      ) (lib.filterAttrs (_: script: script.description != "") config.scripts)
    )}
  '';

  scripts = {
    fmt = {
      description = "Format every Dart file";
      exec = ''
        cd "$DEVENV_ROOT"
        dart format $(git ls-files --cached --others --exclude-standard '*.dart')
      '';
    };
    check = {
      description = "Locked dependencies, formatting, analysis, every test";
      exec = ''
        set -e
        cd "$DEVENV_ROOT"
        flutter pub get --enforce-lockfile
        dart format --output=none --set-exit-if-changed ${dartFiles}
        flutter analyze
        tests
      '';
    };
    # Not named `test`: that would shadow the command of the same name for
    # everything started from this shell.
    tests = {
      description = "Run the tests of every workspace package";
      exec = ''
        set -euo pipefail
        cd "$DEVENV_ROOT"
        for dir in $(dart pub workspace list --json | jq -r '.packages[].path'); do
          [[ -d $dir/test ]] || continue
          # Plain Dart packages, such as the presentor command line, test with dart.
          if grep -q "sdk: flutter" "$dir/pubspec.yaml"; then runner=flutter; else runner=dart; fi
          # Packages that draw 3D need Flutter's own way to the graphics card.
          flags=()
          if grep -q "presentor_3d" "$dir/pubspec.yaml"; then flags=(--enable-impeller --enable-flutter-gpu); fi
          # The launcher's tests of talks with 3D need it too, and no other of
          # its tests may have it.
          parts=("")
          if grep -qs "^  space:" "$dir/dart_test.yaml"; then parts=("!space" "space"); fi
          for part in "''${parts[@]}"; do
            tags=()
            if [[ -n $part ]]; then tags=(--tags "$part"); fi
            if [[ $part == space ]]; then flags=(--enable-impeller --enable-flutter-gpu); fi
            echo "$runner test ''${dir#"$DEVENV_ROOT"/} ''${tags[*]}"
            (cd "$dir" && $runner test "''${flags[@]}" "''${tags[@]}" "$@")
          done
        done
      '';
    };
    # The presentor command line of packages/presentor_cli, run from source.
    # It runs where it is called from, so a relative --sketch path means what
    # the caller sees; the script points it at this folder's talks.
    presentor = {
      description = "Run, check and build the talks: presentor help";
      exec = ''
        exec "$DEVENV_ROOT/tool/presentor.sh" "$DEVENV_ROOT" "$@"
      '';
    };
    run = {
      description = "The launcher: run [talk] [flutter run flags], for example run starlink";
      exec = ''presentor run "$@"'';
    };
    rehearsals = {
      description = "Time per step of a talk's rehearsals: rehearsals [talk]";
      exec = ''presentor rehearsals "$@"'';
    };
    deck = {
      description = "Render and inspect a talk's slides headless: deck help";
      exec = ''presentor deck "$@"'';
    };
    goldens = {
      description = "Redraw the golden images of this pushed branch on CI";
      exec = ''
        cd "$DEVENV_ROOT"
        tool/update_goldens.sh
      '';
    };
  };

  # `devenv up` starts the launcher on the desktop. Without a terminal attached,
  # flutter run cannot ask which device to use, so the process names it.
  processes.launcher.exec = "run -d ${
    if pkgs.stdenv.hostPlatform.isDarwin then "macos" else "linux"
  }";

  git-hooks.hooks = {
    # The pinned Flutter's Dart: nixpkgs' Dart can format differently.
    dart-format = {
      enable = true;
      name = "dart format";
      # dart format takes the language version, and with it the style, from the
      # package config, so a fresh checkout fetches packages first.
      entry = "${pkgs.writeShellScript "dart-format" ''
        [[ -f .dart_tool/package_config.json ]] || ${flutter}/bin/flutter pub get >/dev/null
        exec ${flutter}/bin/dart format --output=none --set-exit-if-changed "$@"
      ''}";
      files = "\\.dart$";
      # One process: parallel batches each run that pub get on a fresh checkout.
      require_serial = true;
    };
    convco = {
      enable = true;
      # git runs this hook for merges too, and convco rejects what git writes itself.
      entry = lib.mkForce "${pkgs.writeShellScript "convco" ''
        IFS= read -r subject < "$1" || true
        case "$subject" in
          "Merge "* | "Revert "* | "fixup! "* | "squash! "* | "amend! "*) exit 0 ;;
        esac
        exec ${lib.getExe pkgs.convco} check --from-stdin < "$1"
      ''}";
    };
    gitleaks.enable = true;
    shellcheck.enable = true;
    actionlint.enable = true;
    nixfmt.enable = true;
    check-yaml.enable = true;
    check-json.enable = true;
    check-merge-conflicts.enable = true;
  };

  # Patch: git shares .git/hooks between worktrees, and the shared hooks fail
  # every commit in a worktree without a generated .pre-commit-config.yaml (one
  # that never entered this shell, or a branch without this file). devenv's
  # install task cannot pass prek's --allow-missing-config, and even with it a
  # collected prek would block them all. So each worktree that enters the shell
  # installs into its own directory, and the others keep committing without hooks.
  # TODO: drop this task once devenv can install hooks that tolerate a missing config.
  tasks."presentor:hooks-path" = {
    exec = ''
      git rev-parse --git-dir >/dev/null 2>&1 || exit 0
      # Shared by all worktrees: write once, so parallel shells do not race on its lock.
      git config --get extensions.worktreeConfig >/dev/null || git config extensions.worktreeConfig true
      git config --worktree core.hooksPath "$DEVENV_ROOT/.devenv/hooks"
    '';
    before = [ "devenv:git-hooks:install" ];
  };

  enterTest = ''
    check
  '';
}
