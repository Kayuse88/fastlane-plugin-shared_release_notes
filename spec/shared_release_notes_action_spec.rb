require 'fastlane/plugins/plugin_manager'

describe Fastlane::Actions::SharedReleaseNotesAction do
  # Validates action options through Fastlane before executing the plugin.
  def run_action(options)
    configuration = FastlaneCore::Configuration.create(described_class.available_options, options)
    described_class.run(configuration)
  end

  before do
    write_notes({ 'ko-KR' => 'Manually written release notes', 'en-US' => 'Handwritten release notes' })
  end

  it 'reads the main IPA version and returns notes for App Store locales' do
    write_notes({ 'ko-KR' => 'Different version' }, version: '99.0.0')
    release = run_action(directory: @directory, ipa: write_ipa, locales: ['ko-KR', 'en-US'])

    expect(release).to eq(
      version: '4.1.0',
      notes: { 'ko' => 'Manually written release notes', 'en-US' => 'Handwritten release notes' }
    )
  end

  it 'reads AAB marketing and build versions while preserving Google Play locale tags' do
    release = run_action(directory: @directory, aab: write_aab, bundletool: write_bundletool)

    expect(release).to eq(
      version: '4.1.0', version_code: 77,
      notes: { 'ko-KR' => 'Manually written release notes', 'en-US' => 'Handwritten release notes' }
    )
  end

  it 'selects separate platform notes for an IPA and AAB with the same version' do
    write_notes({ 'ko-KR' => '위젯 개선' }, platform: :ios)
    write_notes({ 'ko-KR' => '알림 개선' }, platform: :android)

    ios = run_action(directory: @directory, ipa: write_ipa)
    android = run_action(directory: @directory, aab: write_aab, bundletool: write_bundletool)

    expect(ios).to eq(version: '4.1.0', notes: { 'ko' => '위젯 개선' })
    expect(android).to eq(version: '4.1.0', version_code: 77, notes: { 'ko-KR' => '알림 개선' })
  end

  it 'keeps the AAB version and version code when using default notes' do
    write_notes({ 'ko-KR' => '버그 수정' }, version: 'default')
    release = run_action(directory: @directory, aab: write_aab(version: '4.2.0'), bundletool: write_bundletool)

    expect(release).to eq(version: '4.2.0', version_code: 77, notes: { 'ko-KR' => '버그 수정' })
  end

  it 'supports validating an explicit version before a binary has been built' do
    release = run_action(directory: @directory, version: '4.1.0', platform: 'ios')

    expect(release.fetch(:version)).to eq('4.1.0')
    expect(release.fetch(:notes).fetch('ko')).to eq('Manually written release notes')
  end

  it 'passes a project-specific locale mapping through the real option validator' do
    write_notes({ 'es-419' => 'Correcciones y mejoras' })
    release = run_action(
      directory: @directory, version: '4.1.0', platform: 'ios',
      locales: ['es-419'], locale_mapping: { 'es-419' => 'es-MX' }
    )

    expect(release.fetch(:notes)).to eq('es-MX' => 'Correcciones y mejoras')
  end

  it 'is callable from a Fastfile lane through Fastlane action discovery' do
    fastfile = Fastlane::FastFile.new.parse(<<~RUBY)
      lane :preview do |options|
        shared_release_notes(directory: options[:directory], version: '4.1.0', platform: 'android')
      end
    RUBY

    release = fastfile.runner.execute(:preview, nil, { directory: @directory })

    expect(release.fetch(:notes).fetch('ko-KR')).to eq('Manually written release notes')
  end

  it 'registers its action with the plugin manager used by the Fastlane CLI' do
    manager = Fastlane::PluginManager.new
    gem_name = 'fastlane-plugin-shared_release_notes'
    expect(Gem.loaded_specs).to have_key(gem_name)
    expect(Fastlane::UI).not_to receive(:error)

    manager.load_plugins(print_table: false, plugins: [gem_name])

    expect(manager.plugin_references.fetch(gem_name)).to include(
      version_number: Fastlane::SharedReleaseNotes::VERSION,
      actions: [:shared_release_notes]
    )
  end

  it 'requires an artifact or explicit version' do
    expect { run_action(directory: @directory) }.to raise_error(StandardError, /exactly one/)
  end

  it 'requires a platform when only an explicit version is supplied' do
    expect { run_action(directory: @directory, version: '4.1.0') }.to raise_error(StandardError, /platform/i)
  end

  it 'rejects ambiguous IPA and AAB selection' do
    expect do
      run_action(directory: @directory, ipa: write_ipa, aab: write_aab)
    end.to raise_error(StandardError, /exactly one/)
  end

  it 'rejects a manual version override of the artifact version' do
    expect do
      run_action(directory: @directory, ipa: write_ipa, version: '9.0.0')
    end.to raise_error(StandardError, /exactly one/)
  end

  it 'rejects a platform incompatible with the supplied artifact' do
    expect do
      run_action(directory: @directory, ipa: write_ipa, platform: 'android')
    end.to raise_error(StandardError, /platform/i)
  end

  it 'stops when an artifact-selected version has no release notes' do
    expect do
      run_action(directory: @directory, ipa: write_ipa(version: '4.2.0'))
    end.to raise_error(StandardError, /missing/i)
  end

  it 'stops when a required translation is absent' do
    expect do
      run_action(directory: @directory, version: '4.1.0', platform: 'ios', locales: ['ko-KR', 'en-US', 'ja-JP'])
    end.to raise_error(StandardError, /missing/i)
  end
end
