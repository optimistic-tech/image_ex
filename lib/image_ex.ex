defmodule ImageEx do
  @moduledoc false

  alias Vix.Vips.{Image, Operation}

  @target_format ".avif"

  @spec upload(Plug.Upload.t()) :: {:ok, String.t()} | {:error, File.posix()}
  def upload(%Plug.Upload{path: source_path, filename: filename}) do
    file_id = "#{UUID.uuid4()}#{Path.extname(Path.basename(filename))}"
    destination_path = Path.join([storage_path(), file_id])

    with :ok <- File.mkdir_p(Path.dirname(destination_path)),
         :ok <- File.cp(source_path, destination_path) do
      {:ok, file_id, %{filename: filename}}
    end
  end

  @doc """
  Returns the local path to an image, processing and caching it when needed.

  The optional filter must be formatted as `"widthxheight"`.
  The optional target extension may include its leading dot.
  """
  @spec read(String.t(), String.t() | nil, String.t()) :: {:ok, String.t()}
  def read(file_id, filter \\ nil, target_extension \\ @target_format) do
    read_variant(file_id, parse_filters(filter), normalize_extension(target_extension), 100)
  end

  @doc false
  def read_for_response(file_id, filter) do
    filters = parse_filters(filter)
    {extension, content_type, quality} = response_encoding(filters)
    {:ok, path} = read_variant(file_id, filters, extension, quality)
    {:ok, path, content_type}
  end

  defp response_encoding([]), do: {".avif", "image/avif", 100}

  defp response_encoding([{width, height}]) when width * height <= 100_000 do
    {".avif", "image/avif", 85}
  end

  defp response_encoding([_size]), do: {".webp", "image/webp", 88}

  defp read_variant(file_id, filters, target_extension, quality) do
    source_path = Path.join(storage_path(), file_id)
    readable_path = filtered_image_path(source_path, filters, target_extension)

    if File.exists?(readable_path) do
      {:ok, readable_path}
    else
      {:ok, image} = Image.new_from_file(source_path)
      filtered_image = apply_filters(image, filters)
      :ok = write_variant(filtered_image, readable_path, target_extension, quality)
      {:ok, readable_path}
    end
  end

  defp write_variant(image, path, extension, quality) do
    temporary_path = "#{path}.#{UUID.uuid4()}#{extension}"

    try do
      with :ok <- Image.write_to_file(image, temporary_path, Q: quality) do
        File.rename(temporary_path, path)
      end
    after
      File.rm(temporary_path)
    end
  end

  defp apply_filters(image, filters) do
    Enum.reduce(filters, image, fn {target_width, target_height}, filtered_image ->
      Operation.thumbnail_image!(filtered_image, target_width,
        height: target_height,
        crop: :VIPS_INTERESTING_CENTRE
      )
    end)
  end

  defp filtered_image_path(source_path, filters, target_extension) do
    suffix =
      case filters do
        [] -> "original"
        _ -> Enum.map_join(filters, "_", fn {width, height} -> "#{width}x#{height}" end)
      end

    "#{Path.rootname(source_path)}_#{suffix}#{target_extension}"
  end

  defp normalize_extension("." <> _ = extension), do: extension
  defp normalize_extension(extension), do: ".#{extension}"

  defp parse_filters(nil), do: []

  defp parse_filters(filters) do
    case String.split(filters, "x") do
      [width, height] -> [{String.to_integer(width), String.to_integer(height)}]
      _ -> [{500, 500}]
    end
  end

  defp storage_path, do: Application.fetch_env!(:image_ex, :storage_path)
end
