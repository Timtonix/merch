defmodule StickerShop.CustomStickers do
  @moduledoc """
  Manages customer-designed round stickers: decoding client uploads (or cutouts),
  rendering high-resolution 300 DPI transparent PNGs, persisting private `CustomSticker`
  + `Sticker` records, and restoring a visitor's creations via session tokens.
  """

  import Ecto.Query, warn: false
  require Logger

  alias StickerShop.Catalog
  alias StickerShop.Catalog.{ImageOptimizer, Sticker}
  alias StickerShop.CustomStickers.{CustomSticker, Renderer, SvgBuilder}
  alias StickerShop.Orders.{Order, OrderItem}
  alias StickerShop.Repo

  @custom_unit_price_cents 20
  @max_upload_bytes 8_000_000
  @rendered_size_px 2000
  @retention_days 7

  def custom_unit_price_cents, do: @custom_unit_price_cents
  def retention_days, do: @retention_days

  @doc """
  Builds a safe `.png` download filename from a sticker name.
  """
  def download_filename(name) when is_binary(name) do
    slug =
      name
      |> String.normalize(:nfd)
      |> String.replace(~r/[\x{0300}-\x{036f}]/u, "")
      |> String.downcase()
      |> String.replace(~r/[^a-z0-9]+/, "-")
      |> String.trim("-")
      |> String.slice(0, 60)
      |> String.trim_trailing("-")

    if slug == "", do: "sticker-perso.png", else: "#{slug}.png"
  end

  def download_filename(_), do: "sticker-perso.png"

  @doc """
  Decodes and validates a `data:image/(png|jpeg|jpg|webp);base64,...` data URI.
  Returns `{:ok, mime, ext, binary}` or `{:error, reason}`.
  """
  def decode_image_data_url(data_url) when is_binary(data_url) do
    case Regex.run(
           ~r/\Adata:(image\/(?:png|jpeg|jpg|webp));base64,([A-Za-z0-9+\/\r\n=]+)\z/i,
           data_url
         ) do
      [_full, raw_mime, b64] ->
        clean_b64 = String.replace(b64, ~r/\s+/, "")

        case Base.decode64(clean_b64) do
          {:ok, binary} when byte_size(binary) > 0 and byte_size(binary) <= @max_upload_bytes ->
            normalize_decoded_image(String.downcase(raw_mime), binary)

          {:ok, binary} when byte_size(binary) > @max_upload_bytes ->
            {:error, "L'image dépasse la taille maximale autorisée (8 Mo)."}

          _ ->
            {:error, "Impossible de décoder l'image téléversée."}
        end

      _ ->
        {:error, "Format d'image invalide (PNG, JPG ou WebP requis)."}
    end
  end

  def decode_image_data_url(_), do: {:error, "Ajoute d'abord une image à ton sticker."}

  defp normalize_decoded_image("image/png", <<137, 80, 78, 71, 13, 10, 26, 10, _::binary>> = bin),
    do: {:ok, "image/png", ".png", bin}

  defp normalize_decoded_image(mime, <<255, 216, 255, _::binary>> = bin)
       when mime in ["image/jpeg", "image/jpg"],
       do: {:ok, "image/jpeg", ".jpg", bin}

  defp normalize_decoded_image(
         "image/webp",
         <<"RIFF", _size::binary-size(4), "WEBP", _::binary>> = bin
       ),
       do: {:ok, "image/webp", ".webp", bin}

  defp normalize_decoded_image(_, _),
    do: {:error, "Le contenu du fichier ne correspond pas à une image valide."}

  @doc """
  Creates a custom sticker from client editor params (`image_data_url`, `top_text`,
  `bottom_text`, `text_style`, `inner_bg_color`, `font_size`, `zoom`, `offset_x`,
  `offset_y`, `bg_removed`).
  """
  def create_custom_sticker(params) when is_map(params) do
    image_data_url = Map.get(params, :image_data_url) || Map.get(params, "image_data_url")

    with {:ok, mime, ext, source_binary} <- decode_image_data_url(image_data_url),
         {:ok, svg_mime, svg_binary_src} <- ensure_svg_compatible_image(mime, source_binary) do
      dirs = ImageOptimizer.storage_dirs()
      primary_dir = hd(dirs)
      timestamp = System.system_time(:millisecond)
      rand = Base.url_encode64(:crypto.strong_rand_bytes(6), padding: false)

      src_filename = "custom_src_#{timestamp}_#{rand}#{ext}"
      png_filename = "custom_#{timestamp}_#{rand}.png"
      thumb_filename = ImageOptimizer.thumbnail_filename(png_filename)

      primary_src_path = Path.join(primary_dir, src_filename)
      primary_png_path = Path.join(primary_dir, png_filename)
      primary_thumb_path = Path.join(primary_dir, thumb_filename)

      source_web_path = "/uploads/stickers/#{src_filename}"
      rendered_web_path = "/uploads/stickers/#{png_filename}"

      canonical_uri = "data:#{svg_mime};base64,#{Base.encode64(svg_binary_src)}"
      dims = SvgBuilder.extract_dimensions(svg_binary_src)

      svg_binary =
        SvgBuilder.build(params, canonical_uri,
          size_px: @rendered_size_px,
          image_dimensions: dims
        )

      try do
        File.mkdir_p!(primary_dir)
        File.write!(primary_src_path, source_binary)

        with {:ok, ^primary_png_path} <-
               Renderer.render_png(svg_binary, primary_png_path, @rendered_size_px) do
          _ = ImageOptimizer.generate_thumbnail(primary_png_path, primary_thumb_path)

          for extra_dir <- tl(dirs) do
            File.mkdir_p!(extra_dir)
            _ = File.cp(primary_src_path, Path.join(extra_dir, src_filename))
            _ = File.cp(primary_png_path, Path.join(extra_dir, png_filename))

            if ImageOptimizer.valid_file?(primary_thumb_path) do
              _ = File.cp(primary_thumb_path, Path.join(extra_dir, thumb_filename))
            end
          end

          persist_custom_sticker(params, source_web_path, rendered_web_path)
        else
          {:error, _reason} ->
            cleanup_files(source_web_path, rendered_web_path)
            {:error, "Erreur lors du rendu haute définition du sticker."}
        end
      rescue
        exception ->
          Logger.error("[CustomStickers] Render exception: #{inspect(exception)}")
          cleanup_files(source_web_path, rendered_web_path)
          {:error, "Impossible de générer le sticker personnalisé."}
      end
    end
  end

  def create_custom_sticker(_), do: {:error, "Paramètres invalides."}

  defp ensure_svg_compatible_image("image/webp", bin) do
    with {:ok, img} <- Image.from_binary(bin),
         {:ok, png} <- Image.write(img, :memory, suffix: ".png", compression: 6) do
      {:ok, "image/png", png}
    else
      {:error, reason} ->
        Logger.warning("[CustomStickers] WebP->PNG conversion failed: #{inspect(reason)}")
        {:error, "Impossible de convertir l'image WebP pour le rendu HD."}
    end
  end

  defp ensure_svg_compatible_image(mime, bin), do: {:ok, mime, bin}

  @doc """
  Lists active (non-expired) custom stickers belonging to the given visitor
  `public_token` list, ordered newest-first with their associated `Sticker` preloaded.
  """
  def list_by_tokens(tokens) when is_list(tokens) do
    valid_tokens =
      tokens
      |> Enum.filter(&(is_binary(&1) and byte_size(&1) >= 8 and byte_size(&1) <= 128))
      |> Enum.uniq()
      |> Enum.take(20)

    if valid_tokens == [] do
      []
    else
      now = DateTime.utc_now()

      Repo.all(
        from c in CustomSticker,
          where: c.public_token in ^valid_tokens,
          preload: [:sticker],
          order_by: [desc: c.inserted_at, desc: c.id]
      )
      |> Enum.reject(&expired?(&1, now))
    end
  end

  def list_by_tokens(_), do: []

  @doc """
  Returns `{:ok, custom_sticker}`, `:expired`, or `:not_found` for a `public_token`.
  """
  def get_token_status(token, now \\ DateTime.utc_now())

  def get_token_status(token, now)
      when is_binary(token) and byte_size(token) >= 8 and byte_size(token) <= 128 do
    case Repo.one(
           from c in CustomSticker,
             where: c.public_token == ^token,
             preload: [:sticker]
         ) do
      nil -> :not_found
      cs -> if expired?(cs, now), do: :expired, else: {:ok, cs}
    end
  end

  def get_token_status(_, _), do: :not_found

  @doc """
  Fetches a non-expired custom sticker by its shareable `public_token` with `:sticker` preloaded.
  Returns `nil` when missing, invalid, or expired.
  """
  def get_by_token(token) do
    case get_token_status(token) do
      {:ok, cs} -> cs
      _ -> nil
    end
  end

  @doc """
  Returns `true` if a private custom sticker has exceeded the 7-day retention window
  (published or pending-approval stickers never expire automatically).
  """
  def expired?(%CustomSticker{} = cs, now \\ DateTime.utc_now()) do
    cond do
      cs.publish_status in ["approved", "pending"] ->
        false

      match?(%{custom: false}, cs.sticker) ->
        false

      true ->
        cutoff = DateTime.add(now, -@retention_days, :day)
        DateTime.compare(cs.inserted_at, cutoff) == :lt
    end
  end

  @doc """
  Returns the number of remaining whole days (0..7) before expiration.
  """
  def days_remaining(%CustomSticker{inserted_at: inserted_at}, now \\ DateTime.utc_now())
      when not is_nil(inserted_at) do
    expires_at = DateTime.add(inserted_at, @retention_days, :day)
    diff_sec = DateTime.diff(expires_at, now, :second)

    if diff_sec <= 0 do
      0
    else
      min(@retention_days, div(diff_sec + 86_399, 86_400))
    end
  end

  @doc """
  Purges expired (> 7 days) custom stickers that are neither published nor pending admin
  review nor attached to an unprinted order. Unordered stickers are fully removed;
  already-printed ordered ones lose their temporary files and share token while keeping
  accounting order history intact.
  """
  def purge_expired(now \\ DateTime.utc_now()) do
    cutoff = DateTime.add(now, -@retention_days, :day)

    candidates =
      Repo.all(
        from c in CustomSticker,
          join: s in assoc(c, :sticker),
          where:
            c.inserted_at < ^cutoff and
              c.publish_status not in ["approved", "pending"] and
              s.custom == true,
          preload: [sticker: s]
      )

    counts =
      Enum.reduce(candidates, %{deleted_stickers: 0, expired_ordered: 0}, fn cs, acc ->
        cond do
          has_unprinted_orders?(cs.sticker_id) ->
            acc

          has_any_orders?(cs.sticker_id) ->
            case Catalog.delete_sticker(cs.sticker) do
              {:ok, _deleted} ->
                cleanup_files(cs.source_image_path, cs.rendered_image_path)
                %{acc | expired_ordered: acc.expired_ordered + 1}

              {:error, _reason} ->
                acc
            end

          true ->
            cleanup_files(cs.source_image_path, cs.rendered_image_path)
            _ = Repo.delete(cs.sticker)
            %{acc | deleted_stickers: acc.deleted_stickers + 1}
        end
      end)

    {:ok, counts}
  end

  defp has_unprinted_orders?(sticker_id) do
    Repo.exists?(
      from oi in OrderItem,
        join: o in Order,
        on: oi.order_id == o.id,
        where: oi.sticker_id == ^sticker_id and o.status in [:pending, :confirmed]
    )
  end

  defp has_any_orders?(sticker_id) do
    Repo.exists?(from oi in OrderItem, where: oi.sticker_id == ^sticker_id)
  end

  @doc """
  Fetches a custom sticker by its linked `sticker_id` with `:sticker` preloaded.
  """
  def get_by_sticker_id(sticker_id) when is_integer(sticker_id) do
    Repo.one(
      from c in CustomSticker,
        where: c.sticker_id == ^sticker_id,
        preload: [:sticker]
    )
  end

  def get_by_sticker_id(_), do: nil

  @doc """
  Marks a custom sticker as proposed for publication into a shop category.
  """
  def request_publication(token, category_slug) do
    with %CustomSticker{} = cs <- get_by_token(token) do
      target_slug = resolve_valid_category_slug(category_slug)

      cs
      |> CustomSticker.publish_changeset(%{
        publish_status: "pending",
        requested_category: target_slug,
        publish_requested_at: DateTime.utc_now(:second)
      })
      |> Repo.update()
    else
      nil -> {:error, :not_found}
    end
  end

  @doc """
  Lists custom stickers waiting for admin approval to enter a public/shop category.
  """
  def list_pending_publications do
    Repo.all(
      from c in CustomSticker,
        where: c.publish_status == "pending",
        preload: [:sticker],
        order_by: [asc: c.publish_requested_at, asc: c.id]
    )
  end

  @doc """
  Approves a custom sticker publication request, promoting its linked `Sticker` into
  the regular catalog under the chosen category.
  """
  def approve_publication(custom_id, attrs \\ %{})

  def approve_publication(custom_id, attrs) when is_integer(custom_id) and is_map(attrs) do
    Repo.transaction(fn ->
      cs = Repo.get(CustomSticker, custom_id) |> Repo.preload(:sticker)

      if is_nil(cs) or is_nil(cs.sticker) do
        Repo.rollback(:not_found)
      end

      raw_category =
        Map.get(attrs, :category) || Map.get(attrs, "category") || cs.requested_category

      category_slug = resolve_valid_category_slug(raw_category)

      raw_name = Map.get(attrs, :name) || Map.get(attrs, "name") || cs.sticker.name

      final_name =
        case String.trim(to_string(raw_name)) do
          "" -> cs.sticker.name
          trimmed -> String.slice(trimmed, 0, 120)
        end

      with {:ok, updated_sticker} <-
             cs.sticker
             |> Sticker.changeset(%{
               name: final_name,
               category: category_slug,
               custom: false,
               active: true
             })
             |> Repo.update(),
           {:ok, updated_cs} <-
             cs
             |> CustomSticker.publish_changeset(%{
               publish_status: "approved",
               requested_category: category_slug
             })
             |> Repo.update() do
        %{updated_cs | sticker: updated_sticker}
      else
        {:error, reason} -> Repo.rollback(reason)
      end
    end)
    |> case do
      {:ok, _updated_cs} = ok ->
        Catalog.broadcast_catalog_updated()
        ok

      error ->
        error
    end
  end

  def approve_publication(_, _), do: {:error, :invalid_id}

  @doc """
  Rejects a custom sticker publication request while keeping the sticker usable privately.
  """
  def reject_publication(custom_id) when is_integer(custom_id) do
    case Repo.get(CustomSticker, custom_id) |> Repo.preload(:sticker) do
      nil ->
        {:error, :not_found}

      cs ->
        cs
        |> CustomSticker.publish_changeset(%{publish_status: "rejected"})
        |> Repo.update()
    end
  end

  def reject_publication(_), do: {:error, :invalid_id}

  defp resolve_valid_category_slug(slug) do
    normalized = slug |> to_string() |> String.trim()
    valid_slugs = Catalog.list_categories() |> Enum.map(& &1.slug)
    if normalized in valid_slugs, do: normalized, else: "general"
  end

  defp persist_custom_sticker(params, source_web_path, rendered_web_path) do
    top_text = fetch_str(params, :top_text)
    bottom_text = fetch_str(params, :bottom_text)
    token = Base.url_encode64(:crypto.strong_rand_bytes(18), padding: false)

    sticker_attrs = %{
      name: build_display_name(top_text, bottom_text),
      unit_price_cents: @custom_unit_price_cents,
      image_path: rendered_web_path,
      width_mm: 60,
      height_mm: 60,
      single_size_only: false,
      category: "general",
      active: false,
      custom: true
    }

    custom_attrs = %{
      public_token: token,
      top_text: top_text,
      bottom_text: bottom_text,
      text_style: fetch_param(params, :text_style) || "white",
      text_outline_color: fetch_param(params, :text_outline_color) || "#ef4444",
      text_outline_width: fetch_param(params, :text_outline_width) || 8,
      inner_bg_color: fetch_param(params, :inner_bg_color) || "#ffffff",
      font_size: fetch_param(params, :font_size) || 76,
      letter_spacing: fetch_param(params, :letter_spacing) || 330,
      text_boldness: fetch_param(params, :text_boldness) || 1,
      zoom: fetch_param(params, :zoom) || 1.0,
      offset_x: fetch_param(params, :offset_x) || 0.0,
      offset_y: fetch_param(params, :offset_y) || 0.0,
      fit_mode:
        fetch_param(params, :fit_mode) ||
          if(fetch_param(params, :bg_removed) in [true, "true", 1, "1"],
            do: "contain",
            else: "cover"
          ),
      bg_removed: fetch_param(params, :bg_removed) || false,
      bw_filter: fetch_param(params, :bw_filter) || false,
      drop_shadow_enabled: fetch_param(params, :drop_shadow_enabled) || false,
      drop_shadow_color: fetch_param(params, :drop_shadow_color) || "#ff0000",
      drop_shadow_x: fetch_param(params, :drop_shadow_x) || 18,
      drop_shadow_y: fetch_param(params, :drop_shadow_y) || -12,
      source_image_path: source_web_path,
      rendered_image_path: rendered_web_path
    }

    Repo.transaction(fn ->
      with {:ok, sticker} <- %Sticker{} |> Sticker.changeset(sticker_attrs) |> Repo.insert(),
           {:ok, custom} <-
             %CustomSticker{}
             |> CustomSticker.changeset(Map.put(custom_attrs, :sticker_id, sticker.id))
             |> Repo.insert() do
        %{custom_sticker: %{custom | sticker: sticker}, sticker: sticker}
      else
        {:error, changeset} ->
          Repo.rollback(changeset)
      end
    end)
    |> case do
      {:ok, res} ->
        {:ok, res}

      {:error, _changeset} ->
        cleanup_files(source_web_path, rendered_web_path)
        {:error, "Les paramètres du sticker personnalisé ne sont pas valides."}
    end
  end

  defp cleanup_files(source_web_path, rendered_web_path) do
    ImageOptimizer.remove_uploaded_sticker(source_web_path)
    ImageOptimizer.remove_uploaded_sticker(rendered_web_path)
  end

  defp build_display_name(top_text, bottom_text) do
    snippet =
      [String.trim(top_text), String.trim(bottom_text)]
      |> Enum.reject(&(&1 == ""))
      |> Enum.join(" · ")
      |> String.slice(0, 60)

    if snippet == "", do: "Sticker rond perso", else: "Perso · #{snippet}"
  end

  defp fetch_str(params, key) do
    case fetch_param(params, key) do
      val when is_binary(val) -> val
      _ -> ""
    end
  end

  defp fetch_param(params, key) do
    case Map.get(params, key) do
      nil -> Map.get(params, Atom.to_string(key))
      val -> val
    end
  end
end
