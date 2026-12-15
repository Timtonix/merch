defmodule StickerShopWeb.Shop.GalleryComponents do
  @moduledoc false
  use StickerShopWeb, :html

  import StickerShopWeb.Shop.Helpers

  alias StickerShop.Catalog
  alias StickerShop.Catalog.{Category, Formats, Sticker}

  attr :categories, :any, required: true
  attr :category_counts, :any, required: true
  attr :filtered_sticker_ids, :any, required: true
  attr :grid_density, :any, required: true
  attr :live_action, :any, required: true
  attr :search_query, :any, required: true
  attr :selected_category, :any, required: true
  attr :unlocked_categories, :any, required: true

  def shop_filter_bar(assigns) do
    ~H"""
    <div
      :if={@live_action in [:index, :shared_sticker]}
      class="sticky top-[56px] z-30 w-full max-w-full rounded-2xl border border-zinc-200/80 bg-base-100/90 px-3 py-2.5 shadow-2xs backdrop-blur-md sm:top-[64px] sm:px-4 sm:py-3 dark:border-zinc-800/90"
    >
      <!-- Rail de catégories scrollable horizontalement sur mobile -->
      <div class="flex items-center gap-1.5 overflow-x-auto pb-0.5 no-scrollbar sm:flex-wrap sm:overflow-visible sm:pb-0">
        <button
          id="filter-category-all"
          type="button"
          phx-click="filter_category"
          phx-value-category="all"
          class={[
            "inline-flex shrink-0 items-center gap-1.5 rounded-full border px-3 py-1.5 text-xs font-semibold transition active:scale-95",
            if(@selected_category == "all",
              do:
                "border-zinc-900 bg-zinc-900 text-white shadow-xs dark:border-white dark:bg-white dark:text-zinc-900",
              else:
                "border-zinc-200/90 bg-white text-zinc-700 hover:border-zinc-300 hover:bg-zinc-50 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-300 dark:hover:bg-zinc-800"
            )
          ]}
        >
          <.icon name="hero-squares-2x2" class="size-3.5" />
          <span>Tous</span>
          <span class={[
            "rounded-full px-1.5 py-0.5 text-[10px] font-bold tabular-nums leading-none",
            if(@selected_category == "all",
              do: "bg-white/20 text-white dark:bg-zinc-900/15 dark:text-zinc-900",
              else: "bg-zinc-100 text-zinc-600 dark:bg-zinc-800 dark:text-zinc-300"
            )
          ]}>
            {category_count(@category_counts, "all")}
          </span>
        </button>

        <button
          :for={cat <- @categories}
          id={"filter-category-#{cat.slug}"}
          type="button"
          phx-click="filter_category"
          phx-value-category={cat.slug}
          class={[
            "inline-flex shrink-0 items-center gap-1.5 rounded-full border px-3 py-1.5 text-xs font-semibold transition active:scale-95",
            cond do
              Category.protected?(cat) and cat.slug not in @unlocked_categories ->
                "border-amber-200/90 bg-amber-50 text-amber-900 hover:bg-amber-100 dark:border-amber-800/60 dark:bg-amber-950/50 dark:text-amber-200 dark:hover:bg-amber-950/80"

              @selected_category == cat.slug ->
                "border-zinc-900 bg-zinc-900 text-white shadow-xs dark:border-white dark:bg-white dark:text-zinc-900"

              Category.protected?(cat) ->
                "border-emerald-200 bg-emerald-50/80 text-emerald-900 hover:bg-emerald-100 dark:border-emerald-800/70 dark:bg-emerald-950/50 dark:text-emerald-200"

              true ->
                "border-zinc-200/90 bg-white text-zinc-700 hover:border-zinc-300 hover:bg-zinc-50 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-300 dark:hover:bg-zinc-800"
            end
          ]}
        >
          <%= if Category.protected?(cat) do %>
            <%= if cat.slug in @unlocked_categories do %>
              <.icon
                name="hero-lock-open"
                class={[
                  "size-3.5",
                  if(@selected_category == cat.slug,
                    do: "text-emerald-400 dark:text-emerald-600",
                    else: "text-emerald-600 dark:text-emerald-400"
                  )
                ]}
              />
              <span>{cat.name}</span>
              <span class={[
                "rounded-full px-1.5 py-0.5 text-[10px] font-bold tabular-nums leading-none",
                if(@selected_category == cat.slug,
                  do: "bg-white/20 text-white dark:bg-zinc-900/15 dark:text-zinc-900",
                  else: "bg-emerald-100 text-emerald-800 dark:bg-emerald-900 dark:text-emerald-200"
                )
              ]}>
                {category_count(@category_counts, cat.slug)}
              </span>
            <% else %>
              <.icon
                name="hero-lock-closed"
                class="size-3.5 text-amber-600 dark:text-amber-400"
              />
              <span>{cat.name}</span>
              <span class="rounded-full bg-amber-200/70 px-1.5 py-0.5 text-[10px] font-bold leading-none text-amber-900 dark:bg-amber-900/70 dark:text-amber-200">
                Code
              </span>
            <% end %>
          <% else %>
            <span>{cat.name}</span>
            <span class={[
              "rounded-full px-1.5 py-0.5 text-[10px] font-bold tabular-nums leading-none",
              if(@selected_category == cat.slug,
                do: "bg-white/20 text-white dark:bg-zinc-900/15 dark:text-zinc-900",
                else: "bg-zinc-100 text-zinc-600 dark:bg-zinc-800 dark:text-zinc-300"
              )
            ]}>
              {category_count(@category_counts, cat.slug)}
            </span>
          <% end %>
        </button>
      </div>

      <!-- Recherche instantanée + compteur + sélecteur de colonnes 2 / 3 / 4 -->
      <div class="mt-2.5 flex items-center gap-2">
        <form
          id="sticker-search-form"
          phx-change="search"
          phx-submit="search"
          class="relative min-w-0 flex-1"
        >
          <.icon
            name="hero-magnifying-glass"
            class="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 text-zinc-400"
          />
          <input
            id="sticker-search-input"
            type="text"
            name="query"
            value={@search_query}
            placeholder="Rechercher un sticker ou un #tag..."
            phx-debounce="150"
            class="w-full rounded-xl border border-zinc-200 bg-white py-1.5 pl-9 pr-8 text-xs text-zinc-900 placeholder-zinc-400 shadow-2xs focus:border-zinc-900 focus:outline-hidden dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-100 dark:focus:border-zinc-400 sm:text-sm"
          />
          <%= if @search_query != "" do %>
            <button
              id="clear-search-btn"
              type="button"
              phx-click="clear_search"
              aria-label="Effacer la recherche"
              class="absolute right-2 top-1/2 -translate-y-1/2 rounded-md p-0.5 text-zinc-400 hover:text-zinc-700 dark:hover:text-zinc-200"
            >
              <.icon name="hero-x-mark" class="size-3.5" />
            </button>
          <% end %>
        </form>

        <span class="hidden md:inline shrink-0 text-xs font-medium text-zinc-500 whitespace-nowrap">
          {visible_count(@filtered_sticker_ids)} sticker(s)
        </span>

        <%= if @selected_category != "all" or @search_query != "" do %>
          <button
            id="reset-filters-btn"
            type="button"
            phx-click="reset_filters"
            title="Réinitialiser les filtres"
            class="hidden sm:inline-flex shrink-0 items-center gap-1 rounded-xl border border-zinc-200 bg-white px-2.5 py-1.5 text-xs font-medium text-zinc-600 transition hover:bg-zinc-50 hover:text-zinc-900 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-300"
          >
            <.icon name="hero-arrow-path" class="size-3.5" />
            <span>Tout voir</span>
          </button>
        <% end %>

        <!-- Sélecteur de densité de grille : 2, 3 ou 4 colonnes -->
        <div
          role="group"
          aria-label="Nombre de colonnes"
          class="inline-flex shrink-0 items-center rounded-xl border border-zinc-200 bg-zinc-100/90 p-0.5 dark:border-zinc-700 dark:bg-zinc-800"
        >
          <button
            :for={density <- ~w(2 3 4)}
            id={"grid-density-#{density}"}
            type="button"
            phx-click="set_grid_density"
            phx-value-density={density}
            title={"Affichage #{density} colonnes sur mobile"}
            aria-pressed={to_string(@grid_density == density)}
            class={[
              "rounded-lg px-2 py-1 text-xs font-bold tabular-nums transition",
              if(@grid_density == density,
                do: "bg-zinc-900 text-white shadow-2xs dark:bg-white dark:text-zinc-900",
                else: "text-zinc-500 hover:text-zinc-900 dark:text-zinc-400 dark:hover:text-zinc-100"
              )
            ]}
          >
            {density}
          </button>
        </div>
      </div>
    </div>
    """
  end

  attr :filtered_merch, :any, required: true
  attr :gallery_available_only, :boolean, default: false
  attr :gallery_counts, :any, default: %{}
  attr :gallery_filter, :any, required: true
  attr :gallery_full_width, :boolean, default: false
  attr :gallery_search, :any, default: ""
  attr :gallery_sort, :any, default: "recent"
  attr :quantities, :any, required: true

  def merch_gallery(assigns) do
    ~H"""
    <!-- Filtres & Recherche Galerie & Merch -->
    <div class="space-y-2.5 rounded-2xl border border-zinc-200/80 bg-white p-3 shadow-2xs dark:border-zinc-800 dark:bg-zinc-900">
      <div class="flex flex-wrap items-center gap-1.5">
        <button
          :for={
            {key, label} <- [
              {"all", "Tout voir"},
              {"art", "Affiches & Linos"},
              {"merch", "Merch"},
              {"preorder", "Préventes"},
              {"pwyw", "Prix libre"}
            ]
          }
          id={"gallery-filter-#{key}"}
          type="button"
          phx-click="filter_gallery"
          phx-value-filter={key}
          class={[
            "inline-flex items-center gap-1.5 rounded-full border px-3 py-1.5 text-xs font-semibold transition active:scale-95",
            if(@gallery_filter == key,
              do:
                "border-zinc-900 bg-zinc-900 text-white shadow-xs dark:border-white dark:bg-white dark:text-zinc-900",
              else:
                "border-zinc-200 bg-zinc-50 text-zinc-700 hover:bg-zinc-100 dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-300"
            )
          ]}
        >
          <span>{label}</span>
          <span class={[
            "rounded-full px-1.5 py-0.5 text-[10px] font-bold tabular-nums leading-none",
            if(@gallery_filter == key,
              do: "bg-white/20 text-white dark:bg-zinc-900/15 dark:text-zinc-900",
              else: "bg-zinc-200/70 text-zinc-600 dark:bg-zinc-700 dark:text-zinc-300"
            )
          ]}>
            {Map.get(@gallery_counts, key, 0)}
          </span>
        </button>
      </div>

      <div class="flex flex-wrap items-center gap-2">
        <form
          id="gallery-search-form"
          phx-change="search_gallery"
          phx-submit="search_gallery"
          class="relative min-w-0 flex-1"
        >
          <.icon
            name="hero-magnifying-glass"
            class="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 text-zinc-400"
          />
          <input
            id="gallery-search-input"
            type="text"
            name="query"
            value={@gallery_search}
            placeholder="Rechercher une œuvre, technique, #tag..."
            phx-debounce="150"
            class="w-full rounded-xl border border-zinc-200 bg-zinc-50/70 py-1.5 pl-9 pr-8 text-xs text-zinc-900 placeholder-zinc-400 focus:border-zinc-900 focus:bg-white focus:outline-hidden dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-100 sm:text-sm"
          />
          <button
            :if={@gallery_search != ""}
            id="clear-gallery-search-btn"
            type="button"
            phx-click="clear_gallery_search"
            aria-label="Effacer la recherche"
            class="absolute right-2 top-1/2 -translate-y-1/2 rounded-md p-0.5 text-zinc-400 hover:text-zinc-700 dark:hover:text-zinc-200"
          >
            <.icon name="hero-x-mark" class="size-3.5" />
          </button>
        </form>

        <button
          id="gallery-available-toggle"
          type="button"
          phx-click="toggle_gallery_available"
          aria-pressed={to_string(@gallery_available_only)}
          class={[
            "inline-flex shrink-0 items-center gap-1.5 rounded-xl border px-3 py-1.5 text-xs font-semibold transition",
            if(@gallery_available_only,
              do:
                "border-emerald-600 bg-emerald-600 text-white shadow-2xs dark:border-emerald-500 dark:bg-emerald-500",
              else:
                "border-zinc-200 bg-white text-zinc-700 hover:bg-zinc-50 dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-200"
            )
          ]}
        >
          <.icon name="hero-check-circle" class="size-3.5" />
          <span>Disponibles</span>
        </button>

        <form id="gallery-sort-form" phx-change="sort_gallery" class="shrink-0">
          <select
            id="gallery-sort-select"
            name="sort"
            aria-label="Trier la galerie"
            class="rounded-xl border border-zinc-200 bg-white px-2.5 py-1.5 text-xs font-semibold text-zinc-700 focus:border-zinc-900 focus:outline-hidden dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-200"
          >
            <option value="recent" selected={@gallery_sort == "recent"}>Plus récents</option>
            <option value="price_asc" selected={@gallery_sort == "price_asc"}>Prix croissant</option>
            <option value="price_desc" selected={@gallery_sort == "price_desc"}>
              Prix décroissant
            </option>
          </select>
        </form>
      </div>
    </div>

    <%= if @filtered_merch == [] do %>
      <div
        id="merch-gallery-empty"
        class="rounded-3xl border border-dashed border-zinc-300 px-6 py-16 text-center text-sm text-zinc-500 dark:border-zinc-700"
      >
        <p>Aucune pièce disponible pour cette sélection.</p>
        <button
          :if={
            @gallery_filter != "all" or @gallery_search != "" or @gallery_available_only or
              @gallery_sort != "recent"
          }
          type="button"
          phx-click="reset_gallery_filters"
          class="mt-3 inline-flex items-center gap-1.5 rounded-xl bg-zinc-900 px-4 py-2 text-xs font-semibold text-white hover:bg-zinc-700 dark:bg-white dark:text-zinc-900"
        >
          <.icon name="hero-arrow-path" class="size-3.5" />
          <span>Tout afficher</span>
        </button>
      </div>
    <% else %>
      <div
        id="merch-gallery"
        class={[
          "grid grid-cols-1 gap-5 sm:grid-cols-2",
          if(@gallery_full_width, do: "lg:grid-cols-3 xl:grid-cols-4", else: "xl:grid-cols-3")
        ]}
      >
        <article :for={item <- @filtered_merch} class="min-w-0">
          <% item_qty = total_sticker_quantity(@quantities, item.id) %>
          <% sold_out? = Sticker.out_of_stock?(item) %>
          <% thumb_url = Catalog.thumbnail_path(item.image_path) %>
          <button
            id={"merch-tile-#{item.id}"}
            type="button"
            phx-click="open_sticker_modal"
            phx-value-id={item.id}
            class={[
              "group flex h-full w-full flex-col overflow-hidden rounded-3xl border bg-white text-left transition duration-200 hover:-translate-y-0.5 hover:shadow-md active:scale-[0.98] dark:bg-zinc-900",
              if(item_qty > 0,
                do: "border-emerald-500/80 ring-2 ring-emerald-500/70 shadow-sm",
                else:
                  "border-zinc-200/80 shadow-2xs hover:border-zinc-300 dark:border-zinc-800 dark:hover:border-zinc-700"
              )
            ]}
          >
            <div class={[
              "relative flex aspect-[4/5] w-full items-center justify-center overflow-hidden",
              if(item.product_type == "art",
                do: "bg-zinc-100/80 p-3 dark:bg-zinc-950",
                else: "bg-zinc-100 dark:bg-zinc-950"
              )
            ]}>
              <div class="absolute right-3 top-3 z-10 flex flex-col items-end gap-1">
                <span
                  :if={item_qty > 0}
                  class="inline-flex items-center rounded-full bg-emerald-600/95 px-2.5 py-0.5 text-[10px] font-bold tabular-nums text-white shadow-sm backdrop-blur-md"
                >
                  ×{item_qty}
                </span>
                <%= cond do %>
                  <% sold_out? -> %>
                    <span class="inline-flex items-center rounded-full bg-rose-600/95 px-2.5 py-0.5 text-[10px] font-bold uppercase text-white shadow-sm backdrop-blur-md">
                      Épuisé
                    </span>
                  <% Sticker.has_variants?(item) -> %>
                    <% avail = Sticker.available_variants_count(item) %>
                    <% total = Sticker.total_variants_count(item) %>
                    <span class="inline-flex items-center rounded-full bg-zinc-900/85 px-2.5 py-0.5 text-[10px] font-bold tabular-nums text-white shadow-sm backdrop-blur-md dark:bg-white/90 dark:text-zinc-900">
                      {avail}/{total} dispos
                    </span>
                  <% is_integer(item.stock_quantity) and item.stock_quantity == 1 -> %>
                    <span class="inline-flex items-center rounded-full bg-zinc-900/85 px-2.5 py-0.5 text-[10px] font-bold text-white shadow-sm backdrop-blur-md dark:bg-white/90 dark:text-zinc-900">
                      Pièce unique
                    </span>
                  <% is_integer(item.stock_quantity) -> %>
                    <span class="inline-flex items-center rounded-full bg-zinc-900/80 px-2.5 py-0.5 text-[10px] font-bold tabular-nums text-white shadow-sm backdrop-blur-md dark:bg-zinc-100/90 dark:text-zinc-900">
                      Stock : {item.stock_quantity}
                    </span>
                  <% true -> %>
                <% end %>
              </div>

              <img
                src={thumb_url}
                onerror={"this.onerror=null;this.src='#{item.image_path}'"}
                alt={item.name}
                loading="lazy"
                decoding="async"
                class={[
                  "transition-transform duration-500 ease-out group-hover:scale-[1.03]",
                  if(item.product_type == "art",
                    do: "max-h-full max-w-full rounded-lg object-contain drop-shadow-sm",
                    else: "h-full w-full object-cover"
                  ),
                  sold_out? && "opacity-60 grayscale"
                ]}
              />
            </div>

            <div class="flex flex-1 flex-col justify-between gap-2 p-4">
              <div class="space-y-1">
                <div class="flex flex-wrap items-center gap-1">
                  <span class={[
                    "inline-flex items-center rounded-full px-2 py-0.5 text-[10px] font-bold uppercase tracking-wide",
                    if(item.product_type == "art",
                      do: "bg-indigo-100 text-indigo-800 dark:bg-indigo-950/70 dark:text-indigo-300",
                      else: "bg-zinc-100 text-zinc-700 dark:bg-zinc-800 dark:text-zinc-300"
                    )
                  ]}>
                    {Sticker.product_type_label(item.product_type)}
                  </span>
                  <span
                    :if={item.preorder}
                    class="inline-flex items-center rounded-full bg-amber-100 px-2 py-0.5 text-[10px] font-bold uppercase tracking-wide text-amber-800 dark:bg-amber-950/70 dark:text-amber-300"
                  >
                    Prévente
                  </span>
                  <span
                    :if={Map.get(item, :pay_what_you_want, false)}
                    class="inline-flex items-center rounded-full bg-emerald-100 px-2 py-0.5 text-[10px] font-bold uppercase tracking-wide text-emerald-800 dark:bg-emerald-950/70 dark:text-emerald-300"
                  >
                    Prix libre
                  </span>
                </div>
                <p class="text-sm font-bold leading-snug text-zinc-900 dark:text-zinc-50">
                  {item.name}
                </p>
                <p
                  :if={is_binary(item.technique) and item.technique != ""}
                  class="truncate text-xs text-zinc-500 dark:text-zinc-400"
                >
                  {item.technique}
                </p>
              </div>

              <div class="flex items-center justify-between gap-2 border-t border-zinc-100 pt-2 dark:border-zinc-800">
                <span class="truncate text-[11px] font-medium text-zinc-500 dark:text-zinc-400">
                  {item.dimensions_label || item.edition_label || "Édition atelier"}
                </span>
                <span class="shrink-0 text-sm font-bold tabular-nums text-zinc-900 dark:text-zinc-100">
                  <%= if Map.get(item, :pay_what_you_want, false) do %>
                    <span class="text-xs font-semibold text-emerald-700 dark:text-emerald-300">
                      Libre · dès {Catalog.format_price_cents(Sticker.effective_min_price_cents(item))}
                    </span>
                  <% else %>
                    {Catalog.format_price_cents(item.unit_price_cents)}
                  <% end %>
                </span>
              </div>
            </div>
          </button>
        </article>
      </div>
    <% end %>
    """
  end

  attr :active_promotions, :any, required: true
  attr :categories_by_slug, :any, required: true
  attr :grid_density, :any, required: true
  attr :quantities, :any, required: true
  attr :stickers_stream, :any, required: true

  def stickers_grid(assigns) do
    ~H"""
    <div
      id="sticker-gallery"
      phx-update="stream"
      class={["grid", grid_classes(@grid_density)]}
    >
      <div
        id="sticker-gallery-empty"
        class="col-span-full hidden rounded-3xl border border-dashed border-zinc-300 px-6 py-14 text-center text-sm text-zinc-500 only:block dark:border-zinc-700"
      >
        <p>Aucun sticker ne correspond à cette sélection.</p>
        <button
          type="button"
          phx-click="reset_filters"
          class="mt-3 inline-flex items-center gap-1.5 rounded-xl bg-zinc-900 px-4 py-2 text-xs font-semibold text-white hover:bg-zinc-700 dark:bg-white dark:text-zinc-900"
        >
          <.icon name="hero-arrow-path" class="size-3.5" />
          <span>Réinitialiser les filtres</span>
        </button>
      </div>

      <article :for={{dom_id, sticker} <- @stickers_stream} id={dom_id} class="min-w-0">
        <% total_qty = total_sticker_quantity(@quantities, sticker.id) %>
        <% thumb_url = Catalog.thumbnail_path(sticker.image_path) %>
        <button
          id={"sticker-tile-#{sticker.id}"}
          type="button"
          phx-click="open_sticker_modal"
          phx-value-id={sticker.id}
          class={[
            "group flex w-full flex-col overflow-hidden rounded-2xl border bg-white text-left transition duration-200 hover:-translate-y-0.5 hover:shadow-md active:scale-[0.97] dark:bg-zinc-900",
            if(total_qty > 0,
              do: "border-emerald-500/80 ring-2 ring-emerald-500/70 shadow-sm",
              else:
                "border-zinc-200/80 shadow-2xs hover:border-zinc-300 dark:border-zinc-800 dark:hover:border-zinc-700"
            )
          ]}
        >
          <div class="vinyl-studio-bg relative flex aspect-square w-full items-center justify-center overflow-hidden p-2 sm:p-3">
            <%= if sticker.category != "general" do %>
              <span class={[
                "absolute left-1.5 top-1.5 z-10 inline-flex max-w-[60%] items-center gap-0.5 truncate rounded-full px-1.5 py-0.5 text-[9px] font-bold uppercase tracking-wide text-white shadow-2xs",
                if(category_protected?(@categories_by_slug, sticker.category),
                  do: "bg-amber-500/95",
                  else: "bg-indigo-600/90"
                )
              ]}>
                <span class="truncate">
                  {category_name(@categories_by_slug, sticker.category)}
                </span>
              </span>
            <% end %>

            <%= if total_qty > 0 do %>
              <span
                id={"tile-qty-#{sticker.id}"}
                class="absolute right-1.5 top-1.5 z-10 inline-flex items-center rounded-full bg-emerald-600 px-1.5 py-0.5 text-[10px] font-bold tabular-nums text-white shadow-xs"
              >
                ×{total_qty}
              </span>
            <% end %>

            <% tile_auto_promos = auto_promos_for_sticker(@active_promotions, sticker) %>
            <% max_auto_pct = max_auto_discount_for_sticker(@active_promotions, sticker) %>
            <%= if max_auto_pct > 0 do %>
              <span class="absolute bottom-1.5 right-1.5 z-10 inline-flex items-center rounded-full bg-emerald-600/95 px-1.5 py-0.5 text-[9px] font-bold tabular-nums text-white shadow-2xs">
                {if Enum.any?(tile_auto_promos, &(length(&1.tiers || []) > 1)),
                  do: "jusqu'à -#{max_auto_pct}%",
                  else: "-#{max_auto_pct}%"}
              </span>
            <% end %>

            <img
              src={thumb_url}
              onerror={"this.onerror=null;this.src='#{sticker.image_path}'"}
              alt={sticker.name}
              loading="lazy"
              decoding="async"
              class="max-h-full max-w-full object-contain drop-shadow-sm transition-transform duration-200 group-hover:scale-105"
            />
          </div>

          <div class="w-full px-2 py-1.5 sm:px-2.5 sm:py-2">
            <p
              class="truncate text-[11px] font-semibold leading-tight text-zinc-900 dark:text-zinc-100 sm:text-xs"
              title={sticker.name}
            >
              {sticker.name}
            </p>
            <p class="mt-0.5 truncate text-[10px] tabular-nums text-zinc-500 dark:text-zinc-400">
              <%= if sticker.single_size_only do %>
                {Catalog.format_price_cents(sticker.unit_price_cents)} · {Formats.format_dimensions_label(
                  sticker.width_mm,
                  sticker.height_mm
                )}
              <% else %>
                dès {Catalog.format_price_cents(Formats.min_price_for_sticker(sticker))}
              <% end %>
            </p>
          </div>
        </button>
      </article>
    </div>
    """
  end
end
