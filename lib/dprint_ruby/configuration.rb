# frozen_string_literal: true

require 'rubocop'
require 'yaml'

module DprintRuby
  # Turns the dprint configuration into a RuboCop configuration.
  class Configuration
    # The path that RuboCop reports for the configuration. The file does not exist.
    PATH = '/.rubocop.yml'
    # The settings that dprint shares between plugins.
    GLOBAL_KEYS = %w[lineWidth indentWidth useTabs newLineKind].freeze
    # The options of the rubocop command that each value of +autocorrect+ stands for.
    MODES = {
      'layout' => { only: ['Layout'], autocorrect: true },
      'safe' => { autocorrect: true, safe_autocorrect: true },
      'all' => { autocorrect: true }
    }.freeze
    # The sections that make RuboCop read other files or gems.
    UNSUPPORTED = %w[inherit_from inherit_gem plugins require].freeze

    # Lets RuboCop load the configuration from memory instead of from a file.
    module MemoryFile
      # The content of the file at PATH.
      attr_writer :memory_file

      private

      def read_file(path) = path == PATH ? @memory_file : super
    end
    RuboCop::ConfigLoader.singleton_class.prepend(MemoryFile)

    # The RuboCop configuration.
    attr_reader :rubocop
    # The problems that dprint shows to the user.
    attr_reader :diagnostics

    # Builds the configuration from the +global+ and +plugin+ sections of dprint.
    #
    # :call-seq: new(global, plugin)
    def initialize(global: {}, plugin: {})
      @global = global
      @plugin = plugin
      @diagnostics = []
      @rubocop = build
    end

    # A copy in which the keys of +override+ win.
    def with(override)
      global = override.slice(*GLOBAL_KEYS)
      self.class.new(global: @global.merge(global), plugin: @plugin.merge(override.except(*GLOBAL_KEYS)))
    end

    # The options for the RuboCop runner.
    def options
      MODES.fetch(@plugin.fetch('autocorrect', 'layout'), MODES['layout']).dup
    end

    # The settings that are not RuboCop defaults.
    def resolved
      sections = @plugin.except('autocorrect', *UNSUPPORTED).transform_values { |value| section(value) }
      from_global.merge(sections) do |_, from_global, from_plugin|
        from_plugin.is_a?(Hash) ? from_global.merge(from_plugin) : from_plugin
      end
    end

    private

    def build
      check_plugin
      loader = RuboCop::ConfigLoader
      loader.memory_file = regexps(resolved).to_yaml
      config = loader.load_file(PATH)
      config.validate_after_resolution
      without_project_folder(loader.merge_with_default(config, PATH))
    rescue RuboCop::Error, ArgumentError, TypeError, NoMethodError => e
      diagnose('ruby', Rainbow::StringUtils.uncolor(e.message))
      RuboCop::ConfigLoader.default_configuration
    end

    # The defaults of RuboCop name folders in the project, but the plugin does not know that folder.
    # The rules that skip spec and test skip them in every folder. The folders that RuboCop never
    # inspects, such as tmp, are not skipped, because the project itself can be in such a folder.
    def without_project_folder(config)
      config.each do |name, values|
        next unless values.is_a?(Hash) && values['Exclude']

        config[name] = values.merge('Exclude' => excludes(name, values['Exclude']))
      end
      config
    end

    def excludes(name, paths)
      defaults = RuboCop::ConfigLoader.default_configuration[name].to_h['Exclude'].to_a
      return paths - defaults if name == 'AllCops'

      paths.map { |path| defaults.include?(path) ? anywhere(path.delete_prefix("#{Dir.pwd.chomp('/')}/")) : path }
    end

    def check_plugin
      mode = @plugin.fetch('autocorrect', 'layout')
      diagnose('autocorrect', "Expected one of: #{MODES.keys.join(', ')}") unless MODES.key?(mode)
      (@plugin.keys & UNSUPPORTED).each do |key|
        diagnose(key, 'The plugin cannot load other files or gems. Write the settings here instead')
      end
    end

    def from_global
      settings = {} # : Hash[String, untyped]
      settings['Layout/LineLength'] = { 'Max' => @global['lineWidth'] } if @global['lineWidth']
      settings['Layout/IndentationWidth'] = { 'Width' => @global['indentWidth'] } if @global['indentWidth']
      settings['Layout/IndentationStyle'] = { 'EnforcedStyle' => 'tabs' } if @global['useTabs']
      settings
    end

    # Changes the values that mean something else without decimal numbers and a project folder.
    def section(values)
      return values unless values.is_a?(Hash)

      values.to_h do |key, value|
        case key
        when 'TargetRubyVersion', 'TargetRailsVersion' then [key, value.to_f]
        when 'Include', 'Exclude' then [key, Array(value).map { |pattern| anywhere(pattern) }]
        else [key, value]
        end
      end
    end

    # JSON has no regular expressions, so they are text with the tag that YAML uses.
    def regexps(value)
      case value
      when Hash then value.transform_values { |item| regexps(item) }
      when Array then value.map { |item| regexps(item) }
      when %r{\A!ruby/regexp } then YAML.safe_load(value, permitted_classes: [Regexp])
      else value
      end
    end

    def anywhere(pattern) = pattern.start_with?('/', '**/', '!ruby/regexp ') ? pattern : "**/#{pattern.delete_prefix('./')}"

    def diagnose(property, message)
      @diagnostics << { 'propertyName' => property, 'message' => message }
    end
  end
end
