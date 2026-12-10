defmodule StickerShop.CustomStickers.CleanupWorker do
  @moduledoc """
  Periodically purges expired (> 7 days) unpublished custom stickers and their
  rendered assets while keeping unprinted orders and published catalog stickers safe.
  """

  use GenServer
  require Logger

  alias StickerShop.CustomStickers

  @initial_delay_ms :timer.seconds(60)
  @interval_ms :timer.hours(6)

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @impl true
  def init(_opts) do
    Process.send_after(self(), :purge, @initial_delay_ms)
    {:ok, %{}}
  end

  @impl true
  def handle_info(:purge, state) do
    run_purge()
    Process.send_after(self(), :purge, @interval_ms)
    {:noreply, state}
  end

  defp run_purge do
    case CustomStickers.purge_expired() do
      {:ok, %{deleted_stickers: 0, expired_ordered: 0}} ->
        :ok

      {:ok, %{deleted_stickers: deleted, expired_ordered: ordered}} ->
        Logger.info(
          "[CustomStickers.CleanupWorker] Purged #{deleted} expired unordered sticker(s) and expired #{ordered} already-printed custom sticker(s)."
        )
    end
  end
end
