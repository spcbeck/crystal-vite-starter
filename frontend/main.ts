import "vite/modulepreload-polyfill";
import "./styles.css";
import { isJsonApiError } from "@spbeck/fetch-jsonapi";
import { createStarterApi, type AuthorItem, type NotesPage } from "./api.js";
import type { NoteStatus } from "./schemas.js";

interface AppState {
  statusFilter: NoteStatus | undefined;
  page: number;
  authors: readonly AuthorItem[];
  notesPage: NotesPage | null;
  fieldErrors: Record<string, string[]>;
  bannerError: string | null;
  submitting: boolean;
  draftTitle: string;
  draftBody: string;
  draftAuthorId: string;
  draftStatus: NoteStatus;
}

function el<K extends keyof HTMLElementTagNameMap>(
  tag: K,
  className?: string,
  text?: string,
): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag);
  if (className !== undefined) {
    node.className = className;
  }
  if (text !== undefined) {
    node.textContent = text;
  }
  return node;
}

function mountApp(root: HTMLElement): void {
  const api = createStarterApi();
  const state: AppState = {
    statusFilter: undefined,
    page: 1,
    authors: [],
    notesPage: null,
    fieldErrors: {},
    bannerError: null,
    submitting: false,
    draftTitle: "",
    draftBody: "",
    draftAuthorId: "1",
    draftStatus: "draft",
  };

  async function reload(): Promise<void> {
    try {
      const [authors, notesPage] = await Promise.all([
        state.authors.length > 0 ? Promise.resolve(state.authors) : api.listAuthors(),
        api.listNotes({
          ...(state.statusFilter !== undefined ? { status: state.statusFilter } : {}),
          page: state.page,
          size: 3,
        }),
      ]);
      state.authors = authors;
      state.notesPage = notesPage;
      state.bannerError = null;
    } catch (err) {
      state.bannerError = isJsonApiError(err) ? err.message : "Failed to load data";
    }
    render();
  }

  function renderFieldErrors(container: HTMLElement, field: string): void {
    const messages = state.fieldErrors[field];
    if (messages === undefined || messages.length === 0) {
      return;
    }
    for (const msg of messages) {
      container.appendChild(el("p", "field-error", msg));
    }
  }

  function renderNotesColumn(): HTMLElement {
    const col = el("section");
    const toolbar = el("div", "toolbar");
    const filterGroup = el("div", "filter-group");

    const filters: readonly { readonly label: string; readonly value: NoteStatus | undefined }[] = [
      { label: "All", value: undefined },
      { label: "Published", value: "published" },
      { label: "Draft", value: "draft" },
    ];

    for (const entry of filters) {
      const btn = el("button", "btn", entry.label);
      btn.type = "button";
      btn.dataset.active = String(state.statusFilter === entry.value);
      btn.addEventListener("click", () => {
        state.statusFilter = entry.value;
        state.page = 1;
        void reload();
      });
      filterGroup.appendChild(btn);
    }

    toolbar.appendChild(filterGroup);
    col.appendChild(toolbar);

    if (state.bannerError !== null) {
      col.appendChild(el("div", "banner-error", state.bannerError));
    }

    const list = el("div", "notes-list");
    const notes = state.notesPage?.items ?? [];

    if (notes.length === 0) {
      list.appendChild(el("div", "card", "No notes match the selected filter."));
    } else {
      for (const note of notes) {
        const card = el("article", "card");
        const head = el("div", "card-head");
        head.appendChild(el("h2", "card-title", note.attributes.title));
        const tag = el("span", "status-tag", note.attributes.status);
        tag.dataset.status = note.attributes.status;
        head.appendChild(tag);
        card.appendChild(head);

        card.appendChild(el("p", "card-body", note.attributes.body));

        const foot = el("div", "card-foot");
        const authorLabel =
          note.author.attributes !== undefined
            ? `${note.author.attributes.name} · ${note.author.attributes.role}`
            : `Author #${note.author.id}`;
        foot.appendChild(el("span", "author-meta", authorLabel));

        const actions = el("div", "card-actions");
        const nextStatus: NoteStatus =
          note.attributes.status === "published" ? "draft" : "published";
        const toggleBtn = el(
          "button",
          "btn",
          nextStatus === "published" ? "Publish" : "Move to Draft",
        );
        toggleBtn.type = "button";
        toggleBtn.addEventListener("click", () => {
          void api.updateNoteStatus(note.id, nextStatus).then(reload);
        });

        const deleteBtn = el("button", "btn btn-danger", "Delete");
        deleteBtn.type = "button";
        deleteBtn.addEventListener("click", () => {
          void api.deleteNote(note.id).then(reload);
        });

        actions.append(toggleBtn, deleteBtn);
        foot.appendChild(actions);
        card.appendChild(foot);
        list.appendChild(card);
      }
    }

    col.appendChild(list);

    const pager = el("div", "pager");
    const prevBtn = el("button", "btn", "Prev");
    prevBtn.type = "button";
    prevBtn.disabled = !(state.notesPage?.hasPrev ?? false);
    prevBtn.addEventListener("click", () => {
      state.page = Math.max(1, state.page - 1);
      void reload();
    });

    const pageInfo = el("span", "author-meta", `Page ${state.page}`);

    const nextBtn = el("button", "btn", "Next");
    nextBtn.type = "button";
    nextBtn.disabled = !(state.notesPage?.hasNext ?? false);
    nextBtn.addEventListener("click", () => {
      state.page += 1;
      void reload();
    });

    pager.append(prevBtn, pageInfo, nextBtn);
    col.appendChild(pager);
    return col;
  }

  function renderFormColumn(): HTMLElement {
    const aside = el("aside", "panel");
    aside.appendChild(el("h2", "panel-title", "New Note"));

    const form = el("form");

    const titleField = el("div", "field");
    const titleLabel = el("label", undefined, "Title");
    titleLabel.htmlFor = "note-title";
    const titleInput = el("input");
    titleInput.id = "note-title";
    titleInput.name = "title";
    titleInput.type = "text";
    titleInput.value = state.draftTitle;
    titleInput.addEventListener("input", () => {
      state.draftTitle = titleInput.value;
    });
    titleField.append(titleLabel, titleInput);
    renderFieldErrors(titleField, "title");

    const bodyField = el("div", "field");
    const bodyLabel = el("label", undefined, "Body");
    bodyLabel.htmlFor = "note-body";
    const bodyInput = el("textarea");
    bodyInput.id = "note-body";
    bodyInput.name = "body";
    bodyInput.rows = 4;
    bodyInput.value = state.draftBody;
    bodyInput.addEventListener("input", () => {
      state.draftBody = bodyInput.value;
    });
    bodyField.append(bodyLabel, bodyInput);
    renderFieldErrors(bodyField, "body");

    const authorField = el("div", "field");
    const authorLabel = el("label", undefined, "Author");
    authorLabel.htmlFor = "note-author";
    const authorSelect = el("select");
    authorSelect.id = "note-author";
    authorSelect.name = "author";
    for (const author of state.authors) {
      const option = el("option", undefined, `${author.attributes.name} (${author.attributes.role})`);
      option.value = author.id;
      option.selected = author.id === state.draftAuthorId;
      authorSelect.appendChild(option);
    }
    authorSelect.addEventListener("change", () => {
      state.draftAuthorId = authorSelect.value;
    });
    authorField.append(authorLabel, authorSelect);

    const statusField = el("div", "field");
    const statusLabel = el("label", undefined, "Status");
    statusLabel.htmlFor = "note-status";
    const statusSelect = el("select");
    statusSelect.id = "note-status";
    statusSelect.name = "status";
    const draftOpt = el("option", undefined, "Draft");
    draftOpt.value = "draft";
    const pubOpt = el("option", undefined, "Published");
    pubOpt.value = "published";
    statusSelect.append(draftOpt, pubOpt);
    statusSelect.value = state.draftStatus;
    statusSelect.addEventListener("change", () => {
      state.draftStatus = statusSelect.value === "published" ? "published" : "draft";
    });
    statusField.append(statusLabel, statusSelect);
    renderFieldErrors(statusField, "status");

    const submitBtn = el("button", "btn btn-primary", state.submitting ? "Saving..." : "Create Note");
    submitBtn.type = "submit";
    submitBtn.disabled = state.submitting;

    form.addEventListener("submit", (event) => {
      event.preventDefault();
      state.submitting = true;
      state.fieldErrors = {};
      state.bannerError = null;
      render();

      void api
        .createNote({
          title: state.draftTitle,
          body: state.draftBody,
          status: state.draftStatus,
          authorId: state.draftAuthorId || "1",
        })
        .then(async () => {
          state.draftTitle = "";
          state.draftBody = "";
          state.draftStatus = "draft";
          state.page = 1;
          await reload();
        })
        .catch((err: unknown) => {
          if (isJsonApiError(err)) {
            state.fieldErrors = err.fieldErrors();
            state.bannerError = err.message;
          } else {
            state.bannerError = "Failed to create note";
          }
          render();
        })
        .finally(() => {
          state.submitting = false;
          render();
        });
    });

    form.append(titleField, bodyField, authorField, statusField, submitBtn);
    aside.appendChild(form);
    return aside;
  }

  function render(): void {
    const shell = el("div", "shell");
    const header = el("header", "masthead");
    const titleBox = el("div");
    titleBox.appendChild(el("p", "eyebrow", "Crystal + Vite + JSON:API v1.1"));
    titleBox.appendChild(el("h1", "title", "Notes Starter"));
    header.appendChild(titleBox);
    header.appendChild(
      el("div", "total-badge", `${state.notesPage?.total ?? 0} notes`),
    );

    const grid = el("div", "grid");
    grid.append(renderNotesColumn(), renderFormColumn());
    shell.append(header, grid);
    root.replaceChildren(shell);
  }

  void reload();
}

const mountNode = document.getElementById("app");
if (mountNode !== null) {
  mountApp(mountNode);
}
