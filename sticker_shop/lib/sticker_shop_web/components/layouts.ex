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

  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <header class="sticky top-0 z-40 overflow-x-clip border-b border-zinc-200/80 bg-base-100/80 backdrop-blur-md dark:border-zinc-800">
      <div class="mx-auto flex max-w-7xl items-center justify-between gap-2 px-3 py-2.5 sm:gap-4 sm:px-6 sm:py-3 lg:px-8">
        <.link navigate={~p"/"} class="group flex min-w-0 items-center gap-2 sm:gap-3">
          <img
            src={~p"/images/hero_logo.png"}
            alt="Logo"
            class="size-8 shrink-0 rounded-xl object-contain transition group-hover:scale-105 sm:size-10 sm:rounded-2xl"
          />
          <span class="hidden min-[430px]:block min-w-0 leading-tight">
            <span class="block truncate text-sm font-semibold tracking-tight">Timtomerch</span>
            <span class="hidden sm:block text-xs text-zinc-500">
              Stickers · impression à la demande
            </span>
          </span>
        </.link>

        <div class="flex shrink-0 items-center gap-1.5 sm:gap-2.5">
          <.link
            id="nav-shop-link"
            navigate={~p"/boutique"}
            class="inline-flex shrink-0 items-center gap-1.5 rounded-full border border-zinc-200/90 bg-white/90 px-2.5 py-1.5 text-xs font-semibold text-zinc-700 shadow-2xs transition hover:border-zinc-300 hover:bg-zinc-100 hover:text-zinc-900 sm:px-3 dark:border-zinc-700 dark:bg-zinc-900/90 dark:text-zinc-200 dark:hover:bg-zinc-800 dark:hover:text-white"
          >
            <.icon name="hero-squares-2x2" class="size-3.5" />
            <span>Boutique</span>
          </.link>

          <.link
            id="nav-create-link"
            navigate={~p"/creer"}
            title="Créer un sticker rond personnalisé"
            class="inline-flex shrink-0 items-center gap-1.5 rounded-full border border-emerald-300/90 bg-emerald-50/90 px-2.5 py-1.5 text-xs font-semibold text-emerald-800 shadow-2xs transition hover:border-emerald-400 hover:bg-emerald-100 sm:px-3 dark:border-emerald-800 dark:bg-emerald-950/60 dark:text-emerald-200 dark:hover:bg-emerald-900/70"
          >
            <.icon name="hero-sparkles" class="size-3.5" />
            <span class="hidden sm:inline">Créer un sticker</span>
            <span class="sm:hidden">Créer</span>
          </.link>

          <a
            id="nav-admin-link"
            href={~p"/admin"}
            title="Administration"
            class="inline-flex shrink-0 items-center gap-1.5 rounded-full border border-zinc-200/90 bg-white/90 px-2 py-1.5 text-xs font-semibold text-zinc-600 shadow-2xs transition hover:border-zinc-300 hover:bg-zinc-100 hover:text-zinc-900 sm:px-2.5 dark:border-zinc-700 dark:bg-zinc-900/90 dark:text-zinc-300 dark:hover:bg-zinc-800 dark:hover:text-white"
          >
            <.icon name="hero-cog-6-tooth" class="size-3.5" />
            <span class="hidden sm:inline">Admin</span>
          </a>
          <.theme_toggle />
        </div>
      </div>
    </header>

    <main class="overflow-x-clip px-3 py-4 sm:px-6 sm:py-8 lg:px-8">
      <div class={["mx-auto min-w-0 space-y-5 sm:space-y-7", @max_width_class]}>
        {render_slot(@inner_block)}
      </div>
    </main>

    <.flash_group flash={@flash} />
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
