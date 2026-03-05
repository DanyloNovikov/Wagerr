# frozen_string_literal: true

module InviteCodeGenerator
  CODE_LENGTH = 8
  CODE_FORMAT = /\A[A-Z0-9]{8}\z/

  module_function

  # Generate a unique invite code for a given model class.
  # The model must have an `invite_code` column.
  def generate_unique(model_class)
    loop do
      code = SecureRandom.alphanumeric(CODE_LENGTH).upcase
      return code unless model_class.exists?(invite_code: code)
    end
  end
end
