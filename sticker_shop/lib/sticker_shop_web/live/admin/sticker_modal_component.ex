defmodule StickerShopWeb.Admin.StickerModalComponent do
  @moduledoc false
  use StickerShopWeb, :html

  import StickerShopWeb.Admin.FormParsers

  alias StickerShop.Catalog.{Category, Sticker}

  attr :active_admin_sticker, :any, required: true
  attr :all_tags, :any, required: true
  attr :categories, :any, required: true
  attr :edit_sticker_form, :any, required: true
  attr :filtered_admin_stickers, :any, required: true

  def sticker_modal(assigns) do
    ~H"""
    <% sticker = @active_admin_sticker %>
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
        phx-window-keydown="close_admin_sticker_modal"
        phx-key="escape"
        class="relative z-10 max-h-[92dvh] w-full overflow-y-auto rounded-t-3xl border border-zinc-200 bg-white px-5 pb-6 pt-3 shadow-2xl dark:border-zinc-800 dark:bg-zinc-900 sm:max-w-lg sm:rounded-3xl sm:p-6"
      >
        <div class="mx-auto mb-3 h-1 w-10 rounded-full bg-zinc-300 dark:bg-zinc-700 sm:hidden" />

        <!-- Header modale : statut + navigation -->
        <div class="flex items-center justify-between gap-2 pb-3">
          <div class="flex items-center gap-1.5">
            <span class={[
              "inline-flex items-center rounded-full px-2.5 py-0.5 text-[11px] font-bold",
              if(sticker.active,
                do: "bg-emerald-100 text-emerald-800 dark:bg-emerald-950 dark:text-emerald-300",
                else: "bg-zinc-200 text-zinc-700 dark:bg-zinc-800 dark:text-zinc-300"
              )
            ]}>
              {if sticker.active, do: "Actif", else: "Inactif"}
            </span>
            <span class="rounded-full border border-zinc-200 bg-zinc-50 px-2 py-0.5 text-[11px] font-semibold text-zinc-600 dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-300">
              {sticker.width_mm}×{sticker.height_mm} mm
            </span>
          </div>

          <div class="flex items-center gap-1">
            <button
              id="admin-copy-sticker-link"
              type="button"
              phx-hook=".AdminCopyLink"
              data-share-path={~p"/s/#{sticker.share_token}"}
              class="inline-flex items-center gap-1 rounded-xl border border-zinc-200 px-2 py-1 text-[11px] font-semibold text-zinc-600 transition hover:bg-zinc-100 active:scale-95 dark:border-zinc-700 dark:text-zinc-300 dark:hover:bg-zinc-800"
            >
              <.icon name="hero-link" class="size-3.5" />
              <span data-copy-label>Lien direct</span>
            </button>

            <script :type={Phoenix.LiveView.ColocatedHook} name=".AdminCopyLink">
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

            <%= if length(@filtered_admin_stickers) > 1 do %>
              <button
                id="admin-modal-prev-sticker"
                type="button"
                phx-click="navigate_admin_sticker"
                phx-value-dir="prev"
                aria-label="Sticker précédent"
                class="flex size-8 items-center justify-center rounded-xl border border-zinc-200 text-zinc-600 hover:bg-zinc-100 dark:border-zinc-700 dark:text-zinc-300 dark:hover:bg-zinc-800"
              >
                <.icon name="hero-chevron-left" class="size-4" />
              </button>
              <button
                id="admin-modal-next-sticker"
                type="button"
                phx-click="navigate_admin_sticker"
                phx-value-dir="next"
                aria-label="Sticker suivant"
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

        <!-- Aperçu HD sur fond Studio Vinyl -->
        <div class="vinyl-studio-bg flex h-40 w-full items-center justify-center rounded-2xl border border-zinc-100 p-4 dark:border-zinc-800">
          <img
            src={sticker.image_path}
            alt={sticker.name}
            class={[
              "max-h-32 max-w-full object-contain drop-shadow-md",
              not sticker.active && "opacity-60 grayscale"
            ]}
          />
        </div>

        <!-- Catégorie en 1 clic -->
        <div class="mt-4 flex flex-wrap items-center justify-between gap-2">
          <span class="text-xs font-semibold text-zinc-600 dark:text-zinc-400">
            Catégorie :
          </span>
          <div class="flex flex-wrap items-center gap-1 rounded-xl bg-zinc-100 p-0.5 dark:bg-zinc-800">
            <button
              :for={cat <- @categories}
              id={"sticker-#{sticker.id}-cat-#{cat.slug}"}
              type="button"
              phx-click="set_sticker_category"
              phx-value-id={sticker.id}
              phx-value-category={cat.slug}
              class={[
                "inline-flex items-center gap-1 rounded-lg px-2.5 py-1 text-[11px] font-semibold transition",
                cond do
                  sticker.category == cat.slug and Category.protected?(cat) ->
                    "bg-amber-500 text-white shadow-xs"

                  sticker.category == cat.slug ->
                    "bg-white text-zinc-900 shadow-xs dark:bg-zinc-900 dark:text-white"

                  true ->
                    "text-zinc-600 hover:text-zinc-900 dark:text-zinc-400 dark:hover:text-zinc-200"
                end
              ]}
            >
              <%= if Category.protected?(cat) do %>
                <.icon name="hero-lock-closed" class="size-2.5" />
              <% end %>
              <span>{cat.name}</span>
            </button>
          </div>
        </div>

        <!-- Formulaire d'édition complète -->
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
              label="Nom"
              required
            />
            <.input
              field={@edit_sticker_form[:price_euros]}
              type="text"
              label="Prix (€)"
              required
            />
          </div>

          <%= if Sticker.merch_item?(sticker) do %>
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
              <.input
                field={@edit_sticker_form[:stock_quantity]}
                type="number"
                label="Stock (vide = illimité)"
                min="0"
              />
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

            <.input
              field={@edit_sticker_form[:preorder]}
              type="checkbox"
              label="Mode prévente"
            />

            <.input
              field={@edit_sticker_form[:preorder_note]}
              type="text"
              label="Note prévente"
            />
          <% else %>
            <div class="grid grid-cols-2 gap-3">
              <.input
                field={@edit_sticker_form[:width_mm]}
                type="number"
                label="Largeur (mm)"
                min="10"
                max="286"
                required
              />
              <.input
                field={@edit_sticker_form[:height_mm]}
                type="number"
                label="Hauteur (mm)"
                min="10"
                max="286"
                required
              />
            </div>

            <div class="flex flex-wrap items-center justify-between gap-1.5">
              <span class="text-[11px] font-medium text-zinc-500">Grand côté :</span>
              <% active_edit_max = form_max_side_mm(@edit_sticker_form) %>
              <div class="flex flex-wrap items-center gap-1">
                <button
                  :for={mm <- [40, 60, 80, 100, 120]}
                  id={"edit-size-preset-#{mm}"}
                  type="button"
                  phx-click="apply_edit_sticker_size_preset"
                  phx-value-max_mm={mm}
                  class={[
                    "rounded-lg border px-2 py-0.5 text-[11px] font-semibold tabular-nums transition",
                    if(active_edit_max == mm,
                      do:
                        "border-zinc-900 bg-zinc-900 text-white dark:border-white dark:bg-white dark:text-zinc-900",
                      else:
                        "border-zinc-200 bg-white text-zinc-700 hover:bg-zinc-100 dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-300"
                    )
                  ]}
                >
                  {div(mm, 10)} cm
                </button>
              </div>
            </div>
          <% end %>

          <div class="space-y-1.5">
            <.input
              field={@edit_sticker_form[:tags]}
              type="text"
              label="Tags (pour promos / recherche, séparés par virgules)"
              placeholder="ex: militant, antifa"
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

          <div class="flex items-center justify-between gap-2">
            <div class="min-w-0 flex-1">
              <.input
                field={@edit_sticker_form[:single_size_only]}
                type="checkbox"
                label="Taille unique uniquement"
              />
            </div>
            <button
              id={"auto-ratio-sticker-#{sticker.id}"}
              type="button"
              phx-click="auto_ratio_edit_sticker"
              phx-value-id={sticker.id}
              title="Calculer automatiquement la hauteur selon le ratio de l'image"
              class="shrink-0 rounded-lg border border-zinc-200 bg-white px-2.5 py-1 text-[11px] font-semibold text-zinc-700 hover:bg-zinc-100 dark:border-zinc-600 dark:bg-zinc-900 dark:text-zinc-200"
            >
              Auto-ratio
            </button>
          </div>

          <button
            id={"save-edit-sticker-#{sticker.id}"}
            type="submit"
            class="w-full rounded-xl bg-zinc-900 px-4 py-2.5 text-xs font-semibold text-white shadow-xs transition hover:bg-zinc-700 dark:bg-white dark:text-zinc-900 dark:hover:bg-zinc-200"
          >
            Enregistrer les modifications
          </button>
        </.form>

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
            data-confirm={"Supprimer définitivement « #{sticker.name} » ?"}
            class="inline-flex items-center gap-1.5 rounded-xl border border-rose-200 bg-rose-50 px-3.5 py-2 text-xs font-semibold text-rose-700 transition hover:bg-rose-100 dark:border-rose-900/60 dark:bg-rose-950/50 dark:text-rose-300"
          >
            <.icon name="hero-trash" class="size-4" />
            <span>Supprimer</span>
          </button>
        </div>
      </div>
    </div>
    """
  end
end
