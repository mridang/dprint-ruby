# frozen_string_literal: true

require 'json'
require 'rubocop'
require 'rubocop/lsp/stdin_runner'
require_relative 'configuration'
require_relative 'version'

module DprintRuby
  # The functions that the C code calls. An +id+ is the number that dprint gave to a configuration.
  module Plugin
    # The result of ::format when the text is already formatted.
    UNCHANGED = 0
    # The result of ::format when the text changed.
    CHANGED = 1
    # The result of ::format when RuboCop cannot read the text.
    FAILED = 2
    # The settings that all dprint plugins share.
    GLOBAL = %w[lineWidth indentWidth useTabs newLineKind].freeze
    # The home page of the plugin.
    URL = 'https://github.com/mridang/dprint-ruby'

    @configs = {}
    @override = {}

    class << self
      # The license text of the plugin and of everything inside it.
      attr_accessor :license_text
      # The text that ::format produced.
      attr_reader :formatted_text
      # The reason why ::format failed.
      attr_reader :error_text

      # Describes the plugin.
      def plugin_info
        JSON.generate(
          name: 'dprint-plugin-ruby', version: VERSION, configKey: 'ruby', helpUrl: URL,
          configSchemaUrl: "#{URL}/releases/latest/download/schema.json",
          updateUrl: "#{URL}/releases/latest/download/latest.json"
        )
      end

      # Stores the configuration +id+ from the +json+ text of dprint.
      def register_config(id, json)
        @configs[id] = JSON.parse(json)
        0
      end

      # Forgets the configuration +id+.
      def release_config(id)
        @configs.delete(id)
        0
      end

      # Lists the problems in the configuration +id+.
      def config_diagnostics(id)
        load_config(id)
        '[]'
      rescue StandardError => e
        JSON.generate([{ propertyName: 'ruby', message: Rainbow::StringUtils.uncolor(e.message) }])
      end

      # Shows the settings of the configuration +id+.
      def resolved_config(id) = JSON.generate(load_config(id).sections)

      # Lists the files that RuboCop inspects by default.
      def file_matching
        names = RuboCop::ConfigLoader.default_configuration.for_all_cops['Include'].map { |path| File.basename(path) }
        extensions, names = names.partition { |name| name.start_with?('*.') }
        # Other tools use these two extensions for files that are not Ruby.
        JSON.generate(fileExtensions: extensions.map { |name| name.delete_prefix('*.') } - %w[schema spec], fileNames: names)
      end

      # Stores the settings in +json+, which apply to the next file only.
      def override_config(json)
        @override = JSON.parse(json)
        0
      end

      # Stores the +path+ of the next file.
      def file_path(path)
        @path = path.dup.force_encoding(Encoding::UTF_8)
        0
      end

      # Formats +bytes+ with the configuration +id+.
      def format(id, bytes)
        source = bytes.dup.force_encoding(Encoding::UTF_8)
        @formatted_text = correct(source, load_config(id, @override))
        @formatted_text == source ? UNCHANGED : CHANGED
      rescue StandardError, SystemStackError, SyntaxError => e
        @error_text = e.message
        FAILED
      ensure
        @override = {}
      end

      private

      def load_config(id, override = {})
        config = @configs.fetch(id)
        Configuration.new(config.fetch('global', {}).merge(override), config.fetch('plugin', {}).merge(override.except(*GLOBAL)))
      end

      # Runs RuboCop like the rubocop command does for text from the standard input.
      def correct(source, config)
        store = RuboCop::ConfigStore.new
        store.instance_variable_set(:@options_config, config.rubocop)
        runner = RuboCop::Lsp::StdinRunner.new(store)
        runner.run(@path, source, config.options.merge(cache: 'false', raise_cop_error: false))
        # There is no source when the configuration excludes the file.
        parsed = runner.processed_source
        raise syntax_error(parsed) unless parsed.nil? || parsed.valid_syntax?

        runner.formatted_source
      end

      def syntax_error(source)
        return source.parser_error if source.parser_error

        SyntaxError.new(source.diagnostics.select { |item| %i[error fatal].include?(item.level) }.map(&:render).join("\n"))
      end
    end
  end
end
