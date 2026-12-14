defmodule StickerShop.RateLimiter do
  @moduledoc """
  Lightweight ETS-backed sliding/fixed window rate limiter with periodic cleanup.
  Zero external dependencies.
  """

  use GenServer

  @table :sticker_shop_rate_limits
  @sweep_interval_ms 300_000

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Checks and increments the request counter for `{bucket, key}` within `window_ms`.
  Returns `:ok` if allowed or `{:error, :rate_limited}` if `limit` is exceeded.
  Always returns `:ok` when `:rate_limiting_enabled` is `false`.
  """
  def allow?(bucket, key, limit, window_ms)
      when is_integer(limit) and limit > 0 and is_integer(window_ms) and window_ms > 0 do
    if not Application.get_env(:sticker_shop, :rate_limiting_enabled, true) do
      :ok
    else
      if :ets.whereis(@table) == :undefined do
        :ok
      else
        now = System.monotonic_time(:millisecond)
        ets_key = {bucket, key}

        case :ets.lookup(@table, ets_key) do
          [{^ets_key, count, expires_at}] when expires_at > now ->
            if count < limit do
              :ets.update_counter(@table, ets_key, {2, 1})
              :ok
            else
              {:error, :rate_limited}
            end

          _ ->
            :ets.insert(@table, {ets_key, 1, now + window_ms})
            :ok
        end
      end
    end
  end

  @doc """
  Clears all stored rate-limit buckets.
  """
  def reset do
    if :ets.whereis(@table) != :undefined do
      :ets.delete_all_objects(@table)
    end

    :ok
  end

  @impl true
  def init(_opts) do
    :ets.new(@table, [
      :named_table,
      :public,
      :set,
      write_concurrency: true,
      read_concurrency: true
    ])

    schedule_sweep()
    {:ok, %{}}
  end

  @impl true
  def handle_info(:sweep, state) do
    now = System.monotonic_time(:millisecond)
    :ets.select_delete(@table, [{{:_, :_, :"$1"}, [{:"=<", :"$1", now}], [true]}])
    schedule_sweep()
    {:noreply, state}
  end

  defp schedule_sweep do
    Process.send_after(self(), :sweep, @sweep_interval_ms)
  end
end
