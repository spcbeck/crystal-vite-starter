import {
  createJsonApiClient,
  getRelatedOne,
  hydrateMany,
  resourcePayload,
  resourceRef,
  type FetchFn,
  type JsonApiLink,
} from "@spbeck/fetch-jsonapi";
import {
  AuthorSchema,
  NoteSchema,
  type AuthorAttrs,
  type NoteAttrs,
  type NoteStatus,
} from "./schemas.js";

export interface NoteItem {
  readonly id: string;
  readonly attributes: NoteAttrs;
  readonly author: { readonly id: string; readonly attributes?: AuthorAttrs };
}

export interface AuthorItem {
  readonly id: string;
  readonly attributes: AuthorAttrs;
}

export interface ListNotesOptions {
  readonly status?: NoteStatus;
  readonly page?: number;
  readonly size?: number;
}

export interface NotesPage {
  readonly items: readonly NoteItem[];
  readonly total: number;
  readonly hasPrev: boolean;
  readonly hasNext: boolean;
  readonly prevLink: JsonApiLink | undefined;
  readonly nextLink: JsonApiLink | undefined;
}

export interface CreateNoteInput {
  readonly title: string;
  readonly body: string;
  readonly status: NoteStatus;
  readonly authorId: string;
}

export interface StarterApi {
  listAuthors(): Promise<readonly AuthorItem[]>;
  listNotes(options?: ListNotesOptions): Promise<NotesPage>;
  listAllNotes(size?: number): Promise<readonly NoteItem[]>;
  createNote(input: CreateNoteInput): Promise<NoteAttrs | null>;
  updateNoteStatus(id: string, status: NoteStatus): Promise<NoteAttrs | null>;
  deleteNote(id: string): Promise<void>;
}

function hydratePageItems(
  doc: Awaited<ReturnType<ReturnType<typeof createJsonApiClient>["getMany"]>>,
): NoteItem[] {
  const hydrated = hydrateMany(doc);
  const items: NoteItem[] = [];
  for (const node of hydrated) {
    const noteDecoded = NoteSchema["~standard"].validate(node.attributes);
    if ("issues" in noteDecoded && noteDecoded.issues !== undefined) {
      continue;
    }
    if (!("value" in noteDecoded)) {
      continue;
    }
    const authorNode = getRelatedOne(node, "author", AuthorSchema);
    const author =
      authorNode !== null
        ? {
            id: authorNode.id,
            ...(authorNode.attributes !== undefined ? { attributes: authorNode.attributes } : {}),
          }
        : { id: "0" };
    items.push({
      id: node.id,
      attributes: noteDecoded.value,
      author,
    });
  }
  return items;
}

export function createStarterApi(fetchFn?: FetchFn): StarterApi {
  const client = createJsonApiClient({
    baseUrl: "/api",
    ...(fetchFn !== undefined ? { fetch: fetchFn } : {}),
  });

  async function listAuthors(): Promise<readonly AuthorItem[]> {
    const doc = await client.getMany("/authors", { decode: AuthorSchema });
    return doc.data.map((resource) => ({
      id: resource.id,
      attributes: resource.attributes ?? { name: "Unknown", role: "" },
    }));
  }

  async function listNotes(options: ListNotesOptions = {}): Promise<NotesPage> {
    const page = options.page ?? 1;
    const size = options.size ?? 3;
    const doc = await client.getMany("/notes", {
      query: {
        include: ["author"],
        sort: ["-id"],
        page: { number: page, size },
        ...(options.status !== undefined ? { filter: { status: options.status } } : {}),
      },
      decode: NoteSchema,
    });

    const items = hydrateMany(doc).map((node): NoteItem => {
      const authorNode = getRelatedOne(node, "author", AuthorSchema);
      const attrs = node.attributes ?? {
        title: "",
        body: "",
        status: "draft",
        created_at: "",
      };
      return {
        id: node.id,
        attributes: attrs,
        author:
          authorNode !== null
            ? {
                id: authorNode.id,
                ...(authorNode.attributes !== undefined
                  ? { attributes: authorNode.attributes }
                  : {}),
              }
            : { id: "0" },
      };
    });

    const rawTotal = doc.meta?.total;
    const total = typeof rawTotal === "number" ? rawTotal : items.length;
    const prevLink = doc.links?.prev;
    const nextLink = doc.links?.next;

    return {
      items,
      total,
      hasPrev: prevLink !== undefined && prevLink !== null,
      hasNext: nextLink !== undefined && nextLink !== null,
      prevLink,
      nextLink,
    };
  }

  async function listAllNotes(size = 2): Promise<readonly NoteItem[]> {
    const all: NoteItem[] = [];
    for await (const page of client.paginate("/notes", {
      query: {
        include: ["author"],
        sort: ["-id"],
        page: { size },
      },
    })) {
      all.push(...hydratePageItems(page));
    }
    return all;
  }

  async function createNote(input: CreateNoteInput): Promise<NoteAttrs | null> {
    const doc = await client.post(
      "/notes",
      resourcePayload({
        type: "notes",
        attributes: {
          title: input.title,
          body: input.body,
          status: input.status,
        },
        relationships: {
          author: resourceRef("authors", input.authorId),
        },
      }),
      { decode: NoteSchema },
    );
    return doc?.data?.attributes ?? null;
  }

  async function updateNoteStatus(id: string, status: NoteStatus): Promise<NoteAttrs | null> {
    const doc = await client.patch(
      `/notes/${id}`,
      resourcePayload({
        type: "notes",
        id,
        attributes: { status },
      }),
      { decode: NoteSchema },
    );
    return doc?.data?.attributes ?? null;
  }

  async function deleteNote(id: string): Promise<void> {
    await client.delete(`/notes/${id}`);
  }

  return {
    listAuthors,
    listNotes,
    listAllNotes,
    createNote,
    updateNoteStatus,
    deleteNote,
  };
}
