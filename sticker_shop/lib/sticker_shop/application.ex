defmodule StickerShop.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @env Mix.env()

  @impl true
  def start(_type, _args) do
    _ = StickerShop.CustomStickers.Renderer.ensure_fontconfig!()

    base_children = [
      StickerShopWeb.Telemetry,
      StickerShop.Repo,
      {DNSCluster, query: Application.get_env(:sticker_shop, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: StickerShop.PubSub},
      StickerShop.RateLimiter,
      # Start a worker by calling: StickerShop.Worker.start_link(arg)
      # {StickerShop.Worker, arg},
      # Start to serve requests, typically the last entry
      StickerShopWeb.Endpoint
    ]

    children =
      if @env == :test do
        base_children
      else
        base_children ++ [{StickerShop.CustomStickers.CleanupWorker, []}]
      end

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: StickerShop.Supervisor]
    result = Supervisor.start_link(children, opts)

    if @env != :test do
      Task.start(fn ->
        StickerShop.Catalog.ImageOptimizer.optimize_all_uploads()
      end)
    end

    result
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    StickerShopWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
