import Config

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

# ## Using releases
#
# If you use `mix release`, you need to explicitly enable the server
# by passing the PHX_SERVER=true when you start it:
#
#     PHX_SERVER=true bin/sticker_shop start
#
# Alternatively, you can use `mix phx.gen.release` to generate a `bin/server`
# script that automatically sets the env var above.
if System.get_env("PHX_SERVER") do
  config :sticker_shop, StickerShopWeb.Endpoint, server: true
end

config :sticker_shop, StickerShopWeb.Endpoint,
  http: [port: String.to_integer(System.get_env("PORT", "4000"))]

config :sticker_shop, :order_notifications,
  from_name: System.get_env("MAILER_FROM_NAME", "Atelier Stickers"),
  from_email:
    System.get_env("MAILER_FROM_EMAIL") ||
      System.get_env("SMTP_USER") ||
      "commandes@stickers.local",
  reply_to: System.get_env("MAILER_REPLY_TO") || System.get_env("SMTP_USER"),
  wero_phone: System.get_env("PAYMENT_WERO_PHONE"),
  pickup_instructions:
    System.get_env(
      "PICKUP_INSTRUCTIONS",
      "Tes stickers sont prêts à l'atelier ! Contacte-moi ou passe me voir pour les récupérer."
    )

sheet_cost_cents =
  case Integer.parse(String.trim(System.get_env("SHEET_COST_CENTS") || "140")) do
    {val, ""} when val > 0 -> val
    _ -> 140
  end

config :sticker_shop, :sheet_cost_cents, sheet_cost_cents

shipping_stickers_cents =
  case Integer.parse(String.trim(System.get_env("SHIPPING_STICKERS_CENTS") || "152")) do
    {val, ""} when val >= 0 -> val
    _ -> 152
  end

shipping_merch_cents =
  case Integer.parse(String.trim(System.get_env("SHIPPING_MERCH_CENTS") || "310")) do
    {val, ""} when val >= 0 -> val
    _ -> 310
  end

config :sticker_shop, :shipping_stickers_cents, shipping_stickers_cents
config :sticker_shop, :shipping_merch_cents, shipping_merch_cents

if config_env() == :dev do
  # Reload browser tabs when matching files change.
  config :sticker_shop, StickerShopWeb.Endpoint,
    live_reload: [
      web_console_logger: true,
      patterns: [
        # Static assets, except user uploads
        ~r"priv/static/(?!uploads/).*\.(js|css|png|jpeg|jpg|gif|svg)$"E,
        # Gettext translations
        ~r"priv/gettext/.*\.po$"E,
        # Router, Controllers, LiveViews and LiveComponents
        ~r"lib/sticker_shop_web/router\.ex$"E,
        ~r"lib/sticker_shop_web/(controllers|live|components)/.*\.(ex|heex)$"E
      ]
    ]
end

if config_env() == :prod do
  database_url =
    System.get_env("DATABASE_URL") ||
      raise """
      environment variable DATABASE_URL is missing.
      For example: ecto://USER:PASS@HOST/DATABASE
      """

  maybe_ipv6 = if System.get_env("ECTO_IPV6") in ~w(true 1), do: [:inet6], else: []

  config :sticker_shop, StickerShop.Repo,
    # ssl: true,
    url: database_url,
    pool_size: String.to_integer(System.get_env("POOL_SIZE") || "10"),
    # For machines with several cores, consider starting multiple pools of `pool_size`
    # pool_count: 4,
    socket_options: maybe_ipv6

  # The secret key base is used to sign/encrypt cookies and other secrets.
  # A default value is used in config/dev.exs and config/test.exs but you
  # want to use a different value for prod and you most likely don't want
  # to check this value into version control, so we use an environment
  # variable instead.
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  host = System.get_env("PHX_HOST") || "example.com"

  config :sticker_shop, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")

  config :sticker_shop, StickerShopWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    http: [
      # Enable IPv6 and bind on all interfaces.
      # Set it to  {0, 0, 0, 0, 0, 0, 0, 1} for local network only access.
      # See the documentation on https://bandit.hexdocs.pm/Bandit.html#t:options/0
      # for details about using IPv6 vs IPv4 and loopback vs public addresses.
      ip: {0, 0, 0, 0, 0, 0, 0, 0}
    ],
    secret_key_base: secret_key_base

  # ## SSL Support
  #
  # To get SSL working, you will need to add the `https` key
  # to your endpoint configuration:
  #
  #     config :sticker_shop, StickerShopWeb.Endpoint,
  #       https: [
  #         ...,
  #         port: 443,
  #         cipher_suite: :strong,
  #         keyfile: System.get_env("SOME_APP_SSL_KEY_PATH"),
  #         certfile: System.get_env("SOME_APP_SSL_CERT_PATH")
  #       ]
  #
  # The `cipher_suite` is set to `:strong` to support only the
  # latest and more secure SSL ciphers. This means old browsers
  # and clients may not be supported. You can set it to
  # `:compatible` for wider support.
  #
  # `:keyfile` and `:certfile` expect an absolute path to the key
  # and cert in disk or a relative path inside priv, for example
  # "priv/ssl/server.key". For all supported SSL configuration
  # options, see https://plug.hexdocs.pm/Plug.SSL.html#configure/1
  #
  # We also recommend setting `force_ssl` in your config/prod.exs,
  # ensuring no data is ever sent via http, always redirecting to https:
  #
  #     config :sticker_shop, StickerShopWeb.Endpoint,
  #       force_ssl: [hsts: true]
  #
  # Check `Plug.SSL` for all available options in `force_ssl`.

  # ## Configuring the mailer
  #
  # In production, if SMTP_HOST is configured, we use Swoosh.Adapters.SMTP.
  if smtp_host = System.get_env("SMTP_HOST") do
    smtp_host = String.trim(smtp_host)

    if smtp_host != "" do
      smtp_port =
        case Integer.parse(String.trim(System.get_env("SMTP_PORT", "587"))) do
          {port, _} -> port
          :error -> 587
        end

      smtp_user =
        case System.get_env("SMTP_USER") do
          nil -> nil
          u -> String.trim(u)
        end

      smtp_password =
        case System.get_env("SMTP_PASSWORD") do
          nil ->
            nil

          p ->
            trimmed = String.trim(p)

            if String.contains?(String.downcase(smtp_host), "gmail") do
              String.replace(trimmed, " ", "")
            else
              trimmed
            end
        end

      auth_mode =
        if is_binary(smtp_user) and smtp_user != "" do
          :always
        else
          :never
        end

      ssl_enabled = System.get_env("SMTP_SSL") in ~w(true 1) or smtp_port == 465

      tls_mode =
        case System.get_env("SMTP_TLS") do
          "never" -> :never
          "if_available" -> :if_available
          _ -> if(ssl_enabled, do: :never, else: :always)
        end

      ssl_opts = [
        versions: [:"tlsv1.2", :"tlsv1.3"],
        verify: :verify_peer,
        cacerts: :public_key.cacerts_get(),
        server_name_indication: String.to_charlist(smtp_host),
        depth: 99,
        customize_hostname_check: [
          match_fun: :public_key.pkix_verify_hostname_match_fun(:https)
        ]
      ]

      config :sticker_shop, StickerShop.Mailer,
        adapter: Swoosh.Adapters.SMTP,
        relay: smtp_host,
        port: smtp_port,
        username: smtp_user,
        password: smtp_password,
        ssl: ssl_enabled,
        tls: tls_mode,
        tls_options: ssl_opts,
        sockopts: if(ssl_enabled, do: ssl_opts, else: []),
        auth: auth_mode,
        no_mx_lookups: true,
        retries: 1
    end
  end
end
