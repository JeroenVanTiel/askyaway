import type { KVNamespace } from "@cloudflare/workers-types";

// M3 validation check-in (spec 11, S12 T085): the app's opt-in day-7 / day-30 one-tap answers.
// The request carries only the answer in its path; no body is read and nothing about the sender is
// stored. Each answer adds one to a single aggregate object. Counting is approximate (concurrent
// writes can overwrite each other), which is fine for about 100 testers.
export const CHECKIN_KEY = "checkin:v1";

export async function readCheckins(kv: Pick<KVNamespace, "get">): Promise<Record<string, number>> {
  try {
    const raw = await kv.get(CHECKIN_KEY);
    return raw ? (JSON.parse(raw) as Record<string, number>) : {};
  } catch {
    return {};
  }
}

/** Adds one to `<round>.<question>.<answer>`. */
export async function recordCheckin(kv: Pick<KVNamespace, "get" | "put">, round: string, question: string, answer: string): Promise<void> {
  const totals = await readCheckins(kv);
  const key = `${round}.${question}.${answer}`;
  totals[key] = (totals[key] ?? 0) + 1;
  await kv.put(CHECKIN_KEY, JSON.stringify(totals));
}
