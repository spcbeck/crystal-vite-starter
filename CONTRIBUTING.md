# Contributing to crystal-vite-starter

Thank you for your interest in contributing to `crystal-vite-starter`!

## Code of Conduct

This project adheres to the [Contributor Covenant Code of Conduct](CODE_OF_CONDUCT.md). By participating, you are expected to uphold this code.

## Questions & Proposals

For usage questions, deployment setups, or larger template improvements, please open a thread in [GitHub Discussions](https://github.com/spcbeck/crystal-vite-starter/discussions) before opening a pull request.

## Local Setup & Verification

Requires **Crystal `>= 1.16.0, < 2.0.0`** (with SQLite dev libraries on Linux) and **Node.js `>= 20.19.0`**.

```sh
git clone https://github.com/spcbeck/crystal-vite-starter.git
cd crystal-vite-starter
shards install
npm ci
npm run typecheck
npm run build
npm test
crystal spec
ameba src spec
mkdir -p bin && crystal build src/server.cr -o bin/server
```

## Guidelines

- Keep the starter focused on a clean, zero-ORM Crystal + Vite + JSON:API architecture.
- Follow strict TypeScript rules (zero `any`, zero unsafe `as` casts) and pass `ameba src spec` with `0` failures.
- Keep UI markup semantic and accessible without adding unrequested template bloat.

## Pull Request Process

1. Fork the repository and create a branch from `main` (e.g. `feat/short-description` or `fix/short-description`).
2. Follow [Conventional Commits](https://www.conventionalcommits.org/) (`feat:`, `fix:`, `docs:`, `refactor:`, `test:`, `chore:`).
3. Ensure `npm run typecheck`, `npm run build`, `npm test`, `crystal spec`, and `ameba src spec` pass locally.
4. Open a pull request against `main` describing the motivation and changes.

## Security Issues

Please report security vulnerabilities privately to `spbeck@gmail.com` rather than opening a public issue.
