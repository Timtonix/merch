defmodule StickerShop.Printing.SheetPackerTest do
  use ExUnit.Case, async: true

  alias StickerShop.Catalog.Sticker
  alias StickerShop.Orders.{Order, OrderItem}
  alias StickerShop.Printing.SheetPacker

  setup do
    sticker_a = %Sticker{
      id: 1,
      name: "Phoenix",
      width_mm: 60,
      height_mm: 60,
      image_path: "/images/stickers/phoenix.svg"
    }

    sticker_b = %Sticker{
      id: 2,
      name: "Hex",
      width_mm: 60,
      height_mm: 60,
      image_path: "/images/stickers/hex.svg"
    }

    %{sticker_a: sticker_a, sticker_b: sticker_b}
  end

  test "pack_orders/2 groups multiple orders on a single A4 sheet without wasted space", %{
    sticker_a: sticker_a,
    sticker_b: sticker_b
  } do
    # Order 1: 3 stickers A
    order1 = %Order{
      id: 101,
      customer_name: "Alice",
      order_items: [
        %OrderItem{quantity: 3, sticker: sticker_a}
      ]
    }

    # Order 2: 9 stickers B
    order2 = %Order{
      id: 102,
      customer_name: "Bob",
      order_items: [
        %OrderItem{quantity: 9, sticker: sticker_b}
      ]
    }

    packed = SheetPacker.pack_orders([order1, order2])

    assert packed.total_items == 12
    assert packed.total_pages == 1
    assert length(packed.pages) == 1

    [page1] = packed.pages
    assert page1.items_count == 12

    # Check order badges and positions
    order1_items = Enum.filter(page1.items, &(&1.order_id == 101))
    order2_items = Enum.filter(page1.items, &(&1.order_id == 102))

    assert length(order1_items) == 3
    assert length(order2_items) == 9

    # Check that positions are strictly spaced and within A4 bounds
    for item <- page1.items do
      assert item.x_mm >= packed.margin_x_mm
      assert item.x_mm + item.width_mm <= packed.page_width_mm
      assert item.y_mm >= packed.margin_y_mm
      assert item.y_mm + item.height_mm <= packed.page_height_mm
    end
  end

  test "pack_items/2 creates multiple pages when quantity exceeds 12 slots" do
    items =
      for i <- 1..15 do
        %{
          order_id: i,
          customer_name: "Client #{i}",
          sticker: %Sticker{id: i, name: "Sticker #{i}", width_mm: 60, height_mm: 60}
        }
      end

    packed = SheetPacker.pack_items(items)

    assert packed.total_items == 15
    assert packed.total_pages == 2
    assert length(packed.pages) == 2

    [page1, page2] = packed.pages
    assert page1.page_number == 1
    assert page1.items_count == 12

    assert page2.page_number == 2
    assert page2.items_count == 3
  end

  test "pack_orders/2 allocates a dedicated page for poster_a4 format", %{sticker_a: sticker_a} do
    order = %Order{
      id: 201,
      customer_name: "Charlie",
      order_items: [
        %OrderItem{
          quantity: 2,
          sticker: sticker_a,
          format: "poster_a4",
          width_mm: 190,
          height_mm: 270
        }
      ]
    }

    packed = SheetPacker.pack_orders([order])

    assert packed.total_items == 2
    assert packed.total_pages == 2
    assert length(packed.pages) == 2

    for page <- packed.pages do
      assert page.layout_type == :poster_a4
      assert page.items_count == 1
      [item] = page.items
      assert item.width_mm == 190.0
      assert item.height_mm == 270.0
      assert item.format == "poster_a4"
    end
  end

  test "pack_orders/2 packs large 14x14 with up to 8 standard 6x6 stickers on the same page", %{
    sticker_a: sticker_a,
    sticker_b: sticker_b
  } do
    # 1 grand 14x14 + 10 standards 6x6
    order = %Order{
      id: 202,
      customer_name: "Dana",
      order_items: [
        %OrderItem{
          quantity: 1,
          sticker: sticker_a,
          format: "large_14x14",
          width_mm: 140,
          height_mm: 140
        },
        %OrderItem{
          quantity: 10,
          sticker: sticker_b,
          format: "standard_6x6",
          width_mm: 60,
          height_mm: 60
        }
      ]
    }

    packed = SheetPacker.pack_orders([order])

    assert packed.total_items == 11
    assert packed.total_pages == 2

    [page1, page2] = packed.pages

    # Page 1 : 1 grand 14x14 + 8 standards 6x6 = 9 items
    assert page1.layout_type == :mixed_large
    assert page1.items_count == 9

    large_item = Enum.find(page1.items, &(&1.format == "large_14x14"))
    assert large_item.width_mm == 140.0
    assert large_item.height_mm == 140.0

    standard_items_p1 = Enum.filter(page1.items, &(&1.format == "standard_6x6"))
    assert length(standard_items_p1) == 8

    # Page 2 : les 2 standards restants
    assert page2.layout_type == :standard_6x6
    assert page2.items_count == 2
  end

  test "pack_orders/2 packs medium 10x10 stickers in a 2x2 grid (up to 4 per page)", %{
    sticker_a: sticker_a
  } do
    order = %Order{
      id: 203,
      customer_name: "Evan",
      order_items: [
        %OrderItem{
          quantity: 5,
          sticker: sticker_a,
          format: "medium_10x10",
          width_mm: 100,
          height_mm: 100
        }
      ]
    }

    packed = SheetPacker.pack_orders([order])

    assert packed.total_items == 5
    assert packed.total_pages == 2

    [page1, page2] = packed.pages
    assert page1.layout_type == :medium_10x10
    assert page1.items_count == 4
    assert page2.layout_type == :medium_10x10
    assert page2.items_count == 1
  end

  test "estimate_pages/2 calculates page counts correctly" do
    assert SheetPacker.estimate_pages(0) == 0
    assert SheetPacker.estimate_pages(1) == 1
    assert SheetPacker.estimate_pages(12) == 1
    assert SheetPacker.estimate_pages(13) == 2
    assert SheetPacker.estimate_pages(24) == 2
    assert SheetPacker.estimate_pages(25) == 3
  end

  test "2D compact bin-packing mixes medium 10x10 and standard 6x6 on a single A4 sheet without overlap",
       %{sticker_a: sticker_a, sticker_b: sticker_b} do
    # 4 moyens 10x10 + 3 standards 6x6 -> tient sur 1 seule feuille A4 !
    order1 = %Order{
      id: 301,
      customer_name: "Fanny",
      order_items: [
        %OrderItem{
          quantity: 4,
          sticker: sticker_a,
          format: "medium_10x10",
          width_mm: 100,
          height_mm: 100
        },
        %OrderItem{
          quantity: 3,
          sticker: sticker_b,
          format: "standard_6x6",
          width_mm: 60,
          height_mm: 60
        }
      ]
    }

    packed1 = SheetPacker.pack_orders([order1])
    assert packed1.total_pages == 1
    assert packed1.margin_x_mm == 4.0
    assert packed1.margin_y_mm == 5.5
    assert packed1.spacing_mm == 2.0
    assert_no_overlaps_and_in_bounds(packed1)

    # 2 moyens 10x10 + 9 standards 6x6 -> tient aussi sur 1 seule feuille A4 !
    order2 = %Order{
      id: 302,
      customer_name: "Gael",
      order_items: [
        %OrderItem{
          quantity: 2,
          sticker: sticker_a,
          format: "medium_10x10",
          width_mm: 100,
          height_mm: 100
        },
        %OrderItem{
          quantity: 9,
          sticker: sticker_b,
          format: "standard_6x6",
          width_mm: 60,
          height_mm: 60
        }
      ]
    }

    packed2 = SheetPacker.pack_orders([order2])
    assert packed2.total_pages == 1
    assert hd(packed2.pages).items_count == 11
    assert_no_overlaps_and_in_bounds(packed2)

    # 1 grand 14x14 + 2 moyens 10x10 + 2 standards 6x6 -> tient sur 1 seule feuille A4 !
    order3 = %Order{
      id: 303,
      customer_name: "Hugo",
      order_items: [
        %OrderItem{
          quantity: 1,
          sticker: sticker_a,
          format: "large_14x14",
          width_mm: 140,
          height_mm: 140
        },
        %OrderItem{
          quantity: 2,
          sticker: sticker_a,
          format: "medium_10x10",
          width_mm: 100,
          height_mm: 100
        },
        %OrderItem{
          quantity: 2,
          sticker: sticker_b,
          format: "standard_6x6",
          width_mm: 60,
          height_mm: 60
        }
      ]
    }

    packed3 = SheetPacker.pack_orders([order3])
    assert packed3.total_pages == 1
    assert hd(packed3.pages).items_count == 5
    assert_no_overlaps_and_in_bounds(packed3)
  end

  test "fill_bonus fills wasted bottom space ONLY on full pages and rotates multiple bonus stickers",
       %{sticker_a: sticker_a, sticker_b: sticker_b} do
    insantifa = %{
      id: 1,
      name: "Insantifa",
      image_path: "/images/insantifa.png",
      width_mm: 80,
      height_mm: 18,
      active: true
    }

    mini = %{
      id: 2,
      name: "Mini Bonus",
      image_path: "/images/stickers/phoenix.svg",
      width_mm: 35,
      height_mm: 35,
      active: true
    }

    # 1. 15 standards = Page 1 pleine (12) + Page 2 partielle (3)
    order_15 = %Order{
      id: 401,
      customer_name: "Ines",
      order_items: [%OrderItem{quantity: 15, sticker: sticker_a, format: "standard_6x6"}]
    }

    packed =
      SheetPacker.pack_orders([order_15], fill_bonus: true, bonus_stickers: [insantifa])

    assert packed.total_items == 15
    assert packed.bonus_items_count == 4
    [page1, page2] = packed.pages

    # Page 1 (pleine) : 12 commandés + 4 bonus 80x18 mm
    assert page1.items_count == 12
    assert page1.bonus_count == 4
    assert length(page1.items) == 16

    # Page 2 (partielle, 3 stickers) : 0 bonus pour ne pas gaspiller le bas vierge !
    assert page2.items_count == 3
    assert page2.bonus_count == 0
    assert_no_overlaps_and_in_bounds(packed)

    # 2. Rotation entre 2 bonus actifs sur une page pleine de 12 stickers
    order_12 = %Order{
      id: 402,
      customer_name: "Jules",
      order_items: [%OrderItem{quantity: 12, sticker: sticker_a, format: "standard_6x6"}]
    }

    packed_rot =
      SheetPacker.pack_orders([order_12], fill_bonus: true, bonus_stickers: [insantifa, mini])

    [rot_page] = packed_rot.pages
    bonus_names = rot_page.items |> Enum.filter(& &1.bonus?) |> Enum.map(& &1.sticker.name)
    assert "Insantifa" in bonus_names
    assert "Mini Bonus" in bonus_names
    assert_no_overlaps_and_in_bounds(packed_rot)

    # 3. Page mixte pleine (4 moyens 10x10 + 3 standards 6x6) -> +2 bonus 80x18 mm en bas
    order_mixed = %Order{
      id: 403,
      customer_name: "Kenza",
      order_items: [
        %OrderItem{
          quantity: 4,
          sticker: sticker_a,
          format: "medium_10x10",
          width_mm: 100,
          height_mm: 100
        },
        %OrderItem{
          quantity: 3,
          sticker: sticker_b,
          format: "standard_6x6",
          width_mm: 60,
          height_mm: 60
        }
      ]
    }

    packed_mixed =
      SheetPacker.pack_orders([order_mixed], fill_bonus: true, bonus_stickers: [insantifa])

    assert packed_mixed.total_pages == 1
    assert packed_mixed.bonus_items_count == 2
    assert_no_overlaps_and_in_bounds(packed_mixed)

    # 4. Poster A4 -> 0 bonus
    order_poster = %Order{
      id: 404,
      customer_name: "Leo",
      order_items: [
        %OrderItem{
          quantity: 1,
          sticker: sticker_a,
          format: "poster_a4",
          width_mm: 190,
          height_mm: 270
        }
      ]
    }

    packed_poster =
      SheetPacker.pack_orders([order_poster], fill_bonus: true, bonus_stickers: [insantifa])

    assert packed_poster.bonus_items_count == 0
  end

  test "packs heterogeneous rectangular stickers with automatic 90 degree rotation without overlap" do
    wide_banner = %Sticker{
      id: 10,
      name: "Wide Banner 25cm",
      width_mm: 250,
      height_mm: 60,
      image_path: "/images/insantifa.png"
    }

    medium_banner = %Sticker{
      id: 11,
      name: "Banner 12x3",
      width_mm: 120,
      height_mm: 30,
      image_path: "/images/insantifa.png"
    }

    square = %Sticker{
      id: 12,
      name: "Square 6x6",
      width_mm: 60,
      height_mm: 60,
      image_path: "/images/stickers/phoenix.svg"
    }

    order = %Order{
      id: 501,
      customer_name: "Mila",
      order_items: [
        %OrderItem{
          quantity: 1,
          sticker: wide_banner,
          format: "standard_6x6",
          width_mm: 250,
          height_mm: 60
        },
        %OrderItem{
          quantity: 4,
          sticker: medium_banner,
          format: "standard_6x6",
          width_mm: 120,
          height_mm: 30
        },
        %OrderItem{
          quantity: 4,
          sticker: square,
          format: "standard_6x6",
          width_mm: 60,
          height_mm: 60
        }
      ]
    }

    packed = SheetPacker.pack_orders([order])
    assert packed.total_pages == 1
    assert_no_overlaps_and_in_bounds(packed)

    [page] = packed.pages
    # Le bandeau de 250×60 mm est obligatoirement pivoté à 90° (60×250 mm) pour tenir sur A4
    rotated_banner = Enum.find(page.items, &(&1.sticker.id == 10))
    assert rotated_banner.rotated? == true
    assert rotated_banner.width_mm == 60.0
    assert rotated_banner.height_mm == 250.0
  end

  defp assert_no_overlaps_and_in_bounds(packed) do
    for page <- packed.pages do
      for item <- page.items do
        assert item.x_mm >= packed.margin_x_mm - 0.01
        assert item.y_mm >= packed.margin_y_mm - 0.01
        assert item.x_mm + item.width_mm <= packed.page_width_mm - packed.margin_x_mm + 0.01
        assert item.y_mm + item.height_mm <= packed.page_height_mm - packed.margin_y_mm + 0.01
      end

      indexed = Enum.with_index(page.items)

      for {a, i} <- indexed, {b, j} <- indexed, i < j do
        separated =
          a.x_mm + a.width_mm <= b.x_mm + 0.01 or
            b.x_mm + b.width_mm <= a.x_mm + 0.01 or
            a.y_mm + a.height_mm <= b.y_mm + 0.01 or
            b.y_mm + b.height_mm <= a.y_mm + 0.01

        assert separated,
               "Overlap detected between #{inspect(a)} and #{inspect(b)}"
      end
    end
  end
end
