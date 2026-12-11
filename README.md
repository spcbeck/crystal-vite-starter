# crystal-vite-starter

Zero-ORM full-stack web starter template wiring **Crystal** + **Vite** + **JSON:API v1.1** using six focused, zero-dependency packages plus optional `crystal-sqlite3` persistence.

## Stack

| Layer | Package | Role |
| --- | --- | --- |
| Backend Vite tags & dev detection | [`vite-crystal`](https://github.com/spcbeck/vite-crystal) | Manifest parsing, CSP `nonce`, SRI attributes, `Link` preloads |
| Vite integration | [`vite-plugin-crystal`](https://github.com/spcbeck/vite-plugin-crystal) | `public/hot` lifecycle, `public/build` manifest + SRI, `.ecr` reload, `lib/` watch ignore |
| Build precompression | [`precompress.ts`](frontend/precompress.ts) | Emits `.br` (quality 11) and `.gz` (level 9) sidecars for `StaticAssets` |
| Production static serving | [`static-assets`](https://github.com/spcbeck/static-assets) | Immutable `/build/assets/*` caching, `ETag`/`304`, Brotli/Gzip, range requests |
| HTTP security | [`http-security`](https://github.com/spcbeck/http-security) | CSP (`for_vite_dev` / `strict`) + per-request nonces, OWASP headers, Fetch-Metadata CSRF |
| Backend JSON:API v1.1 | [`jsonapi-crystal`](https://github.com/spcbeck/jsonapi-crystal) | Resource serializer, `QueryParams` validation, `Deserializer`, `ResourceRef` linkage, §6.2 media types |
| Frontend JSON:API v1.1 | [`@spbeck/fetch-jsonapi`](https://github.com/spcbeck/fetch-jsonapi) | Typed `fetch` client, Standard Schema v1 decoding, compound hydration, `paginate()`, `fieldErrors()` |
| Persistence | [`crystal-sqlite3`](https://github.com/crystal-lang/crystal-sqlite3) | Zero-ORM parameterized SQL store (`SQLiteStore`, with in-memory `Store` fallback) |

## Development

Install Crystal and Node dependencies once:

```sh
shards install
npm install
```

Run both Vite (`http://localhost:5173`) and the Crystal server (`http://127.0.0.1:3000`, auto-reloading on `.cr`/`.ecr` edits) in a single terminal:

```sh
npm run dev:all
```

Or run them in separate terminals (`npm run dev` and `crystal run src/server.cr`). By default, data persists to SQLite at `sqlite3://./data/app.db` (set `DATABASE_URL=memory` to use the in-memory `Store`).

## Production Build & Deploy

Build fingerprinted + precompressed frontend assets and compile the Crystal binary (graceful `SIGINT`/`SIGTERM` shutdown, `/healthz` readiness probe, `HTTP::LogHandler`, and JSON:API `500` recovery included):

```sh
npm run build
crystal build --release src/server.cr -o bin/server
APP_ENV=production ./bin/server
```

A 3-stage [Dockerfile](Dockerfile) and reverse-proxy [Caddyfile](Caddyfile) (for automatic HTTPS + HTTP/2 + HTTP/3 in front of Crystal's HTTP/1.1 server) are included:

```sh
docker build -t crystal-vite-starter .
docker run -p 3000:3000 -v $(pwd)/data:/app/data crystal-vite-starter
```

## Verification & Tests

```sh
npm run typecheck
npm run test
crystal spec
ameba src spec
```

## Contributing

Contributions and questions are welcome! See [CONTRIBUTING.md](CONTRIBUTING.md) for full-stack setup and pull request steps, read our [Code of Conduct](CODE_OF_CONDUCT.md), or join [GitHub Discussions](https://github.com/spcbeck/crystal-vite-starter/discussions).

## License

MIT © [Sean Beck](LICENSE)
