# frozen_string_literal: true

require_relative 'test_helper'
require 'json'
require 'open3'
require 'tmpdir'

# Runs the built plugin in the real dprint command.
class DprintFmtTest < Minitest::Test
  ROOT = File.expand_path('..', __dir__)

  def fmt(source, config = {})
    Dir.mktmpdir do |dir|
      settings = { 'plugins' => ["#{ROOT}/build/ruby.wasm"], 'ruby' => config }
      File.write("#{dir}/dprint.json", JSON.generate(settings))
      File.binwrite("#{dir}/a.rb", source)
      environment = { 'DPRINT_CACHE_DIR' => "#{ROOT}/build/dprint-cache" }
      output, status = Open3.capture2e(environment, ENV.fetch('DPRINT'), 'fmt', chdir: dir)
      [File.binread("#{dir}/a.rb").force_encoding(Encoding::UTF_8), status.success?, output]
    end
  end

  def test_formats_a_file
    assert_equal "def a(b)\n  b # é\nend\n", fmt("def a( b )\n      b # é\n  end\n").first
  end

  def test_applies_the_configuration
    assert_equal "a( 1 )\n", fmt("a(1)\n", 'Layout/SpaceInsideParens' => { 'EnforcedStyle' => 'space' }).first
  end

  def test_corrects_the_style
    config = { 'autocorrect' => 'all', 'Style/FrozenStringLiteralComment' => { 'Enabled' => false } }

    assert_equal "puts 'b'\n", fmt("puts \"b\"\n", config).first
  end

  def test_parses_the_configured_ruby_version
    source = "a = [1, 2].map { it + 1 }\ndef b(c:, d:) = e(c:, d:)\n"

    assert fmt(source, 'AllCops' => { 'TargetRubyVersion' => '4.0' })[1]
  end

  def test_formats_deeply_nested_code
    source = "a = #{'[' * 200}1#{']' * 200}\n"

    assert_equal [source, true], fmt(source).first(2)
  end

  def test_leaves_a_file_with_a_syntax_error_unchanged
    assert_equal ["def a(\n", false], fmt("def a(\n").first(2)
  end

  def test_refuses_an_unknown_section
    refute fmt("a( 1 )\n", 'Layout/Nope' => {})[1]
  end

  def test_formats_like_rubocop
    files = Dir["#{Gem.loaded_specs.fetch('parser').full_gem_path}/lib/parser/{ast,source}/*.rb"]
    files.each do |file|
      source = File.read(file, encoding: 'UTF-8')

      assert_equal native(source), fmt(source).first, file
    end
  end

  def native(source)
    Dir.mktmpdir do |dir|
      File.write("#{dir}/a.rb", source)
      File.write("#{dir}/.rubocop.yml", "AllCops:\n  SuggestExtensions: false\n  NewCops: disable\n")
      Open3.capture2e(RbConfig.ruby, Gem.bin_path('rubocop', 'rubocop'), '-x', '--cache', 'false', chdir: dir)
      File.read("#{dir}/a.rb", encoding: 'UTF-8')
    end
  end
end
