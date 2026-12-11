require "http/server"
require "./store"

module App
  # Lightweight readiness probe at `GET /healthz` checking active store connectivity.
  class HealthHandler
    include HTTP::Handler

    def initialize(@store : NoteStore)
    end

    def call(context : HTTP::Server::Context) : Nil
      method = context.request.method
      unless context.request.path == "/healthz" && (method == "GET" || method == "HEAD")
        call_next(context)
        return
      end

      ok = @store.healthy?
      context.response.status = ok ? HTTP::Status::OK : HTTP::Status::SERVICE_UNAVAILABLE
      context.response.content_type = "application/json; charset=utf-8"
      return if method == "HEAD"

      context.response.print(ok ? %({"status":"ok"}) : %({"status":"error"}))
    end
  end
end
