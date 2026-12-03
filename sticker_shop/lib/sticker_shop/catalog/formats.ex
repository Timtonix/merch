defmodule StickerShop.Catalog.Formats do
  @moduledoc """
  Définition des formats de stickers disponibles, déclinaison proportionnelle
  pour les formats personnalisés / non carrés et calcul des prix unitaires.
  """

  @formats [
    %{
      id: "small_4x4",
      label: "Petit",
      short_label: "Petit",
      dimensions_label: "4×4 cm",
      width_mm: 40,
      height_mm: 40,
      fixed_price_cents: nil
    },
    %{
      id: "standard_6x6",
      label: "Standard",
      short_label: "Standard",
      dimensions_label: "6×6 cm",
      width_mm: 60,
      height_mm: 60,
      fixed_price_cents: nil
    },
    %{
      id: "medium_10x10",
      label: "Moyen",
      short_label: "Moyen",
      dimensions_label: "10×10 cm",
      width_mm: 100,
      height_mm: 100,
      fixed_price_cents: nil
    },
    %{
      id: "large_14x14",
      label: "Grand",
      short_label: "Grand",
      dimensions_label: "14×14 cm",
      width_mm: 140,
      height_mm: 140,
      fixed_price_cents: nil
    },
    %{
      id: "poster_a4",
      label: "Pleine Page A4",
      short_label: "Poster A4",
      dimensions_label: "19×27 cm",
      width_mm: 190,
      height_mm: 270,
      fixed_price_cents: 250
    }
  ]

  @default_format_id "standard_6x6"

  def all, do: @formats

  def default_id, do: @default_format_id

  def get(format_id) when is_binary(format_id) do
    Enum.find(@formats, &(&1.id == format_id)) || get(@default_format_id)
  end

  def get(_), do: get(@default_format_id)

  @doc """
  Formate des dimensions en millimètres vers un libellé en centimètres propre,
  ex: `(60, 60)` -> `"6×6 cm"`, `(120, 27)` -> `"12×2,7 cm"`.
  """
  def format_dimensions_label(width_mm, height_mm)
      when is_number(width_mm) and is_number(height_mm) do
    "#{format_cm(width_mm)}×#{format_cm(height_mm)} cm"
  end

  def format_dimensions_label(_, _), do: "6×6 cm"

  @doc """
  Retourne la liste des formats disponibles pour un sticker donné, en tenant compte de
  ses dimensions de base (`width_mm`, `height_mm`) et de l'option `single_size_only`.
  """
  def for_sticker(sticker) when is_map(sticker) do
    bw = Map.get(sticker, :width_mm) || 60
    bh = Map.get(sticker, :height_mm) || 60
    single_size? = Map.get(sticker, :single_size_only) || false

    cond do
      single_size? ->
        [
          %{
            id: @default_format_id,
            label: "Taille unique",
            short_label: "Taille unique",
            dimensions_label: format_dimensions_label(bw, bh),
            width_mm: bw,
            height_mm: bh,
            fixed_price_cents: nil
          }
        ]

      bw == 60 and bh == 60 ->
        @formats

      true ->
        sw = round(bw * 40.0 / 60.0)
        sh = round(bh * 40.0 / 60.0)
        {mw, mh} = scale_to_fit_a4(bw, bh, 100.0 / 60.0, 200.0, 270.0)
        {lw, lh} = scale_to_fit_a4(bw, bh, 140.0 / 60.0, 200.0, 270.0)
        {pw, ph} = poster_dimensions_for(bw, bh)

        candidates = [
          %{
            id: "standard_6x6",
            label: "Standard",
            short_label: "Standard",
            dimensions_label: format_dimensions_label(bw, bh),
            width_mm: bw,
            height_mm: bh,
            fixed_price_cents: nil
          },
          %{
            id: "medium_10x10",
            label: "Moyen",
            short_label: "Moyen",
            dimensions_label: format_dimensions_label(mw, mh),
            width_mm: mw,
            height_mm: mh,
            fixed_price_cents: nil
          },
          %{
            id: "large_14x14",
            label: "Grand",
            short_label: "Grand",
            dimensions_label: format_dimensions_label(lw, lh),
            width_mm: lw,
            height_mm: lh,
            fixed_price_cents: nil
          },
          %{
            id: "poster_a4",
            label: "Pleine Page A4",
            short_label: "Poster A4",
            dimensions_label: format_dimensions_label(pw, ph),
            width_mm: pw,
            height_mm: ph,
            fixed_price_cents: 250
          }
        ]

        deduped = deduplicate_formats(candidates)

        if sw >= 15 and sh >= 15 and max(bw, bh) - max(sw, sh) >= 8 do
          small_entry = %{
            id: "small_4x4",
            label: "Petit",
            short_label: "Petit",
            dimensions_label: format_dimensions_label(sw, sh),
            width_mm: sw,
            height_mm: sh,
            fixed_price_cents: nil
          }

          [small_entry | deduped]
        else
          deduped
        end
    end
  end

  def for_sticker(_), do: @formats

  @doc """
  Retourne le plus petit prix unitaire en centimes parmi les formats disponibles
  pour un sticker (utilisé sur les vignettes « dès ... € »).
  """
  def min_price_for_sticker(sticker) when is_map(sticker) do
    base = Map.get(sticker, :unit_price_cents) || 0

    sticker
    |> for_sticker()
    |> Enum.map(&price_for(base, &1.id))
    |> Enum.min(fn -> base end)
  end

  @doc """
  Retourne la définition du format `format_id` adaptée au sticker (ou repli vers son
  format par défaut / unique s'il n'est plus proposé).
  """
  def get_for_sticker(sticker, format_id) do
    formats = for_sticker(sticker)

    case Enum.find(formats, &(&1.id == format_id)) do
      nil -> hd(formats)
      found -> found
    end
  end

  @doc """
  Retourne `{width_mm, height_mm}` calculées pour un sticker et un `format_id`.
  """
  def dimensions_for(sticker, format_id) do
    fmt = get_for_sticker(sticker, format_id)
    {fmt.width_mm, fmt.height_mm}
  end

  @doc """
  Calcule le prix unitaire en centimes selon le prix de base du sticker et le format choisi.
  - Petit (4×4 cm) : -25% du prix de base (ex: 15c pour 20c, 23c pour 30c)
  - Standard (6×6 cm) : prix de base (ex: 20c ou 30c)
  - Moyen (10×10 cm) : 50c (classique) / 70c (shiny) ou 2.5×
  - Grand (14×14 cm) : 100c / 1€ (classique) / 130c (shiny) ou 5.0×
  - Pleine page A4 : 2,50 € (250 centimes)
  """
  def price_for(base_price_cents, format_id) when is_integer(base_price_cents) do
    case format_id do
      "small_4x4" ->
        max(1, round(base_price_cents * 0.75))

      "poster_a4" ->
        250

      "large_14x14" ->
        cond do
          base_price_cents <= 20 -> 100
          base_price_cents <= 30 -> 130
          true -> round(base_price_cents * 5.0)
        end

      "medium_10x10" ->
        cond do
          base_price_cents <= 20 -> 50
          base_price_cents <= 30 -> 70
          true -> round(base_price_cents * 2.5)
        end

      _ ->
        base_price_cents
    end
  end

  defp scale_to_fit_a4(bw, bh, scale, max_short_mm, max_long_mm) do
    sw = bw * scale
    sh = bh * scale
    clamp_factor = min(1.0, min(max_long_mm / max(sw, sh), max_short_mm / min(sw, sh)))
    {max(10, round(sw * clamp_factor)), max(10, round(sh * clamp_factor))}
  end

  defp poster_dimensions_for(bw, bh) do
    factor = min(270.0 / max(bw, bh), 190.0 / min(bw, bh))
    {max(10, round(bw * factor)), max(10, round(bh * factor))}
  end

  defp deduplicate_formats([first | rest]) do
    first_max = max(first.width_mm, first.height_mm)

    {kept_rev, _last_max} =
      Enum.reduce(rest, {[first], first_max}, fn fmt, {acc, prev_max} ->
        cur_max = max(fmt.width_mm, fmt.height_mm)

        if cur_max >= prev_max + 8 do
          {[fmt | acc], cur_max}
        else
          {acc, prev_max}
        end
      end)

    Enum.reverse(kept_rev)
  end

  defp format_cm(mm) do
    rounded_mm = round(mm)

    if rem(rounded_mm, 10) == 0 do
      Integer.to_string(div(rounded_mm, 10))
    else
      "#{div(rounded_mm, 10)},#{rem(rounded_mm, 10)}"
    end
  end
end
