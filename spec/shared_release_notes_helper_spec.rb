describe Fastlane::Helper::SharedReleaseNotesHelper do
  # Loads one fixture version with optional per-project locale configuration.
  def load_notes(platform: :ios, version: '4.1.0', **options)
    described_class.load(version: version, platform: platform, directory: @directory, **options)
  end

  describe '.load' do
    it 'overrides shared notes only for the matching platform and version' do
      write_notes({ 'en-US' => 'Shared' })
      write_notes({ 'en-US' => 'Widgets' }, platform: :ios)
      write_notes({ 'en-US' => 'Next release' }, version: '4.2.0')

      expect(load_notes(platform: :ios)).to eq('en-US' => 'Widgets')
      expect(load_notes(platform: :android)).to eq('en-US' => 'Shared')
      expect(load_notes(platform: :ios, version: '4.2.0')).to eq('en-US' => 'Next release')
    end

    it 'uses default for the other platform when there is no shared version file' do
      write_notes({ 'en-US' => 'General fixes' }, version: 'default')
      write_notes({ 'en-US' => 'Notifications' }, platform: :android)

      expect(load_notes(platform: :android)).to eq('en-US' => 'Notifications')
      expect(load_notes(platform: :ios)).to eq('en-US' => 'General fixes')
    end

    it 'reports missing translations in the platform file even when shared notes contain them' do
      write_notes({ 'en-US' => 'Shared', 'ko-KR' => '공통' })
      path = write_notes({ 'en-US' => 'Widgets' }, platform: :ios)

      expect { load_notes(platform: :ios, locales: ['en-US', 'ko-KR']) }.to raise_error(StandardError, "Release notes missing: #{path} (ko-KR)")
    end

    it 'prefers the version file over default on both platforms' do
      write_notes({ 'en-US' => 'General fixes' }, version: 'default')
      File.write(File.join(@directory, '1.0.0'), "<ko-KR>\n수정\n</ko-KR>")

      expect(load_notes(version: '1.0.0')).to eq('ko' => '수정')
      expect(load_notes(version: '1.0.0', platform: :android)).to eq('ko-KR' => '수정')
    end

    it 'uses default when the requested version is missing and maps iOS locales' do
      write_notes({ 'ko-KR' => '버그 수정' }, version: 'default')

      expect(load_notes).to eq('ko' => '버그 수정')
    end

    it 'reports validation errors in the selected default file' do
      path = write_notes({ 'en-US' => '' }, version: 'default')

      expect { load_notes }.to raise_error(StandardError, "Release notes empty: #{path} (en-US)")
    end

    it 'reports the missing version file when only a .txt file exists' do
      write_notes({ 'en-US' => 'Fixes' }, version: '4.1.0.txt')
      path = File.join(@directory, '4.1.0')

      expect { load_notes }.to raise_error(StandardError, "Release notes file missing: #{path}")
    end

    it 'ignores the .txt file when both names exist' do
      write_notes({ 'en-US' => 'Current' })
      write_notes({ 'en-US' => 'Outdated' }, version: '4.1.0.txt')

      expect(load_notes).to eq('en-US' => 'Current')
    end

    it 'reports an invalid extensionless file even when the .txt file is valid' do
      path = File.join(@directory, '4.1.0')
      File.binwrite(path, "\xff".b)
      write_notes({ 'en-US' => 'Fixes' }, version: '4.1.0.txt')

      expect { load_notes }.to raise_error(StandardError, "Release notes must be UTF-8: #{path}")
    end

    it 'infers languages without requiring the original application locale list' do
      write_notes({ 'en-US' => 'Fixes', 'pt-BR' => 'Correções' })

      expect(load_notes).to eq('en-US' => 'Fixes', 'pt-BR' => 'Correções')
    end

    it 'maps shared Play tags to their App Store counterparts' do
      translations = { 'ko-KR' => 'Bug fixes', 'ja-JP' => '修正', 'zh-CN' => '修复', 'zh-TW' => '修正', 'th' => 'แก้ไข' }
      write_notes(translations)

      expect(load_notes.keys).to eq(['ko', 'ja', 'zh-Hans', 'zh-Hant', 'th'])
      expect(load_notes(platform: :android)).to eq(translations)
    end

    it 'uses the requested version instead of a newer or draft version' do
      write_notes({ 'en-US' => 'Old wording' }, version: '4.0.1')
      write_notes({ 'en-US' => 'Current wording' })
      write_notes({ 'en-US' => 'Draft wording' }, version: '4.2.0.draft')

      expect(load_notes(version: '4.0.1')).to eq('en-US' => 'Old wording')
      expect { load_notes(version: '4.2.0') }.to raise_error(StandardError, /missing/i)
    end

    it 'preserves handwritten quotes, ampersands, angle brackets and blank lines' do
      text = "First line & \"quotation\"\n\nSecond line < 3"
      path = write_notes({ 'ko-KR' => "  #{text}  " })
      File.binwrite(path, File.read(path).gsub("\n", "\r\n"))

      expect(load_notes).to eq('ko' => text)
    end

    it 'counts Unicode characters rather than UTF-8 bytes on both platforms' do
      write_notes({ 'ko-KR' => '★' * 500 })

      expect(load_notes.fetch('ko').length).to eq(500)
      expect(load_notes(platform: :android).fetch('ko-KR').length).to eq(500)

      write_notes({ 'ko-KR' => '★' * 501 })
      expect { load_notes }.to raise_error(StandardError, /500/)
      expect { load_notes(platform: :android) }.to raise_error(StandardError, /500/)
    end

    ['', " \n\t"].each do |text|
      it "rejects an empty translation #{text.inspect}" do
        write_notes({ 'en-US' => text })

        expect { load_notes }.to raise_error(StandardError, /empty/i)
      end
    end

    it 'rejects an empty file when locales are inferred' do
      write_notes({ 'en-US' => 'General fixes' }, version: 'default')
      File.write(File.join(@directory, '4.1.0'), "\n  \n")

      expect { load_notes }.to raise_error(StandardError, /empty/i)
    end

    it 'rejects invalid UTF-8 before parsing' do
      File.binwrite(File.join(@directory, '4.1.0'), "\xff".b)

      expect { load_notes }.to raise_error(StandardError, /UTF-8/)
    end

    [nil, '', '../4.1.0', '4.1.0/', "4.1.0\n", '4.1.0.txt', 'latest'].each do |version|
      it "rejects unsafe or invalid version #{version.inspect}" do
        expect { load_notes(version: version) }.to raise_error(StandardError, /version/i)
      end
    end

    it 'rejects unsupported target platforms' do
      write_notes({ 'en-US' => 'Fixes' })

      expect { load_notes(platform: :unknown) }.to raise_error(StandardError, /platform/i)
    end

    it 'requires all explicitly configured locales' do
      write_notes({ 'en-US' => 'Fixes' })
      write_notes({ 'en-US' => 'General fixes', 'ko-KR' => '버그 수정' }, version: 'default')

      expect { load_notes(locales: ['en-US', 'ko-KR']) }.to raise_error(StandardError, /missing/i)
    end

    it 'rejects a locale outside the explicitly configured set' do
      write_notes({ 'en-US' => 'Fixes', 'ko-KR' => 'Bug fixes' })

      expect { load_notes(locales: ['en-US']) }.to raise_error(StandardError, /locale/i)
    end

    it 'applies explicit mappings and rejects mappings that would overwrite a translation' do
      write_notes({ 'es-419' => 'Correcciones', 'es-ES' => 'Mejoras' })

      expect(load_notes(locale_mapping: { 'es-419' => 'es-MX' })).to eq('es-MX' => 'Correcciones', 'es-ES' => 'Mejoras')
      expect do
        load_notes(locale_mapping: { 'es-419' => 'es-ES' })
      end.to raise_error(StandardError, /map/i)
    end

    {
      'duplicate blocks' => "<en-US>\nFirst\n</en-US>\n<en-US>\nSecond\n</en-US>",
      'mismatched closing tags' => "<en-US>\nFixes\n</ko-KR>",
      'nested language tags' => "<en-US>\n<ko-KR>\nFixes\n</ko-KR>\n</en-US>",
      'unclosed blocks' => "<en-US>\nFixes",
      'a closing tag without an opening tag' => '</en-US>',
      'inline language delimiters' => '<en-US>Fixes</en-US>',
      'text outside language blocks' => "<en-US>\nFixes\n</en-US>\nstray text",
      'a locale containing a path' => "<../en-US>\nFixes\n</../en-US>"
    }.each do |name, contents|
      it "rejects #{name}" do
        File.write(File.join(@directory, '4.1.0'), contents)

        expect { load_notes }.to raise_error(StandardError)
      end
    end

    it 'does not leak required languages or custom mappings between projects' do
      write_notes({ 'es-419' => 'Primera aplicación' })
      expect(load_notes(locales: ['es-419'], locale_mapping: { 'es-419' => 'es-MX' })).to eq('es-MX' => 'Primera aplicación')

      write_notes({ 'es-419' => 'Segunda aplicación', 'ko-KR' => 'Second app' })
      expect(load_notes).to eq('es-419' => 'Segunda aplicación', 'ko' => 'Second app')
    end
  end

  describe '.from_aab' do
    before do
      write_notes({ 'en-US' => 'Fixes' })
      @bundletool = write_bundletool
    end

    it 'uses the BUNDLETOOL environment override when no executable argument is supplied' do
      previous = ENV.fetch('BUNDLETOOL', nil)
      ENV['BUNDLETOOL'] = @bundletool
      begin
        release = described_class.from_aab(artifact: write_aab, directory: @directory)
        expect(release.fetch(:version_code)).to eq(77)
      ensure
        ENV['BUNDLETOOL'] = previous
      end
    end

    it 'reports an unavailable executable' do
      expect do
        described_class.from_aab(artifact: write_aab, directory: @directory, bundletool: File.join(@root, 'missing'))
      end.to raise_error(StandardError, /bundletool/i)
    end

    it 'reports bundletool failure without reading unrelated release notes' do
      artifact = write_aab
      File.write(artifact, 'broken')

      expect do
        described_class.from_aab(artifact: artifact, directory: @directory, bundletool: @bundletool)
      end.to raise_error(StandardError, /invalid bundle fixture/)
    end

    it 'rejects an invalid Android version code' do
      expect do
        described_class.from_aab(artifact: write_aab(version_code: '0'), directory: @directory, bundletool: @bundletool)
      end.to raise_error(StandardError, /versionCode/)
    end

    it 'rejects a malformed manifest version' do
      expect do
        described_class.from_aab(artifact: write_aab(version: '../4.1.0'), directory: @directory, bundletool: @bundletool)
      end.to raise_error(StandardError, /version/i)
    end
  end

  describe '.with_android_metadata' do
    before do
      @release = { version: '4.1.0', version_code: 77, notes: { 'ko-KR' => 'Bug fixes', 'en-US' => 'Fixes' } }
      @metadata = File.join(@root, 'metadata')
      @image = File.join(@metadata, 'ko-KR/images/phoneScreenshots/01.png')
      FileUtils.mkdir_p(File.dirname(@image))
      File.binwrite(@image, 'image bytes')
      FileUtils.mkdir_p(File.join(@metadata, 'en-US/changelogs'))
      File.write(File.join(@metadata, 'en-US/changelogs/default.txt'), 'Stale fallback')
      File.write(File.join(@metadata, 'en-US/changelogs/77.txt'), 'Stale version text')
    end

    it 'stages only selected notes without copying stale fallbacks or modifying the source' do
      staging = nil
      result = described_class.with_android_metadata(release: @release, metadata_directory: @metadata, screenshots: false) do |path|
        staging = path
        expect(File.read(File.join(path, 'en-US/changelogs/77.txt'))).to eq('Fixes')
        expect(File.read(File.join(path, 'ko-KR/changelogs/77.txt'))).to eq('Bug fixes')
        expect(Dir.glob(File.join(path, '**/default.txt'))).to be_empty
        expect(Dir.glob(File.join(path, '**/images'))).to be_empty
        :uploaded
      end

      expect(result).to eq(:uploaded)
      expect(File.exist?(staging)).to be(false)
      expect(File.read(File.join(@metadata, 'en-US/changelogs/77.txt'))).to eq('Stale version text')
    end

    it 'copies existing screenshots only when requested' do
      described_class.with_android_metadata(release: @release, metadata_directory: @metadata, screenshots: true) do |path|
        expect(File.binread(File.join(path, 'ko-KR/images/phoneScreenshots/01.png'))).to eq('image bytes')
      end

      expect(File.binread(@image)).to eq('image bytes')
    end

    it 'cleans staging after a failed upload callback' do
      staging = nil
      expect do
        described_class.with_android_metadata(release: @release, metadata_directory: @metadata, screenshots: true) do |path|
          staging = path
          raise 'upload failed'
        end
      end.to raise_error('upload failed')

      expect(File.exist?(staging)).to be(false)
      expect(File.binread(@image)).to eq('image bytes')
    end

    it 'supports notes-only staging without an existing metadata directory' do
      described_class.with_android_metadata(release: @release) do |path|
        expect(File.read(File.join(path, 'en-US/changelogs/77.txt'))).to eq('Fixes')
      end
    end

    it 'gives overlapping operations independent staging directories and lifetimes' do
      first_path = nil
      second_path = nil
      described_class.with_android_metadata(release: @release) do |outer|
        first_path = outer
        described_class.with_android_metadata(release: @release.merge(version_code: 78)) do |inner|
          second_path = inner
          expect(inner).not_to eq(outer)
          expect(File.exist?(File.join(outer, 'en-US/changelogs/77.txt'))).to be(true)
          expect(File.exist?(File.join(inner, 'en-US/changelogs/78.txt'))).to be(true)
        end
        expect(File.exist?(first_path)).to be(true)
        expect(File.exist?(second_path)).to be(false)
      end
      expect(File.exist?(first_path)).to be(false)
    end

    it 'rejects unsafe locale and version-code paths before yielding' do
      invalid_releases = [
        @release.merge(notes: { '../escape' => 'Fixes' }),
        @release.merge(version_code: '../escape')
      ]
      invalid_releases.each do |release|
        yielded = false
        expect do
          described_class.with_android_metadata(release: release) { yielded = true }
        end.to raise_error(StandardError)
        expect(yielded).to be(false)
      end
    end
  end
end
