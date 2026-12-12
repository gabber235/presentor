/// The version of this command line. Presentor releases the framework and
/// the command line together, so it is also the framework version a talks
/// folder is brought to by `presentor upgrade`. A test keeps it equal to the
/// version in the package's pubspec.
const cliVersion = "0.1.0"; // x-release-please-version

/// How a person updates this command line itself.
const cliUpdateCommand = "dart pub global activate presentor_cli";
