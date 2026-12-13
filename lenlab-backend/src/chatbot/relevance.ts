import { normalized, type catalogContext } from './chatbot-context.js';
import { guidance } from './guidance.js';

type Item = ReturnType<typeof catalogContext>[number];

// Restrict only specific, positively phrased lookups. Generic advice, exclusions,
// comparisons and additional choices still use the model's selection.
export function relevantIds(message: string, rows: Item[], chosen: string[]) {
  const text = normalized(message);
  if (
    /\b(so sanh|hay la|khac|ngoai|khong (?:lay|muon|thich|can)|tru|nhieu mau|vai mau|phoi voi|hoac|va|size|gia|duoi|tren|tu \d)\b/.test(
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
      /\b(shop|minh|toi|em|muon|can|tim|mua|mon|nao|co|khong|voi|nhi|vay|chiec|gi|mau|xin|cho|xem|loai|nhe|a)\b/g,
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
      ];
      const primary = normalized(fields.filter(Boolean).join(' ')).split(' ');
      const tokens = new Set(primary);
      const pairs = new Set(
        primary.slice(1).map((w, i) => primary[i] + ' ' + w),
      );
      const hits = words.filter((w) => tokens.has(w)).length;
      const adjacent = words
        .slice(1)
        .filter((w, i) => pairs.has(words[i] + ' ' + w)).length;
      return { id: row.id, hits, score: hits * 3 + adjacent };
    })
    .sort((a, b) => b.score - a.score);
  const first = ranked[0];
  if (!first || first.hits < 2 || first.hits / words.length < 0.66)
    return chosen;
  const best = ranked.filter((r) => r.score === first.score);
  const selected = chosen.filter((id) => best.some((r) => r.id === id));
  return selected.length ? selected : best.length === 1 ? [first.id] : chosen;
}
