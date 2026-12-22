# frozen_string_literal: true

require 'rubocop'

module DprintRuby
  # Corrects text in memory like the rubocop command corrects files.
  class Formatter < RuboCop::Runner
    # Raised when RuboCop cannot format the text.
    class Error < StandardError; end

    # Gives the runner one configuration for every file.
    class Store
      # Stores +config+.
      def initialize(config)
        @config = config
      end

      # The configuration for the file at +path+.
      def for_file(path) = path && @config
      # The configuration for the folder at +path+.
      def for_dir(path) = path && @config
      # The configuration for the working directory.
      def for_pwd = @config
    end

    # Creates a formatter for a Configuration, +configuration+.
    def initialize(configuration)
      @configuration = configuration.rubocop
      super(configuration.options.merge(cache: 'false', raise_cop_error: false), Store.new(@configuration))
    end

    # Returns the formatted +source+ of the file at +path+.
    def format(path, source)
      return source if @configuration.file_to_exclude?(path)

      @errors.clear
      # RuboCop reads the text from this option and also writes each correction to it.
      @options[:stdin] = source
      file_offenses(path)
      @errors.each { |message| warn(message) }
      @options[:stdin]
    rescue RuboCop::Runner::InfiniteCorrectionLoop => e
      raise Error, e.message
    end

    private

    def do_inspection_loop(*)
      result = super
      raise Error, syntax_errors(result.first) unless result.first.valid_syntax?

      result
    end

    # RuboCop writes the file here. The plugin returns the text instead.
    def finalize_corrections(_file, _original, corrected)
      @options[:stdin] = corrected if corrected
    end

    def syntax_errors(processed)
      return processed.parser_error.message if processed.parser_error

      processed.diagnostics.select { |item| %i[error fatal].include?(item.level) }.map(&:render).join("\n")
    end
  end
end
