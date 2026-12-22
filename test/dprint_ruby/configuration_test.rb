# frozen_string_literal: true

require_relative '../test_helper'
require_relative '../../lib/dprint_ruby/configuration'

class ConfigurationTest < Minitest::Test
  def configuration(plugin = {}, global = {}) = DprintRuby::Configuration.new(global, plugin)

  def rubocop(...) = configuration(...).rubocop

  def test_uses_the_rubocop_defaults
    assert_equal 120, rubocop['Layout/LineLength']['Max']
  end

  def test_maps_the_global_settings
    config = rubocop({}, { 'lineWidth' => 80, 'indentWidth' => 4, 'useTabs' => true })

    assert_equal 80, config['Layout/LineLength']['Max']
    assert_equal 4, config['Layout/IndentationWidth']['Width']
    assert_equal 'tabs', config['Layout/IndentationStyle']['EnforcedStyle']
  end

  def test_the_plugin_section_wins_over_the_global_settings
    assert_equal 100, rubocop({ 'Layout/LineLength' => { 'Max' => 100 } }, { 'lineWidth' => 80 })['Layout/LineLength']['Max']
  end

  def test_reads_the_ruby_version_from_text
    assert_in_delta 3.4, rubocop({ 'AllCops' => { 'TargetRubyVersion' => '3.4' } }).target_ruby_version
  end

  # Each configuration is refused, with a part of the message.
  {
    { 'autocorrect' => 'some' } => /autocorrect must be one of layout, safe, all/,
    { 'inherit_from' => 'a.yml' } => /inherit_from/,
    { 'Layout/Nope' => {} } => %r{Layout/Nope},
    { 'Layout/LineLength' => 80 } => /not a Hash/,
    { 'AllCops' => { 'TargetRubyVersion' => '1.2' } } => /unknown Ruby version 1\.2/
  }.each do |plugin, message|
    define_method("test_refuses_#{plugin}") do
      assert_match message, assert_raises(RuboCop::ValidationError) { configuration(plugin) }.message
    end
  end

  def test_formats_the_layout_by_default
    assert_equal ['Layout'], configuration.options[:only]
  end

  def test_enables_new_rules
    assert rubocop({ 'AllCops' => { 'NewCops' => 'enable' } }).cop_enabled?('Style/ItAssignment')
  end

  def test_disables_a_department
    refute rubocop({ 'Layout' => { 'Enabled' => false } }).cop_enabled?('Layout/LineLength')
  end

  def test_merges_lists_with_inherit_mode
    plugin = { 'inherit_mode' => { 'merge' => ['AllowedMethods'] }, 'Metrics/BlockLength' => { 'AllowedMethods' => ['a'] } }

    assert_equal %w[refine a], rubocop(plugin)['Metrics/BlockLength']['AllowedMethods']
  end

  def test_does_not_exclude_a_project_in_a_temporary_folder
    refute rubocop.file_to_exclude?('/tmp/project/a.rb')
  end

  # The rules that RuboCop does not use in these files by default.
  { 'Style/Documentation' => 'test/a.rb', 'Style/OneClassPerFile' => 'spec/a.rb', 'Style/NumericPredicate' => 'spec/a.rb',
    'Metrics/BlockLength' => 'a.gemspec', 'Style/IpAddresses' => 'Gemfile' }.each do |name, path|
    define_method("test_does_not_use_#{name}_in_#{path}") do
      cop = RuboCop::Cop::Registry.global.find_by_cop_name(name).new(rubocop)

      assert cop.excluded_file?("/home/me/project/#{path}")
      refute cop.excluded_file?('/home/me/project/lib/a.rb')
    end
  end

  def test_excludes_a_relative_path_in_any_folder
    assert rubocop({ 'AllCops' => { 'Exclude' => ['db/schema.rb'] } }).file_to_exclude?('/home/me/project/db/schema.rb')
  end
end
