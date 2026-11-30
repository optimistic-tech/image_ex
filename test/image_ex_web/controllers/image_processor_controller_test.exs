defmodule ImageExWeb.ImageProcessorControllerTest do
  use ImageExWeb.ConnCase, async: false

  alias Vix.Vips.{Image, Operation}

  def encoding({400, 251}), do: %{format: :webp, quality: 88}
  def encoding({400, 250}), do: %{format: :avif, quality: 85}

  @tag :tmp_dir
  test "uses the mounted encoding policy and caches variants by format and quality",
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

    avif = get_with_policy("/api/sample.png/400x250")
    assert get_resp_header(avif, "content-type") == ["image/avif"]
    assert <<_::32, "ftyp", "avif", _::binary>> = response(avif, 200)

    webp = get_with_policy("/api/sample.png/400x251")
    assert get_resp_header(webp, "content-type") == ["image/webp"]
    assert <<"RIFF", _::32, "WEBP", _::binary>> = response(webp, 200)

    default_variant = get(conn, "/api/sample.png/400x251")
    assert get_resp_header(default_variant, "content-type") == ["image/avif"]

    original = get(conn, "/api/sample.png")
    assert get_resp_header(original, "content-type") == ["image/avif"]
    assert <<_::32, "ftyp", "avif", _::binary>> = response(original, 200)

    assert {:ok, legacy_path} = ImageEx.read("sample.png", "400x251", "webp")
    assert Path.basename(legacy_path) == "sample_400x251.webp"
    assert File.exists?(Path.join(storage, "sample_400x251_q88.webp"))
    assert File.exists?(Path.join(storage, "sample_400x250_q85.avif"))

    File.rm!(source)
    cached = get_with_policy("/api/sample.png/400x251")
    assert response(cached, 200) == response(webp, 200)
    assert get_resp_header(cached, "etag") == get_resp_header(webp, "etag")
  end

  defp get_with_policy(path) do
    conn = Plug.Test.conn(:get, path)
    ImageExWeb.Router.call(conn, encoding_policy: {__MODULE__, :encoding})
  end
end
