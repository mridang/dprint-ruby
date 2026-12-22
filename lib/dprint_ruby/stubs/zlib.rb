# frozen_string_literal: true

# The build unpacks the few compressed tables that the gems read.
module Zlib
  # Reads the unpacked copy of a table.
  class GzipReader
    # Opens the copy for the compressed +file+.
    def initialize(file)
      @path = "#{file.path}.raw"
    end

    # Returns the content.
    def read = File.binread(@path)
  end
end
