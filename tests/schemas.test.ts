import { describe, expect, it, vi } from "vitest";
import {
  JSONAPI_MEDIA_TYPE,
  JsonApiError,
  type FetchFn,
} from "@spbeck/fetch-jsonapi";
import { createStarterApi } from "../frontend/api.js";
import { AuthorSchema, NoteSchema } from "../frontend/schemas.js";

function jsonApiResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": JSONAPI_MEDIA_TYPE },
  });
}

describe("starter schemas and API client", () => {
  it("validates author and note attributes with Standard Schema v1", () => {
    const validAuthor = AuthorSchema["~standard"].validate({
      name: "Ada Lovelace",
      role: "Maintainer",
    });
    expect("value" in validAuthor ? validAuthor.value : null).toEqual({
      name: "Ada Lovelace",
      role: "Maintainer",
    });

    const invalidNote = NoteSchema["~standard"].validate({
      title: "",
      body: "Body",
      status: "archived",
      created_at: "2026-12-01T00:00:00Z",
    });
    expect("issues" in invalidNote ? invalidNote.issues?.length : 0).toBe(2);
  });

  it("hydrates notes with authors, paginates with client.paginate, and surfaces 422 fieldErrors", async () => {
    const mockFetch = vi.fn<FetchFn>(async (input, init) => {
      const url = typeof input === "string" ? input : input.toString();
      const method = init?.method ?? "GET";

      if (method === "GET" && url.includes("/api/notes") && url.includes("page%5Bnumber%5D=1")) {
        return jsonApiResponse({
          jsonapi: { version: "1.1" },
          data: [
            {
              type: "notes",
              id: "1",
              attributes: {
                title: "First Note",
                body: "Hello",
                status: "published",
                created_at: "2026-12-01T00:00:00Z",
              },
              relationships: {
                author: { data: { type: "authors", id: "1" } },
              },
            },
          ],
          included: [
            {
              type: "authors",
              id: "1",
              attributes: { name: "Ada Lovelace", role: "Maintainer" },
            },
          ],
          links: {
            next: "/notes?page[number]=2&page[size]=2",
          },
          meta: { total: 2 },
        });
      }

      if (method === "GET" && url.includes("page[number]=2")) {
        return jsonApiResponse({
          jsonapi: { version: "1.1" },
          data: [
            {
              type: "notes",
              id: "2",
              attributes: {
                title: "Second Note",
                body: "World",
                status: "draft",
                created_at: "2026-12-02T00:00:00Z",
              },
              relationships: {
                author: { data: { type: "authors", id: "1" } },
              },
            },
          ],
          included: [
            {
              type: "authors",
              id: "1",
              attributes: { name: "Ada Lovelace", role: "Maintainer" },
            },
          ],
        });
      }

      if (method === "GET" && url.startsWith("/api/notes?include=")) {
        return jsonApiResponse({
          jsonapi: { version: "1.1" },
          data: [
            {
              type: "notes",
              id: "1",
              attributes: {
                title: "First Note",
                body: "Hello",
                status: "published",
                created_at: "2026-12-01T00:00:00Z",
              },
              relationships: {
                author: { data: { type: "authors", id: "1" } },
              },
            },
          ],
          included: [
            {
              type: "authors",
              id: "1",
              attributes: { name: "Ada Lovelace", role: "Maintainer" },
            },
          ],
          links: { next: "/notes?page[number]=2" },
        });
      }

      if (method === "POST" && url === "/api/notes") {
        return jsonApiResponse(
          {
            errors: [
              {
                status: "422",
                code: "invalid_title",
                detail: "Title must be at least 3 characters",
                source: { pointer: "/data/attributes/title" },
              },
            ],
          },
          422,
        );
      }

      if (method === "PATCH") {
        return jsonApiResponse({
          data: {
            type: "notes",
            id: "1",
            attributes: {
              title: "First Note",
              body: "Hello",
              status: "draft",
              created_at: "2026-12-01T00:00:00Z",
            },
          },
        });
      }

      if (method === "DELETE") {
        return new Response(null, { status: 204 });
      }

      return new Response(null, { status: 404 });
    });

    const api = createStarterApi(mockFetch);

    const page1 = await api.listNotes({ page: 1, size: 2 });
    expect(page1.total).toBe(2);
    expect(page1.hasNext).toBe(true);
    expect(page1.items[0]?.author.attributes?.name).toBe("Ada Lovelace");

    const all = await api.listAllNotes(2);
    expect(all.map((item) => item.id)).toEqual(["1", "2"]);

    try {
      await api.createNote({ title: "Hi", body: "Text", status: "draft", authorId: "1" });
      expect.unreachable("Expected 422 JsonApiError");
    } catch (err) {
      expect(err).toBeInstanceOf(JsonApiError);
      if (err instanceof JsonApiError) {
        expect(err.fieldErrors()).toEqual({
          title: ["Title must be at least 3 characters"],
        });
      }
    }

    const updated = await api.updateNoteStatus("1", "draft");
    expect(updated?.status).toBe("draft");

    await expect(api.deleteNote("1")).resolves.toBeUndefined();
  });
});
