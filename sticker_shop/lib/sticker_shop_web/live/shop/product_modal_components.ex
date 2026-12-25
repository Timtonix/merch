defmodule StickerShopWeb.Shop.ProductModalComponents do
  @moduledoc false
  use StickerShopWeb, :html

  import StickerShopWeb.Shop.Helpers

  alias StickerShop.Catalog
  alias StickerShop.Catalog.{Formats, ProductVariant, Sticker}
  alias StickerShop.CustomStickers
  alias StickerShop.Promotions.Promotion

  attr :active_custom_sticker, :any, required: true
  attr :active_photo_index, :any, required: true
  attr :active_promotions, :any, required: true
  attr :active_sticker, :any, required: true
  attr :active_variant_id, :any, required: true
  attr :cart_count, :any, required: true
  attr :cart_total_cents, :any, required: true
  attr :categories, :any, required: true
  attr :categories_by_slug, :any, required: true
  attr :custom_prices, :any, required: true
  attr :custom_sizes, :any, required: true
  attr :eligible_qty_by_promo_id, :any, required: true
  attr :filtered_sticker_ids, :any, required: true
  attr :free_price_error, :any, default: nil
  attr :lightbox_open, :boolean, default: false
  attr :preview_scale_mode, :any, required: true
  attr :quantities, :any, required: true
  attr :selected_formats, :any, required: true

  def product_modal(assigns) do
    ~H"""
    <%= if @active_sticker do %>
      <% sticker = @active_sticker %>
      <% sticker_formats = Formats.for_sticker(sticker) %>
      <% has_variants? = Sticker.has_variants?(sticker) %>
      <% viewing_cover? =
        has_variants? and @active_variant_id == :cover and Sticker.has_distinct_cover?(sticker) %>
      <% active_variant =
        if(has_variants? and not viewing_cover?,
          do: active_variant_for_sticker(sticker, @active_variant_id),
          else: nil
        ) %>
      <% cur_format =
        Formats.get_for_sticker(sticker, selected_format(@selected_formats, sticker.id)) %>
      <% cur_format_id =
        if(active_variant, do: ProductVariant.format_key(active_variant), else: cur_format.id) %>
      <% cur_price =
        if(Map.get(sticker, :pay_what_you_want, false),
          do: selected_free_price_cents(@custom_prices, sticker, cur_format_id),
          else: Formats.price_for_sticker(sticker, cur_format.id)
        ) %>
      <% cur_qty = quantity(@quantities, sticker.id, cur_format_id) %>
      <% custom_bounds = Formats.custom_bounds_for_sticker(sticker) %>
      <% cur_custom_mm = Map.get(@custom_sizes, sticker.id, custom_bounds.default_mm) %>
      <% custom_preview_fmt = Formats.custom_format_for_sticker(sticker, cur_custom_mm) %>
      <% custom_preview_price = Formats.price_for_sticker(sticker, custom_preview_fmt.id) %>
      <% is_custom_selected = not has_variants? and Formats.custom_format_id?(cur_format_id) %>
      <% is_merch? = Sticker.merch_item?(sticker) %>
      <% modal_images = Sticker.all_images(sticker) %>
      <% active_image_src =
        cond do
          active_variant != nil -> active_variant.image_path
          true -> Enum.at(modal_images, @active_photo_index) || sticker.image_path
        end %>
      <div
        id="sticker-order-modal-wrapper"
        class="fixed inset-0 z-50 flex items-end justify-center sm:items-center sm:p-4"
      >
        <div
          id="sticker-order-backdrop"
          class="fixed inset-0 bg-black/65 backdrop-blur-xs transition-opacity"
          phx-click="close_sticker_modal"
          aria-hidden="true"
        />

        <div
          id="sticker-order-modal"
          role="dialog"
          aria-modal="true"
          phx-hook=".ModalKeyboardGuard"
          phx-window-keydown="modal_keydown"
          class={[
            "relative z-10 max-h-[92dvh] w-full overflow-y-auto overflow-x-hidden rounded-t-3xl border border-zinc-200 bg-white px-5 pb-6 pt-3 shadow-2xl dark:border-zinc-800 dark:bg-zinc-900 sm:rounded-3xl sm:p-6",
            if(is_merch?, do: "sm:max-w-4xl", else: "sm:max-w-md")
          ]}
        >
          <script :type={Phoenix.LiveView.ColocatedHook} name=".ModalKeyboardGuard">
            export default {
              mounted() {
                this.onKeyDown = (e) => {
                  const tag = e.target && e.target.tagName;
                  if (
                    (tag === "INPUT" || tag === "TEXTAREA" || tag === "SELECT") &&
                    (e.key === "ArrowLeft" || e.key === "ArrowRight")
                  ) {
                    e.stopPropagation();
                  }
                };
                this.el.addEventListener("keydown", this.onKeyDown);
              },
              destroyed() {
                if (this.onKeyDown) this.el.removeEventListener("keydown", this.onKeyDown);
              }
            };
          </script>
          <div class="mx-auto mb-3 h-1 w-10 rounded-full bg-zinc-300 dark:bg-zinc-700 sm:hidden" />

          <div class="flex items-center justify-between gap-2 pb-3">
            <div class="flex items-center gap-2">
              <%= if not is_merch? and sticker.category != "general" do %>
                <span class={[
                  "inline-flex items-center gap-1 rounded-full px-2.5 py-0.5 text-[10px] font-bold uppercase tracking-wider text-white",
                  if(category_protected?(@categories_by_slug, sticker.category),
                    do: "bg-amber-500",
                    else: "bg-indigo-600"
                  )
                ]}>
                  {category_name(@categories_by_slug, sticker.category)}
                </span>
              <% end %>
              <span
                :if={not is_merch?}
                id={"sticker-dimensions-#{sticker.id}"}
                class="inline-flex items-center rounded-full border border-zinc-200 bg-zinc-50 px-2.5 py-0.5 text-[11px] font-semibold text-zinc-700 dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-300"
              >
                {cur_format.dimensions_label}
              </span>
              <span
                :if={is_merch?}
                class={[
                  "inline-flex items-center rounded-full px-2.5 py-0.5 text-[10px] font-bold uppercase tracking-wider text-white",
                  if(sticker.product_type == "art", do: "bg-indigo-600", else: "bg-zinc-800")
                ]}
              >
                {Sticker.product_type_label(sticker.product_type)}
              </span>
              <span
                :if={
                  is_merch? and is_binary(sticker.dimensions_label) and sticker.dimensions_label != ""
                }
                class="inline-flex items-center rounded-full border border-zinc-200 bg-zinc-50 px-2.5 py-0.5 text-[11px] font-semibold text-zinc-700 dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-300"
              >
                {sticker.dimensions_label}
              </span>
            </div>

            <div class="flex items-center gap-1">
              <button
                :if={share_path_for_sticker(sticker, @active_custom_sticker)}
                id="share-sticker-btn"
                type="button"
                phx-hook=".ShareStickerLink"
                data-share-path={share_path_for_sticker(sticker, @active_custom_sticker)}
                data-share-title={sticker.name}
                aria-label="Partager ce sticker"
                class="inline-flex items-center gap-1 rounded-xl px-2 py-1.5 text-[11px] font-semibold text-zinc-500 transition hover:bg-zinc-100 hover:text-zinc-800 active:scale-95 dark:hover:bg-zinc-800 dark:hover:text-zinc-100"
              >
                <.icon name="hero-share" class="size-4" />
                <span data-share-label>Partager</span>
              </button>

              <button
                id="close-sticker-modal-btn"
                type="button"
                phx-click="close_sticker_modal"
                aria-label="Fermer"
                class="rounded-xl p-1.5 text-zinc-400 transition hover:bg-zinc-100 hover:text-zinc-700 dark:hover:bg-zinc-800 dark:hover:text-zinc-200"
              >
                <.icon name="hero-x-mark" class="size-5" />
              </button>
            </div>
          </div>

          <script :type={Phoenix.LiveView.ColocatedHook} name=".ShareStickerLink">
            export default {
              mounted() {
                this.onClick = async () => {
                  const rel = this.el.dataset.sharePath;
                  if (!rel) return;
                  const url = `${window.location.origin}${rel}`;
                  const title = this.el.dataset.shareTitle || "Sticker";
                  const labelEl = this.el.querySelector("[data-share-label]");
                  const flash = (txt) => {
                    if (!labelEl) return;
                    const prev = labelEl.dataset.original || labelEl.textContent;
                    labelEl.dataset.original = prev;
                    labelEl.textContent = txt;
                    setTimeout(() => { labelEl.textContent = prev; }, 1800);
                  };

                  const isTouch = matchMedia("(pointer: coarse)").matches;
                  if (isTouch && navigator.share) {
                    try {
                      await navigator.share({ title, url });
                      return;
                    } catch (e) {
                      if (e && e.name === "AbortError") return;
                    }
                  }

                  try {
                    await navigator.clipboard.writeText(url);
                    flash("Lien copié ✓");
                  } catch (_e) {
                    flash(rel);
                  }
                };
                this.el.addEventListener("click", this.onClick);
              },
              destroyed() {
                if (this.onClick) this.el.removeEventListener("click", this.onClick);
              }
            };
          </script>

          <!-- Visuel HD (2 colonnes sur desktop pour Galerie & Merch, ou 1 colonne pour stickers) -->
          <div class={
            if(is_merch?,
              do:
                "grid grid-cols-1 gap-5 md:grid-cols-[minmax(0,1.15fr)_minmax(0,1fr)] md:items-start md:gap-6",
              else: ""
            )
          }>
            <div class={if(is_merch?, do: "min-w-0", else: "")}>
              <div class="relative flex items-center justify-center">
                <%= if is_merch? and (has_variants? or length(modal_images) > 1) do %>
                  <button
                    id="modal-prev-media"
                    type="button"
                    phx-click="step_merch_media"
                    phx-value-dir="prev"
                    aria-label="Photo précédente"
                    class="absolute left-2 z-10 flex size-8 items-center justify-center rounded-full border border-zinc-200/80 bg-white/90 text-zinc-700 shadow-sm backdrop-blur-sm transition hover:bg-white active:scale-95 dark:border-zinc-700 dark:bg-zinc-900/90 dark:text-zinc-200"
                  >
                    <.icon name="hero-chevron-left" class="size-4" />
                  </button>
                  <button
                    id="modal-next-media"
                    type="button"
                    phx-click="step_merch_media"
                    phx-value-dir="next"
                    aria-label="Photo suivante"
                    class="absolute right-2 z-10 flex size-8 items-center justify-center rounded-full border border-zinc-200/80 bg-white/90 text-zinc-700 shadow-sm backdrop-blur-sm transition hover:bg-white active:scale-95 dark:border-zinc-700 dark:bg-zinc-900/90 dark:text-zinc-200"
                  >
                    <.icon name="hero-chevron-right" class="size-4" />
                  </button>
                <% end %>

                <%= if not is_merch? and not Map.get(sticker, :custom, false) and length(@filtered_sticker_ids) > 1 do %>
                  <button
                    id="modal-prev-sticker"
                    type="button"
                    phx-click="navigate_sticker"
                    phx-value-dir="prev"
                    aria-label="Sticker précédent"
                    class="absolute left-0 z-10 flex size-9 items-center justify-center rounded-full border border-zinc-200 bg-white/95 text-zinc-700 shadow-sm transition hover:bg-zinc-50 active:scale-95 dark:border-zinc-700 dark:bg-zinc-800/95 dark:text-zinc-200"
                  >
                    <.icon name="hero-chevron-left" class="size-4" />
                  </button>
                <% end %>

                <div class={[
                  "relative flex w-full items-center justify-center overflow-hidden rounded-2xl border",
                  if(is_merch?,
                    do:
                      "h-72 border-zinc-200/80 bg-zinc-100/80 p-3 sm:h-[26rem] dark:border-zinc-800 dark:bg-zinc-950",
                    else:
                      "vinyl-studio-bg mx-11 h-52 border-zinc-100 p-3 sm:h-56 dark:border-zinc-800"
                  )
                ]}>
                  <%= if is_merch? do %>
                    <img
                      id="preview-hd-image"
                      src={active_image_src}
                      alt={sticker.name}
                      phx-click="toggle_lightbox"
                      class="max-h-[17rem] max-w-full cursor-zoom-in rounded-xl object-contain shadow-md transition hover:scale-[1.01] sm:max-h-[24.5rem]"
                    />
                    <button
                      id="open-lightbox-btn"
                      type="button"
                      phx-click="toggle_lightbox"
                      class="absolute bottom-2.5 right-2.5 inline-flex items-center gap-1 rounded-full bg-zinc-900/80 px-2.5 py-1 text-[11px] font-semibold text-white shadow-sm backdrop-blur-sm transition hover:bg-zinc-900"
                    >
                      <.icon name="hero-arrows-pointing-out" class="size-3.5" />
                      <span>Agrandir</span>
                    </button>
                  <% else %>
                    <%= case @preview_scale_mode do %>
                      <% "iphone" -> %>
                        <% geo =
                          preview_scale_geometry(
                            "iphone",
                            cur_format.width_mm,
                            cur_format.height_mm
                          ) %>
                        <div
                          id="scale-preview-iphone"
                          class="relative flex flex-col items-center justify-center"
                        >
                          <div
                            class="relative flex items-center justify-center rounded-[18px] border-2 border-zinc-700/80 bg-zinc-800 shadow-lg transition-all duration-300 ease-out dark:border-zinc-500 dark:bg-zinc-950"
                            style={"width: #{geo.ref_w_px}px; height: #{geo.ref_h_px}px;"}
                          >
                            <%!-- Bloc caméra iPhone --%>
                            <div class="pointer-events-none absolute left-1.5 top-1.5 flex flex-col gap-0.5 rounded-md bg-zinc-900/90 p-1 ring-1 ring-white/10">
                              <span class="block size-1.5 rounded-full bg-zinc-600 ring-1 ring-zinc-400/50" />
                              <span class="block size-1.5 rounded-full bg-zinc-600 ring-1 ring-zinc-400/50" />
                            </div>
                            <img
                              id="scale-preview-sticker"
                              src={sticker.image_path}
                              alt={sticker.name}
                              class="relative z-10 object-contain drop-shadow-md transition-all duration-300 ease-out"
                              style={"width: #{geo.sticker_w_px}px; height: #{geo.sticker_h_px}px;"}
                            />
                          </div>
                          <span class="mt-2 rounded-full border border-zinc-200/80 bg-white/90 px-2.5 py-0.5 text-[10px] font-semibold tabular-nums text-zinc-600 shadow-2xs dark:border-zinc-700 dark:bg-zinc-900/90 dark:text-zinc-300">
                            {geo.ref_label} · Sticker {cur_format.dimensions_label}
                          </span>
                        </div>
                      <% "a4" -> %>
                        <% geo =
                          preview_scale_geometry("a4", cur_format.width_mm, cur_format.height_mm) %>
                        <div
                          id="scale-preview-a4"
                          class="relative flex flex-col items-center justify-center"
                        >
                          <div
                            class="relative flex items-center justify-center rounded-sm border border-zinc-300 bg-white shadow-md transition-all duration-300 ease-out dark:border-zinc-600 dark:bg-zinc-100"
                            style={"width: #{geo.ref_w_px}px; height: #{geo.ref_h_px}px;"}
                          >
                            <img
                              id="scale-preview-sticker"
                              src={sticker.image_path}
                              alt={sticker.name}
                              class="relative z-10 object-contain drop-shadow-sm transition-all duration-300 ease-out"
                              style={"width: #{geo.sticker_w_px}px; height: #{geo.sticker_h_px}px;"}
                            />
                          </div>
                          <span class="mt-2 rounded-full border border-zinc-200/80 bg-white/90 px-2.5 py-0.5 text-[10px] font-semibold tabular-nums text-zinc-600 shadow-2xs dark:border-zinc-700 dark:bg-zinc-900/90 dark:text-zinc-300">
                            {geo.ref_label} · Sticker {cur_format.dimensions_label}
                          </span>
                        </div>
                      <% _ -> %>
                        <img
                          id="preview-hd-image"
                          src={sticker.image_path}
                          alt={sticker.name}
                          class="max-h-44 max-w-full object-contain drop-shadow-md sm:max-h-48"
                        />
                    <% end %>
                  <% end %>
                </div>

                <%= if not is_merch? and not Map.get(sticker, :custom, false) and length(@filtered_sticker_ids) > 1 do %>
                  <button
                    id="modal-next-sticker"
                    type="button"
                    phx-click="navigate_sticker"
                    phx-value-dir="next"
                    aria-label="Sticker suivant"
                    class="absolute right-0 z-10 flex size-9 items-center justify-center rounded-full border border-zinc-200 bg-white/95 text-zinc-700 shadow-sm transition hover:bg-zinc-50 active:scale-95 dark:border-zinc-700 dark:bg-zinc-800/95 dark:text-zinc-200"
                  >
                    <.icon name="hero-chevron-right" class="size-4" />
                  </button>
                <% end %>
              </div>

              <!-- Miniatures des tirages uniques (Lino) ou multi-photos pour Galerie & Merch -->
              <%= if has_variants? do %>
                <div class="mt-3 space-y-2">
                  <div class="flex items-center justify-between text-xs">
                    <span class="font-bold text-zinc-700 dark:text-zinc-200">
                      Choisis ton tirage unique
                    </span>
                    <span class="font-medium tabular-nums text-zinc-500">
                      {Sticker.available_variants_count(sticker)}/{Sticker.total_variants_count(
                        sticker
                      )} disponible(s)
                    </span>
                  </div>
                  <div
                    id="modal-variants-grid"
                    class="grid grid-cols-4 gap-2 sm:grid-cols-5"
                  >
                    <button
                      :if={Sticker.has_distinct_cover?(sticker)}
                      id="modal-variant-cover-btn"
                      type="button"
                      phx-click="select_variant"
                      phx-value-variant_id="cover"
                      class={[
                        "group relative flex flex-col overflow-hidden rounded-2xl border p-1 text-left transition",
                        if(viewing_cover?,
                          do:
                            "border-indigo-600 bg-indigo-50/60 ring-2 ring-indigo-600/70 dark:border-indigo-400 dark:bg-indigo-950/30",
                          else:
                            "border-zinc-200 bg-white hover:border-zinc-400 dark:border-zinc-700 dark:bg-zinc-900"
                        )
                      ]}
                    >
                      <div class="relative aspect-square w-full overflow-hidden rounded-xl bg-zinc-50 dark:bg-zinc-800">
                        <img
                          src={Catalog.thumbnail_path(sticker.image_path)}
                          onerror={"this.onerror=null;this.src='#{sticker.image_path}'"}
                          alt="Présentation"
                          class="h-full w-full object-cover"
                        />
                      </div>
                      <span class="mt-1 truncate px-0.5 text-center text-[10px] font-semibold text-indigo-700 dark:text-indigo-300">
                        Présentation
                      </span>
                    </button>
                    <button
                      :for={variant <- sticker.variants}
                      id={"modal-variant-btn-#{variant.id}"}
                      type="button"
                      phx-click="select_variant"
                      phx-value-variant_id={variant.id}
                      class={[
                        "group relative flex flex-col overflow-hidden rounded-2xl border p-1 text-left transition",
                        if(active_variant && active_variant.id == variant.id,
                          do:
                            "border-zinc-900 bg-zinc-50 ring-2 ring-zinc-900/70 dark:border-white dark:bg-zinc-800 dark:ring-white/70",
                          else:
                            "border-zinc-200 bg-white hover:border-zinc-400 dark:border-zinc-700 dark:bg-zinc-900"
                        ),
                        ProductVariant.sold_out?(variant) && "opacity-60"
                      ]}
                    >
                      <div class="relative aspect-square w-full overflow-hidden rounded-xl bg-zinc-50 dark:bg-zinc-800">
                        <img
                          src={Catalog.thumbnail_path(variant.image_path)}
                          onerror={"this.onerror=null;this.src='#{variant.image_path}'"}
                          alt={variant.label}
                          class={[
                            "h-full w-full object-cover",
                            ProductVariant.sold_out?(variant) && "grayscale"
                          ]}
                        />
                        <span
                          :if={ProductVariant.sold_out?(variant)}
                          class="absolute inset-x-0 bottom-0 bg-rose-600/95 py-0.5 text-center text-[9px] font-bold uppercase text-white"
                        >
                          Vendu
                        </span>
                        <span
                          :if={
                            not ProductVariant.sold_out?(variant) and
                              quantity(@quantities, sticker.id, ProductVariant.format_key(variant)) >
                                0
                          }
                          class="absolute right-0.5 top-0.5 rounded-full bg-emerald-600 px-1 py-0.5 text-[8px] font-bold text-white"
                        >
                          ✓
                        </span>
                      </div>
                      <span class="mt-1 truncate px-0.5 text-center text-[10px] font-semibold text-zinc-700 dark:text-zinc-200">
                        {variant.label}
                      </span>
                    </button>
                  </div>
                </div>
              <% else %>
                <div
                  :if={is_merch? and length(modal_images) > 1}
                  id="modal-photo-thumbs"
                  class="mt-2.5 flex items-center justify-center gap-2 overflow-x-auto py-1 no-scrollbar"
                >
                  <button
                    :for={{img_url, idx} <- Enum.with_index(modal_images)}
                    id={"modal-photo-thumb-#{idx}"}
                    type="button"
                    phx-click="select_modal_photo"
                    phx-value-index={idx}
                    class={[
                      "size-12 shrink-0 overflow-hidden rounded-xl border bg-zinc-50 p-1 transition dark:bg-zinc-800",
                      if(@active_photo_index == idx,
                        do:
                          "border-zinc-900 ring-2 ring-zinc-900/60 dark:border-white dark:ring-white/60",
                        else: "border-zinc-200 opacity-75 hover:opacity-100 dark:border-zinc-700"
                      )
                    ]}
                  >
                    <img
                      src={Catalog.thumbnail_path(img_url)}
                      onerror={"this.onerror=null;this.src='#{img_url}'"}
                      alt={"Photo #{idx + 1}"}
                      class="size-full object-contain"
                    />
                  </button>
                </div>
              <% end %>

              <!-- Sélecteur de mode d'aperçu : HD / vs iPhone / vs A4 (stickers uniquement) -->
              <div :if={not is_merch?} class="mt-2.5 flex justify-center">
                <div
                  role="group"
                  aria-label="Mode d'aperçu"
                  class="inline-flex items-center rounded-full border border-zinc-200/90 bg-zinc-100/90 p-0.5 text-[11px] font-semibold dark:border-zinc-700 dark:bg-zinc-800"
                >
                  <button
                    :for={
                      {mode, label, icon_name} <- [
                        {"hd", "Aperçu HD", "hero-magnifying-glass-plus"},
                        {"iphone", "vs iPhone", "hero-device-phone-mobile"},
                        {"a4", "vs A4", "hero-document"}
                      ]
                    }
                    id={"preview-mode-#{mode}"}
                    type="button"
                    phx-click="set_preview_scale_mode"
                    phx-value-mode={mode}
                    aria-pressed={to_string(@preview_scale_mode == mode)}
                    class={[
                      "inline-flex items-center gap-1 rounded-full px-2.5 py-1 transition active:scale-95",
                      if(@preview_scale_mode == mode,
                        do: "bg-white text-zinc-900 shadow-2xs dark:bg-zinc-900 dark:text-white",
                        else:
                          "text-zinc-500 hover:text-zinc-900 dark:text-zinc-400 dark:hover:text-zinc-100"
                      )
                    ]}
                  >
                    <.icon name={icon_name} class="size-3.5" />
                    <span>{label}</span>
                  </button>
                </div>
              </div>
            </div>
            <div class={if(is_merch?, do: "min-w-0", else: "")}>
              <!-- Nom & Prix du format sélectionné -->
              <div class={if(is_merch?, do: "text-left", else: "mt-4 text-center")}>
                <h3 class="truncate text-lg font-bold tracking-tight text-zinc-900 dark:text-zinc-50">
                  {sticker.name}
                  <span
                    :if={active_variant != nil}
                    class="ml-1 text-sm font-semibold text-violet-700 dark:text-violet-300"
                  >
                    · {active_variant.label}
                  </span>
                </h3>
                <p
                  :if={
                    active_variant != nil and is_binary(active_variant.notes) and
                      active_variant.notes != ""
                  }
                  class="mt-0.5 text-xs italic text-zinc-500 dark:text-zinc-400"
                >
                  {active_variant.notes}
                </p>
                <p class="mt-0.5 text-sm text-zinc-500 dark:text-zinc-400">
                  <span
                    id={"sticker-price-#{sticker.id}"}
                    class="font-bold tabular-nums text-zinc-900 dark:text-zinc-100"
                  >
                    {Catalog.format_price_cents(cur_price)}
                  </span>
                  <span class="text-xs">
                    {if Map.get(sticker, :pay_what_you_want, false),
                      do: "· prix libre",
                      else: "/ pièce"}
                  </span>
                </p>

                <%= if (sticker.tags || []) != [] do %>
                  <div class={
                    if(is_merch?,
                      do: "mt-2 flex flex-wrap items-center gap-1",
                      else: "mt-2 flex flex-wrap items-center justify-center gap-1"
                    )
                  }>
                    <span
                      :for={tag <- sticker.tags}
                      class="rounded-full bg-zinc-100 px-2 py-0.5 text-[10px] font-semibold text-zinc-600 dark:bg-zinc-800 dark:text-zinc-300"
                    >
                      #{tag}
                    </span>
                  </div>
                <% end %>
              </div>

              <% modal_auto_promos = auto_promos_for_sticker(@active_promotions, sticker) %>
              <%= if modal_auto_promos != [] do %>
                <div
                  id="sticker-promo-tiers"
                  class="mt-3 space-y-2 rounded-2xl border border-emerald-200/80 bg-emerald-50/70 p-3 dark:border-emerald-900/50 dark:bg-emerald-950/35"
                >
                  <%= for promo <- modal_auto_promos do %>
                    <% eligible_qty = Map.get(@eligible_qty_by_promo_id, promo.id, 0) %>
                    <% active_t = Promotion.active_tier(promo, eligible_qty) %>
                    <div class="space-y-1.5">
                      <div class="flex items-center justify-between gap-2 text-[11px]">
                        <span class="inline-flex items-center gap-1 font-bold text-emerald-900 dark:text-emerald-200">
                          <.icon
                            name="hero-tag"
                            class="size-3.5 text-emerald-600 dark:text-emerald-400"
                          />
                          <span>{promo.name}</span>
                        </span>
                        <span class="tabular-nums font-medium text-emerald-700 dark:text-emerald-300">
                          {eligible_qty} au panier{if promo.scope_type == "tag",
                            do: " (cumul ##{promo.target_tag})",
                            else: ""}
                        </span>
                      </div>
                      <div class="flex flex-wrap gap-1.5">
                        <%= for tier <- promo.tiers do %>
                          <% unlocked = active_t && active_t["min_qty"] == tier["min_qty"] %>
                          <span class={[
                            "rounded-lg px-2 py-0.5 text-[11px] font-bold tabular-nums transition",
                            if(unlocked,
                              do: "bg-emerald-600 text-white shadow-2xs",
                              else:
                                "border border-emerald-200 bg-white text-emerald-800 dark:border-emerald-800 dark:bg-zinc-900 dark:text-emerald-300"
                            )
                          ]}>
                            {tier["min_qty"]}+ : -{tier["discount_percent"]}%
                          </span>
                        <% end %>
                      </div>
                    </div>
                  <% end %>
                </div>
              <% end %>

              <!-- Sélecteur de format (stickers) ou Fiche infos (Galerie & Merch) -->
              <%= if is_merch? do %>
                <div
                  id="merch-modal-details"
                  class="mt-4 space-y-2.5 rounded-2xl border border-zinc-200/80 bg-zinc-50/70 p-3.5 text-left text-xs dark:border-zinc-800 dark:bg-zinc-800/40"
                >
                  <div class="flex flex-wrap items-center gap-1.5">
                    <span class={[
                      "inline-flex items-center rounded-full px-2 py-0.5 text-[10px] font-bold uppercase text-white",
                      if(sticker.product_type == "art", do: "bg-indigo-600", else: "bg-zinc-800")
                    ]}>
                      {Sticker.product_type_label(sticker.product_type)}
                    </span>
                    <span
                      :if={sticker.preorder}
                      class="inline-flex items-center rounded-full bg-amber-500 px-2 py-0.5 text-[10px] font-bold uppercase text-white"
                    >
                      Prévente
                    </span>
                    <%= cond do %>
                      <% Sticker.out_of_stock?(sticker) -> %>
                        <span class="inline-flex items-center rounded-full bg-rose-100 px-2 py-0.5 text-[10px] font-bold text-rose-800 dark:bg-rose-950 dark:text-rose-300">
                          Épuisé
                        </span>
                      <% is_integer(sticker.stock_quantity) -> %>
                        <span class="inline-flex items-center rounded-full bg-emerald-100 px-2 py-0.5 text-[10px] font-bold tabular-nums text-emerald-800 dark:bg-emerald-950 dark:text-emerald-300">
                          {if sticker.stock_quantity == 1,
                            do: "Dernier exemplaire",
                            else: "#{sticker.stock_quantity} en stock"}
                        </span>
                      <% true -> %>
                    <% end %>
                  </div>

                  <dl class="space-y-1 text-zinc-600 dark:text-zinc-300">
                    <div
                      :if={is_binary(sticker.technique) and sticker.technique != ""}
                      class="flex justify-between gap-2"
                    >
                      <dt class="font-semibold text-zinc-500">Technique</dt>
                      <dd class="text-right font-medium text-zinc-900 dark:text-zinc-100">
                        {sticker.technique}
                      </dd>
                    </div>
                    <div
                      :if={is_binary(sticker.dimensions_label) and sticker.dimensions_label != ""}
                      class="flex justify-between gap-2"
                    >
                      <dt class="font-semibold text-zinc-500">Dimensions</dt>
                      <dd class="text-right font-medium text-zinc-900 dark:text-zinc-100">
                        {sticker.dimensions_label}
                      </dd>
                    </div>
                    <div
                      :if={is_binary(sticker.edition_label) and sticker.edition_label != ""}
                      class="flex justify-between gap-2"
                    >
                      <dt class="font-semibold text-zinc-500">Édition</dt>
                      <dd class="text-right font-medium text-zinc-900 dark:text-zinc-100">
                        {sticker.edition_label}
                      </dd>
                    </div>
                  </dl>

                  <p
                    :if={is_binary(sticker.description) and String.trim(sticker.description) != ""}
                    class="whitespace-pre-line border-t border-zinc-200/80 pt-2 leading-relaxed text-zinc-700 dark:border-zinc-700 dark:text-zinc-300"
                  >
                    {sticker.description}
                  </p>

                  <p
                    :if={
                      sticker.preorder and is_binary(sticker.preorder_note) and
                        String.trim(sticker.preorder_note) != ""
                    }
                    class="rounded-xl border border-amber-200 bg-amber-50 px-2.5 py-1.5 text-[11px] font-medium text-amber-900 dark:border-amber-900/60 dark:bg-amber-950/50 dark:text-amber-200"
                  >
                    <strong>Prévente :</strong> {sticker.preorder_note}
                  </p>
                </div>
              <% else %>
                <%= if length(sticker_formats) > 1 do %>
                  <div class="mt-4 space-y-1.5">
                    <span class="block text-[10px] font-semibold uppercase tracking-wider text-zinc-400 dark:text-zinc-500">
                      Choisir la taille
                    </span>
                    <div class="grid grid-cols-2 gap-2 [&>*]:min-w-0">
                      <%= for format <- sticker_formats do %>
                        <% fmt_qty = quantity(@quantities, sticker.id, format.id) %>
                        <% fmt_price = Formats.price_for(sticker.unit_price_cents, format.id) %>
                        <% is_selected = cur_format_id == format.id %>
                        <button
                          id={"sticker-#{sticker.id}-format-#{format.id}"}
                          type="button"
                          phx-click="select_format"
                          phx-value-id={sticker.id}
                          phx-value-format={format.id}
                          class={[
                            "relative flex min-w-0 flex-col justify-center overflow-hidden rounded-xl border px-3 py-2 text-left transition active:scale-[0.98]",
                            if(is_selected,
                              do:
                                "border-zinc-900 bg-zinc-900 text-white shadow-xs dark:border-white dark:bg-white dark:text-zinc-900",
                              else:
                                "border-zinc-200 bg-zinc-50/90 text-zinc-700 hover:border-zinc-300 hover:bg-zinc-100 dark:border-zinc-800 dark:bg-zinc-800/60 dark:text-zinc-300 dark:hover:bg-zinc-800"
                            )
                          ]}
                        >
                          <div class="flex w-full items-center justify-between gap-1">
                            <span class="truncate text-xs font-semibold leading-tight">
                              {Map.get(format, :short_label, format.label)}
                            </span>
                            <%= if fmt_qty > 0 do %>
                              <span class="shrink-0 rounded-full bg-emerald-600 px-1.5 py-0.5 text-[10px] font-bold tabular-nums leading-none text-white">
                                ×{fmt_qty}
                              </span>
                            <% end %>
                          </div>
                          <span class={[
                            "mt-0.5 truncate text-[11px] leading-tight tabular-nums",
                            if(is_selected,
                              do: "text-zinc-300 dark:text-zinc-600",
                              else: "text-zinc-500 dark:text-zinc-400"
                            )
                          ]}>
                            {format.dimensions_label} · {Catalog.format_price_cents(fmt_price)}
                          </span>
                        </button>
                      <% end %>

                      <button
                        id={"sticker-#{sticker.id}-format-custom"}
                        type="button"
                        phx-click="select_custom_size_mode"
                        phx-value-id={sticker.id}
                        class={[
                          "relative flex min-w-0 flex-col justify-center overflow-hidden rounded-xl border px-3 py-2 text-left transition active:scale-[0.98]",
                          if(is_custom_selected,
                            do:
                              "border-zinc-900 bg-zinc-900 text-white shadow-xs dark:border-white dark:bg-white dark:text-zinc-900",
                            else:
                              "border-zinc-200 bg-zinc-50/90 text-zinc-700 hover:border-zinc-300 hover:bg-zinc-100 dark:border-zinc-800 dark:bg-zinc-800/60 dark:text-zinc-300 dark:hover:bg-zinc-800"
                          )
                        ]}
                      >
                        <div class="flex w-full items-center justify-between gap-1">
                          <span class="truncate text-xs font-semibold leading-tight">
                            Sur-mesure
                          </span>
                          <%= if is_custom_selected and cur_qty > 0 do %>
                            <span class="shrink-0 rounded-full bg-emerald-600 px-1.5 py-0.5 text-[10px] font-bold tabular-nums leading-none text-white">
                              ×{cur_qty}
                            </span>
                          <% end %>
                        </div>
                        <span class={[
                          "mt-0.5 truncate text-[11px] leading-tight tabular-nums",
                          if(is_custom_selected,
                            do: "text-zinc-300 dark:text-zinc-600",
                            else: "text-zinc-500 dark:text-zinc-400"
                          )
                        ]}>
                          {custom_preview_fmt.dimensions_label} · {Catalog.format_price_cents(
                            custom_preview_price
                          )}
                        </span>
                      </button>
                    </div>

                    <div
                      :if={is_custom_selected}
                      id={"custom-size-panel-#{sticker.id}"}
                      class="mt-2 rounded-2xl border border-zinc-200/80 bg-zinc-50/90 p-3 dark:border-zinc-800 dark:bg-zinc-800/60"
                    >
                      <form
                        id={"custom-size-form-#{sticker.id}"}
                        phx-change="set_custom_size"
                        class="space-y-2"
                      >
                        <input type="hidden" name="sticker_id" value={sticker.id} />
                        <div class="flex items-center justify-between gap-2 text-xs">
                          <span class="font-semibold text-zinc-700 dark:text-zinc-200">
                            Taille sur-mesure
                          </span>
                          <span class="font-mono font-bold tabular-nums text-zinc-900 dark:text-zinc-100">
                            {cur_format.dimensions_label} · {Catalog.format_price_cents(cur_price)}
                          </span>
                        </div>
                        <input
                          type="range"
                          name="size_mm"
                          min={custom_bounds.min_mm}
                          max={custom_bounds.max_mm}
                          step="5"
                          value={cur_custom_mm}
                          aria-label="Taille personnalisée en millimètres"
                          class="h-2 w-full cursor-pointer accent-zinc-900 dark:accent-white"
                        />
                        <div class="flex justify-between text-[10px] font-medium tabular-nums text-zinc-400">
                          <span>{div(custom_bounds.min_mm, 10)} cm (0,15 € ≤ 4 cm · 0,20 €+ au-delà)</span>
                          <span>{div(custom_bounds.max_mm, 10)} cm max</span>
                        </div>
                      </form>
                    </div>
                  </div>
                <% else %>
                  <div class="mt-4 flex justify-center">
                    <span
                      id={"sticker-single-size-#{sticker.id}"}
                      class="inline-flex items-center gap-1.5 rounded-xl border border-zinc-200 bg-zinc-50 px-3.5 py-1.5 text-xs font-semibold text-zinc-700 dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-200"
                    >
                      <.icon name="hero-arrows-pointing-out" class="size-3.5 text-zinc-500" />
                      <span>Taille unique · {cur_format.dimensions_label}</span>
                    </span>
                  </div>
                <% end %>
              <% end %>

              <!-- Sélecteur de Prix libre (si activé sur cette pièce) -->
              <%= if Map.get(sticker, :pay_what_you_want, false) do %>
                <% min_free_c = Sticker.effective_min_price_cents(sticker) %>
                <% presets = free_price_presets(sticker) %>
                <div
                  id="free-price-picker"
                  class="mt-4 space-y-2.5 rounded-2xl border border-emerald-200/80 bg-emerald-50/50 p-3.5 dark:border-emerald-900/50 dark:bg-emerald-950/20"
                >
                  <div class="flex flex-wrap items-center justify-between gap-1 text-xs">
                    <span class="font-bold text-emerald-900 dark:text-emerald-200">
                      Prix libre
                    </span>
                    <span class="text-[11px] font-medium text-emerald-700 dark:text-emerald-300">
                      min. {Catalog.format_price_cents(min_free_c)} · conseillé {Catalog.format_price_cents(
                        sticker.unit_price_cents
                      )}
                    </span>
                  </div>
                  <div class="flex flex-wrap gap-1.5">
                    <button
                      :for={preset_c <- presets}
                      id={"free-price-preset-#{preset_c}"}
                      type="button"
                      phx-click="select_free_price"
                      phx-value-sticker_id={sticker.id}
                      phx-value-cents={preset_c}
                      class={[
                        "rounded-xl border px-2.5 py-1 text-xs font-bold tabular-nums transition",
                        if(cur_price == preset_c,
                          do:
                            "border-emerald-700 bg-emerald-700 text-white dark:border-emerald-400 dark:bg-emerald-400 dark:text-zinc-900",
                          else:
                            "border-emerald-200 bg-white text-emerald-900 hover:bg-emerald-100 dark:border-emerald-800 dark:bg-zinc-900 dark:text-emerald-200"
                        )
                      ]}
                    >
                      {Catalog.format_price_cents(preset_c)}
                    </button>
                  </div>
                  <form
                    id={"free-price-form-#{sticker.id}"}
                    phx-change="set_free_price"
                    phx-submit="set_free_price"
                    class="flex items-center gap-2"
                  >
                    <input type="hidden" name="sticker_id" value={sticker.id} />
                    <label class="text-xs font-medium text-zinc-600 dark:text-zinc-300">
                      Ton montant (€) :
                    </label>
                    <input
                      id={"free-price-input-#{sticker.id}"}
                      type="text"
                      inputmode="decimal"
                      name="price_euros"
                      value={format_euro_input(cur_price)}
                      phx-debounce="250"
                      class="w-24 rounded-xl border border-zinc-200 bg-white px-2.5 py-1 text-sm font-bold tabular-nums text-zinc-900 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-100"
                    />
                  </form>
                  <p
                    :if={@free_price_error}
                    id="free-price-error"
                    class="text-[11px] font-semibold text-rose-600 dark:text-rose-400"
                  >
                    {@free_price_error}
                  </p>
                </div>
              <% end %>

              <!-- Contrôle de quantité tactile + Actions rapides -->
              <% sold_out_modal? =
                if(active_variant != nil,
                  do: ProductVariant.sold_out?(active_variant),
                  else: Sticker.out_of_stock?(sticker)
                ) %>
              <% max_modal_qty =
                cond do
                  active_variant != nil -> max(active_variant.stock_quantity || 0, 0)
                  is_integer(sticker.stock_quantity) -> min(99, max(sticker.stock_quantity, 0))
                  true -> 99
                end %>
              <div id="modal-qty-controls" phx-hook=".TactileStepper" class="relative mt-5">
                <%= cond do %>
                  <% viewing_cover? -> %>
                    <div
                      id="modal-pick-variant-hint"
                      class="rounded-2xl border border-indigo-200/80 bg-indigo-50/60 px-4 py-3 text-center text-xs font-semibold text-indigo-800 dark:border-indigo-900/50 dark:bg-indigo-950/30 dark:text-indigo-200"
                    >
                      Aperçu de présentation · Sélectionne un tirage ci-dessus pour l'ajouter au panier.
                    </div>
                  <% sold_out_modal? -> %>
                    <button
                      id="modal-sold-out-btn"
                      type="button"
                      disabled
                      class="inline-flex w-full cursor-not-allowed items-center justify-center rounded-2xl bg-zinc-200 px-4 py-3 text-sm font-semibold text-zinc-500 dark:bg-zinc-800 dark:text-zinc-400"
                    >
                      {if active_variant != nil, do: "Exemplaire déjà vendu", else: "Article épuisé"}
                    </button>
                  <% active_variant != nil and (active_variant.stock_quantity || 0) <= 1 -> %>
                    <div class="space-y-2">
                      <%= if cur_qty == 0 do %>
                        <button
                          id="modal-quick-add-btn"
                          data-tactile="inc"
                          type="button"
                          phx-click="inc"
                          phx-value-id={sticker.id}
                          phx-value-format={cur_format_id}
                          class="inline-flex w-full items-center justify-center gap-2 rounded-2xl bg-zinc-900 px-4 py-3 text-sm font-semibold text-white shadow-sm transition hover:bg-zinc-700 active:scale-[0.97] dark:bg-white dark:text-zinc-900 dark:hover:bg-zinc-200"
                        >
                          <.icon name="hero-sparkles" class="size-4" />
                          <span>Réserver ce tirage ({Catalog.format_price_cents(cur_price)})</span>
                        </button>
                      <% else %>
                        <div class="flex items-center justify-between gap-2 rounded-2xl border border-emerald-200 bg-emerald-50/70 px-3.5 py-2.5 text-xs font-semibold text-emerald-800 dark:border-emerald-900/60 dark:bg-emerald-950/40 dark:text-emerald-200">
                          <span>Tirage réservé dans ton panier ✓</span>
                          <button
                            id={"sticker-dec-#{sticker.id}"}
                            type="button"
                            phx-click="dec"
                            phx-value-id={sticker.id}
                            phx-value-format={cur_format_id}
                            class="rounded-lg bg-white px-2.5 py-1 text-[11px] font-bold text-rose-600 shadow-2xs transition hover:bg-rose-50 dark:bg-zinc-900 dark:text-rose-400"
                          >
                            Retirer
                          </button>
                        </div>
                        <button
                          id="modal-continue-btn"
                          type="button"
                          phx-click="close_sticker_modal"
                          class="inline-flex w-full items-center justify-center rounded-2xl bg-zinc-900 px-4 py-3 text-sm font-semibold text-white shadow-sm transition hover:bg-zinc-700 active:scale-[0.98] dark:bg-white dark:text-zinc-900 dark:hover:bg-zinc-200"
                        >
                          Continuer mes achats
                        </button>
                        <button
                          id="modal-view-cart-btn"
                          type="button"
                          phx-click="open_cart_drawer"
                          class="inline-flex w-full items-center justify-center gap-1.5 rounded-2xl border border-zinc-200 px-4 py-2.5 text-sm font-semibold text-zinc-700 transition hover:bg-zinc-50 active:scale-[0.98] dark:border-zinc-700 dark:text-zinc-200 dark:hover:bg-zinc-800 lg:hidden"
                        >
                          <.icon name="hero-shopping-bag" class="size-4" />
                          <span>Voir le panier</span>
                        </button>
                      <% end %>
                    </div>
                  <% true -> %>
                    <div
                      id="modal-qty-fx"
                      phx-update="ignore"
                      class="pointer-events-none absolute inset-0 overflow-visible"
                      aria-hidden="true"
                    >
                    </div>

                    <div class="flex items-center justify-center gap-5">
                      <button
                        id={"sticker-dec-#{sticker.id}"}
                        data-tactile="dec"
                        type="button"
                        phx-click="dec"
                        phx-value-id={sticker.id}
                        phx-value-format={cur_format_id}
                        disabled={cur_qty == 0}
                        aria-label={"Retirer un #{sticker.name} en format #{cur_format.label}"}
                        class="relative flex size-11 items-center justify-center overflow-visible rounded-full border border-zinc-200 bg-white text-zinc-700 shadow-2xs transition-transform duration-150 hover:scale-105 hover:border-zinc-400 hover:bg-zinc-50 active:scale-90 disabled:cursor-not-allowed disabled:opacity-40 disabled:hover:scale-100 dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-200"
                      >
                        <.icon name="hero-minus" class="size-4" />
                      </button>

                      <span
                        id={"sticker-qty-#{sticker.id}"}
                        data-tactile-qty
                        class="min-w-10 text-center text-xl font-bold tabular-nums text-zinc-900 dark:text-zinc-50"
                      >
                        {cur_qty}
                      </span>

                      <button
                        id={"sticker-inc-#{sticker.id}"}
                        data-tactile="inc"
                        type="button"
                        phx-click="inc"
                        phx-value-id={sticker.id}
                        phx-value-format={cur_format_id}
                        disabled={cur_qty >= max_modal_qty}
                        aria-label={"Ajouter un #{sticker.name} en format #{cur_format.label}"}
                        class="relative flex size-11 items-center justify-center overflow-visible rounded-full bg-zinc-900 text-white shadow-sm transition-transform duration-150 hover:scale-105 hover:bg-zinc-700 active:scale-90 disabled:cursor-not-allowed disabled:opacity-40 disabled:hover:scale-100 dark:bg-white dark:text-zinc-900 dark:hover:bg-zinc-200"
                      >
                        <.icon name="hero-plus" class="size-4" />
                      </button>
                    </div>

                    <div class="mt-5 space-y-2">
                      <%= if cur_qty == 0 do %>
                        <button
                          id="modal-quick-add-btn"
                          data-tactile="inc"
                          type="button"
                          phx-click="inc"
                          phx-value-id={sticker.id}
                          phx-value-format={cur_format_id}
                          class="inline-flex w-full items-center justify-center gap-2 rounded-2xl bg-zinc-900 px-4 py-3 text-sm font-semibold text-white shadow-sm transition hover:bg-zinc-700 active:scale-[0.97] dark:bg-white dark:text-zinc-900 dark:hover:bg-zinc-200"
                        >
                          <.icon name="hero-plus" class="size-4" />
                          <span>Ajouter au panier ({Catalog.format_price_cents(cur_price)})</span>
                        </button>
                      <% else %>
                        <p
                          id="modal-line-subtotal"
                          class="text-center text-xs font-semibold tabular-nums text-emerald-700 dark:text-emerald-300"
                        >
                          ×{cur_qty} · {Catalog.format_price_cents(cur_qty * cur_price)} {if is_merch?,
                            do: "dans ton panier",
                            else: "pour cette taille"}
                        </p>
                        <button
                          id="modal-continue-btn"
                          type="button"
                          phx-click="close_sticker_modal"
                          class="inline-flex w-full items-center justify-center rounded-2xl bg-zinc-900 px-4 py-3 text-sm font-semibold text-white shadow-sm transition hover:bg-zinc-700 active:scale-[0.98] dark:bg-white dark:text-zinc-900 dark:hover:bg-zinc-200"
                        >
                          Continuer mes achats
                        </button>
                        <button
                          id="modal-view-cart-btn"
                          type="button"
                          phx-click="open_cart_drawer"
                          class="inline-flex w-full items-center justify-center gap-1.5 rounded-2xl border border-zinc-200 px-4 py-2.5 text-sm font-semibold text-zinc-700 transition hover:bg-zinc-50 active:scale-[0.98] dark:border-zinc-700 dark:text-zinc-200 dark:hover:bg-zinc-800 lg:hidden"
                        >
                          <.icon name="hero-shopping-bag" class="size-4" />
                          <span>Voir le panier</span>
                        </button>
                      <% end %>
                    </div>
                <% end %>
              </div>

              <script :type={Phoenix.LiveView.ColocatedHook} name=".TactileStepper">
                export default {
                  mounted() {
                    this.pendingBumpAt = 0;

                    this.pulseClass = (el, cls) => {
                      if (!el || matchMedia("(prefers-reduced-motion: reduce)").matches) return;
                      el.classList.remove(cls);
                      void el.offsetWidth;
                      el.classList.add(cls);
                    };

                    this.spawnDelta = (btn, action) => {
                      if (matchMedia("(prefers-reduced-motion: reduce)").matches) return;
                      const fxLayer = this.el.querySelector("#modal-qty-fx");
                      if (!fxLayer) return;

                      const hostRect = this.el.getBoundingClientRect();
                      const btnRect = btn.getBoundingClientRect();
                      const chip = document.createElement("span");
                      chip.textContent = action === "inc" ? "+1" : "-1";
                      chip.className = [
                        "pointer-events-none absolute z-20 select-none rounded-full px-1.5 py-0.5 text-[11px] font-extrabold tabular-nums shadow-xs animate-float-delta",
                        action === "inc"
                          ? "bg-emerald-600 text-white"
                          : "bg-zinc-700 text-white dark:bg-zinc-200 dark:text-zinc-900"
                      ].join(" ");
                      chip.style.left = `${btnRect.left - hostRect.left + btnRect.width / 2}px`;
                      chip.style.top = `${btnRect.top - hostRect.top - 4}px`;

                      const cleanup = () => chip.remove();
                      chip.addEventListener("animationend", cleanup, { once: true });
                      setTimeout(cleanup, 500);
                      fxLayer.appendChild(chip);
                    };

                    this.onClick = (e) => {
                      const btn = e.target.closest("button[data-tactile]");
                      if (!btn || btn.disabled) return;
                      const action = btn.dataset.tactile;
                      this.pendingBumpAt = performance.now();
                      this.pulseClass(btn, "animate-tactile-pop");
                      if (btn.animate && !matchMedia("(prefers-reduced-motion: reduce)").matches) {
                        btn.animate(
                          [
                            { transform: "scale(1)" },
                            { transform: "scale(0.84)" },
                            { transform: "scale(1.1)" },
                            { transform: "scale(1)" }
                          ],
                          { duration: 280, easing: "cubic-bezier(0.22, 1.4, 0.36, 1)" }
                        );
                      }
                      this.pulseClass(this.el.querySelector("[data-tactile-qty]"), "animate-qty-bump");
                      this.spawnDelta(btn, action);
                    };

                    this.el.addEventListener("click", this.onClick);
                  },

                  updated() {
                    if (this.pendingBumpAt && performance.now() - this.pendingBumpAt < 800) {
                      this.pendingBumpAt = 0;
                      const qtyEl = this.el.querySelector("[data-tactile-qty]");
                      if (qtyEl && qtyEl.animate && !matchMedia("(prefers-reduced-motion: reduce)").matches) {
                        qtyEl.animate(
                          [
                            { transform: "scale(1)" },
                            { transform: "scale(1.32)" },
                            { transform: "scale(1)" }
                          ],
                          { duration: 260, easing: "cubic-bezier(0.22, 1.4, 0.36, 1)" }
                        );
                      }
                    }
                  },

                  destroyed() {
                    if (this.onClick) {
                      this.el.removeEventListener("click", this.onClick);
                    }
                  }
                }
              </script>

              <div
                :if={@active_custom_sticker}
                id="custom-share-publish-box"
                class="mt-4 space-y-2.5 rounded-2xl border border-indigo-200/80 bg-indigo-50/60 p-3 dark:border-indigo-900/60 dark:bg-indigo-950/30"
              >
                <div class="flex flex-wrap items-center justify-between gap-2">
                  <span class="text-[11px] font-bold text-indigo-950 dark:text-indigo-200">
                    Partager ou proposer à la boutique
                  </span>
                  <div class="flex flex-wrap items-center gap-1.5">
                    <a
                      id="download-custom-png-link"
                      href={sticker.image_path}
                      download={CustomStickers.download_filename(sticker.name)}
                      class="inline-flex items-center gap-1 rounded-xl border border-indigo-300 bg-white px-2.5 py-1 text-[11px] font-semibold text-indigo-800 shadow-2xs transition hover:bg-indigo-50 active:scale-95 dark:border-indigo-700 dark:bg-zinc-900 dark:text-indigo-200"
                    >
                      <.icon name="hero-arrow-down-tray" class="size-3.5" />
                      <span>Télécharger PNG</span>
                    </a>
                    <button
                      id="copy-custom-share-link"
                      type="button"
                      phx-hook=".CopyShareLink"
                      data-share-path={~p"/s/#{@active_custom_sticker.public_token}"}
                      class="inline-flex items-center gap-1 rounded-xl border border-indigo-300 bg-white px-2.5 py-1 text-[11px] font-semibold text-indigo-800 shadow-2xs transition hover:bg-indigo-50 active:scale-95 dark:border-indigo-700 dark:bg-zinc-900 dark:text-indigo-200"
                    >
                      <.icon name="hero-link" class="size-3.5" />
                      <span data-copy-label>Copier le lien de partage</span>
                    </button>
                  </div>
                </div>

                <script :type={Phoenix.LiveView.ColocatedHook} name=".CopyShareLink">
                  export default {
                    mounted() {
                      this.onClick = async () => {
                        const rel = this.el.dataset.sharePath;
                        if (!rel) return;
                        const url = `${window.location.origin}${rel}`;
                        const labelEl = this.el.querySelector("[data-copy-label]");
                        try {
                          if (navigator.clipboard && navigator.clipboard.writeText) {
                            await navigator.clipboard.writeText(url);
                          }
                          if (labelEl) {
                            labelEl.textContent = "Lien copié ✓";
                            setTimeout(() => {
                              labelEl.textContent = "Copier le lien de partage";
                            }, 2000);
                          }
                        } catch (_e) {
                          if (labelEl) labelEl.textContent = rel;
                        }
                      };
                      this.el.addEventListener("click", this.onClick);
                    },
                    destroyed() {
                      if (this.onClick) this.el.removeEventListener("click", this.onClick);
                    }
                  };
                </script>

                <%= cond do %>
                  <% @active_custom_sticker.publish_status == "pending" -> %>
                    <p
                      id="custom-publish-pending-badge"
                      class="inline-flex w-full items-center justify-center gap-1.5 rounded-xl bg-amber-100 px-3 py-1.5 text-[11px] font-semibold text-amber-900 dark:bg-amber-950/70 dark:text-amber-200"
                    >
                      <.icon name="hero-clock" class="size-3.5" />
                      <span>
                        Proposé pour « {category_name(
                          @categories_by_slug,
                          @active_custom_sticker.requested_category
                        )} » (en attente)
                      </span>
                    </p>
                  <% @active_custom_sticker.publish_status == "approved" -> %>
                    <p
                      id="custom-publish-approved-badge"
                      class="inline-flex w-full items-center justify-center gap-1.5 rounded-xl bg-emerald-100 px-3 py-1.5 text-[11px] font-semibold text-emerald-900 dark:bg-emerald-950/70 dark:text-emerald-200"
                    >
                      <.icon name="hero-check-badge" class="size-3.5" />
                      <span>
                        Publié dans « {category_name(
                          @categories_by_slug,
                          @active_custom_sticker.requested_category
                        )} » ✓
                      </span>
                    </p>
                  <% true -> %>
                    <p class="text-[10px] font-medium text-indigo-800/80 dark:text-indigo-300/80">
                      Lien valable 7 jours (sauf si publié dans la boutique).
                    </p>
                    <form
                      id="request-publish-form"
                      phx-submit="request_custom_publish"
                      class="flex items-center gap-1.5"
                    >
                      <input type="hidden" name="token" value={@active_custom_sticker.public_token} />
                      <select
                        name="category"
                        aria-label="Catégorie souhaitée"
                        class="min-w-0 flex-1 rounded-xl border border-indigo-200 bg-white px-2.5 py-1.5 text-[11px] font-medium text-zinc-800 focus:border-indigo-600 focus:outline-hidden dark:border-indigo-800 dark:bg-zinc-900 dark:text-zinc-100"
                      >
                        <option :for={cat <- @categories} value={cat.slug}>
                          {cat.name}
                        </option>
                      </select>
                      <button
                        id="request-publish-btn"
                        type="submit"
                        class="shrink-0 rounded-xl bg-indigo-600 px-3 py-1.5 text-[11px] font-bold text-white shadow-2xs transition hover:bg-indigo-500 active:scale-95"
                      >
                        Proposer à l'admin
                      </button>
                    </form>
                <% end %>
              </div>

              <div class="mt-2">
                <%= if @cart_count > 0 do %>
                  <button
                    id="modal-open-cart-btn"
                    type="button"
                    phx-click="open_cart_drawer"
                    class="inline-flex w-full items-center justify-center gap-1.5 rounded-xl py-2 text-xs font-semibold text-zinc-600 transition hover:text-zinc-900 dark:text-zinc-400 dark:hover:text-zinc-100 lg:hidden"
                  >
                    <span>
                      Voir le panier ({@cart_count} · {Catalog.format_price_cents(@cart_total_cents)})
                    </span>
                    <.icon name="hero-arrow-right" class="size-3.5" />
                  </button>
                <% end %>
              </div>
            </div>
          </div>
        </div>
      </div>

      <!-- Lightbox HD plein écran pour Galerie & Merch -->
      <div
        :if={@lightbox_open and is_merch?}
        id="merch-lightbox-modal"
        role="dialog"
        aria-modal="true"
        class="fixed inset-0 z-[60] flex flex-col items-center justify-center p-4"
      >
        <div
          id="merch-lightbox-backdrop"
          class="fixed inset-0 bg-black/92 backdrop-blur-sm"
          phx-click="close_lightbox"
          aria-hidden="true"
        />

        <div class="relative z-10 flex w-full max-w-5xl flex-col items-center gap-3">
          <div class="flex w-full items-center justify-between text-white">
            <div class="min-w-0">
              <p class="truncate text-sm font-bold">{sticker.name}</p>
              <p
                :if={active_variant != nil}
                class="truncate text-xs text-violet-300"
              >
                {active_variant.label}
                <span :if={is_binary(active_variant.notes) and active_variant.notes != ""}>
                  · {active_variant.notes}
                </span>
              </p>
            </div>
            <button
              id="close-lightbox-btn"
              type="button"
              phx-click="close_lightbox"
              aria-label="Fermer le zoom"
              class="rounded-full bg-white/15 p-2 text-white transition hover:bg-white/25"
            >
              <.icon name="hero-x-mark" class="size-5" />
            </button>
          </div>

          <div class="relative flex w-full items-center justify-center">
            <button
              :if={has_variants? or length(modal_images) > 1}
              id="lightbox-prev-btn"
              type="button"
              phx-click="step_merch_media"
              phx-value-dir="prev"
              aria-label="Précédent"
              class="absolute left-2 z-10 flex size-10 items-center justify-center rounded-full bg-white/15 text-white transition hover:bg-white/25"
            >
              <.icon name="hero-chevron-left" class="size-5" />
            </button>

            <img
              src={active_image_src}
              alt={sticker.name}
              class="max-h-[82dvh] max-w-[92vw] rounded-xl object-contain shadow-2xl"
            />

            <button
              :if={has_variants? or length(modal_images) > 1}
              id="lightbox-next-btn"
              type="button"
              phx-click="step_merch_media"
              phx-value-dir="next"
              aria-label="Suivant"
              class="absolute right-2 z-10 flex size-10 items-center justify-center rounded-full bg-white/15 text-white transition hover:bg-white/25"
            >
              <.icon name="hero-chevron-right" class="size-5" />
            </button>
          </div>
        </div>
      </div>
    <% end %>
    """
  end

  attr :pending_unlock_category, :any, required: true
  attr :show_password_modal, :any, required: true

  def password_modal(assigns) do
    ~H"""
    <%= if @show_password_modal do %>
      <% modal_cat_name =
        if @pending_unlock_category, do: @pending_unlock_category.name, else: "Bicus" %>
      <div
        id="bicus-password-modal-wrapper"
        class="fixed inset-0 z-50 flex items-center justify-center p-4"
      >
        <div
          id="bicus-password-backdrop"
          class="fixed inset-0 bg-black/60 backdrop-blur-xs transition-opacity"
          phx-click="close_password_modal"
          aria-hidden="true"
        />

        <div
          id="bicus-password-modal"
          role="dialog"
          aria-modal="true"
          class="relative z-10 w-full max-w-md rounded-3xl border border-zinc-200 bg-white p-6 shadow-2xl dark:border-zinc-800 dark:bg-zinc-900 sm:p-7"
          phx-window-keydown="close_password_modal"
          phx-key="escape"
        >
          <div class="flex items-start justify-between gap-4">
            <div class="flex size-11 items-center justify-center rounded-2xl bg-amber-100 text-amber-700 dark:bg-amber-950 dark:text-amber-400">
              <.icon name="hero-lock-closed" class="size-6" />
            </div>
            <button
              id="close-password-modal-btn"
              type="button"
              phx-click="close_password_modal"
              class="rounded-xl p-1.5 text-zinc-400 hover:bg-zinc-100 hover:text-zinc-700 dark:hover:bg-zinc-800 dark:hover:text-zinc-200"
            >
              <.icon name="hero-x-mark" class="size-5" />
            </button>
          </div>

          <div class="mt-4">
            <h3 class="text-lg font-bold tracking-tight text-zinc-900 dark:text-zinc-50">
              Catégorie {modal_cat_name} protégée
            </h3>
            <p class="mt-1 text-sm text-zinc-600 dark:text-zinc-400">
              Cette section est réservée et contient les visuels de la catégorie « {modal_cat_name} ». Saisis le mot de passe pour y accéder.
            </p>
          </div>

          <form phx-submit="unlock_category" class="mt-6 space-y-4">
            <div>
              <label
                for="bicus-password-input"
                class="block text-xs font-semibold uppercase tracking-wider text-zinc-700 dark:text-zinc-300"
              >
                Mot de passe d'accès
              </label>
              <input
                id="bicus-password-input"
                name="password"
                type="password"
                required
                autofocus
                placeholder="Saisis le mot de passe..."
                class="mt-1.5 block w-full rounded-xl border border-zinc-300 bg-white px-3.5 py-2.5 text-sm text-zinc-900 shadow-sm focus:border-zinc-900 focus:outline-hidden focus:ring-1 focus:ring-zinc-900 dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-50 dark:focus:border-white dark:focus:ring-white"
              />
            </div>

            <div class="flex items-center justify-end gap-3 pt-2">
              <button
                type="button"
                phx-click="close_password_modal"
                class="rounded-xl border border-zinc-200 px-4 py-2 text-sm font-medium text-zinc-700 hover:bg-zinc-50 dark:border-zinc-700 dark:text-zinc-300 dark:hover:bg-zinc-800"
              >
                Annuler
              </button>
              <button
                id="unlock-bicus-btn"
                type="submit"
                class="inline-flex items-center gap-1.5 rounded-xl bg-zinc-900 px-5 py-2 text-sm font-semibold text-white shadow hover:bg-zinc-700 dark:bg-white dark:text-zinc-900 dark:hover:bg-zinc-200"
              >
                <.icon name="hero-key" class="size-4" />
                <span>Déverrouiller</span>
              </button>
            </div>
          </form>
        </div>
      </div>
    <% end %>
    """
  end
end
