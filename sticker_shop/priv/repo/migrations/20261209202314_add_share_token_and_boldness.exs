defmodule StickerShop.Repo.Migrations.AddShareTokenAndBoldness do
  use Ecto.Migration

  import Ecto.Query, only: [from: 2]

  def up do
    alter table(:stickers) do
      add :share_token, :string
    end

    alter table(:custom_stickers) do
      add :text_boldness, :integer, default: 1, null: false
    end

    flush()

    ids = repo().all(from(s in "stickers", where: is_nil(s.share_token), select: s.id))

    Enum.each(ids, fn id ->
      token = Base.url_encode64(:crypto.strong_rand_bytes(9), padding: false)
      repo().update_all(from(s in "stickers", where: s.id == ^id), set: [share_token: token])
    end)

    alter table(:stickers) do
      modify :share_token, :string, null: false
    end

    create unique_index(:stickers, [:share_token])
  end

  def down do
    drop unique_index(:stickers, [:share_token])

    alter table(:stickers) do
      remove :share_token
    end

    alter table(:custom_stickers) do
      remove :text_boldness
    end
  end
end
