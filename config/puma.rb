# frozen_string_literal: true

# Threads per worker. Higher = more throughput for IO-bound apps (DB, API calls).
threads_count = ENV.fetch("RAILS_MAX_THREADS", 5)
threads threads_count, threads_count

# Workers (forked processes). Each gets its own thread pool.
# "auto" = one worker per CPU core. Only set in production.
workers ENV.fetch("WEB_CONCURRENCY", 1)

# Preload app before forking workers — saves memory via copy-on-write.
preload_app!

# Specifies the `port` that Puma will listen on to receive requests; default is 3000.
port ENV.fetch("PORT", 3000)

# Allow puma to be restarted by `bin/rails restart` command.
plugin :tmp_restart

# Run the Solid Queue supervisor inside of Puma for single-server deployments.
plugin :solid_queue if ENV["SOLID_QUEUE_IN_PUMA"]

# Specify the PID file. Defaults to tmp/pids/server.pid in development.
# In other environments, only set the PID file if requested.
pidfile ENV["PIDFILE"] if ENV["PIDFILE"]
