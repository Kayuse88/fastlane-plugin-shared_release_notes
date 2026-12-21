require 'fileutils'
require 'open3'
require 'rexml/document'
require 'tmpdir'

module Fastlane
  module Helper
    # Reads handwritten versioned notes and prepares temporary Google Play metadata.
    class SharedReleaseNotesHelper
      PLAY_TO_IOS = {
        'ja-JP' => 'ja', 'ko-KR' => 'ko', 'zh-CN' => 'zh-Hans', 'zh-TW' => 'zh-Hant'
      }.freeze
      LOCALE_PATTERN = /\A[a-z]{2,3}(?:-[A-Za-z0-9]{2,8})*\z/
      ANDROID_NAMESPACE = 'http://schemas.android.com/apk/res/android'.freeze
      private_constant :PLAY_TO_IOS, :LOCALE_PATTERN, :ANDROID_NAMESPACE

      # Reads the IPA marketing version and loads its notes using App Store locale names.
      def self.from_ipa(artifact:, directory:, locales: nil, locale_mapping: {})
        require 'fastlane_core/ipa_file_analyser'
        raise "IPA not found: #{artifact}" unless File.file?(artifact)

        version = FastlaneCore::IpaFileAnalyser.fetch_app_version(artifact)
        { version: version, notes: load(version: version, platform: :ios, directory: directory, locales: locales, locale_mapping: locale_mapping) }
      end

      # Reads versionName and versionCode with bundletool and loads notes using Play locale names.
      def self.from_aab(artifact:, directory:, locales: nil, locale_mapping: {}, bundletool: ENV.fetch('BUNDLETOOL', 'bundletool'))
        raise "App bundle not found: #{artifact}" unless File.file?(artifact)

        command = [bundletool, 'dump', 'manifest', "--bundle=#{artifact}", '--module=base']
        xml, error, status = begin
          Open3.capture3(*command)
        rescue Errno::ENOENT
          raise 'bundletool executable not found. Install bundletool or set BUNDLETOOL to its executable path.'
        end
        raise "Could not read AAB manifest: #{error.strip}" unless status.success?

        manifest = REXML::Document.new(xml).elements['manifest']
        raise "Expected an Android manifest in #{artifact}" unless manifest

        version = manifest.attributes.get_attribute_ns(ANDROID_NAMESPACE, 'versionName')&.value
        version_code = manifest.attributes.get_attribute_ns(ANDROID_NAMESPACE, 'versionCode')&.value
        validate_version_code(version_code)
        {
          version: version,
          version_code: version_code.to_i,
          notes: load(version: version, platform: :android, directory: directory, locales: locales, locale_mapping: locale_mapping)
        }
      rescue REXML::ParseException => e
        raise "Invalid AAB manifest in #{artifact}: #{e.message}"
      end

      # Loads one file for the platform and version and validates its locales and 500-character limit.
      def self.load(version:, platform:, directory:, locales: nil, locale_mapping: {})
        raise "Unsupported release notes platform: #{platform}" unless [:ios, :android].include?(platform)

        mapping = validate_mapping(locale_mapping)
        source = notes_path(directory:, platform:, version:)
        translations = read_translations(source)
        selected_locales = locales || translations.keys
        validate_locales(selected_locales)
        unexpected = translations.keys - selected_locales
        raise "Unknown release notes locales in #{source}: #{unexpected.join(', ')}" unless unexpected.empty?

        notes = {}
        selected_locales.each do |locale|
          entry = "#{source} (#{locale})"
          text = translations.fetch(locale) { raise "Release notes missing: #{entry}" }
          target = platform == :ios ? mapping.fetch(locale, locale) : locale
          raise "Multiple release notes locales map to #{target}: #{source}" if notes.key?(target)

          notes[target] = validate_text(text, entry)
        end
        notes
      end

      # Yields isolated Play changelogs and optional screenshots, deleting staging files even if the block fails.
      def self.with_android_metadata(release:, metadata_directory: nil, screenshots: false)
        version_code = release.fetch(:version_code)
        validate_version_code(version_code)
        translations = release.fetch(:notes)
        raise 'Expected release notes keyed by Google Play locale' unless translations.kind_of?(Hash)

        validate_locales(translations.keys)
        notes = translations.to_h { |locale, text| [locale, validate_text(text, locale)] }
        Dir.mktmpdir('shared-release-notes-') do |staging|
          notes.each do |locale, text|
            target = File.join(staging, locale, 'changelogs')
            FileUtils.mkdir_p(target)
            File.write(File.join(target, "#{version_code}.txt"), text, encoding: 'UTF-8')
          end
          copy_screenshots(metadata_directory, staging) if screenshots
          yield(staging)
        end
      end

      def self.notes_path(directory:, platform:, version:)
        unless version.kind_of?(String) && version.match?(/\A\d+\.\d+\.\d+\z/)
          raise "Expected an app version such as 4.1.0, got #{version.inspect}"
        end

        platform_path = File.join(directory, platform.to_s, version)
        return platform_path if File.file?(platform_path)

        shared_path = File.join(directory, version)
        return shared_path if File.file?(shared_path)

        fallback = File.join(directory, 'default')
        return fallback if File.file?(fallback)

        raise "Release notes file missing: #{shared_path}"
      end

      def self.read_translations(source)
        contents = File.read(source, encoding: 'UTF-8')
        raise "Release notes must be UTF-8: #{source}" unless contents.valid_encoding?

        translations = parse_translations(contents.gsub("\r\n", "\n"), source)
        raise "Release notes empty: #{source}" if translations.empty?

        translations
      end

      def self.copy_screenshots(metadata_directory, staging)
        unless metadata_directory && File.directory?(metadata_directory)
          raise "Screenshot metadata directory missing: #{metadata_directory}"
        end

        Dir.glob(File.join(metadata_directory, '*', 'images')).each do |source|
          target = File.join(staging, File.basename(File.dirname(source)))
          FileUtils.mkdir_p(target)
          FileUtils.cp_r(source, target)
        end
      end

      def self.validate_version_code(version_code)
        unless version_code.to_s.match?(/\A[1-9]\d*\z/)
          raise "Invalid AAB versionCode: #{version_code.inspect}"
        end
      end

      def self.validate_locales(locales)
        unless locales.kind_of?(Array) && !locales.empty? && locales.all? { |locale| locale.kind_of?(String) && locale.match?(LOCALE_PATTERN) }
          raise 'Expected a nonempty list of language tags such as en-US and ko-KR'
        end
        raise 'Duplicate required release notes locales' unless locales.uniq == locales
      end

      def self.validate_mapping(locale_mapping)
        raise 'Expected locale_mapping to be a Hash of language tags' unless locale_mapping.kind_of?(Hash)

        locale_mapping.each do |source, target|
          validate_locales([source])
          validate_locales([target])
        end
        PLAY_TO_IOS.merge(locale_mapping)
      end

      def self.validate_text(text, entry)
        raise "Release notes must be a string: #{entry}" unless text.kind_of?(String)
        raise "Release notes must be UTF-8: #{entry}" unless text.encoding == Encoding::UTF_8 && text.valid_encoding?

        text = text.gsub("\r\n", "\n").strip
        raise "Release notes empty: #{entry}" if text.empty?
        raise "Release notes exceed 500 characters: #{entry}" if text.length > 500

        text
      end

      def self.parse_translations(contents, source)
        translations = {}
        locale = nil
        contents.each_line.with_index(1) do |line, number|
          tag = line.strip
          case tag
          when %r{\A</[\w-]+>\z}
            raise "Unexpected #{tag} at #{source}:#{number}" unless tag == "</#{locale}>"

            locale = nil
          when /\A<[\w-]+>\z/
            locale = start_translation(tag, locale, translations, "#{source}:#{number}")
          else
            if locale
              translations.fetch(locale) << line
            elsif !tag.empty?
              raise "Expected a language tag on its own line at #{source}:#{number}"
            end
          end
        end
        raise "Missing </#{locale}> at end of #{source}" if locale

        translations
      end

      def self.start_translation(tag, current_locale, translations, location)
        raise "Missing </#{current_locale}> before #{tag} at #{location}" if current_locale

        locale = tag.delete_prefix('<').delete_suffix('>')
        raise "Unknown release notes locale #{tag} at #{location}" unless locale.match?(LOCALE_PATTERN)
        raise "Duplicate #{tag} at #{location}" if translations.key?(locale)

        translations[locale] = +''
        locale
      end
      private_class_method :notes_path, :read_translations, :copy_screenshots, :validate_version_code, :validate_locales, :validate_mapping,
                           :validate_text, :parse_translations, :start_translation
    end
  end
end
