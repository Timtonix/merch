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
  @min_custom_price_cents 15
  @min_custom_mm 20
  @max_a4_short_mm 190
  @max_a4_long_mm 270
  @default_custom_mm 80

  def all, do: @formats

  def default_id, do: @default_format_id

  def default_custom_mm, do: @default_custom_mm

  def custom_format_id(max_mm) when is_number(max_mm) do
    "custom_#{round(max_mm)}mm"
  end

  def custom_format_id?(format_id) when is_binary(format_id) do
    match?({:ok, _}, parse_custom_format_id(format_id))
  end

  def custom_format_id?(_), do: false

  def parse_custom_format_id(format_id) when is_binary(format_id) do
    case Regex.run(~r/\Acustom_(\d+)mm\z/, String.trim(format_id)) do
      [_, raw_mm] ->
        mm = String.to_integer(raw_mm)
        if mm >= @min_custom_mm and mm <= @max_a4_long_mm, do: {:ok, mm}, else: :error

      _ ->
        :error
    end
  end

  def parse_custom_format_id(_), do: :error

  def get(format_id) when is_binary(format_id) do
    case parse_custom_format_id(format_id) do
      {:ok, mm} ->
        %{
          id: format_id,
          label: "Sur-mesure",
          short_label: "Sur-mesure",
          dimensions_label: format_dimensions_label(mm, mm),
          width_mm: mm,
          height_mm: mm,
          fixed_price_cents: nil,
          custom_size: true
        }

      :error ->
        Enum.find(@formats, &(&1.id == format_id)) || get(@default_format_id)
    end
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
    product_type = Map.get(sticker, :product_type) || "sticker"
    bw = Map.get(sticker, :width_mm) || 60
    bh = Map.get(sticker, :height_mm) || 60
    single_size? = Map.get(sticker, :single_size_only) || false

    cond do
      product_type != "sticker" ->
        label = if product_type == "art", do: "Pièce", else: "Article"

        dims =
          case Map.get(sticker, :dimensions_label) do
            d when is_binary(d) and d != "" -> d
            _ -> "Édition atelier"
          end

        [
          %{
            id: @default_format_id,
            label: label,
            short_label: label,
            dimensions_label: dims,
            width_mm: bw,
            height_mm: bh,
            fixed_price_cents: nil
          }
        ]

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
  Retourne les bornes min/max (en mm sur le grand côté) autorisées sur A4 pour
  une taille sur-mesure proportionnelle à ce sticker.
  """
  def custom_bounds_for_sticker(sticker) when is_map(sticker) do
    bw = max(10, Map.get(sticker, :width_mm) || 60)
    bh = max(10, Map.get(sticker, :height_mm) || 60)
    long_side = max(bw, bh)
    short_side = min(bw, bh)

    max_scale = min(@max_a4_long_mm / long_side, @max_a4_short_mm / short_side)
    max_mm = trunc(long_side * max_scale) |> max(@min_custom_mm) |> min(@max_a4_long_mm)
    default_mm = @default_custom_mm |> min(max_mm) |> max(@min_custom_mm)

    %{min_mm: @min_custom_mm, max_mm: max_mm, default_mm: default_mm}
  end

  def custom_bounds_for_sticker(_),
    do: %{min_mm: @min_custom_mm, max_mm: @max_a4_short_mm, default_mm: @default_custom_mm}

  @doc """
  Construit la définition complète d'un format sur-mesure à partir du grand côté
  souhaité (`target_max_mm`), borné automatiquement à l'A4 (`190×270 mm`).
  """
  def custom_format_for_sticker(sticker, target_max_mm) when is_map(sticker) do
    bw = max(10, Map.get(sticker, :width_mm) || 60)
    bh = max(10, Map.get(sticker, :height_mm) || 60)
    bounds = custom_bounds_for_sticker(sticker)
    clamped_max = target_max_mm |> round() |> max(bounds.min_mm) |> min(bounds.max_mm)

    {w_mm, h_mm} =
      if bw >= bh do
        {clamped_max, max(10, round(clamped_max * (bh / bw)))}
      else
        {max(10, round(clamped_max * (bw / bh))), clamped_max}
      end

    %{
      id: custom_format_id(clamped_max),
      label: "Sur-mesure",
      short_label: "Sur-mesure",
      dimensions_label: format_dimensions_label(w_mm, h_mm),
      width_mm: w_mm,
      height_mm: h_mm,
      fixed_price_cents: nil,
      custom_size: true
    }
  end

  @doc """
  Retourne la définition du format `format_id` adaptée au sticker (ou repli vers son
  format par défaut / unique s'il n'est plus proposé).
  """
  def get_for_sticker(sticker, format_id) when is_map(sticker) do
    product_type = Map.get(sticker, :product_type) || "sticker"
    single_size? = (Map.get(sticker, :single_size_only) || false) or product_type != "sticker"

    case {single_size?, parse_custom_format_id(format_id)} do
      {false, {:ok, mm}} ->
        custom_format_for_sticker(sticker, mm)

      _ ->
        formats = for_sticker(sticker)

        case Enum.find(formats, &(&1.id == format_id)) do
          nil -> hd(formats)
          found -> found
        end
    end
  end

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
  Calcule le prix unitaire en centimes pour un sticker et un `format_id` donnés,
  en gérant à la fois les 5 formats fixes et le sur-mesure (`custom_<mm>mm`)
  proportionnel à la surface avec plancher strict à `15c`.
  """
  def price_for_sticker(sticker, format_id) when is_map(sticker) do
    base = Map.get(sticker, :unit_price_cents) || 20
    product_type = Map.get(sticker, :product_type) || "sticker"
    single_size? = (Map.get(sticker, :single_size_only) || false) or product_type != "sticker"

    if not single_size? and custom_format_id?(format_id) do
      fmt = get_for_sticker(sticker, format_id)
      custom_price_cents(base, fmt.width_mm, fmt.height_mm)
    else
      price_for(base, format_id)
    end
  end

  @doc """
  Calcule le tarif proportionnel à la surface (`0,50 c/cm²` × `base_price / 20`,
  arrondi à 5c, plancher `15c` jusqu'à 4 cm puis `20c` minimum au-delà de 4 cm).
  """
  def custom_price_cents(base_price_cents, width_mm, height_mm)
      when is_integer(base_price_cents) and is_number(width_mm) and is_number(height_mm) do
    area_cm2 = width_mm * height_mm / 100.0
    raw = area_cm2 * 0.50 * (base_price_cents / 20.0)
    rounded = round(raw / 5.0) * 5
    capped = if base_price_cents <= 20, do: min(rounded, 250), else: rounded

    floor_cents =
      if max(width_mm, height_mm) <= 40 do
        max(@min_custom_price_cents, round(base_price_cents * 0.75))
      else
        max(20, base_price_cents)
      end

    max(floor_cents, capped)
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
