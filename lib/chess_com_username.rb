# frozen_string_literal: true

module ChessComUsername
  module_function

  def normalize(username)
    username.to_s.downcase.strip
  end
end
