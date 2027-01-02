Pod::Spec.new do |s|
  s.name = 'Measure'
  s.version = '1.0.0'
  s.summary = 'Local frame meter'
  s.homepage = 'https://expo.dev'
  s.license = 'MIT'
  s.author = 'Neon'
  s.platform = :ios, '16.4'
  s.source = { :path => '.' }
  s.static_framework = true
  s.dependency 'ExpoModulesCore'
  s.source_files = '*.swift'
end
