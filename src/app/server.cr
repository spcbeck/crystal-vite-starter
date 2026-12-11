require "http/server"
require "http_security"
require "jsonapi"
require "static_assets"
require "vite"
require "./store"
require "./api_handler"
require "./page_handler"

module App
  # Assembles the full middleware pipeline combining security headers, CSRF,
  # static asset serving, JSON:API content negotiation, API routing, and HTML rendering.
  def self.build_handlers(
    store : Store,
    dev : Bool = Vite.dev?,
    build_dir : String = "public/build",
  ) : Array(HTTP::Handler)
    [
      HTTPSecurity.headers do |cfg|
        cfg.csp = dev ? HTTPSecurity::CSP.for_vite_dev(Vite.dev_server_url) : HTTPSecurity::CSP.strict
      end,
      HTTPSecurity.csrf,
      StaticAssets.handler(public_dir: build_dir, url_prefix: "/build"),
      JSONAPI::MediaTypeHandler.new(prefix: "/api"),
      APIHandler.new(store),
      PageHandler.new,
    ] of HTTP::Handler
  end
end
