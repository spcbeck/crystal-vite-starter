require "jsonapi"
require "./store"

module App
  class AuthorResource
    include JSONAPI::Resource

    jsonapi_type "authors"
    jsonapi_attributes :name, :role

    getter id : Int32
    getter name : String
    getter role : String

    def initialize(record : AuthorRecord)
      @id = record.id
      @name = record.name
      @role = record.role
    end
  end

  class NoteResource
    include JSONAPI::Resource

    jsonapi_type "notes"
    jsonapi_attributes :title, :body, :status, :created_at
    jsonapi_has_one :author

    getter id : Int32
    getter title : String
    getter body : String
    getter status : String
    getter created_at : String
    getter author : AuthorResource | JSONAPI::ResourceRef

    def initialize(record : NoteRecord, @author : AuthorResource | JSONAPI::ResourceRef)
      @id = record.id
      @title = record.title
      @body = record.body
      @status = record.status
      @created_at = record.created_at
    end

    def self.from_record(record : NoteRecord, store : NoteStore, include_author : Bool) : NoteResource
      author = if include_author
                 store.find_author(record.author_id).try { |row| AuthorResource.new(row) } ||
                   JSONAPI.ref("authors", record.author_id)
               else
                 JSONAPI.ref("authors", record.author_id)
               end
      new(record, author)
    end
  end
end
