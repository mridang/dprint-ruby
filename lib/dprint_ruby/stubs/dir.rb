# frozen_string_literal: true

# RuboCop enters the folder of a configuration file, but dprint has no folders.
class Dir
  # Runs the block with +path+, without a change of folder.
  def self.chdir(path = '/') = yield(File.path(path))
end
