# frozen_string_literal: true

require 'json'
require_relative 'configuration'
require_relative 'formatter'
require_relative 'version'

module DprintRuby
  # The functions that the C shim calls. Each one takes a number and the bytes that dprint sent.
  # It returns a number, or the text for dprint to read.
  module Plugin
    # The result when the text is already formatted.
    UNCHANGED = 0
    # The result when the text changed.
    CHANGED = 1
    # The result when the text could not be formatted.
    FAILED = 2
    # The home page of the plugin.
    URL = 'https://github.com/mridang/dprint-ruby'
    # RuboCop also lists these extensions, but other tools use them for files that are not Ruby.
    AMBIGUOUS_EXTENSIONS = %w[schema spec].freeze

    @configurations = {}
    @formatters = {}
    @override = {}
    @license = ''

    class << self
      # The license text of the plugin and of everything inside it.
      attr_writer :license

      # Describes the plugin.
      def plugin_info(*)
        JSON.generate(
          name: 'dprint-plugin-ruby', version: VERSION, configKey: 'ruby', helpUrl: URL,
          configSchemaUrl: "#{URL}/releases/latest/download/schema.json",
          updateUrl: "#{URL}/releases/latest/download/latest.json"
        )
      end

      # Returns the license text.
      def license_text(*) = @license

      # Stores the configuration +id+.
      def register_config(id, json)
        config = JSON.parse(json)
        @configurations[id] = Configuration.new(global: config['global'] || {}, plugin: config['plugin'] || {})
        0
      end

      # Forgets the configuration +id+.
      def release_config(id, *)
        @configurations.delete(id)
        @formatters.delete(id)
        0
      end

      # Lists the problems in the configuration +id+.
      def config_diagnostics(id, *) = JSON.generate(@configurations.fetch(id).diagnostics)

      # Shows the settings of the configuration +id+.
      def resolved_config(id, *) = JSON.generate(@configurations.fetch(id).resolved)

      # Lists the files that RuboCop inspects by default.
      def file_matching(*)
        patterns = RuboCop::ConfigLoader.default_configuration.for_all_cops['Include'].map { |item| File.basename(item) }
        globs, names = patterns.partition { |item| item.start_with?('*') }
        extensions = globs.filter_map { |item| item[/\A\*\.(\w+)\z/, 1] } - AMBIGUOUS_EXTENSIONS
        JSON.generate(fileExtensions: extensions, fileNames: names)
      end

      # Stores the settings that apply to the next file only.
      def override_config(_, json)
        @override = JSON.parse(json)
        0
      end

      # Stores the path of the next file.
      def file_path(_, path)
        @path = path.dup.force_encoding(Encoding::UTF_8)
        0
      end

      # Formats +bytes+ with the configuration +id+.
      def format(id, bytes)
        source = bytes.dup.force_encoding(Encoding::UTF_8)
        raise Formatter::Error, 'The file is not valid UTF-8' unless source.valid_encoding?

        @formatted_text = formatter(id).format(@path, source)
        @formatted_text.b == bytes.b ? UNCHANGED : CHANGED
      rescue Formatter::Error => e
        @error_text = e.message
        FAILED
      rescue StandardError, SystemStackError, ScriptError => e
        @error_text = "#{e.class}: #{e.message}\n#{e.backtrace&.first(5)&.join("\n")}"
        FAILED
      ensure
        @override = {}
      end

      # Returns the text that #format produced.
      def formatted_text(*) = @formatted_text

      # Returns the reason why #format failed.
      def error_text(*) = @error_text

      private

      def formatter(id)
        configuration = @configurations.fetch(id)
        return Formatter.new(configuration.with(@override)) unless @override.empty?

        @formatters[id] ||= Formatter.new(configuration)
      end
    end
  end
end
