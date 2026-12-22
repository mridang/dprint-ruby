# frozen_string_literal: true

# RuboCop continues without Bundler when it cannot be loaded.
raise LoadError, 'Bundler is not available in WebAssembly'
