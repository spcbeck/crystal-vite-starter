import type { StandardSchemaIssue, StandardSchemaV1 } from "@spbeck/fetch-jsonapi";

export type NoteStatus = "draft" | "published";

export interface AuthorAttrs {
  readonly name: string;
  readonly role: string;
}

export interface NoteAttrs {
  readonly title: string;
  readonly body: string;
  readonly status: NoteStatus;
  readonly created_at: string;
}

function isObjectRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function readStringField(
  obj: Record<string, unknown>,
  key: string,
  issues: StandardSchemaIssue[],
): string {
  const value = obj[key];
  if (typeof value !== "string" || value.trim().length === 0) {
    issues.push({
      path: [key],
      message: `${key} must be a non-empty string`,
    });
    return "";
  }
  return value;
}

export const AuthorSchema: StandardSchemaV1<unknown, AuthorAttrs> = {
  "~standard": {
    version: 1,
    vendor: "crystal-vite-starter",
    validate(value) {
      if (!isObjectRecord(value)) {
        return { issues: [{ message: "Expected author attributes object" }] };
      }
      const issues: StandardSchemaIssue[] = [];
      const name = readStringField(value, "name", issues);
      const role = readStringField(value, "role", issues);
      if (issues.length > 0) {
        return { issues };
      }
      return { value: { name, role } };
    },
  },
};

export const NoteSchema: StandardSchemaV1<unknown, NoteAttrs> = {
  "~standard": {
    version: 1,
    vendor: "crystal-vite-starter",
    validate(value) {
      if (!isObjectRecord(value)) {
        return { issues: [{ message: "Expected note attributes object" }] };
      }
      const issues: StandardSchemaIssue[] = [];
      const title = readStringField(value, "title", issues);
      const body = readStringField(value, "body", issues);
      const createdAt = readStringField(value, "created_at", issues);
      const rawStatus = value.status;
      let status: NoteStatus = "draft";
      if (rawStatus === "draft" || rawStatus === "published") {
        status = rawStatus;
      } else {
        issues.push({
          path: ["status"],
          message: "status must be 'draft' or 'published'",
        });
      }
      if (issues.length > 0) {
        return { issues };
      }
      return {
        value: {
          title,
          body,
          status,
          created_at: createdAt,
        },
      };
    },
  },
};
