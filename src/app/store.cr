module App
  record AuthorRecord, id : Int32, name : String, role : String

  record NoteRecord,
    id : Int32,
    title : String,
    body : String,
    status : String,
    author_id : Int32,
    created_at : String

  # Common interface implemented by both the in-memory `Store` and `SQLiteStore`.
  module NoteStore
    abstract def all_authors : Array(AuthorRecord)
    abstract def find_author(id : Int32) : AuthorRecord?
    abstract def list_notes(
      status : String? = nil,
      sort_field : String = "id",
      desc : Bool = false,
    ) : Array(NoteRecord)
    abstract def find_note(id : Int32) : NoteRecord?
    abstract def create_note(
      title : String,
      body : String,
      status : String,
      author_id : Int32,
      created_at : String = Time.utc.to_rfc3339,
    ) : NoteRecord
    abstract def update_note(
      id : Int32,
      title : String? = nil,
      body : String? = nil,
      status : String? = nil,
    ) : NoteRecord?
    abstract def delete_note(id : Int32) : Bool
    abstract def healthy? : Bool
    abstract def close : Nil
  end

  # Thread-safe in-memory store backing the starter app without requiring an ORM.
  class Store
    include NoteStore

    def initialize
      @mutex = Mutex.new
      @authors = {} of Int32 => AuthorRecord
      @notes = {} of Int32 => NoteRecord
      @next_note_id = 1
    end

    def self.seeded : Store
      store = new
      ada = store.seed_author(1, "Ada Lovelace", "Maintainer")
      sean = store.seed_author(2, "Sean Beck", "Contributor")
      store.create_note(
        "Zero-ORM JSON:API v1.1",
        "Serializes records directly to application/vnd.api+json without an ORM or ActiveRecord clone.",
        "published",
        ada.id,
        "2026-12-01T10:00:00Z",
      )
      store.create_note(
        "Lazy Linkage via ResourceRef",
        "Emits relationship identifiers when ?include=author is absent and avoids hollow included stubs.",
        "published",
        sean.id,
        "2026-12-02T12:30:00Z",
      )
      store.create_note(
        "CSP Nonces + Vite SRI",
        "Combines HTTPSecurity per-request nonces with vite-plugin-crystal SHA-384 subresource integrity.",
        "published",
        ada.id,
        "2026-12-03T15:45:00Z",
      )
      store.create_note(
        "Draft Release Checklist",
        "Verify immutable cache headers from StaticAssets before tagging v0.1.0.",
        "draft",
        sean.id,
        "2026-12-04T09:15:00Z",
      )
      store
    end

    def seed_author(id : Int32, name : String, role : String) : AuthorRecord
      @mutex.synchronize do
        record = AuthorRecord.new(id: id, name: name, role: role)
        @authors[id] = record
        record
      end
    end

    def all_authors : Array(AuthorRecord)
      @mutex.synchronize do
        @authors.values.sort_by!(&.id)
      end
    end

    def find_author(id : Int32) : AuthorRecord?
      @mutex.synchronize { @authors[id]? }
    end

    def list_notes(
      status : String? = nil,
      sort_field : String = "id",
      desc : Bool = false,
    ) : Array(NoteRecord)
      @mutex.synchronize do
        filtered = if status
                     @notes.values.select { |note| note.status == status }
                   else
                     @notes.values
                   end
        sort_notes(filtered, sort_field, desc)
      end
    end

    def find_note(id : Int32) : NoteRecord?
      @mutex.synchronize { @notes[id]? }
    end

    def create_note(
      title : String,
      body : String,
      status : String,
      author_id : Int32,
      created_at : String = Time.utc.to_rfc3339,
    ) : NoteRecord
      @mutex.synchronize do
        id = @next_note_id
        @next_note_id += 1
        record = NoteRecord.new(
          id: id,
          title: title,
          body: body,
          status: status,
          author_id: author_id,
          created_at: created_at,
        )
        @notes[id] = record
        record
      end
    end

    def update_note(
      id : Int32,
      title : String? = nil,
      body : String? = nil,
      status : String? = nil,
    ) : NoteRecord?
      @mutex.synchronize do
        existing = @notes[id]?
        return if existing.nil?

        updated = NoteRecord.new(
          id: existing.id,
          title: title || existing.title,
          body: body || existing.body,
          status: status || existing.status,
          author_id: existing.author_id,
          created_at: existing.created_at,
        )
        @notes[id] = updated
        updated
      end
    end

    def delete_note(id : Int32) : Bool
      @mutex.synchronize do
        !@notes.delete(id).nil?
      end
    end

    def healthy? : Bool
      true
    end

    def close : Nil
    end

    private def sort_notes(
      items : Array(NoteRecord),
      sort_field : String,
      desc : Bool,
    ) : Array(NoteRecord)
      sorted = case sort_field
               when "title"      then items.sort_by(&.title.downcase)
               when "created_at" then items.sort_by(&.created_at)
               else                   items.sort_by(&.id)
               end
      desc ? sorted.reverse : sorted
    end
  end
end
