# Shared release notes for Fastlane

Share multilingual release notes between the App Store and Google Play. The `shared_release_notes` action reads the version from an IPA or AAB, selects the matching file or falls back to `default`, and returns the notes keyed by locale.

## Getting Started

Requires Ruby 3.2+ and Fastlane 2.241.2+. Reading an AAB also requires Java and `bundletool` on your `PATH`.

Add the plugin to your app’s `fastlane/Pluginfile`.

```ruby
gem "fastlane-plugin-shared_release_notes",
    git: "https://github.com/Kayuse88/fastlane-plugin-shared_release_notes.git"
```

If your `Gemfile` doesn’t already load the Pluginfile, add `eval_gemfile("fastlane/Pluginfile")`. Then run `bundle install` from the app root.

Once the gem is published on RubyGems.org, you can use `gem "fastlane-plugin-shared_release_notes"` in your Pluginfile.

## Example

Create `release_notes/1.0.1` at the app root. The filename must match the app version exactly, with no file extension. Use UTF-8 and Google Play language tags, with up to 500 characters per translation.

```text
<en-US>
Fixed a crash when opening saved items.
</en-US>
```

Add this lane to `fastlane/Fastfile` to preview the notes without building or uploading an app.

```ruby
lane :preview_notes do |options|
  release = shared_release_notes(
    directory: File.expand_path("../release_notes", __dir__),
    version: "1.0.1",
    platform: options[:store]
  )
  release[:notes].each { |locale, text| UI.message("#{locale} — #{text}") }
end
```

```sh
bundle exec fastlane preview_notes store:ios
bundle exec fastlane preview_notes store:android
```

In a release lane, replace `version` and `platform` with `ipa: ipa_path` or `aab: aab_path` to select the notes from the build’s version automatically.

## Platform-specific notes and defaults

To publish different notes for the same version, create `release_notes/ios/1.0.1` and `release_notes/android/1.0.1`. Keep `directory` set to `release_notes` and use the same language tags and extensionless filenames as above.

For version `1.0.1`, each platform uses the first file it finds in its column.

| Priority | iOS | Android |
| --- | --- | --- |
| 1 | `release_notes/ios/1.0.1` | `release_notes/android/1.0.1` |
| 2 | `release_notes/1.0.1` | `release_notes/1.0.1` |
| 3 | `release_notes/default` | `release_notes/default` |

If only iOS needs different notes, add just `ios/1.0.1`. Android will still use the shared version file or `default`. Each file must contain all required translations. The action fails if the selected file is invalid or if no file exists.

## iOS locale mapping

For iOS, the plugin converts `ko-KR` to `ko`, `ja-JP` to `ja`, `zh-CN` to `zh-Hans`, and `zh-TW` to `zh-Hant` by default. All other tags keep their original spelling. To add or override an iOS mapping, pass an option such as `locale_mapping: { "es-419" => "es-MX" }` to `shared_release_notes`. Android always keeps the original tags.

## Google Play upload

In your Google Play lane, set `aab_path` to the bundle’s absolute path. This example uploads the bundle and its notes as a draft on the internal track. The helper writes one changelog per locale using the bundle’s version code and removes the temporary directory when the block ends.

```ruby
release = shared_release_notes(directory: File.expand_path("../release_notes", __dir__), aab: aab_path)
Fastlane::Helper::SharedReleaseNotesHelper.with_android_metadata(release: release) do |metadata_path|
  upload_to_play_store(
    aab: aab_path,
    metadata_path: metadata_path,
    track: "internal",
    release_status: "draft",
    skip_upload_metadata: true,
    skip_upload_images: true,
    skip_upload_screenshots: true,
    skip_upload_changelogs: false
  )
end
```
