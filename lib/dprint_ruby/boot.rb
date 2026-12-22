# frozen_string_literal: true

# The build runs this file inside WebAssembly and then saves the memory of the module.
# The plugin has no file system in dprint, so everything it needs must be loaded here.

ENV['HOME'] = '/'
require 'rubygems'

# The gems are part of the plugin, so there is no version to choose.
module Kernel
  # Always succeeds.
  def gem(*) = true
end

# RuboCop enters the folder of a configuration file, but dprint has no folders.
class Dir
  # Runs the block without a change of folder.
  def self.chdir(*) = yield
end

stubs = $LOAD_PATH.shift
Dir['/gems/*/lib'].each { |path| $LOAD_PATH.unshift(path) }
$LOAD_PATH.unshift(stubs)

require_relative 'plugin'
%w[27 30 31 32 33].each { |version| require "parser/ruby#{version}" }
require 'prism'
require 'prism/translation/parser'

module DprintRuby
  # Loads the constants that Ruby would load at their first use.
  module Boot
    # Constants that need libraries the plugin does not have.
    UNAVAILABLE = %i[Ripper RubyParser].freeze

    module_function

    # Loads every constant below +mod+.
    def load_constants(mod, seen = {}.compare_by_identity)
      return if seen[mod]

      seen[mod] = true
      (mod.constants(false) - UNAVAILABLE).each do |name|
        value = mod.const_get(name, false)
        load_constants(value, seen) if value.is_a?(Module) && path(value).start_with?("#{path(mod)}::")
      end
    end

    # Some classes define their own +name+ method, so this calls the original one.
    def path(mod) = Module.instance_method(:name).bind_call(mod).to_s

    # Formats a small file with each parser, which fills the caches of RuboCop.
    def warm_up
      [nil, 2.7, 3.3, 3.4, 4.0].each do |version|
        settings = version ? { 'AllCops' => { 'TargetRubyVersion' => version } } : {}
        Formatter.new(Configuration.new(plugin: settings.merge('autocorrect' => 'all'))).format('/a.rb', "def a( b )\n[b,{c: 1 }] # é\n end\n")
      end
    end
  end

  [RuboCop::Cop, RuboCop::AST, RuboCop::Ext, Parser, Prism].each { |mod| Boot.load_constants(mod) }
  Boot.warm_up
  Plugin.license = File.read('/plugin/LICENSES')
end
4.times { GC.start }
