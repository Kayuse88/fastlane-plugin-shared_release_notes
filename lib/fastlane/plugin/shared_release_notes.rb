require 'fastlane/plugin/shared_release_notes/version'

module Fastlane
  module SharedReleaseNotes
    # Lists the packaged actions and helpers for Fastlane's plugin discovery.
    def self.all_classes
      Dir[File.join(__dir__, 'shared_release_notes', '{actions,helper}', '*.rb')]
    end
  end
end

Fastlane::SharedReleaseNotes.all_classes.each { |path| require path }
