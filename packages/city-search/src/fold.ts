// Folding shared by the index builder (search keys) and the search function (queries).
// Ports (Swift, Kotlin) must reproduce this exactly: see tools/city-index/README.md.

// Letters that Unicode decomposition (NFD) does not reduce to ASCII.
const SPECIAL: Record<string, string> = {
  "ø": "o",
  "đ": "d",
  "ð": "d",
  "ł": "l",
  "ħ": "h",
  "ı": "i",
  "ß": "ss",
  "æ": "ae",
  "œ": "oe",
  "þ": "th",
};

/** Lower-case, replace special letters, strip combining marks. Does not trim. */
export function fold(text: string): string {
  const lower = text.toLowerCase().replace(/[øđðłħıßæœþ]/g, (c) => SPECIAL[c] ?? c);
  return lower.normalize("NFD").replace(/[̀-ͯ]/g, "").normalize("NFC");
}
