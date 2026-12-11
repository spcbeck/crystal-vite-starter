require "sqlite3"
require "./store"

module App
  # Zero-ORM SQLite implementation of `NoteStore` backed by `crystal-db` + `crystal-sqlite3`.
  class SQLiteStore
    include NoteStore

    getter db : DB::Database

    def self.open(url : String = "sqlite3://./data/app.db") : self
      ensure_parent_dir(url)
      effective_url = normalize_sqlite_url(url)
      new(DB.open(effective_url), memory: memory_url?(url))
    end

    def initialize(@db : DB::Database, memory : Bool = false)
      migrate!(memory)
      seed_if_empty!
    end

    def all_authors : Array(AuthorRecord)
      @db.query_all("SELECT id, name, role FROM authors ORDER BY id ASC") do |row|
        AuthorRecord.new(
          id: row.read(Int32),
          name: row.read(String),
          role: row.read(String),
        )
      end
    end

    def find_author(id : Int32) : AuthorRecord?
      @db.query_one?("SELECT id, name, role FROM authors WHERE id = ? LIMIT 1", id) do |row|
        AuthorRecord.new(
          id: row.read(Int32),
          name: row.read(String),
          role: row.read(String),
        )
      end
    end

    def list_notes(
      status : String? = nil,
      sort_field : String = "id",
      desc : Bool = false,
    ) : Array(NoteRecord)
      order_column = case sort_field
                     when "title"      then "LOWER(title)"
                     when "created_at" then "created_at"
                     else                   "id"
                     end
      direction = desc ? "DESC" : "ASC"

      if status
        sql = "SELECT id, title, body, status, author_id, created_at FROM notes WHERE status = ? ORDER BY #{order_column} #{direction}"
        @db.query_all(sql, status) { |row| read_note(row) }
      else
        sql = "SELECT id, title, body, status, author_id, created_at FROM notes ORDER BY #{order_column} #{direction}"
        @db.query_all(sql) { |row| read_note(row) }
      end
    end

    def find_note(id : Int32) : NoteRecord?
      @db.query_one?(
        "SELECT id, title, body, status, author_id, created_at FROM notes WHERE id = ? LIMIT 1",
        id,
      ) { |row| read_note(row) }
    end

    def create_note(
      title : String,
      body : String,
      status : String,
      author_id : Int32,
      created_at : String = Time.utc.to_rfc3339,
    ) : NoteRecord
      result = @db.exec(
        "INSERT INTO notes (title, body, status, author_id, created_at) VALUES (?, ?, ?, ?, ?)",
        title,
        body,
        status,
        author_id,
        created_at,
      )
      NoteRecord.new(
        id: result.last_insert_id.to_i32,
        title: title,
        body: body,
        status: status,
        author_id: author_id,
        created_at: created_at,
      )
    end

    def update_note(
      id : Int32,
      title : String? = nil,
      body : String? = nil,
      status : String? = nil,
    ) : NoteRecord?
      @db.using_connection do |conn|
        existing = conn.query_one?(
          "SELECT id, title, body, status, author_id, created_at FROM notes WHERE id = ? LIMIT 1",
          id,
        ) { |row| read_note(row) }
        return if existing.nil?

        new_title = title || existing.title
        new_body = body || existing.body
        new_status = status || existing.status

        conn.exec(
          "UPDATE notes SET title = ?, body = ?, status = ? WHERE id = ?",
          new_title,
          new_body,
          new_status,
          id,
        )

        NoteRecord.new(
          id: existing.id,
          title: new_title,
          body: new_body,
          status: new_status,
          author_id: existing.author_id,
          created_at: existing.created_at,
        )
      end
    end

    def delete_note(id : Int32) : Bool
      result = @db.exec("DELETE FROM notes WHERE id = ?", id)
      result.rows_affected > 0
    end

    def healthy? : Bool
      @db.scalar("SELECT 1").as(Int64) == 1
    rescue Exception
      false
    end

    def close : Nil
      @db.close
    end

    private def read_note(row : DB::ResultSet) : NoteRecord
      NoteRecord.new(
        id: row.read(Int32),
        title: row.read(String),
        body: row.read(String),
        status: row.read(String),
        author_id: row.read(Int32),
        created_at: row.read(String),
      )
    end

    private def migrate!(memory : Bool) : Nil
      @db.exec("PRAGMA foreign_keys = ON")
      @db.exec("PRAGMA journal_mode = WAL") unless memory

      @db.exec(
        "CREATE TABLE IF NOT EXISTS authors (" \
        "id INTEGER PRIMARY KEY, " \
        "name TEXT NOT NULL, " \
        "role TEXT NOT NULL)"
      )

      @db.exec(
        "CREATE TABLE IF NOT EXISTS notes (" \
        "id INTEGER PRIMARY KEY AUTOINCREMENT, " \
        "title TEXT NOT NULL, " \
        "body TEXT NOT NULL, " \
        "status TEXT NOT NULL, " \
        "author_id INTEGER NOT NULL REFERENCES authors(id), " \
        "created_at TEXT NOT NULL)"
      )
    end

    private def seed_if_empty! : Nil
      count = @db.scalar("SELECT COUNT(*) FROM authors").as(Int64)
      return unless count == 0

      @db.transaction do |tx|
        conn = tx.connection
        conn.exec("INSERT INTO authors (id, name, role) VALUES (?, ?, ?)", 1, "Ada Lovelace", "Maintainer")
        conn.exec("INSERT INTO authors (id, name, role) VALUES (?, ?, ?)", 2, "Sean Beck", "Contributor")

        seed_note(
          conn,
          "Zero-ORM JSON:API v1.1",
          "Serializes records directly to application/vnd.api+json without an ORM or ActiveRecord clone.",
          "published",
          1,
          "2026-12-01T10:00:00Z",
        )
        seed_note(
          conn,
          "Lazy Linkage via ResourceRef",
          "Emits relationship identifiers when ?include=author is absent and avoids hollow included stubs.",
          "published",
          2,
          "2026-12-02T12:30:00Z",
        )
        seed_note(
          conn,
          "CSP Nonces + Vite SRI",
          "Combines HTTPSecurity per-request nonces with vite-plugin-crystal SHA-384 subresource integrity.",
          "published",
          1,
          "2026-12-03T15:45:00Z",
        )
        seed_note(
          conn,
          "Draft Release Checklist",
          "Verify immutable cache headers from StaticAssets before tagging v0.2.0.",
          "draft",
          2,
          "2026-12-04T09:15:00Z",
        )
      end
    end

    private def seed_note(
      conn : DB::Connection,
      title : String,
      body : String,
      status : String,
      author_id : Int32,
      created_at : String,
    ) : Nil
      conn.exec(
        "INSERT INTO notes (title, body, status, author_id, created_at) VALUES (?, ?, ?, ?, ?)",
        title,
        body,
        status,
        author_id,
        created_at,
      )
    end

    private def self.memory_url?(url : String) : Bool
      url.includes?(":memory:")
    end

    private def self.normalize_sqlite_url(url : String) : String
      return url if url.includes?("max_pool_size=")

      separator = url.includes?('?') ? '&' : '?'
      "#{url}#{separator}initial_pool_size=1&max_pool_size=1"
    end

    private def self.ensure_parent_dir(url : String) : Nil
      return if memory_url?(url)
      return unless url.starts_with?("sqlite3://")

      raw_path = url["sqlite3://".size..].split('?', 2).first
      return if raw_path.empty? || raw_path.starts_with?("file:")

      dir = File.dirname(raw_path)
      return if dir == "." || dir.empty?

      Dir.mkdir_p(dir)
    end
  end
end
