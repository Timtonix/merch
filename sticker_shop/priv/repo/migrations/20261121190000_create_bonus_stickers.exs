defmodule StickerShop.Repo.Migrations.CreateBonusStickers do
  use Ecto.Migration

  def up do
    create table(:bonus_stickers) do
      add :name, :string, null: false
      add :image_path, :string, null: false
      add :width_mm, :integer, null: false, default: 80
      add :height_mm, :integer, null: false, default: 18
      add :active, :boolean, null: false, default: true

      timestamps(type: :utc_datetime)
    end

    now = DateTime.utc_now() |> DateTime.truncate(:second)

    execute(fn ->
      repo().insert_all(
        "bonus_stickers",
        [
          %{
            name: "Insantifa",
            image_path: "/images/insantifa.png",
            width_mm: 80,
            height_mm: 18,
            active: true,
            inserted_at: now,
            updated_at: now
          }
        ]
      )
    end)
  end

  def down do
    drop table(:bonus_stickers)
  end
end
