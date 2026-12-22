# frozen_string_literal: true

require_relative '../test_helper'
require 'open3'
require 'tmpdir'
require_relative '../../lib/dprint_ruby/plugin'

class PluginTest < Minitest::Test
  Plugin = DprintRuby::Plugin

  def setup
    register({})
    Plugin.file_path('/project/a.rb')
  end

  def teardown
    Plugin.release_config(1)
  end

  def register(plugin) = Plugin.register_config(1, JSON.generate(global: {}, plugin: plugin))

  def test_describes_itself
    info = JSON.parse(Plugin.plugin_info)

    assert_equal ['dprint-plugin-ruby', 'ruby', DprintRuby::VERSION], info.values_at('name', 'configKey', 'version')
  end

  def test_matches_the_files_of_rubocop
    matching = JSON.parse(Plugin.file_matching)

    assert_includes matching['fileExtensions'], 'rake'
    assert_includes matching['fileNames'], 'Gemfile'
    refute_includes matching['fileExtensions'], 'spec'
  end

  def test_returns_the_changed_text
    assert_equal Plugin::CHANGED, Plugin.format(1, "a( 1 )\n")
    assert_equal "a(1)\n", Plugin.formatted_text
  end

  def test_reports_unchanged_text
    assert_equal Plugin::UNCHANGED, Plugin.format(1, "a(1)\n")
  end

  def test_leaves_an_excluded_file_unchanged
    register('AllCops' => { 'Exclude' => ['project/**/*'] })

    assert_equal Plugin::UNCHANGED, Plugin.format(1, "a( 1 )\n")
  end

  def test_reports_a_syntax_error
    assert_equal Plugin::FAILED, Plugin.format(1, "def a(\n")
    assert_match(%r{/project/a\.rb:\d+}, Plugin.error_text)
  end

  def test_reports_invalid_utf8
    assert_equal Plugin::FAILED, Plugin.format(1, "a = \"\xff\"\n")
    refute_empty Plugin.error_text
  end

  def test_an_override_applies_to_one_file
    source = "def a\n  1\nend\n"
    Plugin.override_config('{"indentWidth":4}')

    assert_equal Plugin::CHANGED, Plugin.format(1, source)
    assert_equal Plugin::UNCHANGED, Plugin.format(1, source)
  end

  def test_lists_the_problems_of_a_configuration
    assert_equal '[]', Plugin.config_diagnostics(1)
    register('Nope' => {})

    assert_match(/Nope/, JSON.parse(Plugin.config_diagnostics(1)).first['message'])
  end

  def test_shows_the_settings
    register('Layout/LineLength' => { 'Max' => 80 })

    assert_equal({ 'Layout/LineLength' => { 'Max' => 80 } }, JSON.parse(Plugin.resolved_config(1)))
  end

  # Each mode gives the same text as the option of the rubocop command.
  { 'layout' => '-x', 'safe' => '-a', 'all' => '-A' }.each do |mode, option|
    define_method("test_corrects_like_rubocop_#{option}") do
      source = "def a( b )\n  if !b\n    return \"x\"\n  end\n  b.map { |c| c.to_s }\nend\n"
      register('autocorrect' => mode)
      Plugin.format(1, source)

      assert_equal rubocop(option, source), Plugin.formatted_text
    end
  end

  def rubocop(option, source)
    Dir.mktmpdir do |dir|
      File.write("#{dir}/.rubocop.yml", "AllCops:\n  SuggestExtensions: false\n")
      File.write("#{dir}/a.rb", source)
      Open3.capture2e(RbConfig.ruby, Gem.bin_path('rubocop', 'rubocop'), option, '--cache', 'false', chdir: dir)
      File.read("#{dir}/a.rb")
    end
  end
end
