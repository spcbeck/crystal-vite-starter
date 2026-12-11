require "vite"
require "./app/server"

production = ENV["APP_ENV"]? == "production"

Vite.configure do |cfg|
  cfg.mode = production ? Vite::Mode::Production : Vite::Mode::Auto
end

Vite.load_manifest! if production

store = App::Store.seeded
server = HTTP::Server.new(App.build_handlers(store))

host = ENV["HOST"]? || "127.0.0.1"
port = (ENV["PORT"]? || "3000").to_i32
address = server.bind_tcp(host, port)
puts "Listening on http://#{address}"
server.listen
