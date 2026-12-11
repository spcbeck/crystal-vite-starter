require "vite"
require "./app/server"

production = ENV["APP_ENV"]? == "production"

Vite.configure do |cfg|
  cfg.mode = production ? Vite::Mode::Production : Vite::Mode::Auto
end

Vite.load_manifest! if production

database_url = ENV["DATABASE_URL"]?
store : App::NoteStore = if database_url == "memory"
  App::Store.seeded
else
  App::SQLiteStore.open(database_url || "sqlite3://./data/app.db")
end

Log.setup(:info)

handlers = App.build_handlers(
  store,
  log: ::Log.for("http.server"),
  expose_errors: !production,
)
server = HTTP::Server.new(handlers)

Process.on_terminate { server.close }

host = ENV["HOST"]? || "127.0.0.1"
port = (ENV["PORT"]? || "3000").to_i32

begin
  address = server.bind_tcp(host, port)
  puts "Listening on http://#{address}"
  STDOUT.flush
  server.listen
ensure
  store.close
end
