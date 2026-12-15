defmodule StickerShopWeb.Admin.MerchComponents do
  @moduledoc false
  use StickerShopWeb, :html

  alias StickerShop.Catalog
  alias StickerShop.Catalog.Sticker

  attr :admin_merch_filter, :any, default: "all"
  attr :admin_merch_search, :any, default: ""
  attr :filtered_merch_items, :any, required: true
  attr :merch_items, :any, required: true
  attr :new_merch_form, :any, required: true
  attr :uploads, :any, required: true

  def merch_tab(assigns) do
    ~H"""
    <!-- Onglet Galerie & Merch (Affiches, Linogravures, Merch, Stocks limités & Préventes) -->
    <div class="grid items-start gap-8 lg:grid-cols-[26rem_minmax(0,1fr)]">
      <aside class="min-w-0 rounded-3xl border border-zinc-200/80 bg-white p-6 shadow-sm dark:border-zinc-800 dark:bg-zinc-900">
        <div class="flex items-center gap-2">
          <span class="flex size-7 items-center justify-center rounded-lg bg-indigo-600 text-white">
            <.icon name="hero-paint-brush" class="size-4" />
          </span>
          <h2 class="text-lg font-semibold tracking-tight text-zinc-900 dark:text-zinc-50">
            Nouvelle pièce / Merch
          </h2>
        </div>
        <p class="mt-1 text-xs text-zinc-500">
          Ajoute des affiches, linogravures, éditions limitées ou préventes. Ces articles apparaissent dans « Galerie & Merch » et ne passent pas sur les planches A4 de stickers.
        </p>

        <.form
          for={@new_merch_form}
          id="new-merch-form"
          phx-change="validate_merch"
          phx-submit="save_merch"
          class="mt-5 space-y-3.5"
        >
          <.input
            field={@new_merch_form[:name]}
            type="text"
            label="Titre de la pièce"
            placeholder="ex: Lino Chat Noir A4"
            required
          />

          <div class="grid grid-cols-1 gap-3 sm:grid-cols-2">
            <.input
              field={@new_merch_form[:product_type]}
              type="select"
              label="Type"
              options={[
                {"Affiche / Lino / Art", "art"},
                {"Merch / Textile / Autre", "merch"}
              ]}
            />
            <.input
              field={@new_merch_form[:price_euros]}
              type="text"
              label={
                if(@new_merch_form[:pay_what_you_want].value == "true",
                  do: "Prix conseillé (€)",
                  else: "Prix de vente (€)"
                )
              }
              placeholder="15.00"
              required
            />
          </div>

          <div class="space-y-2 rounded-2xl border border-indigo-200/80 bg-indigo-50/50 p-3 dark:border-indigo-900/50 dark:bg-indigo-950/20">
            <.input
              field={@new_merch_form[:unique_variants]}
              type="checkbox"
              label="Exemplaires uniques (1 photo = 1 tirage unique, ex. lino)"
            />
            <p
              :if={@new_merch_form[:unique_variants].value == "true"}
              class="text-[11px] text-indigo-700 dark:text-indigo-300"
            >
              Chaque photo ci-dessous créera automatiquement un tirage (#1, #2…) avec stock = 1.
            </p>
          </div>

          <div class="space-y-2 rounded-2xl border border-emerald-200/80 bg-emerald-50/50 p-3 dark:border-emerald-900/50 dark:bg-emerald-950/20">
            <.input
              field={@new_merch_form[:pay_what_you_want]}
              type="checkbox"
              label="Prix libre (le client choisit son montant)"
            />
            <div class={
              unless(@new_merch_form[:pay_what_you_want].value in [true, "true"], do: "hidden")
            }>
              <.input
                field={@new_merch_form[:min_price_euros]}
                type="text"
                label="Prix minimum (€ · défaut 1,00 €)"
                placeholder="ex: 5.00"
              />
            </div>
          </div>

          <div class="grid grid-cols-2 gap-3">
            <%= if @new_merch_form[:unique_variants].value in [true, "true"] do %>
              <div class="flex flex-col justify-center rounded-xl border border-indigo-200/80 bg-indigo-50/40 px-3 py-2 text-[11px] text-indigo-800 dark:border-indigo-900/50 dark:bg-indigo-950/20 dark:text-indigo-200">
                <span class="font-semibold">Stock = 1 / photo</span>
                <span class="opacity-80">Géré par tirage</span>
              </div>
            <% else %>
              <.input
                field={@new_merch_form[:stock_quantity]}
                type="number"
                label="Stock (vide = illimité)"
                min="0"
                placeholder="ex: 15"
              />
            <% end %>
            <.input
              field={@new_merch_form[:unit_cost_euros]}
              type="text"
              label="Coût matière (€ opt.)"
              placeholder="ex: 2.50"
            />
          </div>

          <div class="grid grid-cols-2 gap-3">
            <.input
              field={@new_merch_form[:dimensions_label]}
              type="text"
              label="Dimensions"
              placeholder="ex: A4 · 21×29,7 cm"
            />
            <.input
              field={@new_merch_form[:edition_label]}
              type="text"
              label="Édition / tirage"
              placeholder="ex: Numéroté /20"
            />
          </div>

          <.input
            field={@new_merch_form[:technique]}
            type="text"
            label="Technique / Support"
            placeholder="ex: Linogravure sur papier 250g"
          />

          <.input
            field={@new_merch_form[:description]}
            type="textarea"
            label="Description / Infos"
            rows="3"
            placeholder="Détails de l'impression, papier, finitions..."
          />

          <div class="space-y-2 rounded-2xl border border-amber-200/80 bg-amber-50/50 p-3 dark:border-amber-900/50 dark:bg-amber-950/20">
            <.input
              field={@new_merch_form[:preorder]}
              type="checkbox"
              label="Mode prévente (commande avant tirage / fabrication)"
            />
            <div class={unless(@new_merch_form[:preorder].value in [true, "true"], do: "hidden")}>
              <.input
                field={@new_merch_form[:preorder_note]}
                type="text"
                label="Note prévente (optionnel)"
                placeholder="ex: Remise en main propre prévue mi-janvier"
              />
            </div>
          </div>

          <.input
            field={@new_merch_form[:tags]}
            type="text"
            label="Tags (optionnel)"
            placeholder="ex: lino, affiche, edition"
          />

          <div>
            <label class="block text-sm font-medium text-zinc-700 dark:text-zinc-300">
              Photo de présentation (couverture, hors tirage · optionnelle)
            </label>
            <p class="mt-0.5 text-[11px] text-zinc-500">
              Affichée en couverture sur la galerie sans compter comme un tirage à vendre. Si vide, la 1re photo ci-dessous est utilisée.
            </p>
            <div
              phx-drop-target={@uploads.merch_cover_image.ref}
              class="mt-1.5 flex items-center justify-between gap-3 rounded-2xl border border-dashed border-zinc-300 bg-zinc-50/70 px-3.5 py-2.5 text-xs transition hover:border-indigo-400 dark:border-zinc-700 dark:bg-zinc-800/40"
            >
              <label class="cursor-pointer font-semibold text-indigo-700 underline hover:text-indigo-500 dark:text-indigo-300">
                Choisir une photo de couverture
                <.live_file_input upload={@uploads.merch_cover_image} class="sr-only" />
              </label>
              <span class="text-[11px] text-zinc-400">1 photo max</span>
            </div>

            <div
              :for={entry <- @uploads.merch_cover_image.entries}
              class="mt-2 flex items-center gap-3 rounded-2xl border border-indigo-200 bg-indigo-50/50 p-2 text-xs dark:border-indigo-900/50 dark:bg-indigo-950/30"
            >
              <.live_img_preview entry={entry} class="size-10 rounded-xl bg-white object-contain" />
              <div class="min-w-0 flex-1 truncate">
                <p class="truncate font-medium text-zinc-800 dark:text-zinc-200">
                  {entry.client_name}
                </p>
              </div>
              <button
                type="button"
                phx-click="cancel_merch_cover_upload"
                phx-value-ref={entry.ref}
                class="rounded-lg p-1 text-zinc-400 hover:text-rose-600"
              >
                <.icon name="hero-x-mark" class="size-4" />
              </button>
            </div>

            <p
              :for={err <- upload_errors(@uploads.merch_cover_image)}
              class="mt-1 text-[11px] font-semibold text-rose-600 dark:text-rose-400"
            >
              {merch_upload_error(err)}
            </p>
            <div :for={entry <- @uploads.merch_cover_image.entries}>
              <p
                :for={err <- upload_errors(@uploads.merch_cover_image, entry)}
                class="mt-1 text-[11px] font-semibold text-rose-600 dark:text-rose-400"
              >
                {entry.client_name} : {merch_upload_error(err)}
              </p>
            </div>
          </div>

          <div>
            <label class="block text-sm font-medium text-zinc-700 dark:text-zinc-300">
              {if(@new_merch_form[:unique_variants].value == "true",
                do: "Photos des tirages uniques (jusqu'à 25)",
                else: "Photos (jusqu'à 25 · la 1re est la principale)"
              )}
            </label>
            <div
              phx-drop-target={@uploads.merch_images.ref}
              class="mt-1.5 flex flex-col items-center justify-center rounded-2xl border-2 border-dashed border-zinc-300 bg-zinc-50/70 px-4 py-5 text-center transition hover:border-indigo-400 dark:border-zinc-700 dark:bg-zinc-800/40"
            >
              <.icon name="hero-photo" class="size-7 text-zinc-400" />
              <label class="mt-2 cursor-pointer text-xs font-semibold text-indigo-700 underline hover:text-indigo-500 dark:text-indigo-300">
                Choisir des photos <.live_file_input upload={@uploads.merch_images} class="sr-only" />
              </label>
              <p class="mt-1 text-[11px] text-zinc-400">
                PNG, JPG, WebP ou SVG · 25 photos max
              </p>
            </div>

            <div class="mt-2.5 space-y-2">
              <div
                :for={entry <- @uploads.merch_images.entries}
                class="flex items-center gap-3 rounded-2xl border border-zinc-200 bg-zinc-50 p-2 text-xs dark:border-zinc-700 dark:bg-zinc-800"
              >
                <.live_img_preview
                  entry={entry}
                  class="size-10 rounded-xl bg-white object-contain"
                />
                <div class="min-w-0 flex-1 truncate">
                  <p class="truncate font-medium text-zinc-800 dark:text-zinc-200">
                    {entry.client_name}
                  </p>
                  <div class="mt-1 h-1.5 w-full overflow-hidden rounded-full bg-zinc-200 dark:bg-zinc-700">
                    <div
                      class="h-full bg-indigo-600 transition-all"
                      style={"width: #{entry.progress}%"}
                    />
                  </div>
                </div>
                <button
                  type="button"
                  phx-click="cancel_merch_upload"
                  phx-value-ref={entry.ref}
                  class="rounded-lg p-1 text-zinc-400 hover:text-rose-600"
                >
                  <.icon name="hero-x-mark" class="size-4" />
                </button>
              </div>
            </div>

            <p
              :for={err <- upload_errors(@uploads.merch_images)}
              class="mt-1.5 text-[11px] font-semibold text-rose-600 dark:text-rose-400"
            >
              {merch_upload_error(err)}
            </p>
            <div :for={entry <- @uploads.merch_images.entries}>
              <p
                :for={err <- upload_errors(@uploads.merch_images, entry)}
                class="mt-1 text-[11px] font-semibold text-rose-600 dark:text-rose-400"
              >
                {entry.client_name} : {merch_upload_error(err)}
              </p>
            </div>
          </div>

          <button
            id="save-merch-btn"
            type="submit"
            phx-disable-with="Publication..."
            class="inline-flex w-full items-center justify-center gap-2 rounded-2xl bg-indigo-600 px-4 py-2.5 text-sm font-semibold text-white shadow-sm transition hover:bg-indigo-500"
          >
            <.icon name="hero-plus" class="size-4" />
            <span>Publier dans Galerie & Merch</span>
          </button>
        </.form>
      </aside>

      <section class="min-w-0 space-y-4">
        <div class="flex flex-wrap items-center justify-between gap-2">
          <h2 class="text-lg font-bold text-zinc-900 dark:text-zinc-50">
            Pièces & Merch ({length(@filtered_merch_items)}/{length(@merch_items)})
          </h2>
          <.link
            navigate={~p"/galerie"}
            target="_blank"
            class="inline-flex items-center gap-1 text-xs font-semibold text-indigo-600 underline hover:text-indigo-500 dark:text-indigo-400"
          >
            <span>Voir la galerie publique</span>
            <.icon name="hero-arrow-top-right-on-square" class="size-3.5" />
          </.link>
        </div>

        <div class="flex flex-col gap-2 rounded-2xl border border-zinc-200/80 bg-white p-2.5 shadow-2xs sm:flex-row sm:items-center sm:justify-between dark:border-zinc-800 dark:bg-zinc-900">
          <form
            id="admin-merch-search-form"
            phx-change="admin_search_merch"
            phx-submit="admin_search_merch"
            class="relative min-w-0 sm:w-56"
          >
            <.icon
              name="hero-magnifying-glass"
              class="pointer-events-none absolute left-3 top-1/2 size-3.5 -translate-y-1/2 text-zinc-400"
            />
            <input
              id="admin-merch-search-input"
              type="text"
              name="query"
              value={@admin_merch_search}
              placeholder="Rechercher une pièce..."
              phx-debounce="150"
              class="w-full rounded-xl border border-zinc-200 bg-zinc-50/70 py-1.5 pl-8 pr-3 text-xs text-zinc-900 placeholder-zinc-400 focus:border-zinc-900 focus:bg-white focus:outline-hidden dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-100"
            />
          </form>

          <div class="flex flex-wrap items-center gap-1 text-[11px] font-semibold">
            <button
              :for={
                {key, label} <- [
                  {"all", "Tout"},
                  {"art", "Art / Lino"},
                  {"merch", "Merch"},
                  {"preorder", "Préventes"},
                  {"sold_out", "Épuisés"}
                ]
              }
              id={"admin-merch-filter-#{key}"}
              type="button"
              phx-click="admin_filter_merch"
              phx-value-filter={key}
              class={[
                "rounded-xl px-2.5 py-1 transition",
                if(@admin_merch_filter == key,
                  do: "bg-zinc-900 text-white dark:bg-white dark:text-zinc-900",
                  else: "text-zinc-600 hover:bg-zinc-100 dark:text-zinc-300 dark:hover:bg-zinc-800"
                )
              ]}
            >
              {label}
            </button>
          </div>
        </div>

        <%= if @filtered_merch_items == [] do %>
          <div class="rounded-3xl border border-dashed border-zinc-300 px-6 py-14 text-center text-sm text-zinc-500 dark:border-zinc-800">
            Aucune pièce artistique ou merch correspondante.
          </div>
        <% else %>
          <div
            id="admin-merch-grid"
            class="grid grid-cols-2 gap-3 sm:grid-cols-3 xl:grid-cols-4"
          >
            <article :for={item <- @filtered_merch_items} class="min-w-0">
              <button
                id={"admin-merch-tile-#{item.id}"}
                type="button"
                phx-click="open_admin_sticker_modal"
                phx-value-id={item.id}
                class={[
                  "group flex h-full w-full flex-col overflow-hidden rounded-2xl border bg-white text-left shadow-2xs transition hover:-translate-y-0.5 hover:shadow-md dark:bg-zinc-900",
                  if(item.active,
                    do: "border-zinc-200/90 dark:border-zinc-800",
                    else: "border-zinc-200/60 opacity-55 grayscale dark:border-zinc-800"
                  )
                ]}
              >
                <div class="relative flex aspect-[4/5] w-full items-center justify-center overflow-hidden bg-zinc-100 dark:bg-zinc-950">
                  <span class="absolute left-1.5 top-1.5 z-10 rounded-full bg-indigo-600/90 px-1.5 py-0.5 text-[9px] font-bold uppercase text-white backdrop-blur-sm">
                    {Sticker.product_type_label(item.product_type)}
                  </span>
                  <span
                    :if={item.preorder}
                    class="absolute right-1.5 top-1.5 z-10 rounded-full bg-amber-500/95 px-1.5 py-0.5 text-[9px] font-bold uppercase text-white backdrop-blur-sm"
                  >
                    Prévente
                  </span>
                  <%= cond do %>
                    <% Sticker.has_variants?(item) -> %>
                      <% avail = Sticker.available_variants_count(item) %>
                      <% total = Sticker.total_variants_count(item) %>
                      <span class={[
                        "absolute bottom-1.5 right-1.5 z-10 rounded-full px-1.5 py-0.5 text-[9px] font-bold tabular-nums text-white backdrop-blur-sm",
                        if(avail == 0, do: "bg-rose-600/95", else: "bg-zinc-900/85")
                      ]}>
                        {avail}/{total} tirages
                      </span>
                    <% is_integer(item.stock_quantity) -> %>
                      <span class={[
                        "absolute bottom-1.5 right-1.5 z-10 rounded-full px-1.5 py-0.5 text-[9px] font-bold tabular-nums text-white backdrop-blur-sm",
                        if(item.stock_quantity <= 0, do: "bg-rose-600/95", else: "bg-zinc-900/85")
                      ]}>
                        Stock: {item.stock_quantity}
                      </span>
                    <% true -> %>
                  <% end %>
                  <img
                    src={Catalog.thumbnail_path(item.image_path)}
                    onerror={"this.onerror=null;this.src='#{item.image_path}'"}
                    alt={item.name}
                    class={[
                      "h-full w-full transition-transform duration-300 group-hover:scale-105",
                      if(item.product_type == "art",
                        do: "object-contain p-2",
                        else: "object-cover"
                      )
                    ]}
                  />
                </div>
                <div class="p-2.5">
                  <p class="truncate text-xs font-bold text-zinc-900 dark:text-zinc-100">
                    {item.name}
                  </p>
                  <p class="mt-0.5 truncate text-[11px] tabular-nums text-zinc-500">
                    <span
                      :if={item.pay_what_you_want}
                      class="mr-1 rounded bg-emerald-100 px-1 py-0.5 text-[9px] font-bold text-emerald-800 dark:bg-emerald-950 dark:text-emerald-300"
                    >
                      Prix libre
                    </span>
                    {Catalog.format_price_cents(item.unit_price_cents)}
                    <span :if={is_integer(item.unit_cost_cents)}>
                      · coût {Catalog.format_price_cents(item.unit_cost_cents)}
                    </span>
                  </p>
                </div>
              </button>
            </article>
          </div>
        <% end %>
      </section>
    </div>
    """
  end

  defp merch_upload_error(:too_large), do: "Fichier trop lourd (max 15 Mo)."
  defp merch_upload_error(:too_many_files), do: "Trop de fichiers sélectionnés."
  defp merch_upload_error(:not_accepted), do: "Format non supporté (PNG, JPG, WebP ou SVG)."
  defp merch_upload_error(err), do: "Erreur d'upload : #{inspect(err)}"
end
