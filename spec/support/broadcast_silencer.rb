# frozen_string_literal: true

# Silence Turbo Stream broadcast methods on models to avoid
# ActionView::Template::Error from missing partials in non-system specs.
# Specs that explicitly test broadcast behaviour should tag with
# `broadcasts: true` to opt out of the silencer.
RSpec.configure do |config|
  config.before(:each, type: :model) do |example|
    next if example.metadata[:broadcasts]

    allow_any_instance_of(Match).to receive(:broadcast_lobby_remove) # rubocop:disable RSpec/AnyInstance
    allow_any_instance_of(Match).to receive(:broadcast_lobby_prepend) # rubocop:disable RSpec/AnyInstance
    allow_any_instance_of(Match).to receive(:broadcast_match_content) # rubocop:disable RSpec/AnyInstance
  end

  config.before(:each, type: :job) do |example|
    next if example.metadata[:broadcasts]

    allow_any_instance_of(Match).to receive(:broadcast_lobby_remove) # rubocop:disable RSpec/AnyInstance
    allow_any_instance_of(Match).to receive(:broadcast_lobby_prepend) # rubocop:disable RSpec/AnyInstance
    allow_any_instance_of(Match).to receive(:broadcast_match_content) # rubocop:disable RSpec/AnyInstance
  end
end
