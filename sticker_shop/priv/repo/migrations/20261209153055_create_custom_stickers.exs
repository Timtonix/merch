defmodule StickerShop.Repo.Migrations.CreateCustomStickers do
  use Ecto.Migration

  def change do
    alter table(:stickers) do
      add :custom, :boolean, default: false, null: false
    end

    create table(:custom_stickers) do
      add :sticker_id, references(:stickers, on_delete: :delete_all), null: false
      add :public_token, :string, null: false
      add :top_text, :string, default: "", null: false
      add :bottom_text, :string, default: "", null: false
      add :text_style, :string, default: "white_red_outline", null: false
      add :inner_bg_color, :string, default: "#ffffff", null: false
      add :font_size, :integer, default: 74, null: false
      add :zoom, :float, default: 1.0, null: false
      add :offset_x, :float, default: 0.0, null: false
      add :offset_y, :float, default: 0.0, null: false
      add :bg_removed, :boolean, default: false, null: false
      add :source_image_path, :string, null: false
      add :rendered_image_path, :string, null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:custom_stickers, [:public_token])
    create unique_index(:custom_stickers, [:sticker_id])
  end
end
