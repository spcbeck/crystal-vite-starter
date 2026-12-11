require "ecr"
require "http/server"
require "http_security"
require "vite"

module App
  # Renders the HTML entry page with Vite asset tags and the per-request CSP nonce.
  class PageHandler
    include HTTP::Handler

    def call(context : HTTP::Server::Context) : Nil
      method = context.request.method
      unless (method == "GET" || method == "HEAD") && context.request.path == "/"
        context.response.status = HTTP::Status::NOT_FOUND
        context.response.content_type = "text/plain; charset=utf-8"
        context.response.print("Not Found") unless method == "HEAD"
        return
      end

      nonce = context.csp_nonce
      vite_tags = Vite.tags("frontend/main.ts", nonce: nonce)
      if link_header = Vite.preload_header("frontend/main.ts")
        context.response.headers["Link"] = link_header
      end

      context.response.status = HTTP::Status::OK
      context.response.content_type = "text/html; charset=utf-8"
      return if method == "HEAD"

      render_index(context.response, nonce, vite_tags)
    end

    private def render_index(io : IO, nonce : String?, vite_tags : String) : Nil
      ECR.embed "#{__DIR__}/../views/index.ecr", "io"
    end
  end
end
