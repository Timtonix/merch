defmodule StickerShopWeb.Admin.OrderLiveTest do
  use StickerShopWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias StickerShop.Catalog
  alias StickerShop.Orders

  setup do
    {:ok, sticker} =
      Catalog.create_sticker(%{
        name: "Phoenix",
        unit_price_cents: 200,
        image_path: "/images/stickers/phoenix.svg",
        width_mm: 60,
        height_mm: 60
      })

    {:ok, order1} =
      Orders.create_order(
        %{customer_name: "Alice", customer_email: "alice@example.com"},
        [%{sticker_id: sticker.id, quantity: 3}]
      )

    {:ok, order2} =
      Orders.create_order(
        %{customer_name: "Bob", customer_email: "bob@example.com"},
        [%{sticker_id: sticker.id, quantity: 9}]
      )

    %{sticker: sticker, order1: order1, order2: order2}
  end

  test "blocks unauthenticated access with 401 Unauthorized", %{conn: conn} do
    conn = get(conn, ~p"/admin")
    assert response(conn, 401)
  end

  test "mounts and displays orders and print banner with valid auth", %{
    conn: conn,
    order1: order1,
    order2: order2
  } do
    conn = admin_conn(conn)
    {:ok, view, _html} = live(conn, ~p"/admin")

    assert has_element?(view, "#print-summary-banner")
    assert has_element?(view, "#summary-pending-orders", "2")
    assert has_element?(view, "#summary-pending-stickers", "12")
    assert has_element?(view, "#summary-estimated-pages", "1")
    assert has_element?(view, "#order-card-#{order1.id}")
    assert has_element?(view, "#order-card-#{order2.id}")
    assert has_element?(view, "#print-all-btn")
  end

  test "marks all pending orders as printed", %{conn: conn, order1: order1, order2: order2} do
    conn = admin_conn(conn)
    {:ok, view, _html} = live(conn, ~p"/admin")

    view |> element("#mark-all-printed-btn") |> render_click()

    assert Orders.get_order!(order1.id).status == :printed
    assert Orders.get_order!(order2.id).status == :printed

    assert has_element?(view, "#summary-pending-orders", "0")
    assert has_element?(view, "#orders-empty")
  end

  test "switches to catalog tab and toggles sticker active status", %{
    conn: conn,
    sticker: sticker
  } do
    conn = admin_conn(conn)
    {:ok, view, _html} = live(conn, ~p"/admin")

    view |> element("#tab-stickers-btn") |> render_click()

    assert has_element?(view, "#new-sticker-form")
    assert has_element?(view, "#admin-sticker-tile-#{sticker.id}")

    view |> element("#admin-sticker-tile-#{sticker.id}") |> render_click()
    assert has_element?(view, "#admin-sticker-modal", "Actif")

    view |> element("#toggle-sticker-#{sticker.id}") |> render_click()

    assert has_element?(view, "#admin-sticker-modal", "Inactif")
    assert has_element?(view, "#admin-sticker-#{sticker.id}", "Inactif")
    assert Catalog.get_sticker!(sticker.id).active == false
  end

  test "updates individual order status, searches orders, and renders clean French badges + overflow menu",
       %{conn: conn, order1: order1, order2: order2} do
    conn = admin_conn(conn)
    {:ok, view, html} = live(conn, ~p"/admin")

    refute html =~ "(pending)"
    assert has_element?(view, "#order-actions-menu-#{order1.id}")
    assert has_element?(view, "#download-order-#{order1.id}-pdf-btn")
    assert has_element?(view, "#print-order-#{order1.id}-btn")

    # Recherche par nom ou #ID
    view
    |> form("#admin-order-search-form", %{"query" => "##{order2.id}"})
    |> render_change()

    assert has_element?(view, "#order-card-#{order2.id}")
    refute has_element?(view, "#order-card-#{order1.id}")

    view |> element("#clear-order-search-btn") |> render_click()
    assert has_element?(view, "#order-card-#{order1.id}")

    # Order 1 has pending status -> click #mark-printed-#{order1.id}
    view
    |> element("#mark-printed-#{order1.id}")
    |> render_click()

    assert Orders.get_order!(order1.id).status == :printed
  end

  test "resends order email from admin card", %{conn: conn, order1: order1} do
    conn = admin_conn(conn)
    {:ok, view, _html} = live(conn, ~p"/admin")

    view
    |> element("#resend-email-#{order1.id}")
    |> render_click()

    assert render(view) =~
             "Email (confirmation) renvoyé à #{order1.customer_email} pour la commande ##{order1.id}."
  end

  @valid_png_binary <<137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1, 0,
                      0, 0, 1, 8, 6, 0, 0, 0, 31, 21, 196, 137, 0, 0, 0, 10, 73, 68, 65, 84, 120,
                      156, 99, 0, 1, 0, 0, 5, 0, 1, 13, 10, 45, 180, 0, 0, 0, 0, 73, 69, 78, 68,
                      174, 66, 96, 130>>

  test "uploads a new sticker and adds it to the catalog", %{conn: conn} do
    conn = admin_conn(conn)
    {:ok, view, _html} = live(conn, ~p"/admin")

    view |> element("#tab-stickers-btn") |> render_click()

    image =
      file_input(view, "#new-sticker-form", :sticker_image, [
        %{
          name: "logo_community.png",
          content: @valid_png_binary,
          type: "image/png"
        }
      ])

    render_upload(image, "logo_community.png")

    view
    |> form("#new-sticker-form",
      new_sticker: %{
        "name" => "Super Logo Community",
        "price_euros" => "4.50",
        "width_mm" => "60",
        "height_mm" => "60"
      }
    )
    |> render_submit()

    assert render(view) =~ "Super Logo Community"
    assert render(view) =~ "4,50 €"

    # Verifies it is saved in database
    assert [new_sticker | _] =
             Catalog.list_stickers() |> Enum.filter(&(&1.name == "Super Logo Community"))

    assert new_sticker.unit_price_cents == 450
    assert new_sticker.width_mm == 60
    assert new_sticker.height_mm == 60
    assert new_sticker.category == "general"
    assert String.starts_with?(new_sticker.image_path, "/uploads/stickers/")
  end

  test "uploads a bicus sticker and displays category badge", %{conn: conn} do
    conn = admin_conn(conn)
    {:ok, view, _html} = live(conn, ~p"/admin")

    view |> element("#tab-stickers-btn") |> render_click()

    image =
      file_input(view, "#new-sticker-form", :sticker_image, [
        %{
          name: "visage_team.png",
          content: @valid_png_binary,
          type: "image/png"
        }
      ])

    render_upload(image, "visage_team.png")

    view
    |> form("#new-sticker-form",
      new_sticker: %{
        "name" => "Visage Equipe",
        "category" => "bicus",
        "price_euros" => "0.30",
        "width_mm" => "60",
        "height_mm" => "60"
      }
    )
    |> render_submit()

    assert render(view) =~ "Visage Equipe"
    assert render(view) =~ "Bicus 🔒"

    assert [new_sticker] =
             Catalog.list_stickers() |> Enum.filter(&(&1.name == "Visage Equipe"))

    assert new_sticker.category == "bicus"
  end

  test "updates category on existing sticker after import", %{conn: conn, sticker: sticker} do
    conn = admin_conn(conn)
    {:ok, view, _html} = live(conn, ~p"/admin")

    view |> element("#tab-stickers-btn") |> render_click()

    # Le sticker est initialement en catégorie general
    assert Catalog.get_sticker!(sticker.id).category == "general"

    # Ouverture de la popup de gestion du sticker
    view |> element("#admin-sticker-tile-#{sticker.id}") |> render_click()
    assert has_element?(view, "#admin-sticker-modal")

    assert has_element?(
             view,
             ~s(#admin-copy-sticker-link[data-share-path="/s/#{sticker.share_token}"])
           )

    # Passage en Bicus
    view |> element("#sticker-#{sticker.id}-cat-bicus") |> render_click()
    assert Catalog.get_sticker!(sticker.id).category == "bicus"
    assert render(view) =~ "Catégorie de « #{sticker.name} » mise à jour : Bicus 🔒."

    # Retour en Général
    view |> element("#sticker-#{sticker.id}-cat-general") |> render_click()
    assert Catalog.get_sticker!(sticker.id).category == "general"
    assert render(view) =~ "Catégorie de « #{sticker.name} » mise à jour : Général."
  end

  test "deletes a sticker and removes its image from disk", %{conn: conn} do
    conn = admin_conn(conn)
    {:ok, view, _html} = live(conn, ~p"/admin")

    view |> element("#tab-stickers-btn") |> render_click()

    image =
      file_input(view, "#new-sticker-form", :sticker_image, [
        %{
          name: "to_delete.png",
          content: @valid_png_binary,
          type: "image/png"
        }
      ])

    render_upload(image, "to_delete.png")

    view
    |> form("#new-sticker-form",
      new_sticker: %{
        "name" => "Sticker To Delete",
        "price_euros" => "0.20",
        "width_mm" => "60",
        "height_mm" => "60"
      }
    )
    |> render_submit()

    assert [created] =
             Catalog.list_stickers() |> Enum.filter(&(&1.name == "Sticker To Delete"))

    source_path =
      Path.expand(Path.join("priv/static/uploads/stickers", Path.basename(created.image_path)))

    assert File.exists?(source_path)

    view |> element("#admin-sticker-tile-#{created.id}") |> render_click()
    view |> element("#delete-sticker-#{created.id}") |> render_click()

    refute has_element?(view, "#admin-sticker-modal")
    assert render(view) =~ "Sticker supprimé du catalogue."
    assert is_nil(Catalog.get_sticker(created.id))
    refute File.exists?(source_path)
  end

  test "creates and deletes custom categories from admin catalog tab", %{
    conn: conn,
    sticker: sticker
  } do
    conn = admin_conn(conn)
    {:ok, view, _html} = live(conn, ~p"/admin")

    view |> element("#tab-stickers-btn") |> render_click()

    # Crée une nouvelle catégorie protégée "Collectif"
    view
    |> form("#new-category-form",
      new_category: %{
        "name" => "Collectif",
        "password" => "code123"
      }
    )
    |> render_submit()

    assert render(view) =~ "Catégorie « Collectif » (privée 🔒) créée !"
    assert has_element?(view, "#admin-category-collectif")

    # Ouvre le sticker en popup et l'assigne à cette nouvelle catégorie
    view |> element("#admin-sticker-tile-#{sticker.id}") |> render_click()
    view |> element("#sticker-#{sticker.id}-cat-collectif") |> render_click()
    assert Catalog.get_sticker!(sticker.id).category == "collectif"

    # Supprime la catégorie "Collectif" -> le sticker revient en "general"
    view |> element("#delete-category-collectif") |> render_click()
    refute has_element?(view, "#admin-category-collectif")
    assert Catalog.get_sticker!(sticker.id).category == "general"
  end

  test "uploads, toggles and deletes a bonus sticker from admin catalog tab", %{conn: conn} do
    conn = admin_conn(conn)
    {:ok, view, _html} = live(conn, ~p"/admin")

    view |> element("#tab-stickers-btn") |> render_click()
    assert has_element?(view, "#bonus-stickers-card")
    assert render(view) =~ "Insantifa"

    image =
      file_input(view, "#new-bonus-sticker-form", :bonus_image, [
        %{
          name: "mini_bonus.png",
          content: @valid_png_binary,
          type: "image/png"
        }
      ])

    render_upload(image, "mini_bonus.png")

    view
    |> form("#new-bonus-sticker-form",
      new_bonus: %{
        "name" => "Mini Bandeau Test",
        "width_mm" => "70",
        "height_mm" => "20"
      }
    )
    |> render_submit()

    assert render(view) =~ "Mini Bandeau Test"

    assert [created] =
             Catalog.list_bonus_stickers() |> Enum.filter(&(&1.name == "Mini Bandeau Test"))

    assert created.width_mm == 70
    assert created.height_mm == 20
    assert created.active == true

    # Toggle actif -> inactif
    view |> element("#toggle-bonus-#{created.id}") |> render_click()
    assert Catalog.get_bonus_sticker!(created.id).active == false

    # Suppression
    view |> element("#delete-bonus-#{created.id}") |> render_click()
    assert is_nil(Catalog.get_bonus_sticker(created.id))
  end

  test "edits price, name, dimensions, single_size_only and tags on existing sticker via popup modal and detects upload ratio",
       %{conn: conn, sticker: sticker} do
    conn = admin_conn(conn)
    {:ok, view, _html} = live(conn, ~p"/admin")

    view |> element("#tab-stickers-btn") |> render_click()

    # 1. Auto-détection du ratio (Option B ~36 cm²) + raccourcis grand côté lors d'un upload
    render_hook(view, "detect_image_ratio", %{"width" => 800, "height" => 400})
    assert render(view) =~ "Ratio détecté : 2.0:1"

    assert has_element?(
             view,
             ~s(#new-sticker-form input[name="new_sticker[width_mm]"][value="85"])
           )

    assert has_element?(
             view,
             ~s(#new-sticker-form input[name="new_sticker[height_mm]"][value="42"])
           )

    # Raccourci "6 cm" -> 60×30 mm
    view |> element("#new-size-preset-60") |> render_click()

    assert has_element?(
             view,
             ~s(#new-sticker-form input[name="new_sticker[width_mm]"][value="60"])
           )

    assert has_element?(
             view,
             ~s(#new-sticker-form input[name="new_sticker[height_mm]"][value="30"])
           )

    # Bandeau 4:1 (1200×300 -> 120×30 mm)
    render_hook(view, "detect_image_ratio", %{"width" => 1200, "height" => 300})
    assert render(view) =~ "Ratio détecté : 4.0:1"

    assert has_element?(
             view,
             ~s(#new-sticker-form input[name="new_sticker[width_mm]"][value="120"])
           )

    assert has_element?(
             view,
             ~s(#new-sticker-form input[name="new_sticker[height_mm]"][value="30"])
           )

    # Modification manuelle de la largeur avec "Conserver les proportions" actif -> ajuste la hauteur
    view
    |> form("#new-sticker-form",
      new_sticker: %{
        "width_mm" => "160",
        "height_mm" => "30",
        "keep_ratio" => "true"
      }
    )
    |> render_change()

    assert has_element?(
             view,
             ~s(#new-sticker-form input[name="new_sticker[height_mm]"][value="40"])
           )

    # 2. Test des raccourcis de taille dans le popup d'édition sur un sticker rectangulaire 120×60 mm
    {:ok, rect_sticker} =
      Catalog.create_sticker(%{
        name: "Bandeau Rect",
        unit_price_cents: 20,
        image_path: "/images/nonexistent_rect_2x1.png",
        width_mm: 120,
        height_mm: 60
      })

    {:ok, view_rect, _html} = live(conn, ~p"/admin")
    view_rect |> element("#tab-stickers-btn") |> render_click()
    view_rect |> element("#admin-sticker-tile-#{rect_sticker.id}") |> render_click()

    view_rect |> element("#edit-size-preset-80") |> render_click()

    assert has_element?(
             view_rect,
             ~s(#edit-sticker-form-#{rect_sticker.id} input[name="edit_sticker[width_mm]"][value="80"])
           )

    assert has_element?(
             view_rect,
             ~s(#edit-sticker-form-#{rect_sticker.id} input[name="edit_sticker[height_mm]"][value="40"])
           )

    view_rect |> element("#edit-size-preset-60") |> render_click()

    assert has_element?(
             view_rect,
             ~s(#edit-sticker-form-#{rect_sticker.id} input[name="edit_sticker[width_mm]"][value="60"])
           )

    assert has_element?(
             view_rect,
             ~s(#edit-sticker-form-#{rect_sticker.id} input[name="edit_sticker[height_mm]"][value="30"])
           )

    # 3. Ouverture de la popup de gestion sur le sticker principal et soumission complète
    view |> element("#admin-sticker-tile-#{sticker.id}") |> render_click()
    assert has_element?(view, "#admin-sticker-modal")
    assert has_element?(view, "#edit-sticker-form-#{sticker.id}")

    view
    |> form("#edit-sticker-form-#{sticker.id}",
      edit_sticker: %{
        "name" => "Phoenix V2",
        "price_euros" => "0.45",
        "width_mm" => "120",
        "height_mm" => "35",
        "single_size_only" => "true",
        "tags" => "militant, luttes"
      }
    )
    |> render_submit()

    refute has_element?(view, "#admin-sticker-modal")
    assert has_element?(view, "#admin-sticker-tile-#{sticker.id}", "Phoenix V2")
    assert has_element?(view, "#admin-sticker-tile-#{sticker.id}", "0,45 €")
    assert has_element?(view, "#admin-sticker-tile-#{sticker.id}", "#militant")

    updated = Catalog.get_sticker!(sticker.id)
    assert updated.name == "Phoenix V2"
    assert updated.unit_price_cents == 45
    assert updated.width_mm == 120
    assert updated.height_mm == 35
    assert updated.single_size_only == true
    assert updated.tags == ["militant", "luttes"]

    # Recherche dans la grille admin par tag
    view
    |> form("#admin-sticker-search-form", %{"query" => "luttes"})
    |> render_change()

    assert has_element?(view, "#admin-sticker-tile-#{sticker.id}")
  end

  test "tracks payment status, payment method and filters unpaid orders in admin dashboard", %{
    conn: conn,
    order1: order1,
    order2: order2
  } do
    conn = admin_conn(conn)
    {:ok, view, _html} = live(conn, ~p"/admin")

    # 3 * 2,00 € = 6,00 € et 9 * 2,00 € = 18,00 € -> 24,00 € à encaisser au départ
    assert has_element?(view, "#payment-summary-banner")
    assert has_element?(view, "#summary-paid-amount", "0,00 €")
    assert has_element?(view, "#summary-unpaid-amount", "24,00 €")

    # Valide le paiement de la commande 1 et règle le moyen sur Wero
    view |> element("#toggle-paid-#{order1.id}") |> render_click()
    view |> element("#order-#{order1.id}-method-wero") |> render_click()

    assert has_element?(view, "#toggle-paid-#{order1.id}", "Payé ✓")
    assert has_element?(view, "#summary-paid-amount", "6,00 €")
    assert has_element?(view, "#summary-unpaid-amount", "18,00 €")

    o1_db = Orders.get_order!(order1.id)
    assert o1_db.paid == true
    assert o1_db.payment_method == "wero"

    # Filtre "À encaisser" -> ne montre plus que order2
    view |> element("#filter-status-unpaid") |> render_click()
    refute has_element?(view, "#order-card-#{order1.id}")
    assert has_element?(view, "#order-card-#{order2.id}")

    # Filtre "Payées" -> ne montre plus que order1
    view |> element("#filter-status-paid") |> render_click()
    assert has_element?(view, "#order-card-#{order1.id}")
    refute has_element?(view, "#order-card-#{order2.id}")
  end

  test "creates, toggles and deletes progressive volume promos and promo codes", %{
    conn: conn,
    sticker: sticker
  } do
    alias StickerShop.Promotions

    conn = admin_conn(conn)
    {:ok, view, _html} = live(conn, ~p"/admin")

    view |> element("#tab-promos-btn") |> render_click()
    assert has_element?(view, "#new-promo-form")

    # 1. Tarif dégressif automatique par tag (#militant) avec preset 5 / 10 / 20
    view |> element("#preset-progressive-tiers-btn") |> render_click()

    view
    |> form("#new-promo-form",
      new_promo: %{
        "name" => "Tarif Militant",
        "auto_apply" => "true",
        "scope_type" => "tag",
        "target_tag" => "militant"
      }
    )
    |> render_submit()

    assert render(view) =~ "Offre « Tarif Militant » (Automatique) créée !"
    assert [auto_promo] = Promotions.list_promotions()
    assert auto_promo.auto_apply == true
    assert auto_promo.target_tag == "militant"
    assert has_element?(view, "#admin-promo-#{auto_promo.id}", "5+ → -20%")
    assert has_element?(view, "#admin-promo-#{auto_promo.id}", "10+ → -35%")
    assert has_element?(view, "#admin-promo-#{auto_promo.id}", "20+ → -50%")

    # 2. Code promo ciblant une sélection manuelle de stickers
    view
    |> form("#new-promo-form",
      new_promo: %{
        "name" => "Code Phoenix",
        "auto_apply" => "false",
        "code" => "PHOENIX25",
        "scope_type" => "stickers"
      }
    )
    |> render_change()

    view |> element("#promo-pick-sticker-#{sticker.id}") |> render_click()

    view
    |> form("#new-promo-form",
      new_promo: %{
        "name" => "Code Phoenix",
        "auto_apply" => "false",
        "code" => "PHOENIX25",
        "scope_type" => "stickers",
        "tiers" => %{"0" => %{"min_qty" => "1", "discount_percent" => "25"}}
      }
    )
    |> render_submit()

    assert render(view) =~ "Offre « Code Phoenix » (Code PHOENIX25) créée !"
    code_promo = Promotions.get_active_by_code("PHOENIX25")
    assert code_promo != nil
    assert code_promo.target_sticker_ids == [sticker.id]

    # Toggle actif -> inactif puis suppression
    view |> element("#toggle-promo-#{code_promo.id}") |> render_click()
    assert Promotions.get_promotion!(code_promo.id).active == false

    view |> element("#delete-promo-#{code_promo.id}") |> render_click()
    assert is_nil(Promotions.get_promotion(code_promo.id))
  end

  test "approves and rejects custom sticker publication requests in catalog tab", %{conn: conn} do
    alias StickerShop.Catalog.ImageOptimizer
    alias StickerShop.CustomStickers

    png_uri = "data:image/png;base64," <> Base.encode64(@valid_png_binary)

    {:ok, %{custom_sticker: custom1, sticker: sticker1}} =
      CustomStickers.create_custom_sticker(%{
        "top_text" => "COMMUNAUTE",
        "image_data_url" => png_uri
      })

    {:ok, %{custom_sticker: custom2, sticker: sticker2}} =
      CustomStickers.create_custom_sticker(%{
        "top_text" => "A REFUSER",
        "image_data_url" => png_uri
      })

    on_exit(fn ->
      ImageOptimizer.remove_uploaded_sticker(custom1.source_image_path)
      ImageOptimizer.remove_uploaded_sticker(custom1.rendered_image_path)
      ImageOptimizer.remove_uploaded_sticker(custom2.source_image_path)
      ImageOptimizer.remove_uploaded_sticker(custom2.rendered_image_path)
    end)

    {:ok, _} = CustomStickers.request_publication(custom1.public_token, "bicus")
    {:ok, _} = CustomStickers.request_publication(custom2.public_token, "general")

    conn = admin_conn(conn)
    {:ok, view, _html} = live(conn, ~p"/admin?tab=stickers")

    assert has_element?(view, "#tab-pending-custom-badge", "2")
    assert has_element?(view, "#pending-custom-submissions")
    assert has_element?(view, "#pending-custom-form-#{custom1.id}")
    assert has_element?(view, "#pending-custom-form-#{custom2.id}")

    # Approuve custom1 dans Bicus avec nouveau nom
    view
    |> form("#pending-custom-form-#{custom1.id}", %{
      "name" => "Badge Bicus Communauté",
      "category" => "bicus"
    })
    |> render_submit()

    refute has_element?(view, "#pending-custom-form-#{custom1.id}")
    updated1 = Catalog.get_sticker!(sticker1.id)
    assert updated1.custom == false
    assert updated1.active == true
    assert updated1.category == "bicus"
    assert updated1.name == "Badge Bicus Communauté"

    # Refuse custom2
    view |> element("#reject-custom-#{custom2.id}") |> render_click()
    refute has_element?(view, "#pending-custom-submissions")
    refute has_element?(view, "#tab-pending-custom-badge")
    assert Catalog.get_sticker!(sticker2.id).custom == true
    assert CustomStickers.get_by_token(custom2.public_token).publish_status == "rejected"
  end

  test "displays A4 sheet costs (1.40€) and net profit summary in orders tab", %{
    conn: conn
  } do
    conn = admin_conn(conn)
    {:ok, view, _html} = live(conn, ~p"/admin")

    # Setup already has 12 pending 6x6cm stickers -> 1 A4 sheet (1,40 €), CA 24,00 €, bénéfice 22,60 €
    assert has_element?(view, "#cost-summary-banner")
    assert has_element?(view, "#summary-total-cost", "1,40 €")
    assert has_element?(view, "#summary-pending-cost", "1,40 €")
    assert has_element?(view, "#summary-net-profit", "22,60 €")
  end

  test "creates and edits art/merch pieces with stock and preorder in Galerie & Merch admin tab",
       %{
         conn: conn
       } do
    conn = admin_conn(conn)
    {:ok, view, _html} = live(conn, ~p"/admin")

    view |> element("#tab-merch-btn") |> render_click()
    assert has_element?(view, "#new-merch-form")

    images =
      file_input(view, "#new-merch-form", :merch_images, [
        %{name: "lino1.png", content: @valid_png_binary, type: "image/png"},
        %{name: "lino2.png", content: @valid_png_binary, type: "image/png"}
      ])

    render_upload(images, "lino1.png")
    render_upload(images, "lino2.png")

    view
    |> form("#new-merch-form",
      new_merch: %{
        "name" => "Affiche A3 Test",
        "product_type" => "art",
        "price_euros" => "15.00",
        "unit_cost_euros" => "3.00",
        "stock_quantity" => "5",
        "preorder" => "true",
        "preorder_note" => "Envoi ou remise fin du mois",
        "dimensions_label" => "A3",
        "technique" => "Sérigraphie",
        "edition_label" => "Série /5",
        "description" => "Super affiche"
      }
    )
    |> render_submit()

    assert [created] = Catalog.list_merch_items() |> Enum.filter(&(&1.name == "Affiche A3 Test"))
    assert created.stock_quantity == 5
    assert created.unit_cost_cents == 300
    assert created.preorder == true
    assert length(created.extra_images) == 1
    assert has_element?(view, "#admin-merch-tile-#{created.id}")

    on_exit(fn ->
      StickerShop.Catalog.ImageOptimizer.remove_uploaded_sticker(created.image_path)

      Enum.each(
        created.extra_images,
        &StickerShop.Catalog.ImageOptimizer.remove_uploaded_sticker/1
      )
    end)
  end

  test "creates unique-variants PWYW lino via /admin?tab=merch and manages variants in modal", %{
    conn: conn
  } do
    conn = admin_conn(conn)
    {:ok, view, _html} = live(conn, ~p"/admin?tab=merch")

    images =
      file_input(view, "#new-merch-form", :merch_images, [
        %{name: "tirage_a.png", content: @valid_png_binary, type: "image/png"},
        %{name: "tirage_b.png", content: @valid_png_binary, type: "image/png"}
      ])

    render_upload(images, "tirage_a.png")
    render_upload(images, "tirage_b.png")

    view
    |> form("#new-merch-form",
      new_merch: %{
        "name" => "Lino Unique Test",
        "product_type" => "art",
        "price_euros" => "15.00",
        "unique_variants" => "true",
        "pay_what_you_want" => "true",
        "min_price_euros" => "6.00"
      }
    )
    |> render_submit()

    assert [created] = Catalog.list_merch_items() |> Enum.filter(&(&1.name == "Lino Unique Test"))
    assert created.unique_variants == true
    assert created.pay_what_you_want == true
    assert created.min_price_cents == 600
    assert [v1, v2] = created.variants
    assert has_element?(view, "#admin-merch-tile-#{created.id}", "2/2 tirages")
    assert has_element?(view, "#admin-merch-tile-#{created.id}", "Prix libre")

    # Ouvre la modale et renomme v1 + marque v2 vendu
    view |> element("#admin-merch-tile-#{created.id}") |> render_click()
    assert has_element?(view, "#admin-variants-section")

    view
    |> form("#rename-variant-form-#{v1.id}", label: "Papier Kraft #1")
    |> render_submit()

    view |> element("#toggle-variant-sold-#{v2.id}") |> render_click()

    assert Catalog.get_variant!(v1.id).label == "Papier Kraft #1"
    assert Catalog.get_variant!(v2.id).stock_quantity == 0

    on_exit(fn ->
      StickerShop.Catalog.ImageOptimizer.remove_uploaded_sticker(created.image_path)

      Enum.each(created.variants, fn v ->
        StickerShop.Catalog.ImageOptimizer.remove_uploaded_sticker(v.image_path)
      end)
    end)
  end

  test "supports a dedicated presentation cover image outside unique variants", %{conn: conn} do
    conn = admin_conn(conn)
    {:ok, view, _html} = live(conn, ~p"/admin?tab=merch")

    cover =
      file_input(view, "#new-merch-form", :merch_cover_image, [
        %{name: "cover.png", content: @valid_png_binary, type: "image/png"}
      ])

    images =
      file_input(view, "#new-merch-form", :merch_images, [
        %{name: "tirage_1.png", content: @valid_png_binary, type: "image/png"},
        %{name: "tirage_2.png", content: @valid_png_binary, type: "image/png"}
      ])

    render_upload(cover, "cover.png")
    render_upload(images, "tirage_1.png")
    render_upload(images, "tirage_2.png")

    view
    |> form("#new-merch-form",
      new_merch: %{
        "name" => "Lino Avec Couverture",
        "product_type" => "art",
        "price_euros" => "15.00",
        "unique_variants" => "true"
      }
    )
    |> render_submit()

    assert [created] =
             Catalog.list_merch_items() |> Enum.filter(&(&1.name == "Lino Avec Couverture"))

    assert String.contains?(created.image_path, "merch_cover_")
    assert length(created.variants) == 2
    assert StickerShop.Catalog.Sticker.has_distinct_cover?(created)

    on_exit(fn ->
      StickerShop.Catalog.ImageOptimizer.remove_uploaded_sticker(created.image_path)

      Enum.each(created.variants, fn v ->
        StickerShop.Catalog.ImageOptimizer.remove_uploaded_sticker(v.image_path)
      end)
    end)
  end

  test "merch modal hides sticker categories/dimensions, allows adding variants & cover on existing item, reordering, notes, and extra images",
       %{conn: conn} do
    {:ok, lino} =
      Catalog.create_sticker(%{
        name: "Lino Éditable",
        product_type: "art",
        unit_price_cents: 1500,
        unique_variants: true,
        image_path: "/images/insantifa.png"
      })

    {:ok, [v1]} = Catalog.create_variants_for_sticker(lino, ["/images/insantifa.png"])

    conn = admin_conn(conn)
    {:ok, view, _html} = live(conn, ~p"/admin?tab=merch")

    view |> element("#admin-merch-tile-#{lino.id}") |> render_click()
    assert has_element?(view, "#admin-sticker-modal")

    # Ne doit PAS afficher les catégories stickers, 200x200 mm, Auto-ratio ou Taille unique
    refute has_element?(view, "#sticker-#{lino.id}-cat-general")
    refute has_element?(view, "#auto-ratio-sticker-#{lino.id}")
    refute render(view) =~ "200×200 mm"
    refute render(view) =~ "Taille unique uniquement"

    # Ajout d'un nouveau tirage sur l'item existant (#add-merch-variants-form avec phx-change)
    new_variant =
      file_input(view, "#add-merch-variants-form", :new_variant_images, [
        %{name: "tirage_2.png", content: @valid_png_binary, type: "image/png"}
      ])

    render_upload(new_variant, "tirage_2.png")
    assert has_element?(view, "#submit-new-variants-btn")

    view |> element("#add-merch-variants-form") |> render_submit()
    reloaded = Catalog.get_sticker!(lino.id)
    assert length(reloaded.variants) == 2
    [_, v2] = reloaded.variants
    assert v2.label == "Tirage #2"

    # Mise à jour de la photo de couverture (#update-merch-cover-form)
    cover =
      file_input(view, "#update-merch-cover-form", :edit_merch_cover_image, [
        %{name: "new_cover.png", content: @valid_png_binary, type: "image/png"}
      ])

    render_upload(cover, "new_cover.png")
    assert has_element?(view, "#submit-merch-cover-btn")
    view |> element("#update-merch-cover-form") |> render_submit()
    assert String.contains?(Catalog.get_sticker!(lino.id).image_path, "merch_cover_")

    # Sauvegarde d'une note sur v1 + réordonnancement
    view
    |> form("#rename-variant-form-#{v1.id}", label: "Tirage #1", notes: "Papier coton 300g")
    |> render_submit()

    assert Catalog.get_variant!(v1.id).notes == "Papier coton 300g"

    view |> element("#move-variant-up-#{v2.id}") |> render_click()
    updated = Catalog.get_sticker!(lino.id)
    assert hd(updated.variants).id == v2.id

    on_exit(fn ->
      StickerShop.Catalog.ImageOptimizer.remove_uploaded_sticker(updated.image_path)

      Enum.each(updated.variants, fn v ->
        StickerShop.Catalog.ImageOptimizer.remove_uploaded_sticker(v.image_path)
      end)
    end)
  end

  test "orders tab filters merch & preorders, opens HD variant preview & series comparison, and skips pure-merch orders in A4 batch print",
       %{conn: conn, order1: order1} do
    {:ok, lino} =
      Catalog.create_sticker(%{
        name: "Lino Série Commande",
        product_type: "art",
        unit_price_cents: 1800,
        unique_variants: true,
        preorder: true,
        image_path: "/images/insantifa.png"
      })

    {:ok, [v1, v2]} =
      Catalog.create_variants_for_sticker(lino, [
        "/images/insantifa.png",
        "/images/hero_logo.png"
      ])

    {:ok, merch_order} =
      Orders.create_order(
        %{customer_name: "Camille Art", customer_email: "camille@example.com"},
        [%{sticker_id: lino.id, variant_id: v2.id, quantity: 1}]
      )

    [merch_item] = merch_order.order_items

    conn = admin_conn(conn)
    {:ok, view, _html} = live(conn, ~p"/admin")

    # Filtre Galerie & Merch
    view |> element("#filter-status-merch") |> render_click()
    assert has_element?(view, "#order-card-#{merch_order.id}")
    refute has_element?(view, "#order-card-#{order1.id}")

    # Commande pure merch : bouton "Marquer prête" + pas de lien PDF A4
    assert has_element?(view, "#mark-printed-#{merch_order.id}", "Marquer prête")
    assert has_element?(view, "#mark-fulfilled-direct-#{merch_order.id}")
    refute has_element?(view, "#download-order-#{merch_order.id}-pdf-btn")

    # Clic sur la vignette -> modale d'aperçu HD + comparaison de série
    view |> element("#preview-order-item-#{merch_item.id}") |> render_click()
    assert has_element?(view, "#admin-order-item-preview-modal", "Tirage #2")
    assert has_element?(view, "#order-item-series-comparison", "← COMMANDÉ")
    assert has_element?(view, "#order-item-series-comparison", v1.label)

    view |> element("#close-order-item-preview-btn") |> render_click()
    refute has_element?(view, "#admin-order-item-preview-modal")

    # Filtre Préventes
    view |> element("#filter-status-preorder") |> render_click()
    assert has_element?(view, "#order-card-#{merch_order.id}")

    # Tout marquer imprimé (planche A4) ne doit pas marquer la commande pure merch
    view |> element("#mark-all-printed-btn") |> render_click()
    assert Orders.get_order!(order1.id).status == :printed
    assert Orders.get_order!(merch_order.id).status == :pending
  end

  test "deletes merch item with only cancelled orders from admin modal and displays 'Image non disponible' on order card",
       %{conn: conn} do
    {:ok, lino} =
      Catalog.create_sticker(%{
        name: "Lino Annulable",
        product_type: "art",
        unit_price_cents: 1500,
        stock_quantity: 1,
        image_path: "/images/insantifa.png"
      })

    {:ok, variant} =
      Catalog.create_variant(lino, %{
        label: "Tirage #1",
        stock_quantity: 1,
        image_path: "/images/insantifa.png"
      })

    {:ok, merch_order} =
      Orders.create_order(
        %{customer_name: "Sacha Test", customer_email: "sacha@example.com"},
        [%{sticker_id: lino.id, variant_id: variant.id, quantity: 1}]
      )

    [item] = merch_order.order_items

    conn = admin_conn(conn)
    {:ok, view, _html} = live(conn, ~p"/admin?tab=merch")

    # Commande active (:pending) -> bouton Supprimer désactivé dans la modale
    view |> element("#admin-merch-tile-#{lino.id}") |> render_click()
    assert has_element?(view, "#delete-sticker-#{lino.id}[disabled]")
    assert has_element?(view, "#delete-sticker-#{lino.id}", "1 cmd active")

    # Annule la commande -> suppression devient possible
    {:ok, _} = Orders.update_order_status(merch_order, :cancelled)
    view |> element("#close-admin-sticker-modal-btn") |> render_click()
    view |> element("#admin-merch-tile-#{lino.id}") |> render_click()
    refute has_element?(view, "#delete-sticker-#{lino.id}[disabled]")

    view |> element("#delete-sticker-#{lino.id}") |> render_click()
    refute has_element?(view, "#admin-sticker-modal")
    assert is_nil(Catalog.get_sticker(lino.id))

    # Onglet Commandes -> filtres Annulées et Toutes + aperçu sans crash
    view |> element("#tab-orders-btn") |> render_click()

    view
    |> element(~s(button[phx-click="filter_status"][phx-value-status="cancelled"]))
    |> render_click()

    assert has_element?(view, "#order-card-#{merch_order.id}", "Lino Annulable")
    assert has_element?(view, "#order-card-#{merch_order.id}", "Tirage #1")
    assert has_element?(view, "#order-card-#{merch_order.id}", "Supprimé")

    view
    |> element(~s(button[phx-click="filter_status"][phx-value-status="all"]))
    |> render_click()

    assert has_element?(view, "#order-card-#{merch_order.id}", "Tirage #1")
    assert has_element?(view, "#preview-order-item-#{item.id}", "Image non dispo")

    view |> element("#preview-order-item-#{item.id}") |> render_click()
    assert has_element?(view, "#admin-order-item-preview-modal", "Image non disponible")
  end

  test "AuthHook rejects unauthenticated LiveView session and update_status ignores unknown statuses",
       %{conn: conn, order1: order1} do
    socket = %Phoenix.LiveView.Socket{}

    assert {:halt, redirected} =
             StickerShopWeb.Admin.AuthHook.on_mount(:ensure_admin, %{}, %{}, socket)

    assert {:redirect, %{to: "/"}} = redirected.redirected

    assert {:cont, _} =
             StickerShopWeb.Admin.AuthHook.on_mount(
               :ensure_admin,
               %{},
               %{"admin_authenticated" => true},
               socket
             )

    conn = admin_conn(conn)
    {:ok, view, _html} = live(conn, ~p"/admin")

    render_hook(view, "update_status", %{
      "order_id" => "#{order1.id}",
      "status" => "totally_bogus"
    })

    assert has_element?(view, "#order-card-#{order1.id}")
    assert Orders.get_order!(order1.id).status == :pending
  end

  test "filters postal orders, shows address, updates shipping cost and tracking, and marks shipped",
       %{conn: conn, order1: order1} do
    {:ok, sticker} =
      Catalog.create_sticker(%{
        name: "Sticker Admin Postal",
        unit_price_cents: 100,
        image_path: "/images/stickers/phoenix.svg",
        width_mm: 60,
        height_mm: 60
      })

    {:ok, postal_order} =
      Orders.create_order(
        %{
          customer_name: "Jules Lettre",
          customer_email: "jules@example.com",
          delivery_method: "postal",
          payment_method: "wero",
          shipping_address: "42 rue Nationale",
          shipping_postal_code: "59000",
          shipping_city: "Lille",
          shipping_country: "France"
        },
        [%{sticker_id: sticker.id, quantity: 2}]
      )

    conn = admin_conn(conn)
    {:ok, view, _html} = live(conn, ~p"/admin")

    view |> element("#filter-status-postal") |> render_click()
    assert has_element?(view, "#order-card-#{postal_order.id}")
    refute has_element?(view, "#order-card-#{order1.id}")
    assert has_element?(view, "#order-shipping-address-#{postal_order.id}", "42 rue Nationale")
    assert has_element?(view, "#copy-shipping-address-#{postal_order.id}")

    # Adjust shipping to 100g rate (3,10 €)
    view |> element("#order-#{postal_order.id}-shipping-merch") |> render_click()
    assert Orders.get_order!(postal_order.id).shipping_cents == 310
    assert Orders.get_order!(postal_order.id).total_cents == 510

    # Save tracking number and custom shipping cost
    view
    |> form("#order-tracking-form-#{postal_order.id}",
      shipping_euros: "3.10",
      tracking_number: "SUIVI-987"
    )
    |> render_submit()

    assert Orders.get_order!(postal_order.id).tracking_number == "SUIVI-987"

    # Mark printed then shipped
    view |> element("#mark-printed-#{postal_order.id}") |> render_click()
    assert has_element?(view, "#mark-fulfilled-#{postal_order.id}", "Marquer expédiée")
    view |> element("#mark-fulfilled-#{postal_order.id}") |> render_click()
    assert has_element?(view, "#order-card-#{postal_order.id}", "Expédiée")
    assert Orders.get_order!(postal_order.id).status == :fulfilled
  end
end
