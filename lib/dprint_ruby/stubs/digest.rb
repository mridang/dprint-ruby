# frozen_string_literal: true

# RuboCop compares digests to find a repeated text, so the text can be its own digest.
module Digest
  # Replaces the SHA-1 digest.
  class SHA1
    # Returns the +text+ itself.
    def self.hexdigest(text) = text.b
  end
end
