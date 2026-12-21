$LOAD_PATH.unshift(File.expand_path('../lib', __dir__))

require 'simplecov'
SimpleCov.start

require 'fastlane'
require 'fastlane/plugin/shared_release_notes'
require 'cfpropertylist'
require 'fileutils'
require 'rbconfig'
require 'tmpdir'
require 'zip'

Fastlane.load_actions

# Builds isolated handwritten notes and synthetic artifacts without accessing a store.
module ReleaseNotesFixtures
  # Writes language-tagged notes and returns their path inside this example's temporary directory.
  def write_notes(notes, version: '4.1.0', platform: nil)
    directory = platform ? File.join(@directory, platform.to_s) : @directory
    FileUtils.mkdir_p(directory)
    path = File.join(directory, version)
    blocks = notes.map { |locale, text| "<#{locale}>\n#{text}\n</#{locale}>\n" }
    File.write(path, blocks.join("\n"), encoding: 'UTF-8')
    path
  end

  # Writes an IPA with a binary main plist and an extension carrying a different version.
  def write_ipa(version: '4.1.0')
    path = File.join(@root, 'example app.ipa')
    Zip::File.open(path, create: true) do |zip|
      {
        'Payload/Example.app/Info.plist' => version,
        'Payload/Example.app/PlugIns/Widget.appex/Info.plist' => '99.0.0'
      }.each do |entry, app_version|
        plist = CFPropertyList::List.new
        plist.value = CFPropertyList.guess(
          'CFBundleIdentifier' => 'example.app',
          'CFBundleVersion' => '77',
          'CFBundleShortVersionString' => app_version
        )
        zip.get_output_stream(entry) { |stream| stream.write(plist.to_str(CFPropertyList::List::FORMAT_BINARY)) }
      end
    end
    path
  end

  # Writes a manifest fixture consumed by the fake bundletool executable.
  def write_aab(version: '4.1.0', version_code: '77')
    path = File.join(@root, 'example with spaces;literal.aab')
    File.write(path, "<manifest xmlns:a=\"http://schemas.android.com/apk/res/android\" a:versionName=\"#{version}\" a:versionCode=\"#{version_code}\"/>")
    path
  end

  # Creates an executable that verifies arguments and emits an isolated AAB fixture's manifest.
  def write_bundletool
    path = File.join(@root, 'fake bundletool')
    File.write(path, <<~RUBY)
      #!#{RbConfig.ruby}
      unless ARGV.length == 4 && ARGV.first(2) == ['dump', 'manifest'] && ARGV.last == '--module=base'
        abort 'Unexpected bundletool arguments'
      end
      manifest = File.read(ARGV.fetch(2).delete_prefix('--bundle='))
      abort 'invalid bundle fixture' if manifest == 'broken'
      print manifest
    RUBY
    FileUtils.chmod(0o755, path)
    path
  end
end

RSpec.configure do |config|
  config.include(ReleaseNotesFixtures)
  config.around do |example|
    Dir.mktmpdir('shared release notes ') do |root|
      @root = root
      @directory = File.join(root, 'notes')
      FileUtils.mkdir_p(@directory)
      example.run
    end
  end
end
