require "http/server"
require "jsonapi"

module App
  # Catches unhandled exceptions from downstream handlers and emits JSON:API `500`
  # error documents for `/api/*` paths (or plain text elsewhere) without leaking stack traces.
  class ErrorHandler
    include HTTP::Handler

    def initialize(@expose_details : Bool = false, @error_io : IO = STDERR)
    end

    def call(context : HTTP::Server::Context) : Nil
      call_next(context)
    rescue ex : Exception
      log_exception(context.request, ex)
      write_error_response(context, ex)
    end

    private def log_exception(request : HTTP::Request, ex : Exception) : Nil
      @error_io.puts("[500] #{request.method} #{request.path} - #{ex.class}: #{ex.message}")
    rescue IO::Error
    end

    private def write_error_response(context : HTTP::Server::Context, ex : Exception) : Nil
      return if context.response.closed?

      detail = if @expose_details
                 ex.message || "Unexpected server error"
               else
                 "An unexpected error occurred"
               end

      path = context.request.path
      if path == "/api" || path.starts_with?("/api/")
        err = JSONAPI::ErrorObject.new(
          status: HTTP::Status::INTERNAL_SERVER_ERROR,
          code: "internal_error",
          title: "Internal Server Error",
          detail: detail,
        )
        JSONAPI.render_errors(context, [err], HTTP::Status::INTERNAL_SERVER_ERROR)
      else
        context.response.status = HTTP::Status::INTERNAL_SERVER_ERROR
        context.response.content_type = "text/plain; charset=utf-8"
        context.response.print(detail)
      end
    rescue IO::Error
    end
  end
end
