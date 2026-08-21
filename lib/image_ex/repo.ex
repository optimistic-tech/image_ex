defmodule ImageEx.Repo do
  use Ecto.Repo,
    otp_app: :image_ex,
    adapter: Ecto.Adapters.Postgres
end
