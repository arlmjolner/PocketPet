export type Proposal = {
  title: string;
  evidence: string;
} & ({ kind: 'task' } | { kind: 'calendar'; start: string; end: string });

function timestamp(value: unknown): number {
  if (typeof value !== 'string') return NaN;
  const match = /^(\d{4}-\d{2}-\d{2})T(?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d(?:Z|[+-](?:0\d|1[0-4]):[0-5]\d)$/.exec(value);
  if (!match) return NaN;
  const day = new Date(match[1] + 'T00:00:00Z');
  if (!Number.isFinite(day.getTime()) || day.toISOString().slice(0, 10) !== match[1]) return NaN;
  return Date.parse(value);
}

export function reviewProposals(output: unknown, source: string): Proposal[] {
  if (!Array.isArray(output)) throw new Error('Invalid model response');
  const results: Proposal[] = [];
  const seen = new Set<string>();
  for (const candidate of output.slice(0, 3)) {
    if (!candidate || typeof candidate !== 'object') continue;
    const { kind, title, evidence, start, end } = candidate as Record<string, unknown>;
    if (kind !== 'task' && kind !== 'calendar') continue;
    if (typeof title !== 'string' || typeof evidence !== 'string') continue;
    const clean = title.trim();
    const quote = evidence.trim();
    if (!clean || clean.length > 180 || !quote || !source.includes(quote)) continue;
    const identity = clean.toLowerCase();
    if (seen.has(identity)) continue;
    seen.add(identity);
    if (kind === 'calendar' && typeof start === 'string' && typeof end === 'string'
      && quote.includes(start) && quote.includes(end) && timestamp(end) > timestamp(start)) {
      results.push({ kind, title: clean, evidence: quote, start, end });
    } else {
      results.push({ kind: 'task', title: clean, evidence: quote });
    }
  }
  return results;
}


/** Preserve a plain one-line action when guided generation returns no grounded draft. */
export function directTask(source: string): Proposal | null {
  const title = source.trim();
  if (title.length > 180 || !/^(?:email|call|text|send|draft|write|review|buy|pick up) [^\r\n?]+$/i.test(title)) {
    return null;
  }
  return { kind: 'task', title, evidence: title };
}
