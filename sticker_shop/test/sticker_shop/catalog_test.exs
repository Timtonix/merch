defmodule StickerShop.CatalogTest do
  use StickerShop.DataCase, async: true

  alias StickerShop.Catalog
  alias StickerShop.Catalog.Sticker

  describe "stickers" do
    @valid_attrs %{
      name: "Logo hex",
      unit_price_cents: 350,
      image_path: "priv/stickers/logo-hex.png",
      width_mm: 50,
      height_mm: 50,
      active: true
    }

    test "create_sticker/1 with valid data creates a sticker" do
      assert {:ok, %Sticker{} = sticker} = Catalog.create_sticker(@valid_attrs)
      assert sticker.name == "Logo hex"
      assert sticker.unit_price_cents == 350
      assert sticker.image_path == "priv/stickers/logo-hex.png"
      assert sticker.width_mm == 50
      assert sticker.height_mm == 50
      assert sticker.active
    end

    test "create_sticker/1 rejects missing fields and non-positive prices" do
      assert {:error, changeset} = Catalog.create_sticker(%{})

      assert %{name: _, unit_price_cents: _, image_path: _, width_mm: _, height_mm: _} =
               errors_on(changeset)

      assert {:error, changeset} =
               Catalog.create_sticker(Map.put(@valid_attrs, :unit_price_cents, 0))

      assert "must be greater than 0" in errors_on(changeset).unit_price_cents
    end

    test "list_active_stickers/0 hides inactive stickers" do
      {:ok, active} = Catalog.create_sticker(@valid_attrs)

      {:ok, _inactive} =
        Catalog.create_sticker(Map.merge(@valid_attrs, %{name: "Old", active: false}))

      assert Catalog.list_active_stickers() == [active]
    end

    test "stickers get a unique auto-generated share_token and can be fetched by it when active" do
      {:ok, a} = Catalog.create_sticker(@valid_attrs)
      {:ok, b} = Catalog.create_sticker(Map.put(@valid_attrs, :name, "Autre"))
      {:ok, off} = Catalog.create_sticker(Map.merge(@valid_attrs, %{name: "Off", active: false}))

      assert byte_size(a.share_token) >= 10
      assert a.share_token != b.share_token
      assert Catalog.get_active_sticker_by_share_token(a.share_token).id == a.id
      assert is_nil(Catalog.get_active_sticker_by_share_token(off.share_token))
      assert is_nil(Catalog.get_active_sticker_by_share_token("inconnu-12345"))
      assert is_nil(Catalog.get_active_sticker_by_share_token(nil))
    end

    test "format_price_cents/1 formats euro amounts" do
      assert Catalog.format_price_cents(0) == "0,00 €"
      assert Catalog.format_price_cents(350) == "3,50 €"
      assert Catalog.format_price_cents(1000) == "10,00 €"
    end

    test "update_sticker/2 updates the sticker" do
      {:ok, sticker} = Catalog.create_sticker(@valid_attrs)
      assert {:ok, updated} = Catalog.update_sticker(sticker, %{unit_price_cents: 400})
      assert updated.unit_price_cents == 400
    end

    test "toggle_sticker_active/1 flips the active flag" do
      {:ok, sticker} = Catalog.create_sticker(@valid_attrs)
      assert sticker.active == true

      {:ok, disabled} = Catalog.toggle_sticker_active(sticker)
      assert disabled.active == false

      {:ok, reenabled} = Catalog.toggle_sticker_active(disabled)
      assert reenabled.active == true
    end

    test "delete_sticker/1 removes the sticker" do
      {:ok, sticker} = Catalog.create_sticker(@valid_attrs)
      assert {:ok, _} = Catalog.delete_sticker(sticker)
      assert Catalog.get_sticker(sticker.id) == nil
    end

    test "supports category assignment and filtering" do
      {:ok, general} =
        Catalog.create_sticker(
          Map.merge(@valid_attrs, %{name: "Général Sticker", category: "general"})
        )

      {:ok, bicus} =
        Catalog.create_sticker(
          Map.merge(@valid_attrs, %{name: "Bicus Sticker", category: "bicus"})
        )

      all_active = Catalog.list_active_stickers()
      assert general in all_active
      assert bicus in all_active

      general_only = Catalog.list_active_stickers(category: "general")
      assert general in general_only
      refute bicus in general_only

      bicus_only = Catalog.list_active_stickers(category: "bicus")
      assert bicus in bicus_only
      refute general in bicus_only

      categories = Catalog.list_categories() |> Enum.map(& &1.slug)
      assert "general" in categories
      assert "bicus" in categories
    end

    test "supports dynamic categories (public and password-protected) and reassigns stickers on delete" do
      alias StickerShop.Catalog.Category

      {:ok, public_cat} = Catalog.create_category(%{name: "BDE Sciences", password: ""})
      assert public_cat.slug == "bde-sciences"
      refute Category.protected?(public_cat)

      {:ok, private_cat} = Catalog.create_category(%{name: "Fanfare", password: "secret42"})
      assert private_cat.slug == "fanfare"
      assert Category.protected?(private_cat)
      assert Category.valid_password?(private_cat, "secret42")
      refute Category.valid_password?(private_cat, "wrong")

      {:ok, fanfare_sticker} =
        Catalog.create_sticker(Map.merge(@valid_attrs, %{name: "Trompette", category: "fanfare"}))

      # Suppression de la catégorie Fanfare -> le sticker repasse en "general"
      assert {:ok, _} = Catalog.delete_category(private_cat)
      assert Catalog.get_sticker!(fanfare_sticker.id).category == "general"

      # La catégorie par défaut "general" ne peut pas être supprimée
      general_cat = Catalog.get_category_by_slug("general")
      assert {:error, :cannot_delete_default} = Catalog.delete_category(general_cat)
    end

    test "thumbnail_path/1 resolves WebP thumbnails when present on disk and falls back to original otherwise" do
      # Si la miniature WebP n'existe pas sur le disque -> fallback sécurisé vers l'image originale (zéro 404)
      assert Catalog.thumbnail_path("/uploads/stickers/missing_sticker_999.png") ==
               "/uploads/stickers/missing_sticker_999.png"

      # Si la miniature WebP existe et n'est pas vide -> renvoie la miniature WebP
      priv_uploads =
        Path.join([:code.priv_dir(:sticker_shop), "static", "uploads", "stickers"])

      File.mkdir_p!(priv_uploads)
      thumb_file = Path.join(priv_uploads, "thumb_sticker_test_123.webp")
      File.write!(thumb_file, "fake_webp_bytes")

      assert Catalog.thumbnail_path("/uploads/stickers/sticker_test_123.png") ==
               "/uploads/stickers/thumb_sticker_test_123.webp"

      File.rm(thumb_file)

      assert Catalog.thumbnail_path("/uploads/stickers/vector.svg") ==
               "/uploads/stickers/vector.svg"

      assert Catalog.thumbnail_path("/images/stickers/phoenix.svg") ==
               "/images/stickers/phoenix.svg"
    end

    test "supports bonus_stickers CRUD for A4 margin filling" do
      # La migration crée automatiquement le sticker bonus par défaut "Insantifa"
      assert Enum.any?(Catalog.list_bonus_stickers(), &(&1.name == "Insantifa"))

      {:ok, bonus} =
        Catalog.create_bonus_sticker(%{
          name: "Mini QR",
          image_path: "/images/insantifa.png",
          width_mm: 35,
          height_mm: 35
        })

      assert bonus.active == true
      assert Enum.any?(Catalog.list_active_bonus_stickers(), &(&1.id == bonus.id))

      {:ok, disabled} = Catalog.toggle_bonus_sticker_active(bonus)
      assert disabled.active == false
      refute Enum.any?(Catalog.list_active_bonus_stickers(), &(&1.id == bonus.id))

      assert {:ok, _} = Catalog.delete_bonus_sticker(disabled)
      assert is_nil(Catalog.get_bonus_sticker(bonus.id))
    end

    test "lists stickers in upload order (newest first) and validates A4 max bounds" do
      {:ok, first} = Catalog.create_sticker(Map.merge(@valid_attrs, %{name: "First Uploaded"}))
      {:ok, second} = Catalog.create_sticker(Map.merge(@valid_attrs, %{name: "Second Uploaded"}))

      ids_all = Catalog.list_stickers() |> Enum.map(& &1.id)
      ids_active = Catalog.list_active_stickers() |> Enum.map(& &1.id)

      assert Enum.find_index(ids_all, &(&1 == second.id)) <
               Enum.find_index(ids_all, &(&1 == first.id))

      assert Enum.find_index(ids_active, &(&1 == second.id)) <
               Enum.find_index(ids_active, &(&1 == first.id))

      # 202×286 mm (ou 286×202 via rotation 90°) tient sur A4
      assert {:ok, rotated_fit} =
               Catalog.create_sticker(
                 Map.merge(@valid_attrs, %{name: "Large Banner", width_mm: 286, height_mm: 202})
               )

      assert rotated_fit.width_mm == 286

      # 250×250 mm dépasse la largeur A4 même pivoté à 90°
      assert {:error, changeset} =
               Catalog.create_sticker(Map.merge(@valid_attrs, %{width_mm: 250, height_mm: 250}))

      assert errors_on(changeset).width_mm != []
    end

    test "supports art and merch items without A4 bounds, separated from sticker listings" do
      {:ok, lino} =
        Catalog.create_sticker(%{
          name: "Lino Chat Noir A3",
          product_type: "art",
          unit_price_cents: 1800,
          unit_cost_cents: 350,
          stock_quantity: 10,
          preorder: true,
          preorder_note: "Tirage prévu fin janvier",
          dimensions_label: "A3 · 30×42 cm",
          technique: "Linogravure sur papier 250g",
          edition_label: "Numéroté /10",
          description: "Impression manuelle à la presse.",
          image_path: "/images/insantifa.png",
          extra_images: ["/images/hero_logo.png"],
          width_mm: 300,
          height_mm: 420
        })

      assert Sticker.merch_item?(lino)
      assert lino.single_size_only == true
      assert Sticker.all_images(lino) == ["/images/insantifa.png", "/images/hero_logo.png"]

      # Ne pollue pas la boutique stickers, mais apparaît dans list_merch_items
      refute Enum.any?(Catalog.list_stickers(), &(&1.id == lino.id))
      refute Enum.any?(Catalog.list_active_stickers(), &(&1.id == lino.id))
      assert Enum.any?(Catalog.list_merch_items(), &(&1.id == lino.id))
      assert Enum.any?(Catalog.list_active_merch_items(product_type: "art"), &(&1.id == lino.id))
    end

    test "numbers new variants without duplicates after deletion, reorders, cleans up empty variants, and manages extra images" do
      {:ok, lino} =
        Catalog.create_sticker(%{
          name: "Lino Série",
          product_type: "art",
          unit_price_cents: 1500,
          unique_variants: true,
          image_path: "/images/insantifa.png"
        })

      {:ok, [v1, v2, v3]} =
        Catalog.create_variants_for_sticker(lino, [
          "/images/insantifa.png",
          "/images/hero_logo.png",
          "/images/stickers/phoenix.svg"
        ])

      assert [v1.label, v2.label, v3.label] == ["Tirage #1", "Tirage #2", "Tirage #3"]

      # Supprime #2 -> ajouter un nouveau tirage doit créer #4 (pas de doublon #3)
      {:ok, _} = Catalog.delete_variant(v2)

      {:ok, [v4]} = Catalog.create_variants_for_sticker(lino, ["/images/stickers/hex.svg"])
      assert v4.label == "Tirage #4"

      # Réordonnancement : monter v4 puis redescendre
      assert {:ok, :moved} = Catalog.move_variant(v4, :up)
      reloaded = Catalog.get_sticker!(lino.id)
      assert Enum.map(reloaded.variants, & &1.id) == [v1.id, v4.id, v3.id]

      assert {:ok, :moved} = Catalog.move_variant(v4, :down)
      reloaded2 = Catalog.get_sticker!(lino.id)
      assert Enum.map(reloaded2.variants, & &1.id) == [v1.id, v3.id, v4.id]

      # Supprimer tous les tirages repasse proprement l'item en épuisé (unique_variants: false, stock: 0)
      {:ok, _} = Catalog.delete_variant(v1)
      {:ok, _} = Catalog.delete_variant(v3)
      {:ok, _} = Catalog.delete_variant(v4)

      empty_lino = Catalog.get_sticker!(lino.id)
      assert empty_lino.unique_variants == false
      assert empty_lino.stock_quantity == 0
      assert Sticker.out_of_stock?(empty_lino)

      # Ajout et suppression de photos supplémentaires
      {:ok, with_extras} =
        Catalog.add_extra_images(empty_lino, ["/images/stickers/elixir.svg"])

      assert with_extras.extra_images == ["/images/stickers/elixir.svg"]

      {:ok, without_extras} =
        Catalog.remove_extra_image(with_extras, "/images/stickers/elixir.svg")

      assert without_extras.extra_images == []
    end

    test "delete_sticker/1 follows Option A: blocks active orders, allows deletion on fulfilled/cancelled (and printed stickers), and snapshots order_items" do
      {:ok, s1} =
        Catalog.create_sticker(%{
          name: "Sticker Option A",
          unit_price_cents: 20,
          image_path: "/images/stickers/phoenix.svg",
          width_mm: 60,
          height_mm: 60
        })

      {:ok, s2} =
        Catalog.create_sticker(%{
          name: "Sticker Second",
          unit_price_cents: 20,
          image_path: "/images/stickers/hex.svg",
          width_mm: 60,
          height_mm: 60
        })

      {:ok, lino} =
        Catalog.create_sticker(%{
          name: "Lino Option A",
          product_type: "art",
          unit_price_cents: 1500,
          unit_cost_cents: 300,
          unique_variants: true,
          image_path: "/images/insantifa.png"
        })

      {:ok, [v1]} = Catalog.create_variants_for_sticker(lino, ["/images/insantifa.png"])

      {:ok, order} =
        StickerShop.Orders.create_order(
          %{customer_name: "Alice", customer_email: "alice@example.com"},
          [
            %{sticker_id: s1.id, quantity: 1},
            %{sticker_id: s2.id, quantity: 1},
            %{sticker_id: lino.id, variant_id: v1.id, quantity: 1}
          ]
        )

      # En attente (:pending) : bloque les deux
      assert {:error, {:active_orders, 1}} = Catalog.delete_sticker(s1)
      assert {:error, {:active_orders, 1}} = Catalog.delete_sticker(lino)

      # Imprimée/Prête (:printed) : sticker débloqué, merch toujours bloqué (Option A)
      {:ok, printed_order} = StickerShop.Orders.update_order_status(order, :printed)
      assert {:ok, _} = Catalog.delete_sticker(s1)
      assert {:error, {:active_orders, 1}} = Catalog.delete_sticker(lino)

      # Livrée (:fulfilled) : merch débloqué + suppression de s2 dans la même commande (pas de conflit unique index)
      {:ok, _fulfilled_order} = StickerShop.Orders.update_order_status(printed_order, :fulfilled)
      assert {:ok, _} = Catalog.delete_sticker(s2)
      assert {:ok, _} = Catalog.delete_sticker(lino)

      reloaded = StickerShop.Orders.get_order!(order.id)
      assert length(reloaded.order_items) == 3

      lino_oi = Enum.find(reloaded.order_items, &(&1.sticker_name == "Lino Option A"))
      assert lino_oi.sticker_id == nil
      assert lino_oi.sticker == nil
      assert lino_oi.product_type == "art"
      assert lino_oi.unit_cost_cents == 300
      assert lino_oi.variant_image_path == nil
      assert StickerShop.Orders.OrderItem.deleted_product?(lino_oi)
      assert StickerShop.Orders.OrderItem.image_path(lino_oi) == nil
    end
  end

  describe "formats" do
    alias StickerShop.Catalog.Formats

    test "calculates correct price according to base price and format" do
      # Base 20c (classique)
      assert Formats.price_for(20, "small_4x4") == 15
      assert Formats.price_for(20, "standard_6x6") == 20
      assert Formats.price_for(20, "medium_10x10") == 50
      assert Formats.price_for(20, "large_14x14") == 100
      assert Formats.price_for(20, "poster_a4") == 250

      # Base 30c (shiny)
      assert Formats.price_for(30, "small_4x4") == 23
      assert Formats.price_for(30, "standard_6x6") == 30
      assert Formats.price_for(30, "medium_10x10") == 70
      assert Formats.price_for(30, "large_14x14") == 130
      assert Formats.price_for(30, "poster_a4") == 250

      # Autre tarif (ex: 200c -> 150c en Petit)
      assert Formats.price_for(200, "small_4x4") == 150

      assert Formats.min_price_for_sticker(%{
               unit_price_cents: 20,
               width_mm: 60,
               height_mm: 60,
               single_size_only: false
             }) == 15

      assert Formats.min_price_for_sticker(%{
               unit_price_cents: 20,
               width_mm: 60,
               height_mm: 60,
               single_size_only: true
             }) == 20
    end

    test "derives proportional formats for custom non-square stickers and respects single_size_only" do
      # Carré 60×60 standard : garde les 5 formats (Petit 4×4 en premier)
      square_formats =
        Formats.for_sticker(%{width_mm: 60, height_mm: 60, single_size_only: false})

      assert length(square_formats) == 5
      assert hd(square_formats).id == "small_4x4"
      assert hd(square_formats).dimensions_label == "4×4 cm"
      assert Formats.dimensions_for(%{width_mm: 60, height_mm: 60}, "poster_a4") == {190, 270}

      # Bandeau rectangulaire 120×30 mm : déclinaison proportionnelle avec Petit (8×2 cm) + déduplication du poster identique
      banner_formats =
        Formats.for_sticker(%{width_mm: 120, height_mm: 30, single_size_only: false})

      assert Enum.map(banner_formats, & &1.id) == [
               "small_4x4",
               "standard_6x6",
               "medium_10x10",
               "large_14x14"
             ]

      assert Enum.map(banner_formats, & &1.dimensions_label) == [
               "8×2 cm",
               "12×3 cm",
               "20×5 cm",
               "27×6,8 cm"
             ]

      # Très petit sticker 18×18 mm : omet le format Petit (< 15 mm) mais garde Standard
      tiny_formats = Formats.for_sticker(%{width_mm: 18, height_mm: 18, single_size_only: false})
      refute Enum.any?(tiny_formats, &(&1.id == "small_4x4"))
      assert hd(tiny_formats).id == "standard_6x6"

      # Option single_size_only : un seul format taille unique
      single = Formats.for_sticker(%{width_mm: 120, height_mm: 30, single_size_only: true})

      assert [%{id: "standard_6x6", label: "Taille unique", width_mm: 120, height_mm: 30}] =
               single
    end

    test "supports proportional custom sizes (custom_<mm>mm) with A4 clamping and 15c minimum pricing" do
      alias StickerShop.Catalog.Formats

      assert Formats.custom_format_id(80) == "custom_80mm"
      assert {:ok, 80} = Formats.parse_custom_format_id("custom_80mm")
      assert :error = Formats.parse_custom_format_id("custom_10mm")
      assert :error = Formats.parse_custom_format_id("standard_6x6")

      square = %Sticker{
        unit_price_cents: 20,
        width_mm: 60,
        height_mm: 60,
        single_size_only: false
      }

      rect = %Sticker{unit_price_cents: 20, width_mm: 120, height_mm: 60, single_size_only: false}
      shiny = %Sticker{unit_price_cents: 30, width_mm: 60, height_mm: 60, single_size_only: false}
      single = %Sticker{unit_price_cents: 40, width_mm: 90, height_mm: 50, single_size_only: true}

      # Square 60x60 custom dimensions & bounds
      assert Formats.custom_bounds_for_sticker(square) == %{
               min_mm: 20,
               max_mm: 190,
               default_mm: 80
             }

      fmt_80 = Formats.get_for_sticker(square, "custom_80mm")
      assert fmt_80.width_mm == 80
      assert fmt_80.height_mm == 80
      assert fmt_80.dimensions_label == "8×8 cm"
      assert fmt_80.short_label == "Sur-mesure"

      # Rectangle 2:1 preserves aspect ratio and allows up to 270mm longest side (27x13.5 cm <= 19x27 A4)
      assert Formats.custom_bounds_for_sticker(rect) == %{
               min_mm: 20,
               max_mm: 270,
               default_mm: 80
             }

      fmt_rect = Formats.get_for_sticker(rect, "custom_100mm")
      assert fmt_rect.width_mm == 100
      assert fmt_rect.height_mm == 50
      assert fmt_rect.dimensions_label == "10×5 cm"

      # Clamps oversized request to A4 max_mm for square (190mm)
      fmt_huge = Formats.get_for_sticker(square, "custom_260mm")
      assert fmt_huge.width_mm == 190
      assert fmt_huge.height_mm == 190

      # single_size_only ignores custom format
      assert Formats.get_for_sticker(single, "custom_100mm").id == "standard_6x6"

      # Proportional surface pricing: 15c up to 40mm, then at least base price (20c) above 40mm
      assert Formats.price_for_sticker(square, "custom_30mm") == 15
      assert Formats.price_for_sticker(square, "custom_40mm") == 15
      assert Formats.price_for_sticker(square, "custom_45mm") == 20
      assert Formats.price_for_sticker(square, "custom_50mm") == 20
      assert Formats.price_for_sticker(square, "custom_55mm") == 20
      assert Formats.price_for_sticker(square, "custom_60mm") == 20
      assert Formats.price_for_sticker(square, "custom_70mm") == 25
      assert Formats.price_for_sticker(square, "custom_80mm") == 30
      assert Formats.price_for_sticker(square, "custom_100mm") == 50
      assert Formats.price_for_sticker(square, "custom_120mm") == 70
      assert Formats.price_for_sticker(square, "custom_140mm") == 100
      assert Formats.price_for_sticker(square, "custom_190mm") == 180

      # Scales linearly with sticker base price (30c = 1.5x of 20c)
      assert Formats.price_for_sticker(shiny, "custom_40mm") == 23
      assert Formats.price_for_sticker(shiny, "custom_50mm") == 30
      assert Formats.price_for_sticker(shiny, "custom_100mm") == 75
      # Rect 4x2cm -> 15c, 5x2.5cm -> 20c, 10x5cm = 50cm2 -> 25c
      assert Formats.price_for_sticker(rect, "custom_40mm") == 15
      assert Formats.price_for_sticker(rect, "custom_50mm") == 20
      assert Formats.price_for_sticker(rect, "custom_100mm") == 25

      # Merch and single_size_only must ignore raw format_id overrides (e.g. "poster_a4" or "small_4x4")
      merch = %Sticker{
        product_type: "merch",
        unit_price_cents: 2500,
        width_mm: 200,
        height_mm: 200,
        single_size_only: true
      }

      assert Formats.price_for_sticker(merch, "poster_a4") == 2500
      assert Formats.price_for_sticker(merch, "small_4x4") == 2500
      assert Formats.price_for_sticker(single, "poster_a4") == 40
      assert Formats.price_for_sticker(single, "small_4x4") == 40
    end
  end

  describe "security and validation regressions" do
    test "Sticker.changeset/2 rejects invalid product_type" do
      cs =
        Sticker.changeset(%Sticker{}, %{
          name: "Bad Type",
          product_type: "invalid_type",
          unit_price_cents: 100,
          image_path: "/images/stickers/phoenix.svg",
          width_mm: 60,
          height_mm: 60
        })

      refute cs.valid?
      assert errors_on(cs).product_type != []
    end

    test "ensure_default_categories/0 hashes bicus password and BICUS_PASSWORD only applies to default password" do
      alias StickerShop.Catalog.Category
      alias StickerShop.Security.PasswordHasher

      prev = System.get_env("BICUS_PASSWORD")

      on_exit(fn ->
        if prev,
          do: System.put_env("BICUS_PASSWORD", prev),
          else: System.delete_env("BICUS_PASSWORD")
      end)

      System.put_env("BICUS_PASSWORD", "env-secret-99")
      StickerShop.Repo.delete_all(from c in Category, where: c.slug == "bicus")
      :ok = Catalog.ensure_default_categories()

      bicus = Catalog.get_category_by_slug("bicus")
      assert PasswordHasher.hashed?(bicus.password)
      assert Category.valid_password?(bicus, "env-secret-99")

      # Once admin changes password in DB, env password must no longer bypass it
      {:ok, updated} = Catalog.update_category(bicus, %{password: "custom-admin-pwd"})
      assert Category.valid_password?(updated, "custom-admin-pwd")
      refute Category.valid_password?(updated, "env-secret-99")
    end
  end

  describe "image_optimizer" do
    alias StickerShop.Catalog.ImageOptimizer

    test "optimizes a large PNG down to max dimensions" do
      tmp_src = Path.join(System.tmp_dir!(), "test_large.png")
      tmp_dst = Path.join(System.tmp_dir!(), "test_optimized.png")

      # Crée une image 2000x2000
      {:ok, img} = Image.new(2000, 2000, color: :blue)
      Image.write(img, tmp_src)

      assert {:ok, ^tmp_dst} = ImageOptimizer.optimize(tmp_src, tmp_dst, max_dimension: 800)
      assert File.exists?(tmp_dst)

      {:ok, opt_img} = Image.open(tmp_dst)
      {w, h, _} = Image.shape(opt_img)
      assert w <= 800
      assert h <= 800

      # Vérifie que la miniature WebP a également été générée automatiquement
      expected_thumb = Path.join(System.tmp_dir!(), "thumb_test_optimized.webp")
      assert File.exists?(expected_thumb)
      {:ok, thumb_img} = Image.open(expected_thumb)
      {tw, th, _} = Image.shape(thumb_img)
      assert tw <= 360
      assert th <= 360

      File.rm(tmp_src)
      File.rm(tmp_dst)
      File.rm(expected_thumb)
    end

    test "preserves SVG files without modification" do
      tmp_svg_src = Path.join(System.tmp_dir!(), "test.svg")
      tmp_svg_dst = Path.join(System.tmp_dir!(), "test_out.svg")

      File.write!(tmp_svg_src, "<svg viewBox='0 0 10 10'><circle cx='5' cy='5' r='5'/></svg>")
      assert {:ok, ^tmp_svg_dst} = ImageOptimizer.optimize(tmp_svg_src, tmp_svg_dst)
      assert File.read!(tmp_svg_dst) == File.read!(tmp_svg_src)

      File.rm(tmp_svg_src)
      File.rm(tmp_svg_dst)
    end

    test "detect_trimmed_dimensions/1 returns real content dimensions excluding transparent padding" do
      tmp_padded =
        Path.join(System.tmp_dir!(), "test_trim_detect_#{System.unique_integer([:positive])}.png")

      on_exit(fn -> File.rm(tmp_padded) end)

      {:ok, bg} = Image.new(300, 200, color: [0, 0, 0, 0])
      {:ok, banner} = Image.new(240, 60, color: [10, 20, 30, 255])
      {:ok, composed} = Image.compose(bg, banner, x: 30, y: 70)
      {:ok, _} = Image.write(composed, tmp_padded)

      assert {:ok, {240, 60}} = ImageOptimizer.detect_trimmed_dimensions(tmp_padded)
    end
  end
end
