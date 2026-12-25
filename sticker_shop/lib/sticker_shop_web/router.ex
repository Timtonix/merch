defmodule StickerShopWeb.Router do
  use StickerShopWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {StickerShopWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  pipeline :admin_auth do
    plug StickerShopWeb.Plugs.AdminAuth
  end

  scope "/", StickerShopWeb do
    pipe_through :browser

    live_session :public do
      live "/", ShopLive, :landing
      live "/boutique", ShopLive, :index
      live "/galerie", ShopLive, :gallery
      live "/galerie/:token", ShopLive, :shared_merch
      live "/creer", ShopLive, :customizer
      live "/s/:token", ShopLive, :shared_sticker
    end
  end

  scope "/admin", StickerShopWeb.Admin do
    pipe_through [:browser, :admin_auth]

    live_session :admin, on_mount: [{StickerShopWeb.Admin.AuthHook, :ensure_admin}] do
      live "/", OrderLive
    end

    get "/print-sheet", PrintSheetController, :sheet
    get "/print-sheet/pdf", PrintSheetController, :pdf
    post "/print-sheet/mark-printed", PrintSheetController, :mark_printed
  end

  # Other scopes may use custom stacks.
  # scope "/api", StickerShopWeb do
  #   pipe_through :api
  # end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:sticker_shop, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: StickerShopWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end
end
