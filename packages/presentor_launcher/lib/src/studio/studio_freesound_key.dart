import "dart:convert";
import "dart:io";

import "package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart";
import "package:presentor_launcher/src/studio/studio_freesound.dart";

const _account = "com.presentor.launcher.freesound";
const _label = "Presentor Freesound API key";

/// The key in the Keychain of a Mac or the Credential Locker of Windows.
class SystemKeyStore implements FreesoundKeyStore {
  /// The store of the system it runs on.
  const SystemKeyStore();

  static const _entry = "$_account.apiKey";
  static const _options = {
    "accountName": _account,
    "accessibility": "unlocked",
    "label": _label,
    "synchronizable": "false",
    "useSecureEnclave": "false",
    "usesDataProtectionKeychain": "false",
    "useBackwardCompatibility": "false",
  };

  static FlutterSecureStoragePlatform get _storage =>
      FlutterSecureStoragePlatform.instance;

  @override
  Future<String?> readKey() => _storage.read(key: _entry, options: _options);

  @override
  Future<void> saveKey(String value) =>
      _storage.write(key: _entry, value: value, options: _options);

  @override
  Future<void> removeKey() => _storage.delete(key: _entry, options: _options);
}

/// The key in the keyring of a Linux desktop, through its `secret-tool`
/// program, so neither building nor running Presentor needs a keyring library
/// for someone who saves no key.
class SecretToolKeyStore implements FreesoundKeyStore {
  /// A store that runs [tool].
  const SecretToolKeyStore({this.tool = "secret-tool"});

  /// The program that reads and writes the keyring.
  final String tool;

  static const _about = ["application", _account];

  @override
  Future<String?> readKey() async {
    final ProcessResult found;
    try {
      found = await Process.run(tool, ["lookup", ..._about]);
    } on ProcessException {
      return null;
    }
    if (found.exitCode == 0) return found.stdout as String;
    if ((found.stderr as String).trim().isEmpty) return null;
    throw const FreesoundFailure("The keyring could not be read");
  }

  @override
  Future<void> saveKey(String value) async {
    final Process saving;
    try {
      saving = await Process.start(tool, [
        "store",
        "--label=$_label",
        ..._about,
      ]);
    } on ProcessException {
      throw const FreesoundFailure(
        "Install secret-tool (the package libsecret-tools or libsecret) to "
        "keep a key, or start Presentor with FREESOUND_API_KEY set",
      );
    }
    final said = Future.wait([
      saving.stdout.drain<void>(),
      saving.stderr.drain<void>(),
    ]);
    saving.stdin.add(utf8.encode(value));
    await saving.stdin.close();
    await said;
    if (await saving.exitCode == 0) return;
    throw const FreesoundFailure(
      "Could not save the key. Unlock the keyring and try again",
    );
  }

  @override
  Future<void> removeKey() async {
    final removed = await Process.run(tool, ["clear", ..._about]);
    if (removed.exitCode == 0) return;
    throw const FreesoundFailure(
      "Could not remove the key. Unlock the keyring and try again",
    );
  }
}
