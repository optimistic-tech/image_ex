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

  The optional filter is `"widthxheight"` (cropped) or `"wWIDTH"` (uncropped).
  The optional target extension may include its leading dot.
  """
  @spec read(String.t(), String.t() | nil, String.t()) :: {:ok, String.t()}
  def read(file_id, filter \\ nil, target_extension \\ @target_format) do
    read_variant(file_id, parse_filters(filter), normalize_extension(target_extension), 100)
  end

  @doc false
  def read_for_response(file_id, filter, encoding_policy) do
    filters = parse_filters(filter)
    size = encoding_size(file_id, filters)
    %{format: format, quality: quality} = response_encoding(encoding_policy, size)
    {extension, content_type} = format_details(format)
    {:ok, path} = read_variant(file_id, filters, extension, quality)
    {:ok, path, content_type}
  end

  defp response_encoding(nil, _size), do: %{format: :avif, quality: 100}

  defp response_encoding({module, function}, size), do: apply(module, function, [size])

  defp format_details(:avif), do: {".avif", "image/avif"}
  defp format_details(:webp), do: {".webp", "image/webp"}

  defp encoding_size(file_id, [{:width, width}]) do
    {:ok, image} = Image.new_from_file(Path.join(storage_path(), file_id))
    source_width = Image.width(image)
    result_width = min(width, source_width)
    {result_width, max(1, round(Image.height(image) * result_width / source_width))}
  end

  defp encoding_size(_file_id, filters), do: List.first(filters)

  defp read_variant(file_id, filters, target_extension, quality)
       when is_integer(quality) and quality in 1..100 do
    source_path = Path.join(storage_path(), file_id)
    readable_path = filtered_image_path(source_path, filters, target_extension, quality)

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
    Enum.reduce(filters, image, fn
      {:width, width}, filtered_image ->
        Operation.thumbnail_image!(filtered_image, width, size: :VIPS_SIZE_DOWN)

      {target_width, target_height}, filtered_image ->
        Operation.thumbnail_image!(filtered_image, target_width,
          height: target_height,
          crop: :VIPS_INTERESTING_CENTRE
        )
    end)
  end

  defp filtered_image_path(source_path, filters, target_extension, quality) do
    suffix =
      case filters do
        [] ->
          "original"

        _ ->
          Enum.map_join(filters, "_", fn
            {:width, width} -> "w#{width}"
            {width, height} -> "#{width}x#{height}"
          end)
      end

    "#{Path.rootname(source_path)}_#{suffix}#{quality_suffix(quality)}#{target_extension}"
  end

  defp quality_suffix(100), do: ""
  defp quality_suffix(quality), do: "_q#{quality}"

  defp normalize_extension("." <> _ = extension), do: extension
  defp normalize_extension(extension), do: ".#{extension}"

  defp parse_filters(nil), do: []

  defp parse_filters("w" <> width) do
    case Integer.parse(width) do
      {width, ""} when width > 0 and width <= 4096 -> [{:width, width}]
      _ -> [{500, 500}]
    end
  end

  defp parse_filters(filters) do
    case String.split(filters, "x") do
      [width, height] -> [{String.to_integer(width), String.to_integer(height)}]
      _ -> [{500, 500}]
    end
  end

  defp storage_path, do: Application.fetch_env!(:image_ex, :storage_path)
end
