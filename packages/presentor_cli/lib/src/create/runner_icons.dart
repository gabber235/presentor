/// The icons `flutter create` makes in the launcher, by their path in it,
/// each with the sha256 of Flutter's stock icon there.
///
/// Presentor writes its own icon over each (tool/bundle.dart carries them
/// from apps/launcher). A file that still holds the stock icon counts as
/// untouched, so a folder made before Presentor had icons gets them on its
/// next upgrade.
const runnerIcons = <String, String>{
  "macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_16.png":
      "cc6928b5adfc00dbf526192e2705dd9af641cdf20ab4c6c7ca7cd4936dca59f0",
  "macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_32.png":
      "ae8c4458e41f1e28b1e851ed87d3268d4a0351ceea427fa2a84cc94ddfb6d4c5",
  "macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_64.png":
      "6ad229623498e5f1277800db3ab7cb11faf85eb2569e1213f7d8e55003c07b42",
  "macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_128.png":
      "15591f03f31313af6fd644ed0512106cc04365130b8b73244f1cfa6dddfb4400",
  "macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_256.png":
      "416efd77cde932d42ef34168da24dd428a495b1f4f34bbbd125a18d2add186a2",
  "macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_512.png":
      "0a91c6c1bf242e54ee179e34629e9ef3e8a6d286c0fce01e302280a8be9277e6",
  "macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_1024.png":
      "6232e5815af17e25e0268b2fec7aea9e068cc92ec709e9605c2b31df4ff2a313",
  "web/favicon.png":
      "7ab2525f4b86b65d3e4c70358a17e5a1aaf6f437f99cbcc046dad73d59bb9015",
  "web/icons/Icon-192.png":
      "3dce99077602f70421c1c6b2a240bc9b83d64d86681d45f2154143310c980be3",
  "web/icons/Icon-512.png":
      "baccb205ae45f0b421be1657259b4943ac40c95094ab877f3bcbe12cd544dcbe",
  "web/icons/Icon-maskable-192.png":
      "d2c842e22a9f4ec9d996b23373a905c88d9a203b220c5c151885ad621f974b5c",
  "web/icons/Icon-maskable-512.png":
      "6aee06cdcab6b2aef74b1734c4778f4421d2da100b0ff9e52b21b55240202929",
  "windows/runner/resources/app_icon.ico":
      "c098d3fc85cacff98b8e69811b48e9f0d852fcee278132d794411d978869cbf8",
};
