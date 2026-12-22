# frozen_string_literal: true

require_relative '../test_helper'
require_relative '../../lib/dprint_ruby/plugin'

class PluginTest < Minitest::Test
  Plugin = DprintRuby::Plugin

  def setup
    Plugin.register_config(1, '{"global":{},"plugin":{}}')
    Plugin.file_path(0, '/a.rb')
  end

  def teardown
    Plugin.release_config(1)
  end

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

  def test_reports_a_syntax_error
    assert_equal Plugin::FAILED, Plugin.format(1, "def a(\n")
    refute_empty Plugin.error_text
  end

  def test_reports_invalid_utf8
    assert_equal Plugin::FAILED, Plugin.format(1, "a = \"\xff\"\n")
    assert_equal 'The file is not valid UTF-8', Plugin.error_text
  end

  def test_an_override_applies_to_one_file
    source = "def a\n  1\nend\n"
    Plugin.override_config(0, '{"indentWidth":4}')

    assert_equal Plugin::CHANGED, Plugin.format(1, source)
    assert_equal Plugin::UNCHANGED, Plugin.format(1, source)
  end

  def test_lists_the_problems_of_a_configuration
    Plugin.register_config(1, '{"global":{},"plugin":{"Nope":{}}}')

    assert_match(/Nope/, JSON.parse(Plugin.config_diagnostics(1)).first['message'])
  end
end
