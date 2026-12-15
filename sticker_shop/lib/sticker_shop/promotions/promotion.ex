defmodule StickerShop.Promotions.Promotion do
  @moduledoc """
  Unified promotion rule supporting both manual promo codes (`auto_apply: false`)
  and automatic volume discounts (`auto_apply: true`) scoped to all stickers,
  a tag (e.g. `#militant`), or an explicit sticker selection.
  """
  use Ecto.Schema
  import Ecto.Changeset

  alias StickerShop.Catalog.Sticker

  @scope_types ["all", "tag", "stickers"]

  schema "promotions" do
    field :name, :string
    field :code, :string
    field :auto_apply, :boolean, default: false
    field :scope_type, :string, default: "tag"
    field :target_tag, :string
    field :target_sticker_ids, {:array, :integer}, default: []
    field :tiers, {:array, :map}, default: []
    field :active, :boolean, default: true

    timestamps(type: :utc_datetime)
  end

  def scope_types, do: @scope_types

  @doc false
  def changeset(promotion, attrs) do
    promotion
    |> cast(attrs, [
      :name,
      :code,
      :auto_apply,
      :scope_type,
      :target_tag,
      :target_sticker_ids,
      :tiers,
      :active
    ])
    |> normalize_fields()
    |> validate_required([:name, :scope_type])
    |> validate_length(:name, min: 1, max: 120)
    |> validate_inclusion(:scope_type, @scope_types)
    |> validate_code_rule()
    |> validate_scope_target()
    |> normalize_and_validate_tiers()
    |> unique_constraint(:code, message: "ce code promo existe déjà")
  end

  @doc """
  Normalizes a manual promo code (trims, removes spaces, uppercases).
  Returns `nil` for blank/invalid inputs.
  """
  def normalize_code(code) when is_binary(code) do
    cleaned =
      code
      |> String.trim()
      |> String.replace(~r/\s+/, "")
      |> String.upcase()

    if cleaned == "", do: nil, else: cleaned
  end

  def normalize_code(_), do: nil

  @doc """
  Returns true if this promotion targets the given sticker struct or map.
  """
  def applies_to_sticker?(%__MODULE__{scope_type: "all"}, sticker) when is_map(sticker) do
    not Sticker.merch_item?(sticker)
  end

  def applies_to_sticker?(%__MODULE__{scope_type: "all"}, _sticker), do: true

  def applies_to_sticker?(%__MODULE__{scope_type: "tag", target_tag: tag}, sticker)
      when is_binary(tag) and is_map(sticker) do
    tag in (Map.get(sticker, :tags) || [])
  end

  def applies_to_sticker?(%__MODULE__{scope_type: "stickers", target_sticker_ids: ids}, sticker)
      when is_list(ids) and is_map(sticker) do
    Map.get(sticker, :id) in ids
  end

  def applies_to_sticker?(_, _), do: false

  @doc """
  Returns the highest tier unlocked for `qty` eligible stickers, or `nil`.
  """
  def active_tier(%__MODULE__{tiers: tiers}, qty) when is_list(tiers) and is_integer(qty) do
    tiers
    |> Enum.filter(&((&1["min_qty"] || 0) <= qty))
    |> Enum.max_by(&(&1["min_qty"] || 0), fn -> nil end)
  end

  def active_tier(_, _), do: nil

  @doc """
  Returns the lowest tier above `qty` eligible stickers, or `nil`.
  """
  def next_tier(%__MODULE__{tiers: tiers}, qty) when is_list(tiers) and is_integer(qty) do
    tiers
    |> Enum.filter(&((&1["min_qty"] || 0) > qty))
    |> Enum.min_by(&(&1["min_qty"] || 0), fn -> nil end)
  end

  def next_tier(_, _), do: nil

  @doc """
  Returns the maximum discount percentage configured in `tiers`, or `0`.
  """
  def max_discount_percent(%__MODULE__{tiers: tiers}) when is_list(tiers) and tiers != [] do
    tiers
    |> Enum.map(&(&1["discount_percent"] || 0))
    |> Enum.max()
  end

  def max_discount_percent(_), do: 0

  defp normalize_fields(changeset) do
    name =
      case get_field(changeset, :name) do
        n when is_binary(n) -> String.trim(n)
        other -> other
      end

    auto_apply = get_field(changeset, :auto_apply) == true
    scope_type = get_field(changeset, :scope_type)

    code =
      if auto_apply do
        nil
      else
        normalize_code(get_field(changeset, :code))
      end

    target_tag =
      if scope_type == "tag" do
        Sticker.normalize_tag(get_field(changeset, :target_tag))
      else
        nil
      end

    target_sticker_ids =
      if scope_type == "stickers" do
        (get_field(changeset, :target_sticker_ids) || [])
        |> Enum.filter(&(is_integer(&1) and &1 > 0))
        |> Enum.uniq()
        |> Enum.sort()
      else
        []
      end

    changeset
    |> put_change(:name, name)
    |> put_change(:auto_apply, auto_apply)
    |> put_change(:code, code)
    |> put_change(:target_tag, target_tag)
    |> put_change(:target_sticker_ids, target_sticker_ids)
  end

  defp validate_code_rule(changeset) do
    if get_field(changeset, :auto_apply) do
      changeset
    else
      changeset
      |> validate_required([:code], message: "un code promo est requis si non automatique")
      |> validate_length(:code, min: 2, max: 40)
      |> validate_format(:code, ~r/^[A-Z0-9_-]+$/,
        message: "lettres, chiffres, - ou _ uniquement"
      )
    end
  end

  defp validate_scope_target(changeset) do
    case get_field(changeset, :scope_type) do
      "tag" ->
        validate_required(changeset, [:target_tag], message: "indique le tag ciblé")

      "stickers" ->
        ids = get_field(changeset, :target_sticker_ids) || []

        if ids == [] do
          add_error(changeset, :target_sticker_ids, "sélectionne au moins un sticker")
        else
          changeset
        end

      _ ->
        changeset
    end
  end

  defp normalize_and_validate_tiers(changeset) do
    raw_tiers = get_field(changeset, :tiers) || []

    {valid_rev, invalid?} =
      Enum.reduce(raw_tiers, {[], false}, fn entry, {acc, bad?} ->
        case normalize_tier_entry(entry) do
          {:ok, tier} -> {[tier | acc], bad?}
          :error -> {acc, true}
        end
      end)

    normalized =
      valid_rev
      |> Enum.group_by(& &1["min_qty"], & &1["discount_percent"])
      |> Enum.map(fn {min_qty, percents} ->
        %{"min_qty" => min_qty, "discount_percent" => Enum.max(percents)}
      end)
      |> Enum.sort_by(& &1["min_qty"])

    changeset =
      if normalized != raw_tiers do
        put_change(changeset, :tiers, normalized)
      else
        changeset
      end

    cond do
      invalid? ->
        add_error(
          changeset,
          :tiers,
          "chaque palier doit avoir une quantité ≥ 1 et une remise entre 1% et 100%"
        )

      normalized == [] ->
        add_error(changeset, :tiers, "ajoute au moins un palier de remise")

      true ->
        changeset
    end
  end

  defp normalize_tier_entry(%{} = entry) do
    raw_qty = Map.get(entry, "min_qty") || Map.get(entry, :min_qty)
    raw_pct = Map.get(entry, "discount_percent") || Map.get(entry, :discount_percent)

    with {:ok, min_qty} <- parse_int(raw_qty),
         {:ok, pct} <- parse_int(raw_pct),
         true <- min_qty >= 1 and pct >= 1 and pct <= 100 do
      {:ok, %{"min_qty" => min_qty, "discount_percent" => pct}}
    else
      _ -> :error
    end
  end

  defp normalize_tier_entry(_), do: :error

  defp parse_int(val) when is_integer(val), do: {:ok, val}

  defp parse_int(val) when is_binary(val) do
    case Integer.parse(String.trim(val)) do
      {int, ""} -> {:ok, int}
      _ -> :error
    end
  end

  defp parse_int(_), do: :error
end
