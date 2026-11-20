defmodule StickerShop.Printing.SheetPacker do
  @moduledoc """
  Algorithme d'imposition 2D compact (MaxRects) pour regrouper les stickers de plusieurs
  commandes sur des planches A4 standards (210 × 297 mm) avec marges minimales (4 mm / 5,5 mm)
  et espacement inter-stickers réduit (2 mm).

  Mélange intelligemment tous les formats sur les mêmes pages A4 pour éliminer le gaspillage :
  - Standard 6×6 cm (jusqu'à 12 par feuille A4)
  - Moyen 10×10 cm (4 moyens + 3 standards 6×6 cm sur 1 feuille, ou 2 moyens + 9 standards !)
  - Grand 14×14 cm (1 grand + 8 standards 6×6 cm, ou 1 grand + 2 moyens + 2 standards sur 1 feuille !)
  - Pleine page A4 19×27 cm (1 poster par feuille A4 dédiée)
  """

  alias StickerShop.Catalog.Formats

  @page_width_mm 210.0
  @page_height_mm 297.0
  @margin_x_mm 4.0
  @margin_y_mm 5.5
  @default_spacing_mm 2.0
  @epsilon 1.0e-6

  @doc """
  Prend une liste de commandes (avec `order_items` et leurs `stickers` préchargés)
  et retourne la structure des pages d'imposition A4 prêtes pour l'impression et le PDF.
  """
  def pack_orders(orders, opts \\ []) when is_list(orders) do
    flattened_items =
      orders
      |> Enum.flat_map(fn order ->
        Enum.flat_map(order.order_items, fn item ->
          format_id = item.format || Formats.default_id()
          format = Formats.get(format_id)

          width_mm = item.width_mm || format.width_mm || 60
          height_mm = item.height_mm || format.height_mm || 60

          for _ <- 1..item.quantity do
            %{
              order_id: order.id,
              customer_name: order.customer_name,
              sticker: item.sticker,
              format: format_id,
              width_mm: width_mm * 1.0,
              height_mm: height_mm * 1.0
            }
          end
        end)
      end)

    pack_items(flattened_items, opts)
  end

  @doc """
  Prend une liste d'éléments individuels démultipliés et les répartit en pages A4 compactes.
  """
  def pack_items(items, opts \\ []) when is_list(items) do
    margin_x_mm = Keyword.get(opts, :margin_x_mm, @margin_x_mm) * 1.0
    margin_y_mm = Keyword.get(opts, :margin_y_mm, @margin_y_mm) * 1.0
    spacing_mm = Keyword.get(opts, :spacing_mm, @default_spacing_mm) * 1.0

    if items == [] do
      %{
        page_width_mm: @page_width_mm,
        page_height_mm: @page_height_mm,
        margin_x_mm: margin_x_mm,
        margin_y_mm: margin_y_mm,
        spacing_mm: spacing_mm,
        total_items: 0,
        total_pages: 0,
        pages: []
      }
    else
      normalized_items =
        Enum.map(items, fn item ->
          format_id = Map.get(item, :format) || Formats.default_id()
          format = Formats.get(format_id)
          w = (Map.get(item, :width_mm) || format.width_mm || 60) * 1.0
          h = (Map.get(item, :height_mm) || format.height_mm || 60) * 1.0

          item
          |> Map.put(:format, format_id)
          |> Map.put(:width_mm, w)
          |> Map.put(:height_mm, h)
        end)

      {posters, packable} =
        Enum.split_with(normalized_items, &(&1.format == "poster_a4"))

      poster_pages = build_poster_pages(posters)
      packed_pages = pack_2d_pages(packable, margin_x_mm, margin_y_mm, spacing_mm)

      all_pages = poster_pages ++ packed_pages
      total_pages = length(all_pages)

      final_pages =
        all_pages
        |> Enum.with_index(1)
        |> Enum.map(fn {page, page_num} ->
          %{page | page_number: page_num, total_pages: total_pages}
        end)

      %{
        page_width_mm: @page_width_mm,
        page_height_mm: @page_height_mm,
        margin_x_mm: margin_x_mm,
        margin_y_mm: margin_y_mm,
        spacing_mm: spacing_mm,
        total_items: length(items),
        total_pages: total_pages,
        pages: final_pages
      }
    end
  end

  # Pages dédiées pour posters A4 (1 par page centrée)
  defp build_poster_pages(posters) do
    Enum.map(posters, fn item ->
      w = min(item.width_mm, @page_width_mm - 2.0 * @margin_x_mm)
      h = min(item.height_mm, @page_height_mm - 2.0 * @margin_y_mm)
      x = Float.round((@page_width_mm - w) / 2.0, 2)
      y = Float.round((@page_height_mm - h) / 2.0, 2)

      positioned_item =
        Map.merge(item, %{
          index: 1,
          x_mm: x,
          y_mm: y,
          width_mm: w,
          height_mm: h
        })

      %{
        page_number: 0,
        total_pages: 0,
        items: [positioned_item],
        items_count: 1,
        layout_type: :poster_a4
      }
    end)
  end

  # Bin-Packing 2D MaxRects (First-Fit Decreasing par aire décroissante)
  defp pack_2d_pages([], _margin_x, _margin_y, _spacing), do: []

  defp pack_2d_pages(items, margin_x, margin_y, spacing) do
    usable_w = @page_width_mm - 2.0 * margin_x
    usable_h = @page_height_mm - 2.0 * margin_y

    # Canvas virtuel étendu d'un `spacing` sur la droite et le bas afin que chaque item
    # occupe (w + spacing) × (h + spacing) tout en pouvant toucher le bord utile exact.
    initial_free_rect = %{
      x: margin_x,
      y: margin_y,
      w: usable_w + spacing,
      h: usable_h + spacing
    }

    # Tri décroissant par surface (les grands 14×14, puis 10×10, puis 6×6)
    sorted_items =
      Enum.sort_by(items, fn item ->
        {-item.width_mm * item.height_mm, -max(item.width_mm, item.height_mm)}
      end)

    bins =
      Enum.reduce(sorted_items, [], fn item, acc_bins ->
        # Clamp de sécurité si un item personnalisé dépasse la zone imprimable
        clamped_w = min(item.width_mm, usable_w)
        clamped_h = min(item.height_mm, usable_h)
        item = %{item | width_mm: clamped_w, height_mm: clamped_h}
        foot_w = clamped_w + spacing
        foot_h = clamped_h + spacing

        case insert_into_existing_bins(acc_bins, item, foot_w, foot_h) do
          {:ok, updated_bins} ->
            updated_bins

          :no_fit ->
            new_bin = %{free_rects: [initial_free_rect], items: []}
            {:ok, placed_bin} = place_in_bin(new_bin, item, foot_w, foot_h)
            acc_bins ++ [placed_bin]
        end
      end)

    Enum.map(bins, fn bin ->
      centered_items =
        bin.items
        |> Enum.reverse()
        |> center_horizontally(margin_x)
        |> Enum.with_index(1)
        |> Enum.map(fn {item, idx} -> Map.put(item, :index, idx) end)

      %{
        page_number: 0,
        total_pages: 0,
        items: centered_items,
        items_count: length(centered_items),
        layout_type: infer_layout_type(centered_items)
      }
    end)
  end

  defp insert_into_existing_bins([], _item, _fw, _fh), do: :no_fit

  defp insert_into_existing_bins([bin | rest], item, fw, fh) do
    case place_in_bin(bin, item, fw, fh) do
      {:ok, updated_bin} ->
        {:ok, [updated_bin | rest]}

      :no_fit ->
        case insert_into_existing_bins(rest, item, fw, fh) do
          {:ok, updated_rest} -> {:ok, [bin | updated_rest]}
          :no_fit -> :no_fit
        end
    end
  end

  # Place l'item dans le rectangle libre le plus haut puis le plus à gauche (Top-Left)
  defp place_in_bin(%{free_rects: free_rects, items: items} = bin, item, fw, fh) do
    candidates =
      Enum.filter(free_rects, fn r ->
        r.w + @epsilon >= fw and r.h + @epsilon >= fh
      end)

    case candidates do
      [] ->
        :no_fit

      _ ->
        best =
          Enum.min_by(candidates, fn r ->
            {Float.round(r.y, 3), Float.round(r.x, 3)}
          end)

        placed_rect = %{x: best.x, y: best.y, w: fw, h: fh}

        positioned_item =
          Map.merge(item, %{
            x_mm: Float.round(best.x, 2),
            y_mm: Float.round(best.y, 2)
          })

        updated_free_rects =
          free_rects
          |> Enum.flat_map(&split_free_rect(&1, placed_rect))
          |> prune_contained_rects()

        {:ok, %{bin | free_rects: updated_free_rects, items: [positioned_item | items]}}
    end
  end

  # Découpe un rectangle libre s'il intersecte le rectangle occupé (algorithme MaxRects)
  defp split_free_rect(free, used) do
    if rects_intersect?(free, used) do
      []
      |> maybe_add_rect(
        free.x,
        free.y,
        free.w,
        used.y - free.y
      )
      |> maybe_add_rect(
        free.x,
        used.y + used.h,
        free.w,
        free.y + free.h - (used.y + used.h)
      )
      |> maybe_add_rect(
        free.x,
        free.y,
        used.x - free.x,
        free.h
      )
      |> maybe_add_rect(
        used.x + used.w,
        free.y,
        free.x + free.w - (used.x + used.w),
        free.h
      )
    else
      [free]
    end
  end

  defp maybe_add_rect(acc, x, y, w, h) do
    if w > @epsilon and h > @epsilon do
      [%{x: x, y: y, w: w, h: h} | acc]
    else
      acc
    end
  end

  defp rects_intersect?(a, b) do
    not (a.x + a.w <= b.x + @epsilon or
           b.x + b.w <= a.x + @epsilon or
           a.y + a.h <= b.y + @epsilon or
           b.y + b.h <= a.y + @epsilon)
  end

  # Supprime les rectangles libres strictement inclus dans un autre rectangle libre
  defp prune_contained_rects(rects) do
    indexed = Enum.with_index(rects)

    for {r, i} <- indexed,
        not Enum.any?(indexed, fn {other, j} -> i != j and rect_contains?(other, r) end) do
      r
    end
  end

  defp rect_contains?(outer, inner) do
    inner.x >= outer.x - @epsilon and
      inner.y >= outer.y - @epsilon and
      inner.x + inner.w <= outer.x + outer.w + @epsilon and
      inner.y + inner.h <= outer.y + outer.h + @epsilon
  end

  # Centre horizontalement l'ensemble des stickers placés sur la page A4
  # tout en garantissant toujours >= margin_x de marge gauche/droite
  defp center_horizontally([], _margin_x), do: []

  defp center_horizontally(items, margin_x) do
    min_x = items |> Enum.map(& &1.x_mm) |> Enum.min()
    max_x = items |> Enum.map(&(&1.x_mm + &1.width_mm)) |> Enum.max()
    used_w = max_x - min_x

    target_min_x = max(margin_x, (@page_width_mm - used_w) / 2.0)
    shift_x = target_min_x - min_x

    Enum.map(items, fn item ->
      %{item | x_mm: Float.round(item.x_mm + shift_x, 2)}
    end)
  end

  defp infer_layout_type(items) do
    formats = items |> Enum.map(& &1.format) |> Enum.uniq()

    cond do
      formats == ["standard_6x6"] -> :standard_6x6
      formats == ["medium_10x10"] -> :medium_10x10
      "large_14x14" in formats -> :mixed_large
      length(formats) > 1 -> :mixed_compact
      true -> :standard_6x6
    end
  end

  @doc """
  Estime le nombre exact de pages A4 nécessaires pour une liste de commandes.
  """
  def estimate_pages_for_orders(orders) when is_list(orders) do
    pack = pack_orders(orders)
    pack.total_pages
  end

  def estimate_pages(total_stickers, capacity_per_page \\ 12) do
    if total_stickers <= 0 do
      0
    else
      ceil(total_stickers / capacity_per_page)
    end
  end
end
