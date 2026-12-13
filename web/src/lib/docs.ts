// The text pages, written as Markdown in /docs so the policy has one source.
import type { Locale } from "./i18n.ts";
import * as privacyEn from "../../../docs/privacy.md";
import * as privacyNl from "../../../docs/privacy.nl.md";
import * as contactEn from "../../../docs/contact.md";
import * as contactNl from "../../../docs/contact.nl.md";

export const DOC_SLUGS = ["privacy", "contact"] as const;
export type DocSlug = (typeof DOC_SLUGS)[number];

const DOCS = {
  privacy: { en: privacyEn, nl: privacyNl },
  contact: { en: contactEn, nl: contactNl },
} as const;

export function docFor(slug: DocSlug, locale: Locale) {
  const doc = DOCS[slug][locale];
  return { Content: doc.Content, title: doc.getHeadings()[0]?.text ?? slug };
}
