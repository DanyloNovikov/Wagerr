# frozen_string_literal: true

puts "Seeding tokens..."

tokens = [
  {
    code: "STRK",
    name: "Starknet Token",
    symbol: "STRK",
    decimals: 18,
    contract_address: "0x04718f5a0fc34cc1af16a1cdee98ffb20c31f5cd61d6ab07201858f4287c938d",
    logo_url: "https://assets.coingecko.com/coins/images/26433/standard/starknet.png",
    network: "all",
    position: 1
  },
  {
    code: "ETH",
    name: "Ether",
    symbol: "ETH",
    decimals: 18,
    contract_address: "0x049d36570d4e46f48e99674bd3fcc84644ddd6b96f7c741b1562b82f9e004dc7",
    logo_url: "https://assets.coingecko.com/coins/images/279/standard/ethereum.png",
    network: "all",
    position: 2
  },
  {
    code: "USDC",
    name: "USD Coin",
    symbol: "USDC",
    decimals: 6,
    contract_address: "0x053c91253bc9682c04929ca02ed00b3e423f6710d2ee7e0d5ebb06f3ecf368a8",
    logo_url: "https://assets.coingecko.com/coins/images/6319/standard/usdc.png",
    network: "mainnet",
    position: 3
  }
]

tokens.each do |attrs|
  Token.find_or_create_by!(code: attrs[:code]) do |token|
    token.assign_attributes(attrs.except(:code))
  end
  puts "  Created: #{attrs[:code]} (#{attrs[:name]})"
end

puts "Done! #{Token.count} tokens seeded."
puts ""

puts "Seeding providers..."

providers = [
  { name: "Chess.com API", slug: "chess-com-api", provider_type: "chess_com", base_url: "https://api.chess.com", api_key: nil },
  { name: "Clash Royale API", slug: "clash-royale-api", provider_type: "supercell", base_url: "https://api.clashroyale.com/v1", api_key: nil },
  { name: "Brawl Stars API", slug: "brawl-stars-api", provider_type: "supercell", base_url: "https://api.brawlstars.com/v1", api_key: nil }
]

providers.each do |attrs|
  provider = Provider.find_or_initialize_by(slug: attrs[:slug])
  provider.assign_attributes(attrs.except(:slug))
  provider.save!
  puts "  #{provider.previously_new_record? ? 'Created' : 'Updated'}: #{attrs[:name]}"
end

puts "Done! #{Provider.active.count} active providers seeded."
puts ""

puts "Seeding games..."

games = [
  {
    name: "Chess.com",
    slug: "chess-com",
    provider_slug: "chess-com-api",
    position: 1,
    api_identifier_label: "Chess.com Username",
    api_identifier_hint: "e.g. hikaru",
    rules: <<~RULES.strip,
      HOW IT WORKS:
      1. Both players enter their Chess.com usernames when joining.
      2. Find your opponent on Chess.com and play a 1v1 match.
      3. After the game, sit back — we automatically fetch the result from Chess.com and settle the wager.

      WIN CONDITIONS:
      • CHECKMATE — the player who delivers checkmate wins.
      • RESIGNATION — if a player resigns, the opponent wins.
      • TIMEOUT — if a player runs out of time, the opponent wins (unless insufficient material — then draw).
      • DRAW (stalemate, repetition, agreement, 50-move rule, insufficient material) — no winner, wagers are refunded.

      RULES:
      • Must be a rated or unrated game on Chess.com (not puzzle, not analysis, not bot game).
      • Both players' Chess.com usernames must match their in-game names.
    RULES
    verification_prompt: nil
  },
  {
    name: "Clash Royale",
    slug: "clash-royale",
    provider_slug: "clash-royale-api",
    position: 2,
    api_identifier_label: "Player Tag",
    api_identifier_hint: "e.g. #ABC123",
    rules: <<~RULES.strip,
      HOW IT WORKS:
      1. Both players enter their Player Tags when joining.
      2. Find your opponent in Clash Royale and play a 1v1 match.
      3. After the game, sit back — we automatically fetch the result from the Clash Royale API and settle the wager.

      WIN CONDITIONS:
      • The player with MORE CROWNS at the end wins.
      • A 3-crown victory (all towers destroyed) always beats fewer crowns.
      • Equal crowns — the player who destroyed the King Tower first wins.
      • Overtime ends with equal crowns — draw, wagers are refunded.

      RULES:
      • Must be a 1v1 ladder or friendly match (not 2v2, not party mode).
      • Both players' tags must match the ones entered when joining.
    RULES
    verification_prompt: nil
  },
  {
    name: "Brawl Stars",
    slug: "brawl-stars",
    provider_slug: "brawl-stars-api",
    position: 3,
    api_identifier_label: "Player Tag",
    api_identifier_hint: "e.g. #XYZ789",
    rules: <<~RULES.strip,
      HOW IT WORKS:
      1. Both players enter their Player Tags when joining.
      2. Find your opponent in Brawl Stars and play a match together.
      3. After the game, sit back — we automatically fetch the result from the Brawl Stars API and settle the wager.

      WIN CONDITIONS:
      • The player shown under the "Victory" banner wins.
      • The player shown under the "Defeat" banner loses.
      • In solo Showdown: the player with higher placement wins.

      RULES:
      • Both players must play the same mode and be in the same match.
      • Star Player status does not affect the outcome — only Victory/Defeat matters.
      • Both players' tags must match the ones entered when joining.
    RULES
    verification_prompt: nil
  }
]

games.each do |attrs|
  provider = Provider.find_by(slug: attrs.delete(:provider_slug))
  game = Game.find_or_initialize_by(slug: attrs[:slug])
  game.assign_attributes(
    name: attrs[:name],
    provider: provider,
    position: attrs[:position] || 0,
    api_identifier_label: attrs[:api_identifier_label],
    api_identifier_hint: attrs[:api_identifier_hint],
    rules: attrs[:rules],
    verification_prompt: attrs[:verification_prompt]
  )
  game.save!
  puts "  #{game.previously_new_record? ? 'Created' : 'Updated'}: #{attrs[:name]} → #{provider&.name || 'no provider'}"
end

puts "Done! #{Game.where(active: true).count} active games seeded."
puts ""

puts "Seeding chains..."

Chain.find_or_create_by!(network: "sepolia") do |c|
  c.name = "Starknet Sepolia"
  c.chain_id = "SN_SEPOLIA"
  c.rpc_url = ENV.fetch("STARKNET_RPC_URL", "https://starknet-sepolia.g.alchemy.com/starknet/version/rpc/v0_8/demo")
  c.escrow_contract_address = ENV.fetch("ESCROW_CONTRACT_ADDRESS", nil)
  c.oracle_wallet_address = ENV.fetch("ORACLE_WALLET_ADDRESS", nil)
  c.explorer_url = "https://sepolia.voyager.online"
  c.active = true
end
puts "  Created: Starknet Sepolia (active)"

Chain.find_or_create_by!(network: "mainnet") do |c|
  c.name = "Starknet Mainnet"
  c.chain_id = "SN_MAIN"
  c.rpc_url = "https://starknet-mainnet.g.alchemy.com/starknet/version/rpc/v0_8/demo"
  c.explorer_url = "https://voyager.online"
  c.active = false
end
puts "  Created: Starknet Mainnet (inactive)"

puts "Done! #{Chain.count} chains seeded."
puts ""

if Rails.env.development?
  AdminUser.find_or_create_by!(email: "admin@example.com") do |admin|
    admin.password = "password1234"
    admin.password_confirmation = "password1234"
    admin.role = "super_admin"
  end

  AdminUser.find_or_create_by!(email: "support@example.com") do |admin|
    admin.password = "password1234"
    admin.password_confirmation = "password1234"
    admin.role = "support"
  end
end
