Pod::Spec.new do |s|
 s.name = 'PocketAI'
 s.version = '0.1.0'
 s.summary = 'Local Apple Intelligence bridge'
 s.description = 'Local inference only'
 s.license = { :type => 'MIT' }
 s.author = 'PocketPet'
 s.homepage = 'https://example.com'
 s.platform = :ios, '15.1'
 s.source = { :git => '' }
 s.static_framework = true
 s.dependency 'ExpoModulesCore'
 s.source_files = '**/*.{h,m,mm,swift}'
 s.swift_version = '5.0'
end

