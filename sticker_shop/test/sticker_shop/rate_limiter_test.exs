defmodule StickerShop.RateLimiterTest do
  use ExUnit.Case, async: false

  @moduletag :phase3

  alias StickerShop.RateLimiter

  setup do
    prev = Application.get_env(:sticker_shop, :rate_limiting_enabled, false)
    Application.put_env(:sticker_shop, :rate_limiting_enabled, true)

    on_exit(fn ->
      Application.put_env(:sticker_shop, :rate_limiting_enabled, prev)
    end)

    :ok
  end

  test "allows up to limit requests per key/bucket then blocks until window expires" do
    key = "test_ip_#{System.unique_integer([:positive])}"

    assert :ok = RateLimiter.allow?(:test_bucket, key, 2, 50)
    assert :ok = RateLimiter.allow?(:test_bucket, key, 2, 50)
    assert {:error, :rate_limited} = RateLimiter.allow?(:test_bucket, key, 2, 50)

    # Separate key/bucket is unaffected
    assert :ok = RateLimiter.allow?(:test_bucket, "#{key}_other", 2, 50)
    assert :ok = RateLimiter.allow?(:other_bucket, key, 2, 50)

    Process.sleep(60)
    assert :ok = RateLimiter.allow?(:test_bucket, key, 2, 50)
  end
end
