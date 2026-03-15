# frozen_string_literal: true

module MetaTagsHelper
  DEFAULT_TITLE = "StarkZeal"
  DEFAULT_DESCRIPTION = "Competitive 1v1 gaming wagers on Starknet. Stake crypto, play Chess.com, Clash Royale or Brawl Stars, and settle on-chain."
  DEFAULT_IMAGE_PATH = "/og-image.png"
  SITE_NAME = "StarkZeal"

  def page_title(title = nil)
    title = content_for(:title) || title
    title.present? ? "#{title} | #{DEFAULT_TITLE}" : DEFAULT_TITLE
  end

  def page_description
    content_for(:description).presence || DEFAULT_DESCRIPTION
  end

  def page_image
    if content_for?(:og_image)
      content_for(:og_image)
    else
      "#{request.base_url}#{DEFAULT_IMAGE_PATH}"
    end
  end

  def canonical_url
    content_for(:canonical).presence || request.original_url.split("?").first
  end

  def meta_tags
    safe_join([
      tag.meta(name: "description", content: page_description),
      tag.link(rel: "canonical", href: canonical_url),

      # Open Graph
      tag.meta(property: "og:type", content: content_for(:og_type).presence || "website"),
      tag.meta(property: "og:site_name", content: SITE_NAME),
      tag.meta(property: "og:title", content: page_title),
      tag.meta(property: "og:description", content: page_description),
      tag.meta(property: "og:image", content: page_image),
      tag.meta(property: "og:url", content: canonical_url),

      # Twitter Card
      tag.meta(name: "twitter:card", content: "summary_large_image"),
      tag.meta(name: "twitter:title", content: page_title),
      tag.meta(name: "twitter:description", content: page_description),
      tag.meta(name: "twitter:image", content: page_image)
    ], "\n")
  end

  def json_ld(data)
    tag.script(data.to_json.html_safe, type: "application/ld+json") # rubocop:disable Rails/OutputSafety
  end
end
