# frozen_string_literal: true

module Starknet
  module Constants
    STARKNET_ADDRESS_RE = /\A0x[0-9a-fA-F]{1,64}\z/
    URL_RE = /\Ahttps?:\/\/[\w.\-]+(:\d+)?(\/[\w.\-\/]*)?\z/
    FELT_HEX_RE = /\A0x0*[0-9a-f]{1,63}\z/i
    FELT_DECIMAL_RE = /\A[1-9]\d{0,76}\z/ # max 252-bit decimal is ~77 digits

    STARKLI_PATH = File.expand_path("~/.starkli/bin/starkli")
    ACCOUNT_PATH = File.expand_path("~/.starkli-wallets/deployer/account.json")
  end
end
