Pod::Spec.new do |s|
  s.name             = "presentor_launcher"
  s.version          = "0.0.1"
  s.summary          = "The launcher app of a Presentor talks folder."
  s.homepage         = "https://github.com/gabber235/presentor"
  s.license          = { :file => "../LICENSE" }
  s.author           = "Presentor"
  s.source           = { :path => "." }
  s.source_files     = "presentor_launcher/Sources/presentor_launcher/**/*.swift"
  s.dependency "FlutterMacOS"

  s.platform = :osx, "12.0"
  s.pod_target_xcconfig = { "DEFINES_MODULE" => "YES" }
  s.swift_version = "5.0"
end
