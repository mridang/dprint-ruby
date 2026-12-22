# frozen_string_literal: true

require 'rubocop'

# RuboCop looks for the excluded folders in the project, but the plugin does not know the project folder.
RuboCop::ConfigLoader.default_configuration.tap do |defaults|
  defaults.for_all_cops['Exclude'].clear
  defaults.to_h.values.grep(Hash).filter_map { |section| section['Exclude'] }.each do |paths|
    paths.map! { |path| path.delete_prefix(File.join(Dir.pwd, '')).sub(%r{\A(?!\*\*/)}, '**/') }
  end
end

module DprintRuby
  # A RuboCop configuration from the dprint configuration.
  class Configuration
    # The path that RuboCop shows in messages. Relative patterns start in its folder.
    PATH = '/.rubocop.dprint.json'
    # The options of the rubocop command for each value of +autocorrect+: -x, -a and -A.
    MODES = {
      'layout' => { autocorrect: true, only: ['Layout'] },
      'safe' => { autocorrect: true, safe_autocorrect: true },
      'all' => { autocorrect: true }
    }.freeze

    # The sections that are different from the RuboCop defaults.
    attr_reader :sections
    # The options for the RuboCop runner.
    attr_reader :options
    # The RuboCop configuration.
    attr_reader :rubocop

    # Loads the configuration from the +global+ and +plugin+ sections of dprint.
    def initialize(global, plugin)
      mode = plugin.fetch('autocorrect', 'layout')
      @options = MODES.fetch(mode) { raise RuboCop::ValidationError, "autocorrect must be one of #{MODES.keys.join(', ')}" }
      @sections = shared(global).merge(plugin.except('autocorrect').transform_values { |section| convert(section) })
      config = RuboCop::Config.create(@sections, PATH)
      config.validate_after_resolution
      @rubocop = RuboCop::ConfigLoader.merge_with_default(config, PATH)
    end

    private

    # The settings that all dprint plugins share.
    def shared(global)
      { 'Layout/LineLength' => { 'Max' => global['lineWidth'] },
        'Layout/IndentationWidth' => { 'Width' => global['indentWidth'] },
        'Layout/IndentationStyle' => { 'EnforcedStyle' => ('tabs' if global['useTabs']) } }
        .transform_values(&:compact).reject { |_, section| section.empty? }
    end

    # The dprint configuration has no decimal numbers, and the plugin does not know the project folder.
    def convert(section)
      return section unless section.is_a?(Hash)

      section.to_h do |key, value|
        case key
        when 'TargetRubyVersion', 'TargetRailsVersion' then [key, value.to_f]
        when 'Include', 'Exclude' then [key, [value].flatten.map { |path| path.sub(%r{\A(?!/|\*\*/)}, '**/') }]
        else [key, value]
        end
      end
    end
  end
end
