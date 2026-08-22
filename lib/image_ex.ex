defmodule ImageEx do
  @moduledoc false

  @spec upload(Plug.Upload.t()) :: {:ok, String.t()} | {:error, File.posix()}
  def upload(%Plug.Upload{path: source_path, filename: filename}) do
    file_id = "#{UUID.uuid4()}#{Path.extname(Path.basename(filename))}"
    destination_path = Path.join([storage_path(), file_id])

    with :ok <- File.mkdir_p(Path.dirname(destination_path)),
         :ok <- File.cp(source_path, destination_path) do
      {:ok, file_id, %{filename: filename}}
    end
  end

  defp storage_path, do: Application.fetch_env!(:image_ex, :storage_path)
end
