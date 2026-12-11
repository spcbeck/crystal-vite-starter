require "http/server"
require "jsonapi"
require "./resources"
require "./store"

module App
  # JSON:API v1.1 REST handler serving `/api/authors` and `/api/notes`.
  class APIHandler
    include HTTP::Handler

    VALID_STATUSES = Set{"draft", "published"}
    ALLOWED_FIELDS = {
      "notes"   => ["title", "body", "status", "created_at", "author"],
      "authors" => ["name", "role"],
    }
    ALLOWED_INCLUDES = ["author"]
    ALLOWED_SORTS    = ["id", "title", "created_at"]
    ALLOWED_FILTERS  = ["status"]

    def initialize(@store : NoteStore)
    end

    def call(context : HTTP::Server::Context) : Nil
      path = context.request.path
      unless path == "/api" || path.starts_with?("/api/")
        call_next(context)
        return
      end

      dispatch(context, context.request.method, path)
    rescue ex : JSONAPI::Error
      JSONAPI.render_error(context, ex)
    end

    private def dispatch(context : HTTP::Server::Context, method : String, path : String) : Nil
      if method == "GET" && path == "/api/authors"
        list_authors(context)
      elsif method == "GET" && path == "/api/notes"
        list_notes(context)
      elsif method == "POST" && path == "/api/notes"
        create_note(context)
      elsif note_id = extract_note_id(path)
        dispatch_note(context, method, note_id)
      else
        render_not_found(context, "Endpoint '#{method} #{path}' does not exist")
      end
    end

    private def dispatch_note(context : HTTP::Server::Context, method : String, id : Int32) : Nil
      case method
      when "GET"    then show_note(context, id)
      when "PATCH"  then update_note(context, id)
      when "DELETE" then delete_note(context, id)
      else               render_not_found(context, "Endpoint '#{method} /api/notes/#{id}' does not exist")
      end
    end

    private def extract_note_id(path : String) : Int32?
      return unless path.starts_with?("/api/notes/")

      segment = path["/api/notes/".size..]
      return if segment.empty? || segment.includes?('/')

      segment.to_i32?
    end

    private def list_authors(context : HTTP::Server::Context) : Nil
      resources = @store.all_authors.map { |author| AuthorResource.new(author) }
      JSONAPI.render(context, resources)
    end

    private def list_notes(context : HTTP::Server::Context) : Nil
      query = JSONAPI.parse_query(context.request).validate!(
        allowed_includes: ALLOWED_INCLUDES,
        allowed_sorts: ALLOWED_SORTS,
        allowed_filters: ALLOWED_FILTERS,
        allowed_fields: ALLOWED_FIELDS,
      )

      status_filter = query.filter["status"]?
      primary_sort = query.sort.first?
      sort_field = primary_sort ? primary_sort.name : "id"
      desc = primary_sort ? primary_sort.desc? : false

      all_notes = @store.list_notes(status: status_filter, sort_field: sort_field, desc: desc)
      render_paginated_notes(context, all_notes, query)
    end

    private def render_paginated_notes(
      context : HTTP::Server::Context,
      all_notes : Array(NoteRecord),
      query : JSONAPI::QueryParams,
    ) : Nil
      page = Math.max(1, query.page_number || 1)
      per_page = (query.page_size || 3).clamp(1, 50)
      offset = (page - 1) * per_page

      slice = offset < all_notes.size ? all_notes[offset, per_page] : [] of NoteRecord
      include_author = query.include?("author")
      resources = slice.map { |note| NoteResource.from_record(note, @store, include_author) }

      links = JSONAPI::PaginationLinks.build(
        "/api/notes",
        page: page,
        per_page: per_page,
        total_count: all_notes.size,
        query: context.request.query_params,
      )
      meta = {"total" => JSON::Any.new(all_notes.size.to_i64)}

      JSONAPI.render(context, resources, query: query, links: links, meta: meta)
    end

    private def show_note(context : HTTP::Server::Context, id : Int32) : Nil
      query = JSONAPI.parse_query(context.request).validate!(
        allowed_includes: ALLOWED_INCLUDES,
        allowed_fields: ALLOWED_FIELDS,
      )
      note = @store.find_note(id)
      if note.nil?
        render_not_found(context, "Note '#{id}' was not found")
        return
      end

      resource = NoteResource.from_record(note, @store, query.include?("author"))
      JSONAPI.render(context, resource, query: query)
    end

    private def create_note(context : HTTP::Server::Context) : Nil
      raw_body = context.request.body.try(&.gets_to_end) || ""
      input = JSONAPI.deserialize(raw_body, expected_type: "notes")

      errors = [] of JSONAPI::ErrorObject
      title = validate_title(input.attribute?("title"), required: true, errors: errors)
      body = validate_body(input.attribute?("body"), required: true, errors: errors)
      status = validate_status(input.attribute?("status"), default_value: "draft", errors: errors)
      author_id = validate_author_id(input.relationship_id("author"), errors)

      unless errors.empty?
        JSONAPI.render_errors(context, errors, HTTP::Status::UNPROCESSABLE_ENTITY)
        return
      end

      record = @store.create_note(
        title || "",
        body || "",
        status || "draft",
        author_id || 1,
      )
      resource = NoteResource.from_record(record, @store, include_author: true)
      JSONAPI.render(context, resource, status: HTTP::Status::CREATED, includes: ALLOWED_INCLUDES)
    end

    private def update_note(context : HTTP::Server::Context, id : Int32) : Nil
      existing = @store.find_note(id)
      if existing.nil?
        render_not_found(context, "Note '#{id}' was not found")
        return
      end

      raw_body = context.request.body.try(&.gets_to_end) || ""
      input = JSONAPI.deserialize(raw_body, expected_type: "notes", require_id: true)
      if input.id != id.to_s
        raise JSONAPI::DeserializationError.new(
          "Resource id '#{input.id}' does not match path id '#{id}'",
          pointer: "/data/id",
          http_status: HTTP::Status::CONFLICT,
          code: "id_mismatch",
          title: "Resource ID Mismatch",
        )
      end

      errors = [] of JSONAPI::ErrorObject
      title = validate_title(input.attribute?("title"), required: false, errors: errors)
      body = validate_body(input.attribute?("body"), required: false, errors: errors)
      status = validate_status(input.attribute?("status"), default_value: nil, errors: errors)

      unless errors.empty?
        JSONAPI.render_errors(context, errors, HTTP::Status::UNPROCESSABLE_ENTITY)
        return
      end

      updated = @store.update_note(id, title: title, body: body, status: status) || existing
      resource = NoteResource.from_record(updated, @store, include_author: true)
      JSONAPI.render(context, resource, includes: ALLOWED_INCLUDES)
    end

    private def delete_note(context : HTTP::Server::Context, id : Int32) : Nil
      unless @store.delete_note(id)
        render_not_found(context, "Note '#{id}' was not found")
        return
      end

      context.response.status = HTTP::Status::NO_CONTENT
    end

    private def validate_title(
      raw : JSON::Any?,
      required : Bool,
      errors : Array(JSONAPI::ErrorObject),
    ) : String?
      return validate_missing("title", "Title is required", errors) if raw.nil? && required
      return if raw.nil?

      text = raw.as_s?.try(&.strip)
      if text.nil? || text.size < 3
        errors << validation_error(
          "/data/attributes/title",
          "invalid_title",
          "Title must be at least 3 characters",
        )
        return
      end
      text
    end

    private def validate_body(
      raw : JSON::Any?,
      required : Bool,
      errors : Array(JSONAPI::ErrorObject),
    ) : String?
      return validate_missing("body", "Body is required", errors) if raw.nil? && required
      return if raw.nil?

      text = raw.as_s?.try(&.strip)
      if text.nil? || text.empty?
        errors << validation_error(
          "/data/attributes/body",
          "invalid_body",
          "Body cannot be blank",
        )
        return
      end
      text
    end

    private def validate_status(
      raw : JSON::Any?,
      default_value : String?,
      errors : Array(JSONAPI::ErrorObject),
    ) : String?
      return default_value if raw.nil?

      text = raw.as_s?.try(&.strip)
      if text.nil? || !VALID_STATUSES.includes?(text)
        errors << validation_error(
          "/data/attributes/status",
          "invalid_status",
          "Status must be 'draft' or 'published'",
        )
        return
      end
      text
    end

    private def validate_author_id(
      raw_id : String?,
      errors : Array(JSONAPI::ErrorObject),
    ) : Int32?
      parsed_id = raw_id.try(&.to_i32?)
      if parsed_id.nil? || @store.find_author(parsed_id).nil?
        errors << validation_error(
          "/data/relationships/author/data",
          "invalid_author",
          "Author must reference an existing author",
        )
        return
      end
      parsed_id
    end

    private def validate_missing(
      field : String,
      detail : String,
      errors : Array(JSONAPI::ErrorObject),
    ) : Nil
      errors << validation_error("/data/attributes/#{field}", "missing_#{field}", detail)
      nil
    end

    private def validation_error(pointer : String, code : String, detail : String) : JSONAPI::ErrorObject
      JSONAPI::ErrorObject.new(
        status: HTTP::Status::UNPROCESSABLE_ENTITY,
        code: code,
        title: "Validation Failed",
        detail: detail,
        source: JSONAPI::ErrorSource.new(pointer: pointer),
      )
    end

    private def render_not_found(context : HTTP::Server::Context, detail : String) : Nil
      err = JSONAPI::ErrorObject.new(
        status: HTTP::Status::NOT_FOUND,
        code: "not_found",
        title: "Resource Not Found",
        detail: detail,
      )
      JSONAPI.render_errors(context, [err], HTTP::Status::NOT_FOUND)
    end
  end
end
