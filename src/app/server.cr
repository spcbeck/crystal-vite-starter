require "http/server"
require "http_security"
require "jsonapi"
require "static_assets"
require "vite"
require "./store"
require "./sqlite_store"
require "./error_handler"
require "./health_handler"
require "./api_handler"
require "./page_handler"

module App
  # Assembles the full middleware pipeline combining optional request logging,
  # JSON:API 500 recovery, `/healthz`, security headers, CSRF, static asset serving,
  # JSON:API content negotiation, API routing, and HTML rendering.
  def self.build_handlers(
    store : NoteStore,
    dev : Bool = Vite.dev?,
    build_dir : String = "public/build",
    log : ::Log? = nil,
    error_io : IO = STDERR,
    expose_errors : Bool = false,
  ) : Array(HTTP::Handler)
    handlers = [] of HTTP::Handler
    handlers << HTTP::LogHandler.new(log) if log
    handlers << ErrorHandler.new(expose_details: expose_errors, error_io: error_io)
    handlers << HealthHandler.new(store)
    handlers << HTTPSecurity.headers do |cfg|
      cfg.csp = dev ? HTTPSecurity::CSP.for_vite_dev(Vite.dev_server_url) : HTTPSecurity::CSP.strict
    end
    handlers << HTTPSecurity.csrf
    handlers << StaticAssets.handler(public_dir: build_dir, url_prefix: "/build")
    handlers << JSONAPI::MediaTypeHandler.new(prefix: "/api")
    handlers << APIHandler.new(store)
    handlers << PageHandler.new
    handlers
  end
end
