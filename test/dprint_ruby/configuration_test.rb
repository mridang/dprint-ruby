# frozen_string_literal: true

require_relative '../test_helper'
require_relative '../../lib/dprint_ruby/configuration'

class ConfigurationTest < Minitest::Test
  def configuration(...) = DprintRuby::Configuration.new(...)

  def test_uses_the_rubocop_defaults
    assert_equal 120, configuration.rubocop['Layout/LineLength']['Max']
  end

  def test_maps_the_global_settings
    rubocop = configuration(global: { 'lineWidth' => 80, 'indentWidth' => 4, 'useTabs' => true }).rubocop

    assert_equal 80, rubocop['Layout/LineLength']['Max']
    assert_equal 4, rubocop['Layout/IndentationWidth']['Width']
    assert_equal 'tabs', rubocop['Layout/IndentationStyle']['EnforcedStyle']
  end

  def test_the_plugin_section_wins_over_the_global_settings
    config = configuration(global: { 'lineWidth' => 80 }, plugin: { 'Layout/LineLength' => { 'Max' => 100 } })

    assert_equal 100, config.rubocop['Layout/LineLength']['Max']
  end

  def test_reads_the_ruby_version_from_text
    config = configuration(plugin: { 'AllCops' => { 'TargetRubyVersion' => '3.4' } })

    assert_in_delta 3.4, config.rubocop.target_ruby_version
    assert_empty config.diagnostics
  end

  def test_reports_an_unknown_section
    config = configuration(plugin: { 'Layout/Nope' => { 'Max' => 1 } })

    assert_match(%r{unrecognized cop.*Layout/Nope}, config.diagnostics.first['message'])
  end

  def test_reports_a_section_that_is_not_an_object
    assert_equal 1, configuration(plugin: { 'Layout/LineLength' => 80 }).diagnostics.size
  end

  def test_reports_an_unknown_ruby_version
    config = configuration(plugin: { 'AllCops' => { 'TargetRubyVersion' => '1.2' } })

    assert_match(/1\.2/, config.diagnostics.first['message'])
  end

  def test_an_override_wins
    config = configuration(global: { 'lineWidth' => 80 }).with('lineWidth' => 60, 'Layout/IndentationWidth' => { 'Width' => 8 })

    assert_equal 60, config.rubocop['Layout/LineLength']['Max']
    assert_equal 8, config.rubocop['Layout/IndentationWidth']['Width']
  end

  def test_formats_the_layout_by_default
    assert_equal({ only: ['Layout'], autocorrect: true }, configuration.options)
  end

  def test_reports_an_unknown_autocorrect_mode
    assert_equal 'autocorrect', configuration(plugin: { 'autocorrect' => 'some' }).diagnostics.first['propertyName']
  end

  def test_reports_sections_that_need_other_files
    config = configuration(plugin: { 'inherit_from' => 'a.yml', 'plugins' => ['rubocop-rails'] })

    assert_equal(%w[inherit_from plugins], config.diagnostics.map { |item| item['propertyName'] })
  end

  def test_enables_new_rules_like_rubocop
    config = configuration(plugin: { 'AllCops' => { 'NewCops' => 'enable' } })

    assert_predicate config.rubocop.for_cop('Style/ItAssignment'), :any?
    assert config.rubocop.cop_enabled?('Style/ItAssignment')
  end

  def test_disables_a_department
    refute configuration(plugin: { 'Layout' => { 'Enabled' => false } }).rubocop.cop_enabled?('Layout/LineLength')
  end

  def test_merges_lists_with_inherit_mode
    plugin = { 'inherit_mode' => { 'merge' => ['AllowedMethods'] }, 'Metrics/BlockLength' => { 'AllowedMethods' => ['a'] } }

    assert_equal %w[refine a], configuration(plugin: plugin).rubocop['Metrics/BlockLength']['AllowedMethods']
  end

  def test_reads_a_regular_expression
    config = configuration(plugin: { 'Layout/LineLength' => { 'AllowedPatterns' => ['!ruby/regexp /^a/i'] } })

    assert_equal [/^a/i], config.rubocop['Layout/LineLength']['AllowedPatterns']
  end

  def test_does_not_exclude_the_folders_at_the_root_of_the_disk
    config = configuration

    assert_empty(%w[tmp vendor node_modules].select { |name| config.rubocop.file_to_exclude?("/#{name}/project/a.rb") })
  end

  def test_rules_that_skip_the_specs_skip_them_in_any_folder
    excludes = configuration.rubocop.to_h.values.grep(Hash).flat_map { |rule| rule['Exclude'].to_a }

    assert_includes excludes, '**/spec/**/*'
    refute_includes excludes, "#{Dir.pwd}/spec/**/*"
  end

  def test_excludes_a_relative_path_in_any_folder
    config = configuration(plugin: { 'AllCops' => { 'Exclude' => ['db/schema.rb'] } })

    assert config.rubocop.file_to_exclude?('/home/me/project/db/schema.rb')
  end
end
