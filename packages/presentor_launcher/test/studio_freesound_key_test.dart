@TestOn("vm")
library;

import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:presentor_launcher/src/studio/studio_freesound.dart";
import "package:presentor_launcher/src/studio/studio_freesound_key.dart";

void main() {
  late Directory folder;

  setUp(() => folder = Directory.systemTemp.createTempSync("freesound_key"));
  tearDown(() => folder.deleteSync(recursive: true));

  SecretToolKeyStore storeOf(String script) {
    final tool = File("${folder.path}/secret-tool")
      ..writeAsStringSync("#!/bin/sh\n$script\n");
    Process.runSync("chmod", ["+x", tool.path]);
    return SecretToolKeyStore(tool: tool.path);
  }

  test(
    "a key is kept in the keyring and never named on a command line",
    () async {
      final store = storeOf('''
echo "\$*" >> "${folder.path}/calls"
case \$1 in
store) cat > "${folder.path}/kept" ;;
lookup) cat "${folder.path}/kept" 2>/dev/null || exit 1 ;;
clear) rm "${folder.path}/kept" ;;
esac''');
      expect(
        await store.readKey(),
        isNull,
        reason: "a keyring without a key should read as none",
      );
      await store.saveKey("made-up-key");
      expect(
        await store.readKey(),
        "made-up-key",
        reason: "the saved key should be read back",
      );
      await store.removeKey();
      expect(
        await store.readKey(),
        isNull,
        reason: "a removed key should be gone",
      );
      expect(
        File("${folder.path}/calls").readAsStringSync(),
        isNot(contains("made-up-key")),
        reason: "other programs can read a command line",
      );
    },
  );

  test(
    "a machine without a keyring program searches with no saved key",
    () async {
      final store = SecretToolKeyStore(tool: "${folder.path}/none");
      expect(
        await store.readKey(),
        isNull,
        reason: "someone who saves no key should not be told of a problem",
      );
      await expectLater(
        store.saveKey("made-up-key"),
        throwsA(
          isA<FreesoundFailure>().having(
            (failure) => failure.message,
            "message",
            allOf(contains("libsecret"), contains("FREESOUND_API_KEY")),
          ),
        ),
        reason: "saving should say what to install, or how to do without",
      );
    },
  );

  test("a locked keyring is a problem, not a missing key", () async {
    await expectLater(
      storeOf("echo locked >&2; exit 1").readKey(),
      throwsA(isA<FreesoundFailure>()),
      reason: "the presenter should learn why their key is not used",
    );
  });
}
