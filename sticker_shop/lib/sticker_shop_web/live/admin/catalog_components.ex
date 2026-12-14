defmodule StickerShopWeb.Admin.CatalogComponents do
  @moduledoc false
  use StickerShopWeb, :html

  import StickerShopWeb.Admin.FormParsers

  alias StickerShop.Catalog
  alias StickerShop.Catalog.{Category, Sticker}

  attr :admin_sticker_category, :any, required: true
  attr :admin_sticker_search, :any, required: true
  attr :all_tags, :any, required: true
  attr :bonus_stickers, :any, required: true
  attr :categories, :any, required: true
  attr :categories_by_slug, :any, required: true
  attr :detected_image_ratio, :any, required: true
  attr :filtered_admin_stickers, :any, required: true
  attr :new_bonus_form, :any, required: true
  attr :new_category_form, :any, required: true
  attr :new_sticker_form, :any, required: true
  attr :pending_custom_submissions, :any, required: true
  attr :stickers, :any, required: true
  attr :uploads, :any, required: true

  def catalog_tab(assigns) do
    ~H"""
    <!-- Onglet Catalogue, Catégories & Upload -->
    <div class="grid items-start gap-8 lg:grid-cols-[24rem_minmax(0,1fr)]">
      <div class="min-w-0 space-y-6">
        <!-- Formulaire d'ajout / Upload de sticker -->
        <aside class="rounded-3xl border border-zinc-200/80 bg-white p-6 shadow-sm dark:border-zinc-800 dark:bg-zinc-900">
          <div class="flex items-center gap-2">
            <span class="flex size-7 items-center justify-center rounded-lg bg-zinc-900 text-white dark:bg-white dark:text-zinc-900">
              <.icon name="hero-plus" class="size-4" />
            </span>
            <h2 class="text-lg font-semibold tracking-tight text-zinc-900 dark:text-zinc-50">
              Nouveau sticker
            </h2>
          </div>
          <p class="mt-1 text-xs text-zinc-500">
            Téléverse ton image haute définition (SVG, PNG ou JPG). Une miniature WebP ultra-légère sera générée automatiquement pour la boutique.
          </p>

          <.form
            for={@new_sticker_form}
            id="new-sticker-form"
            phx-change="validate_sticker"
            phx-submit="save_sticker"
            class="mt-5 space-y-4"
          >
            <.input
              field={@new_sticker_form[:name]}
              type="text"
              label="Nom du sticker"
              placeholder="ex: Elixir Drop, Phoenix Logo..."
              required
            />

            <.input
              field={@new_sticker_form[:category]}
              type="select"
              label="Catégorie"
              options={category_select_options(@categories)}
            />

            <.input
              field={@new_sticker_form[:price_euros]}
              type="text"
              label="Prix unitaire de base (€)"
              placeholder="ex: 0.20 ou 0.30"
              required
            />

            <div class="grid grid-cols-2 gap-3">
              <.input
                field={@new_sticker_form[:width_mm]}
                type="number"
                label="Largeur (mm)"
                placeholder="60"
                min="10"
                max="286"
                required
              />
              <.input
                field={@new_sticker_form[:height_mm]}
                type="number"
                label="Hauteur (mm)"
                placeholder="60"
                min="10"
                max="286"
                required
              />
            </div>

            <div class="flex flex-wrap items-center justify-between gap-1.5">
              <span class="text-[11px] font-medium text-zinc-500">Grand côté :</span>
              <% active_new_max = form_max_side_mm(@new_sticker_form) %>
              <div class="flex flex-wrap items-center gap-1">
                <button
                  :for={mm <- [40, 60, 80, 100, 120]}
                  id={"new-size-preset-#{mm}"}
                  type="button"
                  phx-click="apply_new_sticker_size_preset"
                  phx-value-max_mm={mm}
                  class={[
                    "rounded-lg border px-2 py-0.5 text-[11px] font-semibold tabular-nums transition",
                    if(active_new_max == mm,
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

            <%= if @detected_image_ratio do %>
              <div class="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-emerald-200/80 bg-emerald-50/70 px-3 py-2 text-[11px] text-emerald-900 dark:border-emerald-900/50 dark:bg-emerald-950/40 dark:text-emerald-200">
                <span class="font-medium">Ratio détecté : {@detected_image_ratio}:1</span>
                <div class="shrink-0">
                  <.input
                    field={@new_sticker_form[:keep_ratio]}
                    type="checkbox"
                    label="Conserver les proportions"
                  />
                </div>
              </div>
            <% else %>
              <input
                type="hidden"
                name="new_sticker[keep_ratio]"
                value={@new_sticker_form[:keep_ratio].value}
              />
            <% end %>

            <.input
              field={@new_sticker_form[:single_size_only]}
              type="checkbox"
              label="Taille unique uniquement (ne pas décliner en plusieurs formats)"
            />

            <div class="space-y-1.5">
              <.input
                field={@new_sticker_form[:tags]}
                type="text"
                label="Tags (optionnel, séparés par virgules)"
                placeholder="ex: militant, antifa, colle"
              />
              <%= if @all_tags != [] do %>
                <% selected_new_tags = Sticker.parse_tags(@new_sticker_form[:tags].value || "") %>
                <div class="flex flex-wrap items-center gap-1">
                  <span class="text-[10px] font-medium text-zinc-400">Existants :</span>
                  <button
                    :for={tag <- @all_tags}
                    type="button"
                    phx-click="toggle_new_sticker_tag"
                    phx-value-tag={tag}
                    class={[
                      "rounded-full px-2 py-0.5 text-[10px] font-semibold transition",
                      if(tag in selected_new_tags,
                        do: "bg-zinc-900 text-white dark:bg-white dark:text-zinc-900",
                        else:
                          "border border-zinc-200 bg-zinc-50 text-zinc-600 hover:bg-zinc-100 dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-300"
                      )
                    ]}
                  >
                    #{tag}
                  </button>
                </div>
              <% end %>
            </div>

            <!-- Upload de fichier image LiveView + Détection automatique du ratio réel -->
            <div class="space-y-2">
              <label class="block text-sm font-medium text-zinc-900 dark:text-zinc-100">
                Fichier image (SVG, PNG, JPG)
              </label>

              <div
                id="sticker-upload-dropzone"
                phx-hook=".StickerRatioDetector"
                class="rounded-2xl border-2 border-dashed border-zinc-300 p-5 text-center transition hover:border-zinc-400 hover:bg-zinc-50/50 dark:border-zinc-700 dark:hover:border-zinc-600 dark:hover:bg-zinc-800/40"
                phx-drop-target={@uploads.sticker_image.ref}
              >
                <.live_file_input upload={@uploads.sticker_image} class="sr-only" />
                <label
                  for={@uploads.sticker_image.ref}
                  class="flex flex-col items-center justify-center cursor-pointer gap-2"
                >
                  <span class="flex size-10 items-center justify-center rounded-xl bg-zinc-100 text-zinc-600 transition group-hover:scale-105 dark:bg-zinc-800 dark:text-zinc-300">
                    <.icon name="hero-arrow-up-tray" class="size-5" />
                  </span>
                  <span class="text-xs font-semibold text-zinc-900 underline dark:text-zinc-100">
                    Choisir une image (PNG, JPG, SVG)
                  </span>
                  <span class="text-[11px] text-zinc-500">
                    ou glisser-déposer le fichier ici (max 15 Mo)
                  </span>
                </label>
              </div>

              <!-- Prévisualisation de l'upload -->
              <%= for entry <- @uploads.sticker_image.entries do %>
                <div class="flex items-center gap-3 rounded-2xl border border-zinc-200 bg-zinc-50 p-2.5 text-xs dark:border-zinc-700 dark:bg-zinc-800">
                  <.live_img_preview
                    entry={entry}
                    class="size-12 rounded-xl object-contain bg-white p-1 drop-shadow-sm dark:bg-zinc-900"
                  />
                  <div class="min-w-0 flex-1 truncate">
                    <p class="font-medium text-zinc-900 dark:text-zinc-100 truncate">
                      {entry.client_name}
                    </p>
                    <p class="text-[11px] text-zinc-500">
                      {Float.round(entry.client_size / 1024, 1)} Ko
                    </p>
                    <!-- Barre de progression -->
                    <div class="mt-1 h-1.5 w-full overflow-hidden rounded-full bg-zinc-200 dark:bg-zinc-700">
                      <div
                        class="h-full bg-emerald-500 transition-all duration-200"
                        style={"width: #{entry.progress}%"}
                      >
                      </div>
                    </div>
                  </div>
                  <button
                    type="button"
                    phx-click="cancel_upload"
                    phx-value-ref={entry.ref}
                    class="rounded-lg p-1 text-zinc-400 hover:bg-zinc-200 hover:text-rose-500 dark:hover:bg-zinc-700"
                    aria-label="Annuler"
                  >
                    <.icon name="hero-x-mark" class="size-4" />
                  </button>
                </div>
              <% end %>

              <%= for err <- upload_errors(@uploads.sticker_image) do %>
                <p class="text-xs text-rose-500 font-medium">Erreur upload : {inspect(err)}</p>
              <% end %>
            </div>

            <button
              id="save-sticker-btn"
              type="submit"
              class="w-full rounded-xl bg-zinc-900 px-4 py-2.5 text-sm font-semibold text-white shadow transition hover:bg-zinc-700 dark:bg-white dark:text-zinc-900 dark:hover:bg-zinc-200"
            >
              Ajouter au catalogue
            </button>
          </.form>

          <script :type={Phoenix.LiveView.ColocatedHook} name=".StickerRatioDetector">
            export default {
              mounted() {
                const detectFile = (file) => {
                  if (!file || !file.type || !file.type.startsWith("image/")) return;
                  const reader = new FileReader();
                  reader.onload = () => {
                    const img = new Image();
                    img.onload = () => {
                      const natW = img.naturalWidth || img.width;
                      const natH = img.naturalHeight || img.height;
                      if (!natW || !natH) return;

                      const scale = Math.min(1, 360 / Math.max(natW, natH));
                      const cw = Math.max(1, Math.round(natW * scale));
                      const ch = Math.max(1, Math.round(natH * scale));
                      const canvas = document.createElement("canvas");
                      canvas.width = cw;
                      canvas.height = ch;
                      const ctx = canvas.getContext("2d", { willReadFrequently: true });
                      if (!ctx) {
                        this.pushEvent("detect_image_ratio", { width: natW, height: natH });
                        return;
                      }

                      ctx.drawImage(img, 0, 0, cw, ch);
                      let minX = cw, minY = ch, maxX = -1, maxY = -1;
                      try {
                        const data = ctx.getImageData(0, 0, cw, ch).data;
                        for (let y = 0; y < ch; y++) {
                          for (let x = 0; x < cw; x++) {
                            const alpha = data[(y * cw + x) * 4 + 3];
                            if (alpha > 12) {
                              if (x < minX) minX = x;
                              if (x > maxX) maxX = x;
                              if (y < minY) minY = y;
                              if (y > maxY) maxY = y;
                            }
                          }
                        }
                      } catch (_e) {
                        this.pushEvent("detect_image_ratio", { width: natW, height: natH });
                        return;
                      }

                      if (maxX >= minX && maxY >= minY) {
                        this.pushEvent("detect_image_ratio", {
                          width: maxX - minX + 1,
                          height: maxY - minY + 1
                        });
                      } else {
                        this.pushEvent("detect_image_ratio", { width: natW, height: natH });
                      }
                    };
                    img.src = reader.result;
                  };
                  reader.readAsDataURL(file);
                };

                this.el.addEventListener("change", (e) => {
                  const file = e.target && e.target.files && e.target.files[0];
                  if (file) detectFile(file);
                });

                this.el.addEventListener("drop", (e) => {
                  const file = e.dataTransfer && e.dataTransfer.files && e.dataTransfer.files[0];
                  if (file) detectFile(file);
                });
              }
            }
          </script>
        </aside>

        <!-- Gestion des catégories (publiques ou protégées par mot de passe) -->
        <aside
          id="categories-management-card"
          class="rounded-3xl border border-zinc-200/80 bg-white p-6 shadow-sm dark:border-zinc-800 dark:bg-zinc-900"
        >
          <div class="flex items-center gap-2">
            <span class="flex size-7 items-center justify-center rounded-lg bg-amber-500 text-white">
              <.icon name="hero-tag" class="size-4" />
            </span>
            <h2 class="text-lg font-semibold tracking-tight text-zinc-900 dark:text-zinc-50">
              Catégories ({length(@categories)})
            </h2>
          </div>
          <p class="mt-1 text-xs text-zinc-500">
            Crée de nouvelles catégories (ex: BDE, Asso, Événement). Laisse le mot de passe vide pour une catégorie publique, ou définis un code pour la rendre privée 🔒.
          </p>

          <!-- Liste des catégories existantes -->
          <ul id="admin-categories-list" class="mt-4 space-y-2.5">
            <li
              :for={cat <- @categories}
              id={"admin-category-#{cat.slug}"}
              class="rounded-2xl border border-zinc-200/80 bg-zinc-50/70 p-3 text-xs dark:border-zinc-800 dark:bg-zinc-800/40"
            >
              <div class="flex items-center justify-between gap-2">
                <div class="flex items-center gap-2 min-w-0">
                  <span class="truncate font-bold text-zinc-900 dark:text-zinc-100">
                    {cat.name}
                  </span>
                  <%= if Category.protected?(cat) do %>
                    <span class="inline-flex items-center gap-1 rounded-full bg-amber-100 px-2 py-0.5 text-[10px] font-bold text-amber-800 dark:bg-amber-950 dark:text-amber-300">
                      <.icon name="hero-lock-closed" class="size-3" /> Privé
                    </span>
                  <% else %>
                    <span class="inline-flex items-center gap-1 rounded-full bg-emerald-100 px-2 py-0.5 text-[10px] font-semibold text-emerald-800 dark:bg-emerald-950 dark:text-emerald-300">
                      Public
                    </span>
                  <% end %>
                </div>

                <%= if cat.slug != "general" do %>
                  <button
                    id={"delete-category-#{cat.slug}"}
                    type="button"
                    phx-click="delete_category"
                    phx-value-id={cat.id}
                    data-confirm={"Supprimer la catégorie « #{cat.name} » ? Ses stickers seront basculés dans Général."}
                    class="rounded-lg p-1 text-zinc-400 hover:bg-rose-50 hover:text-rose-600 dark:hover:bg-rose-950/40"
                    title="Supprimer la catégorie"
                  >
                    <.icon name="hero-trash" class="size-3.5" />
                  </button>
                <% end %>
              </div>

              <%= if cat.slug != "general" do %>
                <form
                  id={"category-password-form-#{cat.slug}"}
                  phx-submit="update_category_password"
                  class="mt-2 flex items-center gap-1.5"
                >
                  <input type="hidden" name="category_id" value={cat.id} />
                  <input
                    type="text"
                    name="password"
                    value={cat.password || ""}
                    placeholder="Vide = public, ou mot de passe..."
                    class="min-w-0 flex-1 rounded-lg border border-zinc-200 bg-white px-2.5 py-1 text-[11px] text-zinc-800 placeholder-zinc-400 focus:border-zinc-900 focus:outline-hidden dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-200"
                  />
                  <button
                    type="submit"
                    class="shrink-0 rounded-lg bg-zinc-900 px-2.5 py-1 text-[11px] font-semibold text-white hover:bg-zinc-700 dark:bg-white dark:text-zinc-900"
                  >
                    Enregistrer
                  </button>
                </form>
              <% end %>
            </li>
          </ul>

          <!-- Formulaire de création d'une nouvelle catégorie -->
          <.form
            for={@new_category_form}
            id="new-category-form"
            phx-change="validate_category"
            phx-submit="save_category"
            class="mt-4 space-y-3 border-t border-zinc-200/80 pt-4 dark:border-zinc-800"
          >
            <.input
              field={@new_category_form[:name]}
              type="text"
              label="Nouvelle catégorie"
              placeholder="ex: BDE, Fanfare, Privé..."
              required
            />
            <.input
              field={@new_category_form[:password]}
              type="text"
              label="Mot de passe (optionnel)"
              placeholder="Laisser vide si publique"
            />
            <button
              id="save-category-btn"
              type="submit"
              class="w-full rounded-xl border border-zinc-900 bg-zinc-900 px-4 py-2 text-xs font-semibold text-white transition hover:bg-zinc-700 dark:border-white dark:bg-white dark:text-zinc-900 dark:hover:bg-zinc-200"
            >
              Créer la catégorie
            </button>
          </.form>
        </aside>

        <!-- Gestion des stickers bonus (remplissage automatique des espaces perdus A4) -->
        <aside
          id="bonus-stickers-card"
          class="rounded-3xl border border-zinc-200/80 bg-white p-6 shadow-sm dark:border-zinc-800 dark:bg-zinc-900"
        >
          <div class="flex items-center gap-2">
            <span class="flex size-7 items-center justify-center rounded-lg bg-emerald-600 text-white">
              <.icon name="hero-sparkles" class="size-4" />
            </span>
            <h2 class="text-lg font-semibold tracking-tight text-zinc-900 dark:text-zinc-50">
              Stickers bonus A4 ({length(@bonus_stickers)})
            </h2>
          </div>
          <p class="mt-1 text-xs text-zinc-500">
            Comblent automatiquement les marges perdues en bas des planches A4 pleines (en alternance si plusieurs sont actifs).
          </p>

          <ul id="admin-bonus-stickers-list" class="mt-4 space-y-2.5">
            <li
              :if={@bonus_stickers == []}
              class="rounded-2xl border border-dashed border-zinc-200 px-3 py-4 text-center text-xs text-zinc-400 dark:border-zinc-800"
            >
              Aucun sticker bonus configuré.
            </li>
            <li
              :for={bonus <- @bonus_stickers}
              id={"admin-bonus-#{bonus.id}"}
              class="flex items-center justify-between gap-2.5 rounded-2xl border border-zinc-200/80 bg-zinc-50/70 p-2.5 text-xs dark:border-zinc-800 dark:bg-zinc-800/40"
            >
              <img
                src={Catalog.thumbnail_path(bonus.image_path)}
                onerror={"this.onerror=null;this.src='#{bonus.image_path}'"}
                alt={bonus.name}
                loading="lazy"
                class="h-10 w-16 shrink-0 rounded-lg bg-white p-1 object-contain shadow-2xs dark:bg-zinc-900"
              />
              <div class="min-w-0 flex-1">
                <p class="truncate font-bold text-zinc-900 dark:text-zinc-100">{bonus.name}</p>
                <div class="mt-0.5 flex items-center gap-1.5">
                  <span class="font-mono text-[10px] text-zinc-500">
                    {bonus.width_mm}×{bonus.height_mm} mm
                  </span>
                  <span class={[
                    "rounded-full px-1.5 py-0.5 text-[9px] font-bold",
                    if(bonus.active,
                      do: "bg-emerald-100 text-emerald-800 dark:bg-emerald-950 dark:text-emerald-300",
                      else: "bg-zinc-200 text-zinc-600 dark:bg-zinc-700 dark:text-zinc-400"
                    )
                  ]}>
                    {if bonus.active, do: "Actif", else: "Inactif"}
                  </span>
                </div>
              </div>
              <div class="flex shrink-0 items-center gap-1">
                <button
                  id={"toggle-bonus-#{bonus.id}"}
                  type="button"
                  phx-click="toggle_bonus_sticker"
                  phx-value-id={bonus.id}
                  class="rounded-lg border border-zinc-200 p-1.5 text-zinc-600 hover:bg-zinc-100 dark:border-zinc-700 dark:text-zinc-300 dark:hover:bg-zinc-800"
                  title={if bonus.active, do: "Désactiver", else: "Activer"}
                >
                  <.icon
                    name={if bonus.active, do: "hero-eye-slash", else: "hero-eye"}
                    class="size-3.5"
                  />
                </button>
                <button
                  id={"delete-bonus-#{bonus.id}"}
                  type="button"
                  phx-click="delete_bonus_sticker"
                  phx-value-id={bonus.id}
                  data-confirm={"Supprimer le sticker bonus « #{bonus.name} » ?"}
                  class="rounded-lg border border-zinc-200 p-1.5 text-zinc-400 hover:bg-rose-50 hover:text-rose-600 dark:border-zinc-700 dark:hover:bg-rose-950/40"
                  title="Supprimer"
                >
                  <.icon name="hero-trash" class="size-3.5" />
                </button>
              </div>
            </li>
          </ul>

          <.form
            for={@new_bonus_form}
            id="new-bonus-sticker-form"
            phx-change="validate_bonus"
            phx-submit="save_bonus_sticker"
            class="mt-4 space-y-3 border-t border-zinc-200/80 pt-4 dark:border-zinc-800"
          >
            <.input
              field={@new_bonus_form[:name]}
              type="text"
              label="Nouveau sticker bonus"
              placeholder="ex: Mini bandeau, QR code..."
              required
            />

            <div class="grid grid-cols-2 gap-2.5">
              <.input
                field={@new_bonus_form[:width_mm]}
                type="number"
                label="Largeur (mm)"
                min="10"
                max="200"
                required
              />
              <.input
                field={@new_bonus_form[:height_mm]}
                type="number"
                label="Hauteur (mm)"
                min="10"
                max="200"
                required
              />
            </div>

            <div class="space-y-2">
              <div
                class="rounded-2xl border-2 border-dashed border-zinc-300 p-3.5 text-center transition hover:border-zinc-400 hover:bg-zinc-50/50 dark:border-zinc-700 dark:hover:border-zinc-600 dark:hover:bg-zinc-800/40"
                phx-drop-target={@uploads.bonus_image.ref}
              >
                <.live_file_input upload={@uploads.bonus_image} class="sr-only" />
                <label
                  for={@uploads.bonus_image.ref}
                  class="flex cursor-pointer flex-col items-center justify-center gap-1"
                >
                  <span class="text-xs font-semibold text-zinc-900 underline dark:text-zinc-100">
                    Choisir une image bonus (PNG, JPG, SVG)
                  </span>
                  <span class="text-[10px] text-zinc-500">ou glisser-déposer ici</span>
                </label>
              </div>

              <%= for entry <- @uploads.bonus_image.entries do %>
                <div class="flex items-center gap-2 rounded-xl border border-zinc-200 bg-zinc-50 p-2 text-xs dark:border-zinc-700 dark:bg-zinc-800">
                  <.live_img_preview
                    entry={entry}
                    class="h-8 w-12 rounded-lg bg-white p-0.5 object-contain dark:bg-zinc-900"
                  />
                  <span class="min-w-0 flex-1 truncate font-medium text-zinc-800 dark:text-zinc-200">
                    {entry.client_name}
                  </span>
                  <button
                    type="button"
                    phx-click="cancel_bonus_upload"
                    phx-value-ref={entry.ref}
                    class="rounded p-0.5 text-zinc-400 hover:text-rose-500"
                  >
                    <.icon name="hero-x-mark" class="size-3.5" />
                  </button>
                </div>
              <% end %>
            </div>

            <button
              id="save-bonus-btn"
              type="submit"
              class="w-full rounded-xl bg-emerald-600 px-4 py-2 text-xs font-semibold text-white shadow-2xs transition hover:bg-emerald-500"
            >
              Ajouter ce sticker bonus
            </button>
          </.form>
        </aside>
      </div>

      <!-- Grille compacte des stickers existants (clic -> popup de gestion) -->
      <section class="space-y-4">
        <div
          :if={@pending_custom_submissions != []}
          id="pending-custom-submissions"
          class="space-y-3 rounded-3xl border border-indigo-200/90 bg-indigo-50/50 p-4 shadow-2xs dark:border-indigo-900/60 dark:bg-indigo-950/30"
        >
          <div class="flex items-center justify-between gap-2">
            <div class="flex items-center gap-2">
              <span class="flex size-7 items-center justify-center rounded-xl bg-indigo-600 text-white">
                <.icon name="hero-sparkles" class="size-4" />
              </span>
              <div>
                <h2 class="text-sm font-bold text-indigo-950 dark:text-indigo-100">
                  Propositions de stickers personnalisés ({length(@pending_custom_submissions)})
                </h2>
                <p class="text-[11px] text-indigo-800/80 dark:text-indigo-300/80">
                  Choisis la catégorie et publie en 1 clic dans le catalogue public ou privé.
                </p>
              </div>
            </div>
          </div>

          <div class="grid grid-cols-1 gap-3 sm:grid-cols-2">
            <form
              :for={cs <- @pending_custom_submissions}
              :if={cs.sticker != nil}
              id={"pending-custom-form-#{cs.id}"}
              phx-submit="approve_custom_sticker"
              class="flex flex-col gap-2.5 rounded-2xl border border-indigo-200/80 bg-white p-3 shadow-2xs dark:border-indigo-900/50 dark:bg-zinc-900"
            >
              <input type="hidden" name="custom_id" value={cs.id} />
              <div class="flex items-center gap-3">
                <img
                  src={Catalog.thumbnail_path(cs.sticker.image_path)}
                  onerror={"this.onerror=null;this.src='#{cs.sticker.image_path}'"}
                  alt={cs.sticker.name}
                  class="vinyl-studio-bg size-16 shrink-0 rounded-xl border border-zinc-200 object-contain p-1 dark:border-zinc-700"
                />
                <div class="min-w-0 flex-1 space-y-1.5">
                  <input
                    type="text"
                    name="name"
                    value={cs.sticker.name}
                    required
                    maxlength="120"
                    aria-label="Nom dans le catalogue"
                    class="block w-full rounded-lg border border-zinc-200 bg-zinc-50 px-2 py-1 text-xs font-semibold text-zinc-900 focus:border-indigo-600 focus:bg-white focus:outline-hidden dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-100"
                  />
                  <select
                    name="category"
                    aria-label="Catégorie de publication"
                    class="block w-full rounded-lg border border-zinc-200 bg-zinc-50 px-2 py-1 text-[11px] font-medium text-zinc-700 focus:border-indigo-600 focus:bg-white focus:outline-hidden dark:border-zinc-700 dark:bg-zinc-800 dark:text-zinc-200"
                  >
                    <option
                      :for={cat <- @categories}
                      value={cat.slug}
                      selected={cat.slug == (cs.requested_category || "general")}
                    >
                      {category_badge_label(cat)}
                    </option>
                  </select>
                </div>
              </div>

              <div class="flex items-center justify-between gap-2 border-t border-zinc-100 pt-2 dark:border-zinc-800">
                <a
                  href={~p"/s/#{cs.public_token}"}
                  target="_blank"
                  class="text-[11px] font-semibold text-indigo-600 underline hover:text-indigo-500 dark:text-indigo-400"
                >
                  Aperçu
                </a>
                <div class="flex items-center gap-1.5">
                  <button
                    id={"reject-custom-#{cs.id}"}
                    type="button"
                    phx-click="reject_custom_sticker"
                    phx-value-custom_id={cs.id}
                    class="rounded-lg border border-zinc-200 px-2.5 py-1 text-[11px] font-semibold text-zinc-600 hover:bg-rose-50 hover:text-rose-600 dark:border-zinc-700 dark:text-zinc-300"
                  >
                    Refuser
                  </button>
                  <button
                    id={"approve-custom-#{cs.id}"}
                    type="submit"
                    class="rounded-lg bg-emerald-600 px-3 py-1 text-[11px] font-bold text-white shadow-2xs hover:bg-emerald-500"
                  >
                    Publier
                  </button>
                </div>
              </div>
            </form>
          </div>
        </div>

        <div class="flex flex-wrap items-center justify-between gap-3">
          <div>
            <h2 class="text-lg font-semibold tracking-tight text-zinc-900 dark:text-zinc-50">
              Stickers enregistrés ({length(@stickers)})
            </h2>
            <p class="text-xs text-zinc-500">
              Touche un sticker pour modifier son prix, ses tags, sa catégorie, sa taille ou le supprimer.
            </p>
          </div>

          <button
            id="optimize-uploads-btn"
            type="button"
            phx-click="optimize_all_uploads"
            class="inline-flex items-center gap-1.5 rounded-xl border border-zinc-200 bg-white px-3.5 py-2 text-xs font-semibold text-zinc-700 shadow-2xs transition hover:bg-zinc-50 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-200 dark:hover:bg-zinc-800"
          >
            <.icon name="hero-bolt" class="size-4 text-amber-500" />
            <span>Optimiser & générer les miniatures WebP</span>
          </button>
        </div>

        <!-- Barre de recherche & filtres rapides du catalogue admin -->
        <div class="flex flex-col gap-2.5 sm:flex-row sm:items-center sm:justify-between">
          <form
            id="admin-sticker-search-form"
            phx-change="admin_search_stickers"
            phx-submit="admin_search_stickers"
            class="relative min-w-0 flex-1 sm:max-w-xs"
          >
            <.icon
              name="hero-magnifying-glass"
              class="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 text-zinc-400"
            />
            <input
              id="admin-sticker-search-input"
              type="text"
              name="query"
              value={@admin_sticker_search}
              placeholder="Rechercher par nom ou #tag..."
              phx-debounce="150"
              class="w-full rounded-xl border border-zinc-200 bg-white py-1.5 pl-9 pr-3 text-xs text-zinc-900 placeholder-zinc-400 shadow-2xs focus:border-zinc-900 focus:outline-hidden dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-100"
            />
          </form>

          <div class="flex items-center gap-1 overflow-x-auto pb-0.5 no-scrollbar sm:flex-wrap">
            <button
              type="button"
              phx-click="admin_filter_stickers"
              phx-value-category="all"
              class={[
                "shrink-0 rounded-full border px-2.5 py-1 text-[11px] font-semibold transition",
                if(@admin_sticker_category == "all",
                  do:
                    "border-zinc-900 bg-zinc-900 text-white dark:border-white dark:bg-white dark:text-zinc-900",
                  else:
                    "border-zinc-200 bg-white text-zinc-600 hover:bg-zinc-50 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-300"
                )
              ]}
            >
              Tous
            </button>
            <button
              :for={cat <- @categories}
              type="button"
              phx-click="admin_filter_stickers"
              phx-value-category={cat.slug}
              class={[
                "shrink-0 rounded-full border px-2.5 py-1 text-[11px] font-semibold transition",
                if(@admin_sticker_category == cat.slug,
                  do:
                    "border-zinc-900 bg-zinc-900 text-white dark:border-white dark:bg-white dark:text-zinc-900",
                  else:
                    "border-zinc-200 bg-white text-zinc-600 hover:bg-zinc-50 dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-300"
                )
              ]}
            >
              {category_badge_label(cat)}
            </button>
          </div>
        </div>

        <div
          id="admin-stickers-grid"
          class="grid grid-cols-2 gap-2.5 sm:grid-cols-3 sm:gap-3 md:grid-cols-4 xl:grid-cols-5"
        >
          <div
            :if={@filtered_admin_stickers == []}
            id="admin-stickers-empty"
            class="col-span-full rounded-3xl border border-dashed border-zinc-300 px-6 py-12 text-center text-sm text-zinc-500 dark:border-zinc-700"
          >
            Aucun sticker ne correspond à ce filtre.
          </div>

          <article
            :for={sticker <- @filtered_admin_stickers}
            id={"admin-sticker-#{sticker.id}"}
            class="min-w-0"
          >
            <button
              id={"admin-sticker-tile-#{sticker.id}"}
              type="button"
              phx-click="open_admin_sticker_modal"
              phx-value-id={sticker.id}
              class={[
                "group flex h-full w-full flex-col overflow-hidden rounded-2xl border bg-white text-left shadow-2xs transition duration-200 hover:-translate-y-0.5 hover:border-zinc-300 hover:shadow-md active:scale-[0.97] dark:bg-zinc-900 dark:hover:border-zinc-700",
                if(sticker.active,
                  do: "border-zinc-200/80 dark:border-zinc-800",
                  else: "border-zinc-200/60 opacity-65 dark:border-zinc-800/60"
                )
              ]}
            >
              <div class="vinyl-studio-bg relative flex aspect-square w-full items-center justify-center overflow-hidden p-2.5 sm:p-3">
                <%= if sticker.category != "general" do %>
                  <span class={[
                    "absolute left-1.5 top-1.5 z-10 inline-flex max-w-[62%] items-center truncate rounded-full px-1.5 py-0.5 text-[9px] font-bold uppercase tracking-wide text-white shadow-2xs",
                    if(sticker_category_protected?(@categories_by_slug, sticker.category),
                      do: "bg-amber-500/95",
                      else: "bg-indigo-600/90"
                    )
                  ]}>
                    <span class="truncate">
                      {sticker_category_badge(@categories_by_slug, sticker.category)}
                    </span>
                  </span>
                <% end %>

                <%= if not sticker.active do %>
                  <span class="absolute right-1.5 top-1.5 z-10 rounded-full bg-zinc-800/85 px-1.5 py-0.5 text-[9px] font-bold text-white">
                    Inactif
                  </span>
                <% else %>
                  <span
                    class="absolute right-2 top-2 z-10 size-2 rounded-full bg-emerald-500 shadow-2xs"
                    title="Actif"
                  />
                <% end %>

                <img
                  src={Catalog.thumbnail_path(sticker.image_path)}
                  onerror={"this.onerror=null;this.src='#{sticker.image_path}'"}
                  alt={sticker.name}
                  loading="lazy"
                  decoding="async"
                  class={[
                    "max-h-full max-w-full object-contain drop-shadow-sm transition-transform duration-200 group-hover:scale-105",
                    not sticker.active && "grayscale"
                  ]}
                />
              </div>

              <div class="flex w-full flex-1 flex-col justify-between gap-1 px-2.5 py-2">
                <div>
                  <h3
                    class="truncate text-xs font-semibold leading-tight text-zinc-900 dark:text-zinc-100"
                    title={sticker.name}
                  >
                    {sticker.name}
                  </h3>
                  <p class="mt-0.5 truncate text-[10px] tabular-nums text-zinc-500 dark:text-zinc-400">
                    {Catalog.format_price_cents(sticker.unit_price_cents)} · {sticker.width_mm}×{sticker.height_mm} mm
                  </p>
                </div>

                <% tags = sticker.tags || [] %>
                <%= if tags != [] do %>
                  <div class="flex flex-wrap gap-1 pt-0.5">
                    <span
                      :for={tag <- Enum.take(tags, 2)}
                      class="rounded-full bg-zinc-100 px-1.5 py-0.5 text-[9px] font-semibold text-zinc-600 dark:bg-zinc-800 dark:text-zinc-300"
                    >
                      #{tag}
                    </span>
                    <span
                      :if={length(tags) > 2}
                      class="rounded-full bg-zinc-100 px-1.5 py-0.5 text-[9px] font-semibold text-zinc-500 dark:bg-zinc-800"
                    >
                      +{length(tags) - 2}
                    </span>
                  </div>
                <% end %>
              </div>
            </button>
          </article>
        </div>
      </section>
    </div>
    """
  end
end
