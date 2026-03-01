# frozen_string_literal: true

namespace :starknet do
  desc "Build the Cairo contract with Scarb"
  task :build do
    contract_dir = Rails.root.join("contracts/starkzeal")

    puts "Building contract..."
    system("scarb build", chdir: contract_dir.to_s, exception: true)
    puts "Build complete. Artifacts in #{contract_dir}/target/dev/"
  end

  desc "Declare the contract class on Starknet"
  task declare: :environment do
    ensure_tools!

    contract_dir = Rails.root.join("contracts/starkzeal")
    sierra = contract_dir.join("target/dev/starkzeal_Escrow.contract_class.json")
    casm = contract_dir.join("target/dev/starkzeal_Escrow.compiled_contract_class.json")

    unless sierra.exist? && casm.exist?
      abort "Contract not built. Run: rake starknet:build"
    end

    puts "Declaring contract on #{network}..."
    cmd = [
      "starkli", "declare",
      sierra.to_s,
      "--casm-file", casm.to_s,
      "--rpc", rpc_url,
      "--account", account_file,
      "--keystore", keystore_file
    ]

    output = run_cmd(cmd)
    class_hash = output[/0x[0-9a-f]+/]

    if class_hash
      puts "Class hash: #{class_hash}"
      puts ""
      puts "Save this and run:"
      puts "  rake starknet:deploy CLASS_HASH=#{class_hash}"
    else
      abort "Failed to extract class hash from output"
    end
  end

  desc "Deploy (instantiate) the escrow contract"
  task deploy: :environment do
    ensure_tools!

    class_hash = ENV["CLASS_HASH"]
    abort "CLASS_HASH is required. Run: rake starknet:declare" unless class_hash

    owner     = ENV.fetch("OWNER_ADDRESS")     { abort "OWNER_ADDRESS required" }
    oracle    = ENV.fetch("ORACLE_ADDRESS")     { abort "ORACLE_ADDRESS required" }
    treasury  = ENV.fetch("TREASURY_ADDRESS")   { abort "TREASURY_ADDRESS required" }
    commission = ENV.fetch("COMMISSION_BPS", "350") # 3.5% default

    puts "Deploying escrow contract on #{network}..."
    puts "  Owner:      #{owner}"
    puts "  Oracle:     #{oracle}"
    puts "  Treasury:   #{treasury}"
    puts "  Commission: #{commission} bps (#{commission.to_f / 100}%)"
    puts ""

    cmd = [
      "starkli", "deploy",
      class_hash,
      owner, oracle, treasury, commission,
      "--rpc", rpc_url,
      "--account", account_file,
      "--keystore", keystore_file
    ]

    output = run_cmd(cmd)
    contract_address = output[/0x[0-9a-f]+/]

    if contract_address
      puts ""
      puts "Escrow contract deployed at: #{contract_address}"
      puts ""
      puts "Next steps:"
      puts "  1. Add allowed tokens:"
      puts "     rake starknet:add_token CONTRACT=#{contract_address} TOKEN=<STRK_address>"
      puts "  2. Set ESCROW_CONTRACT_ADDRESS=#{contract_address} in your env"
    else
      abort "Failed to extract contract address from output"
    end
  end

  desc "Add an allowed token to the escrow contract"
  task add_token: :environment do
    ensure_tools!

    contract = ENV.fetch("CONTRACT") { abort "CONTRACT address required" }
    token    = ENV.fetch("TOKEN")    { abort "TOKEN address required" }

    puts "Adding token #{token} to escrow #{contract}..."

    cmd = [
      "starkli", "invoke",
      contract, "add_allowed_token", token,
      "--rpc", rpc_url,
      "--account", account_file,
      "--keystore", keystore_file
    ]

    run_cmd(cmd)
    puts "Token added."
  end

  desc "Setup: declare, deploy, and whitelist all tokens"
  task setup: :environment do
    ensure_tools!

    puts "=== StarkZeal Escrow Full Setup ==="
    puts ""

    # Step 1: Build
    Rake::Task["starknet:build"].invoke

    # Step 2: Declare
    contract_dir = Rails.root.join("contracts/starkzeal")
    sierra = contract_dir.join("target/dev/starkzeal_Escrow.contract_class.json")
    casm = contract_dir.join("target/dev/starkzeal_Escrow.compiled_contract_class.json")

    puts "\nDeclaring..."
    declare_output = run_cmd([
      "starkli", "declare", sierra.to_s,
      "--casm-file", casm.to_s,
      "--rpc", rpc_url,
      "--account", account_file,
      "--keystore", keystore_file
    ])
    class_hash = declare_output[/0x[0-9a-f]+/]
    abort "Declare failed" unless class_hash
    puts "Class hash: #{class_hash}"

    # Step 3: Deploy
    owner    = ENV.fetch("OWNER_ADDRESS")
    oracle   = ENV.fetch("ORACLE_ADDRESS")
    treasury = ENV.fetch("TREASURY_ADDRESS")
    commission = ENV.fetch("COMMISSION_BPS", "350")

    puts "\nDeploying..."
    deploy_output = run_cmd([
      "starkli", "deploy", class_hash,
      owner, oracle, treasury, commission,
      "--rpc", rpc_url,
      "--account", account_file,
      "--keystore", keystore_file
    ])
    contract_address = deploy_output[/0x[0-9a-f]+/]
    abort "Deploy failed" unless contract_address
    puts "Contract: #{contract_address}"

    # Step 4: Whitelist tokens
    Token.available.each do |token|
      puts "\nWhitelisting #{token.code} (#{token.contract_address})..."
      run_cmd([
        "starkli", "invoke",
        contract_address, "add_allowed_token", token.contract_address,
        "--rpc", rpc_url,
        "--account", account_file,
        "--keystore", keystore_file
      ])
      puts "  #{token.code} added."
    end

    puts ""
    puts "=" * 50
    puts "Setup complete!"
    puts "Contract address: #{contract_address}"
    puts "Set in your environment:"
    puts "  ESCROW_CONTRACT_ADDRESS=#{contract_address}"
    puts "=" * 50
  end

  desc "Check contract status"
  task :status do
    contract = ENV.fetch("CONTRACT") { abort "CONTRACT address required" }

    puts "Checking escrow contract #{contract}..."

    %w[get_oracle get_commission_bps get_treasury].each do |fn|
      output = `starkli call #{contract} #{fn} --rpc #{rpc_url} 2>&1`.strip
      puts "  #{fn}: #{output}"
    end

    Token.available.each do |token|
      output = `starkli call #{contract} is_token_allowed #{token.contract_address} --rpc #{rpc_url} 2>&1`.strip
      puts "  #{token.code} allowed: #{output}"
    end
  end

  private

  def network
    Chain.current_network
  rescue
    ENV.fetch("STARKNET_NETWORK", "sepolia")
  end

  def rpc_url
    Chain.current_rpc_url || ENV.fetch("STARKNET_RPC_URL") {
      case network
      when "mainnet"
        "https://starknet-mainnet.g.alchemy.com/starknet/version/rpc/v0_8/demo"
      else
        "https://starknet-sepolia.g.alchemy.com/starknet/version/rpc/v0_8/demo"
      end
    }
  end

  def account_file
    ENV.fetch("STARKNET_ACCOUNT", File.expand_path("~/.starkli-wallets/deployer/account.json"))
  end

  def keystore_file
    ENV.fetch("STARKNET_KEYSTORE", File.expand_path("~/.starkli-wallets/deployer/keystore.json"))
  end

  def ensure_tools!
    %w[scarb starkli].each do |tool|
      unless system("which #{tool} > /dev/null 2>&1")
        abort "#{tool} not found. Install: curl https://get.starkli.sh | sh && starkliup"
      end
    end
  end

  def run_cmd(cmd)
    puts "  $ #{cmd.join(' ')}"
    output = `#{cmd.join(" ")} 2>&1`
    unless $?.success?
      puts output
      abort "Command failed with exit code #{$?.exitstatus}"
    end
    puts output
    output
  end
end
