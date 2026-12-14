defmodule StickerShopWeb.Layouts do
  @moduledoc """
  This module holds layouts and related functionality
  used by your application.
  """
  use StickerShopWeb, :html

  # Embed all files in layouts/* within this module.
  # The default root.html.heex file contains the HTML
  # skeleton of your application, namely HTML headers
  # and other static content.
  embed_templates "layouts/*"

  @doc """
  Renders your app layout.

  This function is typically invoked from every template,
  and it often contains your application menu, sidebar,
  or similar.

  ## Examples

      <Layouts.app flash={@flash}>
        <h1>Content</h1>
      </Layouts.app>

  """
  attr :flash, :map, required: true, doc: "the map of flash messages"

  attr :current_scope, :map,
    default: nil,
    doc: "the current [scope](https://phoenix.hexdocs.pm/scopes.html)"

  attr :max_width_class, :string, default: "max-w-2xl"
  attr :in_shop_live, :boolean, default: false

  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <header class="sticky top-0 z-40 overflow-x-clip border-b border-zinc-200/80 bg-base-100/85 backdrop-blur-md dark:border-zinc-800">
      <div class="mx-auto flex max-w-7xl items-center justify-between gap-2 px-3 py-2.5 sm:gap-4 sm:px-6 sm:py-3 lg:px-8">
        <.link navigate={~p"/"} class="group flex min-w-0 items-center gap-2 sm:gap-3">
          <img
            src={~p"/images/hero_logo.png"}
            alt="Logo"
            class="size-8 shrink-0 rounded-xl object-contain transition group-hover:scale-105 sm:size-10 sm:rounded-2xl"
          />
          <span class="min-w-0 leading-tight">
            <span class="block truncate text-sm font-semibold tracking-tight">Timtomerch</span>
            <span class="hidden sm:block text-xs text-zinc-500">
              Stickers · linos & merch
            </span>
          </span>
        </.link>

        <div class="flex shrink-0 items-center gap-1.5 sm:gap-2">
          <!-- Navigation Desktop -->
          <nav class="hidden md:flex items-center gap-2">
            <.shop_nav_link
              id="nav-shop-link"
              to={~p"/boutique"}
              in_shop_live={@in_shop_live}
              class="inline-flex shrink-0 items-center gap-1.5 rounded-full border border-zinc-200/90 bg-white/90 px-3 py-1.5 text-xs font-semibold text-zinc-700 shadow-2xs transition hover:border-zinc-300 hover:bg-zinc-100 hover:text-zinc-900 dark:border-zinc-700 dark:bg-zinc-900/90 dark:text-zinc-200 dark:hover:bg-zinc-800 dark:hover:text-white"
            >
              <.icon name="hero-squares-2x2" class="size-3.5" />
              <span>Stickers</span>
            </.shop_nav_link>

            <.shop_nav_link
              id="nav-gallery-link"
              to={~p"/galerie"}
              in_shop_live={@in_shop_live}
              class="inline-flex shrink-0 items-center gap-1.5 rounded-full border border-indigo-200/90 bg-indigo-50/90 px-3 py-1.5 text-xs font-semibold text-indigo-800 shadow-2xs transition hover:border-indigo-300 hover:bg-indigo-100 dark:border-indigo-800 dark:bg-indigo-950/60 dark:text-indigo-200 dark:hover:bg-indigo-900/70"
            >
              <.icon name="hero-photo" class="size-3.5" />
              <span>Galerie & Merch</span>
            </.shop_nav_link>

            <.shop_nav_link
              id="nav-create-link"
              to={~p"/creer"}
              in_shop_live={@in_shop_live}
              title="Créer un sticker rond personnalisé"
              class="inline-flex shrink-0 items-center gap-1.5 rounded-full border border-emerald-300/90 bg-emerald-50/90 px-3 py-1.5 text-xs font-semibold text-emerald-800 shadow-2xs transition hover:border-emerald-400 hover:bg-emerald-100 dark:border-emerald-800 dark:bg-emerald-950/60 dark:text-emerald-200 dark:hover:bg-emerald-900/70"
            >
              <.icon name="hero-sparkles" class="size-3.5" />
              <span>Créer</span>
            </.shop_nav_link>

            <a
              id="nav-admin-link"
              href={~p"/admin"}
              title="Administration"
              class="inline-flex shrink-0 items-center gap-1.5 rounded-full border border-zinc-200/90 bg-white/90 px-2.5 py-1.5 text-xs font-semibold text-zinc-600 shadow-2xs transition hover:border-zinc-300 hover:bg-zinc-100 hover:text-zinc-900 dark:border-zinc-700 dark:bg-zinc-900/90 dark:text-zinc-300 dark:hover:bg-zinc-800 dark:hover:text-white"
            >
              <.icon name="hero-cog-6-tooth" class="size-3.5" />
              <span>Admin</span>
            </a>
          </nav>

          <.theme_toggle />

          <button
            id="mobile-nav-toggle"
            type="button"
            phx-click={JS.toggle(to: "#mobile-nav-menu")}
            aria-label="Ouvrir le menu de navigation"
            class="flex size-8 cursor-pointer items-center justify-center rounded-full border border-zinc-200/90 bg-white/90 text-zinc-700 shadow-2xs transition hover:bg-zinc-100 md:hidden dark:border-zinc-700 dark:bg-zinc-900/90 dark:text-zinc-200"
          >
            <.icon name="hero-bars-3" class="size-4" />
          </button>
        </div>
      </div>

      <!-- Menu mobile dépliable -->
      <nav
        id="mobile-nav-menu"
        class="hidden border-t border-zinc-200/80 bg-base-100/95 px-3 py-3 backdrop-blur-md md:hidden dark:border-zinc-800"
      >
        <div class="grid grid-cols-2 gap-2">
          <.shop_nav_link
            id="mobile-nav-shop-link"
            to={~p"/boutique"}
            in_shop_live={@in_shop_live}
            phx-click={JS.hide(to: "#mobile-nav-menu")}
            class="flex items-center gap-2 rounded-2xl border border-zinc-200 bg-white px-3 py-2.5 text-xs font-bold text-zinc-800 shadow-2xs dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-100"
          >
            <.icon name="hero-squares-2x2" class="size-4 text-zinc-500" />
            <span>Stickers</span>
          </.shop_nav_link>

          <.shop_nav_link
            id="mobile-nav-gallery-link"
            to={~p"/galerie"}
            in_shop_live={@in_shop_live}
            phx-click={JS.hide(to: "#mobile-nav-menu")}
            class="flex items-center gap-2 rounded-2xl border border-indigo-200 bg-indigo-50/80 px-3 py-2.5 text-xs font-bold text-indigo-900 shadow-2xs dark:border-indigo-800 dark:bg-indigo-950/60 dark:text-indigo-200"
          >
            <.icon name="hero-photo" class="size-4 text-indigo-600 dark:text-indigo-400" />
            <span>Galerie & Merch</span>
          </.shop_nav_link>

          <.shop_nav_link
            id="mobile-nav-create-link"
            to={~p"/creer"}
            in_shop_live={@in_shop_live}
            phx-click={JS.hide(to: "#mobile-nav-menu")}
            class="flex items-center gap-2 rounded-2xl border border-emerald-200 bg-emerald-50/80 px-3 py-2.5 text-xs font-bold text-emerald-900 shadow-2xs dark:border-emerald-800 dark:bg-emerald-950/60 dark:text-emerald-200"
          >
            <.icon name="hero-sparkles" class="size-4 text-emerald-600 dark:text-emerald-400" />
            <span>Créer un sticker</span>
          </.shop_nav_link>

          <a
            id="mobile-nav-admin-link"
            href={~p"/admin"}
            class="flex items-center gap-2 rounded-2xl border border-zinc-200 bg-white px-3 py-2.5 text-xs font-bold text-zinc-700 shadow-2xs dark:border-zinc-700 dark:bg-zinc-900 dark:text-zinc-200"
          >
            <.icon name="hero-cog-6-tooth" class="size-4 text-zinc-500" />
            <span>Admin</span>
          </a>
        </div>
      </nav>
    </header>

    <main class="overflow-x-clip px-3 py-4 sm:px-6 sm:py-8 lg:px-8">
      <div class={["mx-auto min-w-0 space-y-5 sm:space-y-7", @max_width_class]}>
        {render_slot(@inner_block)}
      </div>
    </main>

    <.flash_group flash={@flash} />
    """
  end

  attr :to, :string, required: true
  attr :in_shop_live, :boolean, default: false
  attr :rest, :global, include: ~w(id class title phx-click)
  slot :inner_block, required: true

  defp shop_nav_link(%{in_shop_live: true} = assigns) do
    ~H"""
    <.link patch={@to} {@rest}>
      {render_slot(@inner_block)}
    </.link>
    """
  end

  defp shop_nav_link(assigns) do
    ~H"""
    <.link navigate={@to} {@rest}>
      {render_slot(@inner_block)}
    </.link>
    """
  end

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title={gettext("We can't find the internet")}
        phx-disconnected={
          show(".phx-client-error #client-error")
          |> JS.remove_attribute("hidden", to: ".phx-client-error #client-error")
        }
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title={gettext("Something went wrong!")}
        phx-disconnected={
          show(".phx-server-error #server-error")
          |> JS.remove_attribute("hidden", to: ".phx-server-error #server-error")
        }
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>
    </div>
    """
  end

  @doc """
  Provides dark vs light theme toggle based on themes defined in app.css.

  See <head> in root.html.heex which applies the theme before page load.
  """
  def theme_toggle(assigns) do
    ~H"""
    <button
      id="theme-toggle-btn"
      type="button"
      phx-click={JS.dispatch("phx:set-theme")}
      data-phx-theme="toggle"
      aria-label="Changer le thème clair/sombre"
      title="Changer le thème"
      class="flex size-8 cursor-pointer items-center justify-center rounded-full border border-zinc-200/90 bg-white/90 text-zinc-600 shadow-2xs transition hover:bg-zinc-100 hover:text-zinc-900 dark:border-zinc-700 dark:bg-zinc-900/90 dark:text-zinc-300 dark:hover:bg-zinc-800 dark:hover:text-white"
    >
      <.icon name="hero-moon" class="size-4 dark:hidden" />
      <.icon name="hero-sun" class="hidden size-4 dark:block" />
    </button>
    """
  end
end
