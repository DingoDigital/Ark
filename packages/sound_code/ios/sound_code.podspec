Pod::Spec.new do |s|
  s.name             = 'sound_code'
  s.version          = '1.0.0'
  s.summary          = 'Sound to a small file and back.'
  s.homepage         = 'https://dingodigital.app'
  s.license          = { :type => 'MIT' }
  s.author           = 'Dingo Digital'
  s.source           = { :path => '.' }
  s.source_files     = 'sound_code/Sources/sound_code/**/*.swift'
  s.dependency 'Flutter'
  s.platform         = :ios, '13.0'
  s.swift_version    = '5.0'
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
end
