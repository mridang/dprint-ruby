# frozen_string_literal: true

# The build runs this file inside WebAssembly and then saves the memory of the module.
# The plugin has no file system in dprint, so everything it needs must be loaded here.

ENV['HOME'] = '/'
require 'rubygems'
# WebAssembly has no sockets or processes. RuboCop names these libraries, but the plugin does not use them.
$LOADED_FEATURES.push('socket.rb', 'io/wait.rb', 'parallel.rb')

require_relative 'plugin'
require 'prism/translation/parser'
%w[27 30 31 32 33].each { |version| require "parser/ruby#{version}" }

# A dprint plugin that formats Ruby code with RuboCop.
module DprintRuby
  # Loads the constants below +mod+ that Ruby would load at their first use.
  def self.load_constants(mod)
    mod.constants(false).each do |name|
      # These two need gems that the plugin does not have.
      next if %i[Ripper RubyParser].include?(name)

      value = mod.const_get(name, false)
      load_constants(value) if value.is_a?(Module) && value.to_s == "#{mod}::#{name}"
    end
  end

  [RuboCop::Cop, RuboCop::AST, RuboCop::Ext, Parser, Prism].each { |mod| load_constants(mod) }
  Plugin.license_text = File.read('/plugin/LICENSES')

  # Formats a small file with each parser, which fills the caches of RuboCop.
  %w[2.7 3.3 3.4 4.0].each do |version|
    Plugin.register_config(0, JSON.generate(plugin: { autocorrect: 'all', AllCops: { TargetRubyVersion: version } }))
    Plugin.file_path('/a.rb')
    Plugin.format(0, "def a( b )\n[b,{c: 1 }] # é\n end\n")
  end
  Plugin.release_config(0)
end
4.times { GC.start }
