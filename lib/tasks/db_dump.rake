# frozen_string_literal: true

namespace :db do
  desc "Dump production database to timestamped SQL file"
  task dump: :environment do
    config = ActiveRecord::Base.connection_db_config.configuration_hash
    timestamp = Time.current.strftime("%Y%m%d_%H%M%S")
    filename = "db/dumps/#{timestamp}.sql.gz"

    FileUtils.mkdir_p("db/dumps")

    host = config[:host] || "localhost"
    port = config[:port] || 5432
    db   = config[:database]
    user = config[:username]

    env = {}
    env["PGPASSWORD"] = config[:password].to_s if config[:password].present?

    cmd = "pg_dump -h #{host} -p #{port} -U #{user} -Fc #{db} | gzip > #{filename}"

    puts "Dumping #{db} → #{filename}..."
    system(env, cmd, exception: true)
    puts "Done. Size: #{File.size(filename) / 1024}KB"
  end

  desc "Restore database from dump file (FILE=path/to/dump.sql.gz)"
  task restore: :environment do
    file = ENV.fetch("FILE") { abort "Usage: rails db:restore FILE=db/dumps/20260315.sql.gz" }
    abort "File not found: #{file}" unless File.exist?(file)

    config = ActiveRecord::Base.connection_db_config.configuration_hash
    host = config[:host] || "localhost"
    port = config[:port] || 5432
    db   = config[:database]
    user = config[:username]

    env = {}
    env["PGPASSWORD"] = config[:password].to_s if config[:password].present?

    puts "Restoring #{file} → #{db}..."
    system(env, "gunzip -c #{file} | pg_restore -h #{host} -p #{port} -U #{user} -d #{db} --clean --no-owner", exception: true)
    puts "Done."
  end
end
