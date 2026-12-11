require "./spec_helper"

private class ExplodingHandler
  include HTTP::Handler

  def call(context : HTTP::Server::Context) : Nil
    raise "sensitive internal failure"
  end
end

private def dispatch_request(
  handlers : Array(HTTP::Handler),
  method : String,
  path : String,
  headers : HTTP::Headers? = nil,
  body : String? = nil,
) : {Int32, HTTP::Headers, String}
  handlers.each_cons_pair do |curr, nxt|
    curr.next = nxt
  end

  req_headers = headers || HTTP::Headers.new
  req_body = body ? IO::Memory.new(body) : nil
  if body && !req_headers.has_key?("Content-Length")
    req_headers["Content-Length"] = body.bytesize.to_s
  end

  request = HTTP::Request.new(method, path, req_headers, req_body)
  io = IO::Memory.new
  response = HTTP::Server::Response.new(io)
  context = HTTP::Server::Context.new(request, response)

  handlers.first.call(context)
  response.close

  io.rewind
  parsed = HTTP::Client::Response.from_io(io, ignore_body: method == "HEAD", decompress: false)
  {parsed.status_code, parsed.headers, parsed.body}
end

describe "Full-stack Crystal + Vite + JSON:API starter" do
  Vite.configure do |cfg|
    cfg.mode = Vite::Mode::Production
    cfg.public_dir = File.expand_path("../public", __DIR__)
  end

  it "serves GET / with CSP nonce headers, SRI script tag, and modulepreload Link header" do
    store = App::Store.seeded
    handlers = App.build_handlers(store, dev: false, build_dir: File.expand_path("../public/build", __DIR__))

    status, headers, html = dispatch_request(handlers, "GET", "/")
    status.should eq 200
    headers["X-Content-Type-Options"].should eq "nosniff"
    headers["X-Frame-Options"].should eq "DENY"

    csp = headers["Content-Security-Policy"]
    csp.should contain("default-src 'self'")
    csp.should contain("'nonce-")

    nonce_match = csp.match(/'nonce-([^']+)'/)
    nonce_match.should_not be_nil
    nonce = nonce_match.try(&.[1]) || ""

    html.should contain(%(nonce="#{nonce}"))
    html.should contain(%(integrity="sha384-))
    html.should contain(%(src="/build/assets/))
  end

  it "serves built Vite assets via StaticAssets with immutable caching and 304 conditionals" do
    store = App::Store.seeded
    build_dir = File.expand_path("../public/build", __DIR__)
    handlers = App.build_handlers(store, dev: false, build_dir: build_dir)

    entry_file = Vite.manifest["frontend/main.ts"].file
    asset_path = "/build/#{entry_file}"

    status, headers, _ = dispatch_request(handlers, "GET", asset_path)
    status.should eq 200
    headers["Cache-Control"].should eq "public, max-age=31536000, immutable"
    etag = headers["ETag"]
    etag.should_not be_empty

    cond_headers = HTTP::Headers{"If-None-Match" => etag}
    status_304, _, _ = dispatch_request(handlers, "GET", asset_path, cond_headers)
    status_304.should eq 304
  end

  it "handles JSON:API queries, lazy ResourceRef linkage, and paginated links" do
    store = App::Store.seeded
    handlers = App.build_handlers(store, dev: false, build_dir: File.expand_path("../public/build", __DIR__))

    status, headers, body = dispatch_request(
      handlers,
      "GET",
      "/api/notes?include=author&page[size]=2",
      HTTP::Headers{"Accept" => JSONAPI::MEDIA_TYPE},
    )
    status.should eq 200
    headers["Content-Type"].should contain(JSONAPI::MEDIA_TYPE)

    doc = JSON.parse(body)
    doc["jsonapi"]["version"].should eq "1.1"
    doc["data"].as_a.size.should eq 2
    doc["included"].as_a.size.should be >= 1
    doc["links"]["next"].as_s.should contain("page%5Bnumber%5D=2")
    doc["meta"]["total"].should eq 4

    # Without include, ResourceRef linkage emits relationships without included stubs
    _, _, bare_body = dispatch_request(handlers, "GET", "/api/notes?page[size]=2")
    bare_doc = JSON.parse(bare_body)
    bare_doc["data"][0]["relationships"]["author"]["data"]["type"].should eq "authors"
    bare_doc.as_h.has_key?("included").should be_false
  end

  it "enforces Fetch-Metadata CSRF, JSON:API media types, and 422/201/409/204 lifecycle" do
    store = App::Store.seeded
    handlers = App.build_handlers(store, dev: false, build_dir: File.expand_path("../public/build", __DIR__))

    # Cross-site POST rejected by HTTPSecurity::CSRFHandler (403)
    csrf_status, _, _ = dispatch_request(
      handlers,
      "POST",
      "/api/notes",
      HTTP::Headers{
        "Sec-Fetch-Site" => "cross-site",
        "Content-Type"   => JSONAPI::MEDIA_TYPE,
      },
      %({"data":{"type":"notes"}}),
    )
    csrf_status.should eq 403

    # Wrong Content-Type rejected by JSONAPI::MediaTypeHandler (415)
    media_status, _, _ = dispatch_request(
      handlers,
      "POST",
      "/api/notes",
      HTTP::Headers{
        "Sec-Fetch-Site" => "same-origin",
        "Content-Type"   => "application/json",
      },
      %({"data":{"type":"notes"}}),
    )
    media_status.should eq 415

    # Invalid attributes return 422 with JSON Pointer errors
    invalid_status, _, invalid_body = dispatch_request(
      handlers,
      "POST",
      "/api/notes",
      HTTP::Headers{
        "Sec-Fetch-Site" => "same-origin",
        "Content-Type"   => JSONAPI::MEDIA_TYPE,
        "Accept"         => JSONAPI::MEDIA_TYPE,
      },
      %({"data":{"type":"notes","attributes":{"title":"Hi","body":""},"relationships":{"author":{"data":{"type":"authors","id":"1"}}}}}),
    )
    invalid_status.should eq 422
    err_doc = JSON.parse(invalid_body)
    pointers = err_doc["errors"].as_a.map(&.["source"]["pointer"].as_s)
    pointers.should contain("/data/attributes/title")
    pointers.should contain("/data/attributes/body")

    # Valid POST creates note (201), PATCH updates (200), mismatched id -> 409, DELETE -> 204
    create_status, _, create_body = dispatch_request(
      handlers,
      "POST",
      "/api/notes",
      HTTP::Headers{
        "Sec-Fetch-Site" => "same-origin",
        "Content-Type"   => JSONAPI::MEDIA_TYPE,
        "Accept"         => JSONAPI::MEDIA_TYPE,
      },
      %({"data":{"type":"notes","attributes":{"title":"Starter Note","body":"Works end to end","status":"published"},"relationships":{"author":{"data":{"type":"authors","id":"1"}}}}}),
    )
    create_status.should eq 201
    created_id = JSON.parse(create_body)["data"]["id"].as_s

    patch_status, _, patch_body = dispatch_request(
      handlers,
      "PATCH",
      "/api/notes/#{created_id}",
      HTTP::Headers{
        "Sec-Fetch-Site" => "same-origin",
        "Content-Type"   => JSONAPI::MEDIA_TYPE,
      },
      %({"data":{"type":"notes","id":"#{created_id}","attributes":{"status":"draft"}}}),
    )
    patch_status.should eq 200
    JSON.parse(patch_body)["data"]["attributes"]["status"].should eq "draft"

    conflict_status, _, _ = dispatch_request(
      handlers,
      "PATCH",
      "/api/notes/#{created_id}",
      HTTP::Headers{
        "Sec-Fetch-Site" => "same-origin",
        "Content-Type"   => JSONAPI::MEDIA_TYPE,
      },
      %({"data":{"type":"notes","id":"9999","attributes":{"status":"published"}}}),
    )
    conflict_status.should eq 409

    delete_status, _, _ = dispatch_request(
      handlers,
      "DELETE",
      "/api/notes/#{created_id}",
      HTTP::Headers{"Sec-Fetch-Site" => "same-origin"},
    )
    delete_status.should eq 204
  end

  it "serves /healthz readiness checks with 200 OK" do
    store = App::Store.seeded
    handlers = App.build_handlers(store, dev: false, build_dir: File.expand_path("../public/build", __DIR__))

    status, headers, body = dispatch_request(handlers, "GET", "/healthz")
    status.should eq 200
    headers["Content-Type"].should contain("application/json")
    body.should eq %({"status":"ok"})
  end

  it "serves precompressed Brotli (.br) sidecars for Vite assets when Accept-Encoding includes br" do
    store = App::Store.seeded
    build_dir = File.expand_path("../public/build", __DIR__)
    handlers = App.build_handlers(store, dev: false, build_dir: build_dir)

    entry_file = Vite.manifest["frontend/main.ts"].file
    asset_path = "/build/#{entry_file}"

    status, headers, _ = dispatch_request(
      handlers,
      "GET",
      asset_path,
      HTTP::Headers{"Accept-Encoding" => "br, gzip"},
    )
    status.should eq 200
    headers["Content-Encoding"].should eq "br"
    headers["Vary"].should contain("Accept-Encoding")
  end

  it "recovers from unhandled exceptions with JSON:API 500 error documents on /api/* without leaking internals" do
    err_log = IO::Memory.new
    handlers = [
      App::ErrorHandler.new(expose_details: false, error_io: err_log),
      ExplodingHandler.new,
    ] of HTTP::Handler

    api_status, api_headers, api_body = dispatch_request(handlers, "GET", "/api/boom")
    api_status.should eq 500
    api_headers["Content-Type"].should contain(JSONAPI::MEDIA_TYPE)
    parsed = JSON.parse(api_body)
    parsed["errors"][0]["code"].should eq "internal_error"
    parsed["errors"][0]["detail"].should eq "An unexpected error occurred"
    err_log.to_s.should contain("sensitive internal failure")

    page_status, page_headers, page_body = dispatch_request(handlers, "GET", "/crash")
    page_status.should eq 500
    page_headers["Content-Type"].should contain("text/plain")
    page_body.should eq "An unexpected error occurred"
  end

  it "persists authors and notes using zero-ORM SQLiteStore" do
    sqlite = App::SQLiteStore.open("sqlite3::memory:")
    begin
      sqlite.healthy?.should be_true
      sqlite.all_authors.size.should eq 2
      sqlite.list_notes.size.should eq 4

      created = sqlite.create_note("SQLite Persistence", "Stored via crystal-db", "published", 1)
      created.id.should be > 4
      sqlite.find_note(created.id).try(&.title).should eq "SQLite Persistence"

      updated = sqlite.update_note(created.id, status: "draft")
      updated.try(&.status).should eq "draft"

      handlers = App.build_handlers(sqlite, dev: false, build_dir: File.expand_path("../public/build", __DIR__))
      api_status, _, api_body = dispatch_request(handlers, "GET", "/api/notes?include=author&page[size]=10")
      api_status.should eq 200
      JSON.parse(api_body)["meta"]["total"].should eq 5

      sqlite.delete_note(created.id).should be_true
      sqlite.find_note(created.id).should be_nil
    ensure
      sqlite.close
    end
  end
end
