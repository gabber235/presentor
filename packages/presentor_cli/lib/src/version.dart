/// The version of this command line. Presentor releases the framework and
/// the command line together, so it is also the framework version a talks
/// folder is brought to by `presentor upgrade`. A test keeps it equal to the
/// version in the package's pubspec.
const cliVersion = "0.1.3"; // x-release-please-version

/// How a person installs this command line, and updates it.
const cliUpdateCommand = "dart install presentor_cli";
