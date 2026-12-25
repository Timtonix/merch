defmodule StickerShopWeb.Admin.MerchModalComponent do
  @moduledoc false
  use StickerShopWeb, :html

  import StickerShopWeb.Admin.FormParsers

  alias StickerShop.Catalog
  alias StickerShop.Catalog.Sticker

  attr :active_admin_sticker, :any, required: true
  attr :active_blocking_orders_count, :integer, default: 0
  attr :active_merch_orders, :any, required: true
  attr :all_tags, :any, required: true
  attr :edit_sticker_form, :any, required: true
  attr :image_preview_open, :boolean, default: false
  attr :merch_items, :any, required: true
  attr :uploads, :any, required: true

  def merch_modal(assigns) do
    ~H"""
    <% sticker = @active_admin_sticker %>
    <% variants = Sticker.loaded_variants(sticker) %>
    <% has_variants? = Sticker.has_variants?(sticker) %>
    <% orders_by_variant_id = Map.new(@active_merch_orders, &{&1.variant_id, &1}) %>
    <% total_ordered_qty = Enum.reduce(@active_merch_orders, 0, &(&1.quantity + &2)) %>
    <div
      id="admin-sticker-modal-wrapper"
      class="fixed inset-0 z-50 flex items-end justify-center sm:items-center sm:p-4"
    >
      <div
        id="admin-sticker-backdrop"
        class="fixed inset-0 bg-black/65 backdrop-blur-xs transition-opacity"
        phx-click="close_admin_sticker_modal"
        aria-hidden="true"
      />

      <div
        id="admin-sticker-modal"
        role="dialog"
        aria-modal="true"
        phx-window-keydown={if !@image_preview_open, do: "close_admin_sticker_modal"}
        phx-key="escape"
        class="relative z-10 max-h-[92dvh] w-full overflow-y-auto rounded-t-3xl border border-zinc-200 bg-white px-5 pb-6 pt-3 shadow-2xl dark:border-zinc-800 dark:bg-zinc-900 sm:max-w-2xl sm:rounded-3xl sm:p-6"
      >
        <div class="mx-auto mb-3 h-1 w-10 rounded-full bg-zinc-300 dark:bg-zinc-700 sm:hidden" />

        <!-- Header modale Merch : statut + type + navigation -->
        <div class="flex items-center justify-between gap-2 pb-3">
          <div class="flex flex-wrap items-center gap-1.5">
            <span class={[
              "inline-flex items-center rounded-full px-2.5 py-0.5 text-[11px] font-bold",
              if(sticker.active,
                do: "bg-emerald-100 text-emerald-800 dark:bg-emerald-950 dark:text-emerald-300",
                else: "bg-zinc-200 text-zinc-700 dark:bg-zinc-800 dark:text-zinc-300"
              )
            ]}>
              {if sticker.active, do: "Actif", else: "Inactif"}
            </span>
            <span class="rounded-full bg-indigo-100 px-2.5 py-0.5 text-[11px] font-bold text-indigo-800 dark:bg-indigo-950 dark:text-indigo-300">
              {Sticker.product_type_label(sticker.product_type)}
            </span>
            <%= cond do %>
              <% has_variants? -> %>
                <span class="rounded-full border border-zinc-200 bg-zinc-50 px-2 py-0.5 text-[11px] font-semibold tabular-nums text-zinc-700 dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-300">
                  {Sticker.available_variants_count(sticker)}/{Sticker.total_variants_count(sticker)} tirages
                </span>
              <% is_integer(sticker.stock_quantity) -> %>
                <span class="rounded-full border border-zinc-200 bg-zinc-50 px-2 py-0.5 text-[11px] font-semibold tabular-nums text-zinc-700 dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-300">
                  Stock : {sticker.stock_quantity}
                </span>
              <% true -> %>
            <% end %>
          </div>

          <div class="flex items-center gap-1">
            <button
              id="admin-copy-sticker-link"
              type="button"
              phx-hook=".AdminCopyMerchLink"
              data-share-path={~p"/galerie/#{sticker.share_token}"}
              class="inline-flex items-center gap-1 rounded-xl border border-zinc-200 px-2 py-1 text-[11px] font-semibold text-zinc-600 transition hover:bg-zinc-100 active:scale-95 dark:border-zinc-700 dark:text-zinc-300 dark:hover:bg-zinc-800"
            >
              <.icon name="hero-link" class="size-3.5" />
              <span data-copy-label>Lien direct</span>
            </button>

            <script :type={Phoenix.LiveView.ColocatedHook} name=".AdminCopyMerchLink">
              export default {
                mounted() {
                  this.onClick = async () => {
                    const rel = this.el.dataset.sharePath;
                    if (!rel) return;
                    const labelEl = this.el.querySelector("[data-copy-label]");
                    try {
                      await navigator.clipboard.writeText(`${window.location.origin}${rel}`);
                      if (labelEl) {
                        labelEl.textContent = "Lien copié ✓";
                        setTimeout(() => { labelEl.textContent = "Lien direct"; }, 1800);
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

            <%= if length(@merch_items) > 1 do %>
              <button
                id="admin-modal-prev-sticker"
                type="button"
                phx-click="navigate_admin_sticker"
                phx-value-dir="prev"
                aria-label="Pièce précédente"
                class="flex size-8 items-center justify-center rounded-xl border border-zinc-200 text-zinc-600 hover:bg-zinc-100 dark:border-zinc-700 dark:text-zinc-300 dark:hover:bg-zinc-800"
              >
                <.icon name="hero-chevron-left" class="size-4" />
              </button>
              <button
                id="admin-modal-next-sticker"
                type="button"
                phx-click="navigate_admin_sticker"
                phx-value-dir="next"
                aria-label="Pièce suivante"
                class="flex size-8 items-center justify-center rounded-xl border border-zinc-200 text-zinc-600 hover:bg-zinc-100 dark:border-zinc-700 dark:text-zinc-300 dark:hover:bg-zinc-800"
              >
                <.icon name="hero-chevron-right" class="size-4" />
              </button>
            <% end %>

            <button
              id="close-admin-sticker-modal-btn"
              type="button"
              phx-click="close_admin_sticker_modal"
              aria-label="Fermer"
              class="rounded-xl p-1.5 text-zinc-400 transition hover:bg-zinc-100 hover:text-zinc-700 dark:hover:bg-zinc-800 dark:hover:text-zinc-200"
            >
              <.icon name="hero-x-mark" class="size-5" />
            </button>
          </div>
        </div>

        <!-- Aperçu HD sur fond galerie sobre -->
        <div class="flex h-48 w-full items-center justify-center rounded-2xl border border-zinc-200/80 bg-zinc-100 p-4 dark:border-zinc-800 dark:bg-zinc-950">
          <img
            src={sticker.image_path}
            alt={sticker.name}
            class={[
              "max-h-40 max-w-full rounded-lg object-contain drop-shadow-md",
              not sticker.active && "opacity-60 grayscale"
            ]}
          />
        </div>

        <!-- Changer la photo de présentation (avec phx-change obligatoire pour LiveView uploads) -->
        <form
          id="update-merch-cover-form"
          phx-change="validate_merch_uploads"
          phx-submit="update_merch_cover"
          phx-drop-target={@uploads.edit_merch_cover_image.ref}
          class="mt-2.5 space-y-2 rounded-2xl border border-dashed border-zinc-200 bg-zinc-50/60 px-3 py-2.5 text-xs dark:border-zinc-700 dark:bg-zinc-800/40"
        >
          <input type="hidden" name="sticker_id" value={sticker.id} />
          <div class="flex flex-wrap items-center justify-between gap-2">
            <label class="cursor-pointer font-semibold text-indigo-700 underline hover:text-indigo-500 dark:text-indigo-300">
              Changer la photo de présentation
              <.live_file_input upload={@uploads.edit_merch_cover_image} class="sr-only" />
            </label>
            <div
              :for={entry <- @uploads.edit_merch_cover_image.entries}
              class="flex items-center gap-2"
            >
              <.live_img_preview
                entry={entry}
                class="size-8 rounded-lg bg-white object-contain"
              />
              <span class="max-w-32 truncate text-[11px] text-zinc-600 dark:text-zinc-300">
                {entry.client_name}
              </span>
              <button
                type="button"
                phx-click="cancel_edit_merch_cover_upload"
                phx-value-ref={entry.ref}
                class="text-zinc-400 hover:text-rose-600"
              >
                ×
              </button>
              <button
                id="submit-merch-cover-btn"
                type="submit"
                class="rounded-xl bg-indigo-600 px-2.5 py-1 text-[11px] font-semibold text-white hover:bg-indigo-500"
              >
                Enregistrer
              </button>
            </div>
          </div>

          <p
            :for={err <- upload_errors(@uploads.edit_merch_cover_image)}
            class="text-[11px] font-semibold text-rose-600 dark:text-rose-400"
          >
            {upload_error_to_string(err)}
          </p>
          <div :for={entry <- @uploads.edit_merch_cover_image.entries}>
            <p
              :for={err <- upload_errors(@uploads.edit_merch_cover_image, entry)}
              class="text-[11px] font-semibold text-rose-600 dark:text-rose-400"
            >
              {entry.client_name} : {upload_error_to_string(err)}
            </p>
          </div>
        </form>

        <!-- Formulaire d'édition complète Merch / Art -->
        <.form
          for={@edit_sticker_form}
          id={"edit-sticker-form-#{sticker.id}"}
          phx-change="validate_edit_sticker"
          phx-submit="update_sticker"
          class="mt-4 space-y-3 rounded-2xl border border-zinc-200/80 bg-zinc-50/80 p-4 dark:border-zinc-800 dark:bg-zinc-800/40"
        >
          <input type="hidden" name="sticker_id" value={sticker.id} />

          <div class="grid grid-cols-1 gap-3 sm:grid-cols-[minmax(0,1fr)_8rem]">
            <.input
              field={@edit_sticker_form[:name]}
              type="text"
              label="Titre de la pièce"
              required
            />
            <.input
              field={@edit_sticker_form[:price_euros]}
              type="text"
              label={
                if(@edit_sticker_form[:pay_what_you_want].value in [true, "true"],
                  do: "Prix conseillé (€)",
                  else: "Prix (€)"
                )
              }
              required
            />
          </div>

          <div class="grid grid-cols-1 gap-3 sm:grid-cols-2">
            <.input
              field={@edit_sticker_form[:product_type]}
              type="select"
              label="Type"
              options={[
                {"Affiche / Lino / Art", "art"},
                {"Merch / Textile / Autre", "merch"}
              ]}
            />
            <%= if has_variants? do %>
              <div class="flex flex-col justify-center rounded-xl border border-indigo-200/80 bg-indigo-50/50 px-3 py-2 text-xs text-indigo-800 dark:border-indigo-900/50 dark:bg-indigo-950/30 dark:text-indigo-200">
                <span class="font-semibold">Stock géré par tirages uniques</span>
                <span class="text-[11px] opacity-80">
                  {Sticker.available_variants_count(sticker)}/{Sticker.total_variants_count(sticker)} disponible(s) ci-dessous
                </span>
              </div>
            <% else %>
              <.input
                field={@edit_sticker_form[:stock_quantity]}
                type="number"
                label="Stock (vide = illimité)"
                min="0"
              />
            <% end %>
          </div>

          <div class="grid grid-cols-1 gap-3 sm:grid-cols-2">
            <.input
              field={@edit_sticker_form[:unit_cost_euros]}
              type="text"
              label="Coût matière (€ opt.)"
            />
            <.input
              field={@edit_sticker_form[:dimensions_label]}
              type="text"
              label="Dimensions"
            />
          </div>

          <div class="grid grid-cols-1 gap-3 sm:grid-cols-2">
            <.input
              field={@edit_sticker_form[:technique]}
              type="text"
              label="Technique / Support"
            />
            <.input
              field={@edit_sticker_form[:edition_label]}
              type="text"
              label="Édition / tirage"
            />
          </div>

          <.input
            field={@edit_sticker_form[:description]}
            type="textarea"
            label="Description"
            rows="3"
          />

          <div class="space-y-2 rounded-2xl border border-amber-200/80 bg-amber-50/40 p-3 dark:border-amber-900/50 dark:bg-amber-950/20">
            <.input
              field={@edit_sticker_form[:preorder]}
              type="checkbox"
              label="Mode prévente"
            />
            <div :if={@edit_sticker_form[:preorder].value in [true, "true"]}>
              <.input
                field={@edit_sticker_form[:preorder_note]}
                type="text"
                label="Note prévente"
                placeholder="ex: Remise en main propre prévue mi-janvier"
              />
            </div>
          </div>

          <div class="space-y-2 rounded-2xl border border-emerald-200/80 bg-emerald-50/40 p-3 dark:border-emerald-900/50 dark:bg-emerald-950/20">
            <.input
              field={@edit_sticker_form[:pay_what_you_want]}
              type="checkbox"
              label="Prix libre (conseillé = Prix ci-dessus)"
            />
            <div :if={@edit_sticker_form[:pay_what_you_want].value in [true, "true"]}>
              <.input
                field={@edit_sticker_form[:min_price_euros]}
                type="text"
                label="Prix minimum (€ · défaut 1,00 €)"
                placeholder="ex: 5.00"
              />
            </div>
          </div>

          <div class="space-y-1.5">
            <.input
              field={@edit_sticker_form[:tags]}
              type="text"
              label="Tags (séparés par virgules)"
              placeholder="ex: lino, affiche, edition"
            />
            <%= if @all_tags != [] do %>
              <% selected_edit_tags =
                Sticker.parse_tags(@edit_sticker_form[:tags].value || "") %>
              <div class="flex flex-wrap items-center gap-1">
                <span class="text-[10px] font-medium text-zinc-400">Raccourcis :</span>
                <button
                  :for={tag <- @all_tags}
                  type="button"
                  phx-click="toggle_edit_sticker_tag"
                  phx-value-tag={tag}
                  class={[
                    "rounded-full px-2 py-0.5 text-[10px] font-semibold transition",
                    if(tag in selected_edit_tags,
                      do: "bg-zinc-900 text-white dark:bg-white dark:text-zinc-900",
                      else:
                        "border border-zinc-200 bg-white text-zinc-600 hover:bg-zinc-100 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-300"
                    )
                  ]}
                >
                  #{tag}
                </button>
              </div>
            <% end %>
          </div>

          <button
            id={"save-edit-sticker-#{sticker.id}"}
            type="submit"
            class="w-full rounded-xl bg-zinc-900 px-4 py-2.5 text-xs font-semibold text-white shadow-xs transition hover:bg-zinc-700 dark:bg-white dark:text-zinc-900 dark:hover:bg-zinc-200"
          >
            Enregistrer les modifications
          </button>
        </.form>

        <!-- Gestion des exemplaires uniques / tirages -->
        <div
          id="admin-variants-section"
          class="mt-5 space-y-3 border-t border-zinc-100 pt-4 dark:border-zinc-800"
        >
          <div class="flex items-center justify-between gap-2">
            <h4 class="text-xs font-bold uppercase tracking-wider text-zinc-600 dark:text-zinc-300">
              Exemplaires uniques ({length(variants)})
            </h4>
            <span
              :if={has_variants?}
              class="text-[11px] font-semibold text-indigo-600 dark:text-indigo-400"
            >
              {Sticker.available_variants_count(sticker)}/{Sticker.total_variants_count(sticker)} dispo(s)
            </span>
          </div>

          <div :if={variants != []} class="space-y-2">
            <div
              :for={{variant, v_idx} <- Enum.with_index(variants)}
              id={"admin-variant-row-#{variant.id}"}
              class="space-y-2 rounded-2xl border border-zinc-200/80 bg-zinc-50/70 p-2.5 dark:border-zinc-700 dark:bg-zinc-800/50"
            >
              <% linked_order_item = Map.get(orders_by_variant_id, variant.id) %>
              <div class="flex items-start gap-2.5">
                <button
                  type="button"
                  phx-click="open_admin_image_preview"
                  phx-value-src={variant.image_path}
                  phx-value-title={"#{sticker.name} · #{variant.label}"}
                  class="group relative size-14 shrink-0 overflow-hidden rounded-xl border border-zinc-200 bg-white p-0.5 transition hover:border-indigo-400 dark:border-zinc-700 dark:bg-zinc-900"
                  title="Agrandir ce tirage"
                >
                  <img
                    src={Catalog.thumbnail_path(variant.image_path)}
                    onerror={"this.onerror=null;this.src='#{variant.image_path}'"}
                    alt={variant.label}
                    class={[
                      "h-full w-full object-contain",
                      variant.stock_quantity <= 0 && "opacity-50 grayscale"
                    ]}
                  />
                </button>

                <form
                  id={"rename-variant-form-#{variant.id}"}
                  phx-submit="rename_variant"
                  class="flex min-w-0 flex-1 flex-col gap-1.5"
                >
                  <input type="hidden" name="variant_id" value={variant.id} />
                  <div class="flex items-center gap-1.5">
                    <input
                      type="text"
                      name="label"
                      value={variant.label}
                      class="min-w-0 flex-1 rounded-lg border border-zinc-200 bg-white px-2 py-1 text-xs font-semibold text-zinc-800 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-100"
                    />
                    <button
                      type="submit"
                      class="rounded-lg bg-zinc-900 px-2.5 py-1 text-[10px] font-bold text-white hover:bg-zinc-700 dark:bg-white dark:text-zinc-900"
                    >
                      OK
                    </button>
                  </div>
                  <input
                    type="text"
                    name="notes"
                    value={variant.notes || ""}
                    placeholder="Note opt. (papier, défaut, couleur...)"
                    class="w-full rounded-lg border border-zinc-200/80 bg-white/80 px-2 py-1 text-[11px] text-zinc-700 placeholder-zinc-400 dark:border-zinc-700 dark:bg-zinc-900/70 dark:text-zinc-200"
                  />
                </form>

                <div class="flex shrink-0 flex-col items-end gap-1">
                  <div class="flex items-center gap-1">
                    <button
                      :if={v_idx > 0}
                      id={"move-variant-up-#{variant.id}"}
                      type="button"
                      phx-click="move_variant"
                      phx-value-variant_id={variant.id}
                      phx-value-dir="up"
                      title="Monter"
                      class="rounded-lg border border-zinc-200 bg-white p-1 text-zinc-500 hover:bg-zinc-100 hover:text-zinc-900 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-400"
                    >
                      <.icon name="hero-chevron-up" class="size-3" />
                    </button>
                    <button
                      :if={v_idx < length(variants) - 1}
                      id={"move-variant-down-#{variant.id}"}
                      type="button"
                      phx-click="move_variant"
                      phx-value-variant_id={variant.id}
                      phx-value-dir="down"
                      title="Descendre"
                      class="rounded-lg border border-zinc-200 bg-white p-1 text-zinc-500 hover:bg-zinc-100 hover:text-zinc-900 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-400"
                    >
                      <.icon name="hero-chevron-down" class="size-3" />
                    </button>
                    <button
                      id={"toggle-variant-sold-#{variant.id}"}
                      type="button"
                      phx-click="toggle_variant_sold"
                      phx-value-variant_id={variant.id}
                      class={[
                        "rounded-lg px-2 py-1 text-[10px] font-bold transition",
                        if(variant.stock_quantity > 0,
                          do:
                            "bg-emerald-100 text-emerald-800 hover:bg-emerald-200 dark:bg-emerald-950 dark:text-emerald-300",
                          else:
                            "bg-rose-100 text-rose-800 hover:bg-rose-200 dark:bg-rose-950 dark:text-rose-300"
                        )
                      ]}
                    >
                      {if variant.stock_quantity > 0, do: "Dispo", else: "Vendu"}
                    </button>
                    <button
                      id={"delete-variant-#{variant.id}"}
                      type="button"
                      phx-click="delete_variant"
                      phx-value-variant_id={variant.id}
                      data-confirm={"Supprimer le tirage « #{variant.label} » ?"}
                      class="rounded-lg p-1 text-zinc-400 hover:bg-rose-50 hover:text-rose-600 dark:hover:bg-rose-950/40"
                      title="Supprimer ce tirage"
                    >
                      <.icon name="hero-trash" class="size-3.5" />
                    </button>
                  </div>

                  <span
                    :if={linked_order_item}
                    class="inline-flex items-center gap-1 rounded-full bg-indigo-100 px-2 py-0.5 text-[10px] font-semibold text-indigo-800 dark:bg-indigo-950 dark:text-indigo-200"
                  >
                    Cmd #{linked_order_item.order.id} · {linked_order_item.order.customer_name} ({if linked_order_item.order.paid,
                      do: "Payé ✓",
                      else: "À encaisser"})
                  </span>
                </div>
              </div>
            </div>
          </div>

          <form
            id="add-merch-variants-form"
            phx-change="validate_merch_uploads"
            phx-submit="add_merch_variants"
            phx-drop-target={@uploads.new_variant_images.ref}
            class="rounded-2xl border border-dashed border-zinc-300 bg-zinc-50/60 p-3 dark:border-zinc-700 dark:bg-zinc-800/30"
          >
            <input type="hidden" name="sticker_id" value={sticker.id} />
            <div class="flex flex-wrap items-center justify-between gap-2">
              <label class="cursor-pointer text-xs font-semibold text-indigo-700 underline hover:text-indigo-500 dark:text-indigo-300">
                + Ajouter des tirages uniques
                <.live_file_input upload={@uploads.new_variant_images} class="sr-only" />
              </label>
              <button
                :if={@uploads.new_variant_images.entries != []}
                id="submit-new-variants-btn"
                type="submit"
                class="rounded-xl bg-indigo-600 px-3 py-1.5 text-xs font-semibold text-white hover:bg-indigo-500"
              >
                Ajouter ({length(@uploads.new_variant_images.entries)})
              </button>
            </div>

            <div
              :if={@uploads.new_variant_images.entries != []}
              class="mt-2.5 grid grid-cols-2 gap-2 sm:grid-cols-3"
            >
              <div
                :for={entry <- @uploads.new_variant_images.entries}
                class="flex items-center gap-2 rounded-xl border border-zinc-200 bg-white p-1.5 text-[11px] dark:border-zinc-700 dark:bg-zinc-900"
              >
                <.live_img_preview
                  entry={entry}
                  class="size-9 shrink-0 rounded-lg bg-zinc-50 object-contain"
                />
                <div class="min-w-0 flex-1">
                  <p class="truncate font-medium text-zinc-700 dark:text-zinc-200">
                    {entry.client_name}
                  </p>
                  <div class="mt-1 h-1 w-full overflow-hidden rounded-full bg-zinc-200 dark:bg-zinc-700">
                    <div
                      class="h-full bg-indigo-600 transition-all"
                      style={"width: #{entry.progress}%"}
                    />
                  </div>
                </div>
                <button
                  type="button"
                  phx-click="cancel_variant_upload"
                  phx-value-ref={entry.ref}
                  class="shrink-0 text-zinc-400 hover:text-rose-600"
                >
                  ×
                </button>
              </div>
            </div>

            <p
              :for={err <- upload_errors(@uploads.new_variant_images)}
              class="mt-2 text-[11px] font-semibold text-rose-600 dark:text-rose-400"
            >
              {upload_error_to_string(err)}
            </p>
            <div :for={entry <- @uploads.new_variant_images.entries}>
              <p
                :for={err <- upload_errors(@uploads.new_variant_images, entry)}
                class="mt-1 text-[11px] font-semibold text-rose-600 dark:text-rose-400"
              >
                {entry.client_name} : {upload_error_to_string(err)}
              </p>
            </div>
          </form>
        </div>

        <!-- Gestion des photos supplémentaires (hors tirages uniques) -->
        <div
          :if={not has_variants?}
          id="admin-extra-images-section"
          class="mt-5 space-y-3 border-t border-zinc-100 pt-4 dark:border-zinc-800"
        >
          <h4 class="text-xs font-bold uppercase tracking-wider text-zinc-600 dark:text-zinc-300">
            Photos supplémentaires ({length(sticker.extra_images)})
          </h4>

          <div
            :if={sticker.extra_images != []}
            class="flex flex-wrap gap-2"
          >
            <div
              :for={extra_img <- sticker.extra_images}
              class="group relative size-16 overflow-hidden rounded-xl border border-zinc-200 bg-zinc-50 p-1 dark:border-zinc-700 dark:bg-zinc-800"
            >
              <img
                src={Catalog.thumbnail_path(extra_img)}
                onerror={"this.onerror=null;this.src='#{extra_img}'"}
                alt={sticker.name}
                class="h-full w-full object-contain"
              />
              <button
                type="button"
                phx-click="remove_merch_extra_image"
                phx-value-sticker_id={sticker.id}
                phx-value-path={extra_img}
                data-confirm="Supprimer cette photo supplémentaire ?"
                class="absolute right-0.5 top-0.5 flex size-5 items-center justify-center rounded-full bg-rose-600 text-[11px] font-bold text-white shadow hover:bg-rose-500"
                title="Supprimer cette photo"
              >
                ×
              </button>
            </div>
          </div>

          <form
            id="add-merch-extra-images-form"
            phx-change="validate_merch_uploads"
            phx-submit="add_merch_extra_images"
            phx-drop-target={@uploads.new_extra_images.ref}
            class="rounded-2xl border border-dashed border-zinc-300 bg-zinc-50/60 p-3 dark:border-zinc-700 dark:bg-zinc-800/30"
          >
            <input type="hidden" name="sticker_id" value={sticker.id} />
            <div class="flex flex-wrap items-center justify-between gap-2">
              <label class="cursor-pointer text-xs font-semibold text-indigo-700 underline hover:text-indigo-500 dark:text-indigo-300">
                + Ajouter des photos supplémentaires
                <.live_file_input upload={@uploads.new_extra_images} class="sr-only" />
              </label>
              <button
                :if={@uploads.new_extra_images.entries != []}
                id="submit-new-extra-images-btn"
                type="submit"
                class="rounded-xl bg-indigo-600 px-3 py-1.5 text-xs font-semibold text-white hover:bg-indigo-500"
              >
                Ajouter ({length(@uploads.new_extra_images.entries)})
              </button>
            </div>

            <div
              :if={@uploads.new_extra_images.entries != []}
              class="mt-2 flex flex-wrap gap-1.5"
            >
              <span
                :for={entry <- @uploads.new_extra_images.entries}
                class="inline-flex items-center gap-1.5 rounded-lg bg-white px-2 py-1 text-[11px] font-medium text-zinc-700 shadow-2xs dark:bg-zinc-900 dark:text-zinc-200"
              >
                <.live_img_preview entry={entry} class="size-5 rounded object-contain" />
                <span class="max-w-28 truncate">{entry.client_name}</span>
                <button
                  type="button"
                  phx-click="cancel_extra_image_upload"
                  phx-value-ref={entry.ref}
                  class="text-zinc-400 hover:text-rose-600"
                >
                  ×
                </button>
              </span>
            </div>

            <p
              :for={err <- upload_errors(@uploads.new_extra_images)}
              class="mt-2 text-[11px] font-semibold text-rose-600 dark:text-rose-400"
            >
              {upload_error_to_string(err)}
            </p>
          </form>
        </div>

        <!-- Ventes & Préventes associées à cette pièce -->
        <div
          id="admin-merch-orders-section"
          class="mt-5 space-y-2.5 border-t border-zinc-100 pt-4 dark:border-zinc-800"
        >
          <div class="flex items-center justify-between gap-2">
            <h4 class="text-xs font-bold uppercase tracking-wider text-zinc-600 dark:text-zinc-300">
              Ventes & Préventes ({length(@active_merch_orders)})
            </h4>
            <span
              :if={total_ordered_qty > 0}
              class="text-[11px] font-semibold tabular-nums text-emerald-700 dark:text-emerald-400"
            >
              {total_ordered_qty} exemplaire(s) commandé(s)
            </span>
          </div>

          <%= if @active_merch_orders == [] do %>
            <p class="text-xs text-zinc-500">Aucune commande active pour cette pièce.</p>
          <% else %>
            <div class="max-h-48 space-y-1.5 overflow-y-auto pr-1">
              <div
                :for={oi <- @active_merch_orders}
                class="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-zinc-200/80 bg-zinc-50/70 px-3 py-2 text-xs dark:border-zinc-700 dark:bg-zinc-800/40"
              >
                <div class="min-w-0">
                  <span class="font-mono font-bold text-zinc-700 dark:text-zinc-200">
                    #{oi.order.id}
                  </span>
                  <span class="ml-1 font-semibold text-zinc-900 dark:text-zinc-100">
                    {oi.order.customer_name}
                  </span>
                  <span
                    :if={is_binary(oi.variant_label) and oi.variant_label != ""}
                    class="ml-1 rounded-full bg-violet-100 px-1.5 py-0.5 text-[10px] font-bold text-violet-800 dark:bg-violet-950 dark:text-violet-300"
                  >
                    {oi.variant_label}
                  </span>
                </div>
                <div class="flex items-center gap-1.5 tabular-nums">
                  <span class="font-bold text-zinc-800 dark:text-zinc-200">
                    ×{oi.quantity} · {Catalog.format_price_cents(oi.unit_price_cents)}
                  </span>
                  <span class="rounded-full bg-zinc-200 px-1.5 py-0.5 text-[10px] font-semibold text-zinc-700 dark:bg-zinc-700 dark:text-zinc-200">
                    {status_label(oi.order.status)}
                  </span>
                  <span class={[
                    "rounded-full px-1.5 py-0.5 text-[10px] font-bold",
                    if(oi.order.paid,
                      do: "bg-emerald-100 text-emerald-800 dark:bg-emerald-950 dark:text-emerald-300",
                      else: "bg-amber-100 text-amber-800 dark:bg-amber-950 dark:text-amber-300"
                    )
                  ]}>
                    {if oi.order.paid, do: "Payé", else: "À encaisser"}
                  </span>
                </div>
              </div>
            </div>
          <% end %>
        </div>

        <!-- Actions rapides : Activer/Désactiver & Supprimer -->
        <div class="mt-4 flex items-center justify-between gap-3 border-t border-zinc-100 pt-4 dark:border-zinc-800">
          <button
            id={"toggle-sticker-#{sticker.id}"}
            type="button"
            phx-click="toggle_sticker"
            phx-value-id={sticker.id}
            class="inline-flex items-center gap-1.5 rounded-xl border border-zinc-200 bg-white px-3.5 py-2 text-xs font-semibold text-zinc-700 transition hover:bg-zinc-50 dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-200 dark:hover:bg-zinc-700"
          >
            <.icon
              name={if sticker.active, do: "hero-eye-slash", else: "hero-eye"}
              class="size-4"
            />
            <span>{if sticker.active, do: "Désactiver", else: "Activer"}</span>
          </button>

          <button
            id={"delete-sticker-#{sticker.id}"}
            type="button"
            phx-click="delete_sticker"
            phx-value-id={sticker.id}
            disabled={@active_blocking_orders_count > 0}
            title={
              if(@active_blocking_orders_count > 0,
                do:
                  "Impossible de supprimer : #{@active_blocking_orders_count} commande(s) active(s) en cours",
                else: "Supprimer définitivement"
              )
            }
            data-confirm={"Supprimer définitivement « #{sticker.name} » ? Les anciennes commandes garderont son nom avec « Image non disponible »."}
            class={[
              "inline-flex items-center gap-1.5 rounded-xl border px-3.5 py-2 text-xs font-semibold transition",
              if(@active_blocking_orders_count > 0,
                do:
                  "cursor-not-allowed border-zinc-200 bg-zinc-100 text-zinc-400 dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-500",
                else:
                  "border-rose-200 bg-rose-50 text-rose-700 hover:bg-rose-100 dark:border-rose-900/60 dark:bg-rose-950/50 dark:text-rose-300"
              )
            ]}
          >
            <.icon
              name={if(@active_blocking_orders_count > 0, do: "hero-lock-closed", else: "hero-trash")}
              class="size-4"
            />
            <span>
              {if(@active_blocking_orders_count > 0,
                do: "Supprimer (#{@active_blocking_orders_count} cmd active)",
                else: "Supprimer"
              )}
            </span>
          </button>
        </div>
      </div>
    </div>
    """
  end

  defp upload_error_to_string(:too_large), do: "Fichier trop lourd (max 15 Mo)."
  defp upload_error_to_string(:too_many_files), do: "Trop de fichiers sélectionnés."
  defp upload_error_to_string(:not_accepted), do: "Format non supporté (PNG, JPG, WebP ou SVG)."
  defp upload_error_to_string(err), do: "Erreur d'upload : #{inspect(err)}"
end
