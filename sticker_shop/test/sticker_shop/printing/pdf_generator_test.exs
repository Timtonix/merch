defmodule StickerShop.Printing.PdfGeneratorTest do
  use ExUnit.Case, async: true

  alias StickerShop.Catalog.Sticker
  alias StickerShop.Orders.{Order, OrderItem}
  alias StickerShop.Printing.{PdfGenerator, SheetPacker}

  test "auto-trims transparent borders on PNG so sticker draws at exact 60.000 mm (170.079 pt)" do
    tmp_path =
      Path.join(System.tmp_dir!(), "sticker_padded_#{System.unique_integer([:positive])}.png")

    on_exit(fn -> File.rm(tmp_path) end)

    # Crée un PNG 300×300 transparent avec un carré rouge 200×200 centré (50 px de marge vide par côté)
    {:ok, bg} = Image.new(300, 300, color: [0, 0, 0, 0])
    {:ok, art} = Image.new(200, 200, color: [220, 30, 30, 255])
    {:ok, padded} = Image.compose(bg, art, x: 50, y: 50)
    {:ok, _} = Image.write(padded, tmp_path)

    # 1. Vérifie que prepare_image_file rogne bien les 50 px transparents autour
    assert {:ok, prepared} = PdfGenerator.prepare_image_file(tmp_path, 60.0)
    assert prepared.width == 200
    assert prepared.height == 200
    assert byte_size(prepared.jpeg_bytes) > 0

    # 2. Vérifie que le PDF généré place le motif exactement à 60.000 mm = 170.079 pt
    sticker = %Sticker{
      id: 10,
      name: "Padded Circle",
      width_mm: 60,
      height_mm: 60,
      image_path: tmp_path
    }

    order = %Order{
      id: 42,
      customer_name: "Alice",
      order_items: [%OrderItem{quantity: 5, sticker: sticker, format: "standard_6x6"}]
    }

    packed = SheetPacker.pack_orders([order])
    assert {:ok, pdf_binary} = PdfGenerator.generate(packed, [order])

    assert String.starts_with?(pdf_binary, "%PDF-1.4\n")
    assert String.ends_with?(pdf_binary, "%%EOF\n")
    assert pdf_binary =~ "/MediaBox [0 0 595.276 841.890]"

    # Déduplication : 5 copies du même sticker => exactement 1 seul XObject Image embarqué !
    image_xobjects = Regex.scan(~r/\/Subtype \/Image/, pdf_binary)
    assert length(image_xobjects) == 1

    # Vérifie la matrice de transformation exacte 170.079 pt (60,000 mm) dans le flux décompressé
    decompressed = extract_flate_streams(pdf_binary) |> Enum.join("\n")
    assert decompressed =~ "170.079 0 0 170.079"
    assert decompressed =~ "50 mm - Echelle 100%"
    assert decompressed =~ "(#42)"
  end

  test "generates valid multi-page PDF with SVG assets and handles empty sheets gracefully" do
    sticker = %Sticker{
      id: 1,
      name: "Phoenix",
      width_mm: 60,
      height_mm: 60,
      image_path: "/images/stickers/phoenix.svg"
    }

    order = %Order{
      id: 7,
      customer_name: "Bob",
      order_items: [%OrderItem{quantity: 14, sticker: sticker, format: "standard_6x6"}]
    }

    packed = SheetPacker.pack_orders([order])
    assert packed.total_pages == 2

    assert {:ok, pdf_binary} = PdfGenerator.generate(packed, [order])
    assert String.starts_with?(pdf_binary, "%PDF-1.4\n")
    assert pdf_binary =~ "/Count 2"

    # Page vide
    empty_packed = SheetPacker.pack_orders([])
    assert {:ok, empty_pdf} = PdfGenerator.generate(empty_packed, [])
    assert String.starts_with?(empty_pdf, "%PDF-1.4\n")
    assert empty_pdf =~ "/Count 1"
  end

  test "embeds insantifa.png bonus stickers on full 12-sticker page with deduplication" do
    sticker = %Sticker{
      id: 1,
      name: "Phoenix",
      width_mm: 60,
      height_mm: 60,
      image_path: "/images/stickers/phoenix.svg"
    }

    insantifa = %{
      id: 1,
      name: "Insantifa",
      image_path: "/images/insantifa.png",
      width_mm: 80,
      height_mm: 18,
      active: true
    }

    order = %Order{
      id: 99,
      customer_name: "Nora",
      order_items: [%OrderItem{quantity: 12, sticker: sticker, format: "standard_6x6"}]
    }

    packed = SheetPacker.pack_orders([order], fill_bonus: true, bonus_stickers: [insantifa])
    assert packed.bonus_items_count == 4

    assert {:ok, pdf_binary} = PdfGenerator.generate(packed, [order])
    assert String.starts_with?(pdf_binary, "%PDF-1.4\n")

    # 2 images uniques (phoenix.svg + insantifa.png) même pour 12 + 4 = 16 stickers !
    image_xobjects = Regex.scan(~r/\/Subtype \/Image/, pdf_binary)
    assert length(image_xobjects) == 2

    decompressed = extract_flate_streams(pdf_binary) |> Enum.join("\n")
    assert decompressed =~ "\\(+4 BONUS\\)"
    assert decompressed =~ "226.772 0 0"
  end

  test "draws auto-rotated 90 degree rectangular banner stickers using rigid rotation cm matrix" do
    banner = %Sticker{
      id: 21,
      name: "Long Banner 250x60",
      width_mm: 250,
      height_mm: 60,
      image_path: "/images/insantifa.png"
    }

    order = %Order{
      id: 105,
      customer_name: "Soren",
      order_items: [
        %OrderItem{
          quantity: 1,
          sticker: banner,
          format: "standard_6x6",
          width_mm: 250,
          height_mm: 60
        }
      ]
    }

    packed = SheetPacker.pack_orders([order])
    assert {:ok, pdf_binary} = PdfGenerator.generate(packed, [order])

    assert String.starts_with?(pdf_binary, "%PDF-1.4\n")
    decompressed = extract_flate_streams(pdf_binary) |> Enum.join("\n")

    # Vérifie que la matrice de rotation affine 90° CCW [0 ph -pw 0 ...] est utilisée
    assert Regex.match?(
             ~r/q 0 \d+\.\d+ -\d+\.\d+ 0 \d+\.\d+ \d+\.\d+ cm \/Im1 Do Q/,
             decompressed
           )
  end

  defp extract_flate_streams(pdf_binary) do
    Regex.scan(~r/\/Filter \/FlateDecode >>\nstream\n(.*?)\nendstream/s, pdf_binary)
    |> Enum.map(fn [_, compressed] -> :zlib.uncompress(compressed) end)
  end
end
