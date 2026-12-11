# crystal-vite-starter

Zero-ORM full-stack web starter template wiring **Crystal** + **Vite** + **JSON:API v1.1** using six focused, zero-dependency packages.

## Stack

| Layer | Package | Role |
| --- | --- | --- |
| Backend Vite tags & dev detection | [`vite-crystal`](https://github.com/spcbeck/vite-crystal) | Manifest parsing, CSP `nonce`, SRI attributes, `Link` preloads |
| Vite integration | [`vite-plugin-crystal`](https://github.com/spcbeck/vite-plugin-crystal) | `public/hot` lifecycle, `public/build` manifest + SRI, `.ecr` reload, `lib/` watch ignore |
| Production static serving | [`static-assets`](https://github.com/spcbeck/static-assets) | Immutable `/build/assets/*` caching, `ETag`/`304`, Brotli/Gzip, range requests |
| HTTP security | [`http-security`](https://github.com/spcbeck/http-security) | CSP (`for_vite_dev` / `strict`) + per-request nonces, OWASP headers, Fetch-Metadata CSRF |
| Backend JSON:API v1.1 | [`jsonapi-crystal`](https://github.com/spcbeck/jsonapi-crystal) | Resource serializer, `QueryParams` validation, `Deserializer`, `ResourceRef` linkage, §6.2 media types |
| Frontend JSON:API v1.1 | [`@spbeck/fetch-jsonapi`](https://github.com/spcbeck/fetch-jsonapi) | Typed `fetch` client, Standard Schema v1 decoding, compound hydration, `paginate()`, `fieldErrors()` |

## Development

Install Crystal and Node dependencies once:

```sh
shards install
npm install
```

Run Vite (`http://localhost:5173`) and the Crystal server (`http://127.0.0.1:3000`) in two terminals:

```sh
npm run dev
```

```sh
crystal run src/server.cr
```

`vite-plugin-crystal` writes `public/hot` automatically while Vite runs, switching `Vite::Mode::Auto` and `HTTPSecurity::CSP.for_vite_dev` into live HMR mode.

## Production Build

Build fingerprinted frontend assets (with SRI hashes) and compile the Crystal binary:

```sh
npm run build
crystal build --release src/server.cr -o bin/server
APP_ENV=production ./bin/server
```

## Verification & Tests

```sh
npm run typecheck
npm run test
crystal spec
```

## License

MIT © [Sean Beck](LICENSE)
