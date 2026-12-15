defmodule StickerShop.Printing.PdfGenerator do
  @moduledoc """
  Générateur PDF 1.4 natif côté serveur pour les planches d'impression A4 (210 × 297 mm).

  Garantit une précision physique 1:1 au millimètre près :
  - Page A4 exacte (`595.276 × 841.890 pt`, soit `210.000 × 297.000 mm`).
  - Rognage automatique (`Image.trim/2` sur le canal alpha) des bordures transparentes vides
    des PNG afin que le motif lui-même mesure exactement 6,0 cm (60,0 mm) bord à bord.
  - Rendu 300 DPI net, déduplication des images identiques, repères de coupe vectoriels
    et barre témoin calibrée de 50,0 mm.
  """

  require Logger

  alias StickerShop.Catalog.ImageOptimizer

  @pt_per_mm 72.0 / 25.4
  @print_dpi 300
  @jpeg_quality 96

  @doc """
  Génère le binaire PDF A4 à partir de la structure retournée par `SheetPacker.pack_orders/2`.
  Retourne `{:ok, pdf_binary}`.
  """
  def generate(packed, orders \\ []) when is_map(packed) do
    page_w_mm = Map.get(packed, :page_width_mm, 210.0) * 1.0
    page_h_mm = Map.get(packed, :page_height_mm, 297.0) * 1.0
    pages = Map.get(packed, :pages, [])

    # 1. Préparer et dédupliquer chaque image unique utilisée sur l'ensemble des pages
    prepared_images = prepare_unique_images(pages)

    # 2. Construire les objets PDF (1: Catalog, 2: Pages, 3: Font Helvetica, 4..: Images + Pages)
    # Attribution des numéros d'objets pour les XObjects images (à partir de 4)
    {image_objects, images_by_path, next_obj_id} =
      prepared_images
      |> Enum.with_index(1)
      |> Enum.reduce({[], %{}, 4}, fn {{path, img_data}, idx}, {objs, map, obj_id} ->
        ref_name = "Im#{idx}"
        obj_body = build_image_xobject(img_data)

        entry =
          img_data
          |> Map.put(:ref_name, ref_name)
          |> Map.put(:obj_id, obj_id)

        {[{obj_id, obj_body} | objs], Map.put(map, path, entry), obj_id + 1}
      end)

    image_objects = Enum.reverse(image_objects)

    # 3. Construire les pages (ou une page vide informative si aucun sticker)
    effective_pages =
      case pages do
        [] -> [%{page_number: 1, total_pages: 1, items: [], items_count: 0}]
        list -> list
      end

    order_ids_label =
      orders
      |> Enum.map(&"##{&1.id}")
      |> Enum.uniq()
      |> Enum.join(", ")

    {page_objects, page_obj_ids, _next_id} =
      Enum.reduce(effective_pages, {[], [], next_obj_id}, fn page, {objs, page_ids, obj_id} ->
        content_obj_id = obj_id
        page_obj_id = obj_id + 1

        raw_stream =
          build_page_stream(page, page_w_mm, page_h_mm, images_by_path, order_ids_label)

        compressed = :zlib.compress(raw_stream)

        content_body = [
          "<< /Length ",
          Integer.to_string(byte_size(compressed)),
          " /Filter /FlateDecode >>\nstream\n",
          compressed,
          "\nendstream"
        ]

        # XObjects utilisés uniquement sur cette page
        page_xobjects =
          page.items
          |> Enum.map(&(&1.sticker && &1.sticker.image_path))
          |> Enum.reject(&is_nil/1)
          |> Enum.uniq()
          |> Enum.map(&Map.get(images_by_path, &1))
          |> Enum.reject(&is_nil/1)
          |> Enum.map(fn img -> "/#{img.ref_name} #{img.obj_id} 0 R" end)
          |> Enum.join(" ")

        xobject_dict =
          if page_xobjects == "" do
            ""
          else
            " /XObject << #{page_xobjects} >>"
          end

        page_body =
          "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 #{fmt(mm_to_pt(page_w_mm))} #{fmt(mm_to_pt(page_h_mm))}] " <>
            "/Resources << /Font << /F1 3 0 R >>#{xobject_dict} >> " <>
            "/Contents #{content_obj_id} 0 R >>"

        new_objs = [{page_obj_id, page_body}, {content_obj_id, content_body} | objs]
        {new_objs, [page_obj_id | page_ids], obj_id + 2}
      end)

    page_objects = Enum.reverse(page_objects)
    page_obj_ids = Enum.reverse(page_obj_ids)

    kids_str = Enum.map_join(page_obj_ids, " ", &"#{&1} 0 R")

    base_objects = [
      {1, "<< /Type /Catalog /Pages 2 0 R >>"},
      {2, "<< /Type /Pages /Kids [#{kids_str}] /Count #{length(page_obj_ids)} >>"},
      {3, "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>"}
    ]

    all_objects = base_objects ++ image_objects ++ page_objects
    pdf_binary = assemble_pdf(all_objects)

    {:ok, pdf_binary}
  end

  @doc """
  Charge une image depuis son chemin disque, rogne automatiquement les bordures transparentes
  vides (`background: :alpha`), aplatit sur fond blanc `#FFFFFF` et retourne ses dimensions
  effectives et ses octets JPEG haute qualité pour l'embarquement PDF.
  """
  def prepare_image_file(disk_path, max_slot_mm \\ 60.0) when is_binary(disk_path) do
    ext = Path.extname(disk_path) |> String.downcase()

    open_result =
      case ext do
        ".svg" ->
          case Vix.Vips.Operation.svgload(disk_path, dpi: @print_dpi) do
            {:ok, {img, _flags}} -> {:ok, img}
            {:ok, img} -> {:ok, img}
            _ -> Image.open(disk_path)
          end

        _ ->
          Image.open(disk_path)
      end

    with {:ok, img} <- open_result do
      # 1. Auto-trim des marges transparentes vides pour que le motif remplisse 100% des 6,0 cm
      img = trim_transparent_padding(img)

      # 2. Plafonner la résolution à 300 DPI pour la plus grande case utilisée (évite un PDF obèse)
      max_px = max(round(max_slot_mm / 25.4 * @print_dpi), 300)
      {w, h, _bands} = Image.shape(img)

      img =
        if max(w, h) > max_px do
          case Image.thumbnail(img, max_px) do
            {:ok, resized} -> resized
            _ -> img
          end
        else
          img
        end

      # 3. Aplatir la transparence proprement sur fond blanc papier (#FFFFFF)
      img =
        if Image.has_alpha?(img) do
          case Image.flatten(img, background: :white) do
            {:ok, flat} -> flat
            _ -> img
          end
        else
          img
        end

      # 4. S'assurer d'un espace couleur sRGB (3 bandes) ou niveaux de gris (1 bande)
      img = ensure_pdf_colorspace(img)
      {final_w, final_h, final_bands} = Image.shape(img)

      color_space = if final_bands == 1, do: "/DeviceGray", else: "/DeviceRGB"

      case Image.write(img, :memory, suffix: ".jpg", quality: @jpeg_quality, strip_metadata: true) do
        {:ok, jpeg_bytes} ->
          {:ok,
           %{
             width: final_w,
             height: final_h,
             color_space: color_space,
             jpeg_bytes: jpeg_bytes
           }}

        {:error, reason} ->
          Logger.warning(
            "[PdfGenerator] Impossible d'encoder #{disk_path} en JPEG : #{inspect(reason)}"
          )

          {:error, reason}
      end
    else
      {:error, reason} ->
        Logger.warning("[PdfGenerator] Impossible d'ouvrir #{disk_path} : #{inspect(reason)}")
        {:error, reason}
    end
  end

  # --- Helpers privés ---

  defp prepare_unique_images(pages) do
    # Pour chaque image_path unique, trouver la plus grande case (mm) afin d'ajuster la résolution 300 DPI
    max_dim_by_path =
      pages
      |> Enum.flat_map(& &1.items)
      |> Enum.reduce(%{}, fn item, acc ->
        path = item.sticker && item.sticker.image_path

        if is_binary(path) do
          dim = max(item.width_mm, item.height_mm)
          Map.update(acc, path, dim, &max(&1, dim))
        else
          acc
        end
      end)

    max_dim_by_path
    |> Enum.sort_by(fn {path, _dim} -> path end)
    |> Enum.reduce([], fn {image_path, max_dim_mm}, acc ->
      with {:ok, disk_path} <- ImageOptimizer.resolve_disk_path(image_path),
           {:ok, img_data} <- prepare_image_file(disk_path, max_dim_mm) do
        [{image_path, img_data} | acc]
      else
        _ -> acc
      end
    end)
    |> Enum.reverse()
  end

  defp trim_transparent_padding(img) do
    if Image.has_alpha?(img) do
      case Image.trim(img, background: :alpha, threshold: 5) do
        {:ok, trimmed} ->
          {tw, th, _} = Image.shape(trimmed)
          if tw > 0 and th > 0, do: trimmed, else: img

        _ ->
          img
      end
    else
      img
    end
  end

  defp ensure_pdf_colorspace(img) do
    {_w, _h, bands} = Image.shape(img)

    if bands in [1, 3] do
      img
    else
      case Image.to_colorspace(img, :srgb) do
        {:ok, srgb} -> srgb
        _ -> img
      end
    end
  end

  defp build_image_xobject(%{
         width: w,
         height: h,
         color_space: color_space,
         jpeg_bytes: jpeg_bytes
       }) do
    [
      "<< /Type /XObject /Subtype /Image /Width ",
      Integer.to_string(w),
      " /Height ",
      Integer.to_string(h),
      " /ColorSpace ",
      color_space,
      " /BitsPerComponent 8 /Filter /DCTDecode /Length ",
      Integer.to_string(byte_size(jpeg_bytes)),
      " >>\nstream\n",
      jpeg_bytes,
      "\nendstream"
    ]
  end

  defp build_page_stream(page, page_w_mm, page_h_mm, images_by_path, order_ids_label) do
    header_ops = build_header_ops(page, page_w_mm, page_h_mm, order_ids_label)

    item_ops =
      if page.items == [] do
        text_y = mm_to_pt(page_h_mm / 2.0)
        text_x = mm_to_pt(65.0)

        [
          "BT /F1 11 Tf 0.45 g #{fmt(text_x)} #{fmt(text_y)} Td (Aucun sticker a imprimer.) Tj ET\n"
        ]
      else
        Enum.map(page.items, &build_item_ops(&1, page_h_mm, images_by_path))
      end

    IO.iodata_to_binary([header_ops, item_ops])
  end

  # En-tête minimaliste dans la marge supérieure (0..5 mm) + barre de calibration exacte 50,0 mm
  defp build_header_ops(page, page_w_mm, page_h_mm, order_ids_label) do
    # Texte tout en haut à y = 3.5 mm depuis le bord supérieur
    text_y = mm_to_pt(page_h_mm - 3.6)
    left_x = mm_to_pt(4.5)

    bonus_count = Map.get(page, :bonus_count, 0)
    bonus_suffix = if bonus_count > 0, do: " (+#{bonus_count} BONUS)", else: ""

    left_text =
      "PLANCHE A4 - PAGE #{page.page_number}/#{page.total_pages} - #{page.items_count} STICKER(S)#{bonus_suffix}"

    # Barre de calibration exactement 50.000 mm centrée sur la feuille (x = 80 mm -> 130 mm)
    cal_x1 = mm_to_pt(page_w_mm / 2.0 - 25.0)
    cal_x2 = mm_to_pt(page_w_mm / 2.0 + 25.0)
    cal_y = mm_to_pt(page_h_mm - 2.6)
    tick_h = mm_to_pt(0.9)
    cal_label_x = mm_to_pt(page_w_mm / 2.0 - 9.0)
    cal_label_y = mm_to_pt(page_h_mm - 4.4)

    right_text =
      if order_ids_label != "" do
        short_ids = String.slice(order_ids_label, 0, 32)
        "CMD: #{short_ids}"
      else
        "ECHELLE 100% (1:1)"
      end

    right_x = mm_to_pt(page_w_mm - 44.0)

    [
      # Texte gauche
      "q 0.55 g BT /F1 6 Tf #{fmt(left_x)} #{fmt(text_y)} Td (#{pdf_escape(left_text)}) Tj ET Q\n",
      # Barre témoin calibrée 50.000 mm exacts
      "q 0.45 w 0.55 G ",
      "#{fmt(cal_x1)} #{fmt(cal_y)} m #{fmt(cal_x2)} #{fmt(cal_y)} l ",
      "#{fmt(cal_x1)} #{fmt(cal_y - tick_h)} m #{fmt(cal_x1)} #{fmt(cal_y + tick_h)} l ",
      "#{fmt(cal_x2)} #{fmt(cal_y - tick_h)} m #{fmt(cal_x2)} #{fmt(cal_y + tick_h)} l S ",
      "0.55 g BT /F1 5 Tf #{fmt(cal_label_x)} #{fmt(cal_label_y)} Td (50 mm - Echelle 100%) Tj ET Q\n",
      # Texte droite
      "q 0.55 g BT /F1 6 Tf #{fmt(right_x)} #{fmt(text_y)} Td (#{pdf_escape(right_text)}) Tj ET Q\n"
    ]
  end

  defp build_item_ops(item, page_h_mm, images_by_path) do
    slot_x = mm_to_pt(item.x_mm)
    slot_y = mm_to_pt(page_h_mm - item.y_mm - item.height_mm)
    slot_w = mm_to_pt(item.width_mm)
    slot_h = mm_to_pt(item.height_mm)

    # 1. Image du sticker placée exactement à l'échelle 1:1 (avec rotation 90° si besoin)
    image_draw =
      case item.sticker && Map.get(images_by_path, item.sticker.image_path) do
        %{ref_name: ref_name, width: img_w, height: img_h} ->
          if Map.get(item, :rotated?, false) do
            scale = min(item.height_mm / img_w, item.width_mm / img_h)
            draw_slot_w_mm = img_h * scale
            draw_slot_h_mm = img_w * scale

            draw_x_mm = item.x_mm + (item.width_mm - draw_slot_w_mm) / 2.0
            draw_y_mm = item.y_mm + (item.height_mm - draw_slot_h_mm) / 2.0

            px = mm_to_pt(draw_x_mm)
            py = mm_to_pt(page_h_mm - draw_y_mm - draw_slot_h_mm)
            pw = mm_to_pt(draw_slot_w_mm)
            ph = mm_to_pt(draw_slot_h_mm)

            "q 0 #{fmt(ph)} #{fmt(-pw)} 0 #{fmt(px + pw)} #{fmt(py)} cm /#{ref_name} Do Q\n"
          else
            scale = min(item.width_mm / img_w, item.height_mm / img_h)
            draw_w_mm = img_w * scale
            draw_h_mm = img_h * scale

            draw_x_mm = item.x_mm + (item.width_mm - draw_w_mm) / 2.0
            draw_y_mm = item.y_mm + (item.height_mm - draw_h_mm) / 2.0

            pdf_x = mm_to_pt(draw_x_mm)
            pdf_y = mm_to_pt(page_h_mm - draw_y_mm - draw_h_mm)
            pdf_w = mm_to_pt(draw_w_mm)
            pdf_h = mm_to_pt(draw_h_mm)

            "q #{fmt(pdf_w)} 0 0 #{fmt(pdf_h)} #{fmt(pdf_x)} #{fmt(pdf_y)} cm /#{ref_name} Do Q\n"
          end

        nil ->
          ""
      end

    # 2. Cadre guide discret en pointillés au contour exact de la case (60 × 60 mm)
    guide_box =
      "q 0.25 w 0.80 G [2 2] 0 d #{fmt(slot_x)} #{fmt(slot_y)} #{fmt(slot_w)} #{fmt(slot_h)} re S Q\n"

    # 3. Repères de coupe vectoriels fins aux 4 coins (à l'extérieur du motif)
    mark_len = mm_to_pt(1.6)
    mark_gap = mm_to_pt(0.35)
    x_l = slot_x
    x_r = slot_x + slot_w
    y_b = slot_y
    y_t = slot_y + slot_h

    crop_marks = [
      "q 0.35 w 0.55 G ",
      # Bas-gauche
      "#{fmt(x_l - mark_gap - mark_len)} #{fmt(y_b)} m #{fmt(x_l - mark_gap)} #{fmt(y_b)} l ",
      "#{fmt(x_l)} #{fmt(y_b - mark_gap - mark_len)} m #{fmt(x_l)} #{fmt(y_b - mark_gap)} l ",
      # Bas-droit
      "#{fmt(x_r + mark_gap)} #{fmt(y_b)} m #{fmt(x_r + mark_gap + mark_len)} #{fmt(y_b)} l ",
      "#{fmt(x_r)} #{fmt(y_b - mark_gap - mark_len)} m #{fmt(x_r)} #{fmt(y_b - mark_gap)} l ",
      # Haut-gauche
      "#{fmt(x_l - mark_gap - mark_len)} #{fmt(y_t)} m #{fmt(x_l - mark_gap)} #{fmt(y_t)} l ",
      "#{fmt(x_l)} #{fmt(y_t + mark_gap)} m #{fmt(x_l)} #{fmt(y_t + mark_gap + mark_len)} l ",
      # Haut-droit
      "#{fmt(x_r + mark_gap)} #{fmt(y_t)} m #{fmt(x_r + mark_gap + mark_len)} #{fmt(y_t)} l ",
      "#{fmt(x_r)} #{fmt(y_t + mark_gap)} m #{fmt(x_r)} #{fmt(y_t + mark_gap + mark_len)} l ",
      "S Q\n"
    ]

    # 4. Discret numéro de commande (#ID) dans le coin inférieur droit de la case
    order_badge =
      if item.order_id do
        badge_text = "##{item.order_id}"
        est_width_pt = String.length(badge_text) * 3.3
        bx = x_r - est_width_pt - mm_to_pt(0.8)
        by = y_b + mm_to_pt(0.8)

        "q 0.55 g BT /F1 5.5 Tf #{fmt(bx)} #{fmt(by)} Td (#{pdf_escape(badge_text)}) Tj ET Q\n"
      else
        ""
      end

    [image_draw, guide_box, crop_marks, order_badge]
  end

  defp assemble_pdf(objects) do
    header = <<"%PDF-1.4\n%", 0xE2, 0xE3, 0xCF, 0xD3, "\n">>

    {body_chunks, offsets, current_offset} =
      Enum.reduce(objects, {[], [], byte_size(header)}, fn {obj_id, body},
                                                           {chunks, offs, offset} ->
        chunk = IO.iodata_to_binary(["#{obj_id} 0 obj\n", body, "\nendobj\n"])
        {[chunk | chunks], [{obj_id, offset} | offs], offset + byte_size(chunk)}
      end)

    body = body_chunks |> Enum.reverse() |> IO.iodata_to_binary()
    xref_offset = current_offset
    total_objs = length(objects) + 1

    xref_entries =
      offsets
      |> Enum.sort_by(fn {id, _} -> id end)
      |> Enum.map(fn {_id, offset} ->
        :io_lib.format("~10..0B 00000 n \n", [offset])
      end)

    xref = [
      "xref\n0 #{total_objs}\n0000000000 65535 f \n",
      xref_entries,
      "trailer\n<< /Size #{total_objs} /Root 1 0 R >>\n",
      "startxref\n#{xref_offset}\n%%EOF\n"
    ]

    IO.iodata_to_binary([header, body, xref])
  end

  defp mm_to_pt(mm), do: mm * @pt_per_mm

  defp fmt(val) when is_number(val) do
    :erlang.float_to_binary(val * 1.0, decimals: 3)
  end

  defp pdf_escape(str) when is_binary(str) do
    str
    |> String.replace("·", "-")
    |> String.replace("×", "x")
    |> String.replace("\\", "\\\\")
    |> String.replace("(", "\\(")
    |> String.replace(")", "\\)")
    |> to_latin1_safe()
  end

  defp to_latin1_safe(str) do
    case :unicode.characters_to_binary(str, :utf8, :latin1) do
      bin when is_binary(bin) -> bin
      _ -> String.replace(str, ~r/[^\x20-\x7E]/, "")
    end
  end
end
