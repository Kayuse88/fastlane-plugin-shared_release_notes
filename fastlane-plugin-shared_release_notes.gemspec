lib = File.expand_path("lib", __dir__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)
require 'fastlane/plugin/shared_release_notes/version'

Gem::Specification.new do |spec|
  spec.name          = 'fastlane-plugin-shared_release_notes'
  spec.version       = Fastlane::SharedReleaseNotes::VERSION
  spec.author        = 'Yunseok Kang'
  spec.email         = 'kayuse@icloud.com'

  spec.summary       = 'Share handwritten versioned release notes between App Store and Google Play'
  spec.description   = 'Select release notes from IPA or AAB versions, validate language blocks, and prepare localized store metadata.'
  spec.homepage      = 'https://github.com/Kayuse88/fastlane-plugin-shared_release_notes'
  spec.license       = "MIT"

  spec.files         = Dir["lib/**/*"] + %w(README.md LICENSE)
  spec.require_paths = ['lib']
  spec.metadata['rubygems_mfa_required'] = 'true'
  spec.metadata['source_code_uri'] = spec.homepage
  spec.required_ruby_version = '>= 3.2.0'

  spec.add_dependency('rexml', '~> 3.4', '>= 3.4.2')
end
