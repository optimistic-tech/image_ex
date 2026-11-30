defmodule ImageExWeb.ImageProcessorControllerTest do
  use ImageExWeb.ConnCase, async: false

  alias Vix.Vips.{Image, Operation}

  @tag :tmp_dir
  test "serves AVIF at the pixel limit and WebP above it, then reuses the cached files",
       %{conn: conn, tmp_dir: storage} do
    previous_storage = Application.get_env(:image_ex, :storage_path)
    Application.put_env(:image_ex, :storage_path, storage)

    on_exit(fn ->
      if previous_storage do
        Application.put_env(:image_ex, :storage_path, previous_storage)
      else
        Application.delete_env(:image_ex, :storage_path)
      end
    end)

    source = Path.join(storage, "sample.png")
    :ok = Image.write_to_file(Operation.black!(480, 480), source)

    avif = get(conn, "/api/sample.png/400x250")
    assert get_resp_header(avif, "content-type") == ["image/avif"]
    assert <<_::32, "ftyp", "avif", _::binary>> = response(avif, 200)

    webp = get(conn, "/api/sample.png/400x251")
    assert get_resp_header(webp, "content-type") == ["image/webp"]
    assert <<"RIFF", _::32, "WEBP", _::binary>> = response(webp, 200)

    original = get(conn, "/api/sample.png")
    assert get_resp_header(original, "content-type") == ["image/avif"]
    assert <<_::32, "ftyp", "avif", _::binary>> = response(original, 200)

    File.rm!(source)
    cached = get(conn, "/api/sample.png/400x251")
    assert response(cached, 200) == response(webp, 200)
    assert get_resp_header(cached, "etag") == get_resp_header(webp, "etag")
  end
end
