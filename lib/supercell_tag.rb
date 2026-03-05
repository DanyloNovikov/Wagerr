# frozen_string_literal: true

# Canonical normalization and URL-encoding for Supercell player tags.
#
# Supercell games (Clash Royale, Brawl Stars) use tags like "#ABC123".
# The API expects the "#" encoded as "%23" in URL paths.
#
# Usage:
#   SupercellTag.normalize(" abc123 ")  # => "#ABC123"
#   SupercellTag.url_encode("#ABC123")  # => "ABC123"  (ready for %23 prefix in path)
#
module SupercellTag
  module_function

  # Normalize a player tag to canonical format: "#ABC123"
  def normalize(tag)
    tag = tag.to_s.strip.upcase
    tag = "##{tag}" unless tag.start_with?("#")
    tag
  end

  # Encode a player tag for use in Supercell API URL paths.
  # Returns the tag without "#" and URI-encoded, ready to be prefixed with %23.
  def url_encode(tag)
    URI.encode_uri_component(normalize(tag).delete_prefix("#"))
  end
end
