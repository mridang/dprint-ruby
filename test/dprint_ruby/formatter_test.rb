# frozen_string_literal: true

require_relative '../test_helper'
require 'open3'
require 'tmpdir'
require_relative '../../lib/dprint_ruby/configuration'
require_relative '../../lib/dprint_ruby/formatter'

class FormatterTest < Minitest::Test
  def setup
    @formatter = DprintRuby::Formatter.new(DprintRuby::Configuration.new)
  end

  def test_formats_the_layout
    assert_equal "def a(b)\n  b\nend\n", @formatter.format('/a.rb', "def a( b )\n      b\n  end\n")
  end

  def test_keeps_the_style
    source = "x = \"a\"\n"

    assert_equal source, @formatter.format('/a.rb', source)
  end

  def test_refuses_a_syntax_error
    error = assert_raises(DprintRuby::Formatter::Error) { @formatter.format('/a.rb', "def a(\n") }

    assert_match(%r{/a\.rb:\d+}, error.message)
  end

  def test_formats_after_an_error
    assert_raises(DprintRuby::Formatter::Error) { @formatter.format('/a.rb', "def a(\n") }

    assert_equal "a(1)\n", @formatter.format('/a.rb', "a( 1 )\n")
  end

  def test_leaves_an_excluded_file_unchanged
    config = DprintRuby::Configuration.new(plugin: { 'AllCops' => { 'Exclude' => ['db/**/*'] } })

    assert_equal "a( 1 )\n", DprintRuby::Formatter.new(config).format('/project/db/a.rb', "a( 1 )\n")
  end

  # Each mode gives the same text as the option of the rubocop command.
  { 'layout' => '-x', 'safe' => '-a', 'all' => '-A' }.each do |mode, option|
    define_method("test_corrects_like_rubocop_#{option}") do
      formatter = DprintRuby::Formatter.new(DprintRuby::Configuration.new(plugin: { 'autocorrect' => mode }))
      source = "def a( b )\n  if !b\n    return \"x\"\n  end\n  b.map { |c| c.to_s }\nend\n"

      assert_equal rubocop(option, source), formatter.format('/a.rb', source)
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
