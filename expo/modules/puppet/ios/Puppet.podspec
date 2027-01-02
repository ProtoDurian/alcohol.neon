Pod::Spec.new do |s|
  s.name = 'Puppet'
  s.version = '1.0.0'
  s.summary = 'Metal puppet mesh player'
  s.homepage = 'https://expo.dev'
  s.license = 'MIT'
  s.author = 'Neon'
  s.platform = :ios, '16.4'
  s.swift_version = '5.9'
  s.source = { :path => '.' }
  s.static_framework = true
  s.dependency 'ExpoModulesCore'
  s.frameworks = 'Metal', 'QuartzCore', 'UIKit'
  s.source_files = '*.swift'
  s.resources = 'Assets/wisp-*.puppet.json', 'Assets/wisp-*.webp'
end
