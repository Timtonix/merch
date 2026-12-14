import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :sticker_shop, StickerShop.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  database: "sticker_shop_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :sticker_shop, StickerShopWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "mZCdLuFFGQ5u3HGZZNhLP8+gUOC0nrw5ynR4D8MjKZojP/6ENt+YUDrQwUEe0/LT",
  server: false

# In test we don't send emails
config :sticker_shop, StickerShop.Mailer, adapter: Swoosh.Adapters.Test

# Disable swoosh api client as it is only required for production adapters
config :swoosh, :api_client, false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true

# Disable rate limiting during general test runs; RateLimiterTest toggles this explicitly
config :sticker_shop, :rate_limiting_enabled, false
