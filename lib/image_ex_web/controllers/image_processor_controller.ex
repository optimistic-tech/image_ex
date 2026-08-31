defmodule ImageExWeb.ImageProcessorController do
  use ImageExWeb, :controller

  alias Vix.Vips.{Image, Operation}

  @cache_control "public, max-age=31536000, immutable"
  @target_format ".avif"

  def serve(conn, %{"file_id" => file_id} = params) do
    {:ok, filters} = parse_filters(params["filter"])
    serve_image(conn, file_id, filters)
  end

  defp serve_image(conn, file_id, filters) do
    source_path = Path.join(storage_path(), "#{file_id}")
    filtered_image_path = filtered_image_path(source_path, filters)

    case File.read(filtered_image_path) do
      {:ok, binary} ->
        send_image(conn, binary)

      {:error, _} ->
        {:ok, image} = Image.new_from_file(source_path)
        filtered_image = apply_filters(image, filters)

        :ok = Image.write_to_file(filtered_image, filtered_image_path, Q: 100)
        filtered_image_binary = File.read!(filtered_image_path)
        send_image(conn, filtered_image_binary)
    end
  end

  defp send_image(conn, binary) do
    conn
    |> put_resp_content_type("image/jpeg")
    |> put_resp_header("cache-control", @cache_control)
    |> put_resp_header("content-length", byte_size(binary) |> Integer.to_string())
    |> put_resp_header("etag", etag(binary))
    |> send_resp(:ok, binary)
  end

  defp etag(binary) do
    hash = :crypto.hash(:sha256, binary) |> Base.encode16(case: :lower)
    "\"#{hash}\""
  end

  defp apply_filters(image, filters) do
    Enum.reduce(filters, image, fn {target_width, target_height}, filtered_image ->
      crop(filtered_image, target_width, target_height)
    end)
  end

  defp crop(image, target_width, target_height) do
    Operation.thumbnail_image!(image, target_width,
      height: target_height,
      crop: :VIPS_INTERESTING_CENTRE
    )
  end

  defp filtered_image_path(source_path, filters) do
    suffix =
      case filters do
        [] -> "original"
        _ -> Enum.map_join(filters, "_", fn {width, height} -> "#{width}x#{height}" end)
      end

    "#{Path.rootname(source_path)}_#{suffix}#{@target_format}"
  end

  defp parse_filters(nil), do: {:ok, []}

  defp parse_filters(filters) do
    case String.split(filters, "x") do
      [width, height] -> {:ok, [{String.to_integer(width), String.to_integer(height)}]}
      _ -> {:ok, [{500, 500}]}
    end
  end

  defp storage_path, do: Application.fetch_env!(:image_ex, :storage_path)
end
