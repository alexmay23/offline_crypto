Pod::Spec.new do |s|
  s.name             = 'offline_core_ffi'
  s.version          = '0.1.0'
  s.summary          = 'Rust FFI bindings for the offline note protocol.'
  s.description      = 'Packages the shared Rust offline_core library for Flutter FFI.'
  s.homepage         = 'https://example.com'
  s.license          = { :type => 'MIT' }
  s.author           = { 'Offline' => 'dev@example.com' }
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.dependency 'FlutterMacOS'
  s.platform = :osx, '10.15'
  s.pod_target_xcconfig = {
    'DEFINES_MODULE' => 'YES',
    'OTHER_LDFLAGS' => '-force_load $(PODS_TARGET_SRCROOT)/Libraries/liboffline_ffi.a',
  }
  s.swift_version = '5.0'
end
