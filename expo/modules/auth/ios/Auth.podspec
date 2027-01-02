Pod::Spec.new do |s|
  s.name = 'Auth'
  s.version = '1.0.0'
  s.summary = 'Pichu sign-in'
  s.homepage = 'https://expo.dev'
  s.license = 'MIT'
  s.author = 'Neon'
  s.platform = :ios, '16.4'
  s.source = { :path => '.' }
  s.static_framework = true
  s.dependency 'ExpoModulesCore'
  s.dependency 'GoogleSignIn', '>= 9.0', '< 11.0'
  s.source_files = '*.swift'
end
