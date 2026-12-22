# frozen_string_literal: true

# The gems are part of the plugin, so there is no version to choose.
module Kernel
  # Accepts the +name+ and the +versions+ and does nothing.
  def gem(name, *versions) = nil # rubocop:disable Lint/UnusedMethodArgument
end
