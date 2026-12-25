defmodule StickerShopWeb.Admin.AuthHook do
  @moduledoc """
  LiveView `on_mount` hook ensuring admin LiveViews can only be joined by
  sessions authenticated through `StickerShopWeb.Plugs.AdminAuth`.
  """

  import Phoenix.LiveView

  def on_mount(:ensure_admin, _params, session, socket) do
    if session["admin_authenticated"] == true do
      {:cont, socket}
    else
      {:halt, redirect(socket, to: "/")}
    end
  end
end
