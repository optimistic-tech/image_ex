defmodule ImageExWeb.ImageProcessorController do
  use ImageExWeb, :controller

  @cache_control "public, max-age=31536000, immutable"

  def serve(conn, %{"file_id" => file_id} = params) do
    {:ok, readable_path} = ImageEx.read(file_id, params["filter"])
    send_image(conn, File.read!(readable_path))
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
end
