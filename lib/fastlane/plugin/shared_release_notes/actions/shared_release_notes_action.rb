require 'fastlane/action'
require 'fastlane_core/configuration/config_item'
require 'fastlane_core/ui/ui'
require_relative '../helper/shared_release_notes_helper'

module Fastlane
  module Actions
    # Selects handwritten release notes from a built artifact or an explicit app version.
    class SharedReleaseNotesAction < Action
      # Validates one source and returns its version and translated notes without contacting either store.
      def self.run(params)
        platform = resolve_platform(params)

        options = { directory: File.expand_path(params[:directory]), locales: params[:locales], locale_mapping: params[:locale_mapping] || {} }
        if params[:ipa]
          Helper::SharedReleaseNotesHelper.from_ipa(artifact: File.expand_path(params[:ipa]), **options)
        elsif params[:aab]
          Helper::SharedReleaseNotesHelper.from_aab(artifact: File.expand_path(params[:aab]), bundletool: params[:bundletool] || ENV.fetch('BUNDLETOOL', 'bundletool'), **options)
        else
          { version: params[:version], notes: Helper::SharedReleaseNotesHelper.load(version: params[:version], platform: platform, **options) }
        end
      end

      def self.resolve_platform(params)
        sources = [:ipa, :aab, :version].reject { |key| params[key].nil? }
        FastlaneCore::UI.user_error!('Provide exactly one of ipa, aab, or version') unless sources.length == 1

        inferred_platform = { ipa: :ios, aab: :android }[sources.first]
        platform = params[:platform]&.to_sym || inferred_platform
        FastlaneCore::UI.user_error!('platform must be ios or android; specify it when using version') unless [:ios, :android].include?(platform)
        if inferred_platform && platform != inferred_platform
          FastlaneCore::UI.user_error!("#{sources.first} requires platform #{inferred_platform}")
        end
        platform
      end
      private_class_method :resolve_platform

      # Describes the action in Fastlane's action listing.
      def self.description
        'Select and validate shared, handwritten store release notes by app version'
      end

      # Identifies the plugin maintainer.
      def self.authors
        ['Yunseok Kang']
      end

      # Documents the result consumed by upload_to_app_store or the Play metadata helper.
      def self.return_value
        'Hash containing :version and :notes keyed by store locale; AAB sources also include :version_code'
      end

      # Explains the source format and locale validation contract.
      def self.details
        'Reads notes from the file named after the IPA marketing version, AAB versionName, or explicit version. Uses the default file if the version file is missing. Validates UTF-8, Google Play language tags, required locales and the shared 500-character limit before any upload.'
      end

      # Declares supported sources, project locales and the optional bundletool executable.
      def self.available_options
        [
          FastlaneCore::ConfigItem.new(key: :directory, description: 'Directory containing extensionless release notes named by version and an optional default file', type: String),
          FastlaneCore::ConfigItem.new(key: :ipa, description: 'IPA whose marketing version selects the notes', type: String, optional: true),
          FastlaneCore::ConfigItem.new(key: :aab, description: 'AAB whose versionName selects the notes', type: String, optional: true),
          FastlaneCore::ConfigItem.new(key: :version, description: 'Explicit major.minor.patch version for validation without an artifact', type: String, optional: true),
          FastlaneCore::ConfigItem.new(key: :platform, description: 'ios or android, inferred from an artifact and required for an explicit version', type: String, optional: true),
          FastlaneCore::ConfigItem.new(key: :locales, description: 'Exact required Google Play language tags, otherwise all languages in the file are used', type: Array, optional: true),
          FastlaneCore::ConfigItem.new(key: :locale_mapping, description: 'Google Play to App Store locale overrides', type: Hash, default_value: {}, optional: true),
          FastlaneCore::ConfigItem.new(key: :bundletool, env_name: 'BUNDLETOOL', description: 'bundletool executable used to read an AAB', type: String, default_value: 'bundletool', optional: true)
        ]
      end

      # Supports both mobile stores and platform-independent validation lanes.
      def self.is_supported?(platform)
        [nil, :ios, :android].include?(platform)
      end
    end
  end
end
