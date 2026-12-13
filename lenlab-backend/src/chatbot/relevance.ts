import { normalized, type catalogContext } from './chatbot-context.js';
import { guidance } from './guidance.js';

type Item = ReturnType<typeof catalogContext>[number];

// Restrict only specific, positively phrased lookups. Generic advice, exclusions,
// comparisons and additional choices still use the model's selection.
export function relevantIds(
  message: string,
  rows: Item[],
  chosen: string[],
  recovery = false,
) {
  // Preserve Vietnamese words that would collide with stopwords after accent folding.
  const fold = (s: string) =>
    normalized(
      s
        .replace(/cổ(?=\s|$|[,.?])/gi, ' collar ')
        .replace(/mùa(?=\s|$|[,.?])/gi, ' season '),
    );
  const text = fold(message)
    .replace(/\bba lo\b/g, 'balo')
    .replace(/\bnon len\b/g, 'mu len');
  if (
    /\b(so sanh|hay la|khac|ngoai|khong (?:lay|muon|thich|can)|tru|vai mau|phoi voi|hoac|va|size|gia|duoi|tu \d)\b/.test(
      text,
    ) ||
    /\d/.test(text)
  )
    return chosen;
  const words = text
    .replace(
      /\b(lien quan den|hop voi|cho minh xem|loai do|co gi|co em|goi y|tu van|kieu|dang tim|mot chiec|mau nao)\b/g,
      ' ',
    )
    .replace(
      /\b(shop|minh|toi|em|muon|can|tim|mua|mon|nao|co|khong|voi|nhi|vay|chiec|gi|mau|xin|cho|xem|loai|nhe|a|tren|hinh|duoc|de|con|lam|cai)\b/g,
      ' ',
    )
    .trim()
    .split(/\s+/)
    .filter(Boolean);
  if (words.length < 2) return chosen;
  const ranked = rows
    .map((row) => {
      const guide = guidance.get(row.name);
      const fields = [
        row.name,
        guide?.kind,
        ...(guide?.features ?? []),
        ...(guide?.colors ?? []),
        guide?.tags,
        row.description,
        recovery ? guide?.reason : '',
        ...row.options.map((o: { color?: string }) => o.color),
      ];
      const primary = fold(fields.filter(Boolean).join(' ')).split(' ');
      const tokens = new Set(primary);
      const pairs = new Set(
        primary.slice(1).map((w, i) => primary[i] + ' ' + w),
      );
      const hits = words.filter((w) => tokens.has(w)).length;
      const adjacent = words
        .slice(1)
        .filter((w, i) => pairs.has(words[i] + ' ' + w)).length;
      const specific = new Set(
        fold([row.name, ...(guide?.features ?? [])].join(' ')).split(' '),
      );
      const directHits = words.filter((w) => specific.has(w)).length;
      return { id: row.id, hits, score: hits * 3 + adjacent + directHits };
    })
    .sort((a, b) => b.score - a.score);
  const first = ranked[0];
  if (!first || first.hits < 2 || first.hits / words.length < 0.66)
    return chosen;
  const best = ranked.filter((r) => r.score === first.score);
  const selected = chosen.filter((id) => best.some((r) => r.id === id));
  return selected.length
    ? selected
    : best.length === 1 || recovery
      ? [first.id]
      : chosen;
}
