// Only simultaneous reads in one function isolate share the promise. There
// is no TTL for webhook credentials or cache of per-recipient information.
export function sharePending<T>(load: () => Promise<T>): () => Promise<T> {
  let pending: Promise<T> | undefined;
  return () => {
    pending ??= load().finally(() => { pending = undefined; });
    return pending;
  };
}

// Spread the two recipient lookups for bulk announcements across 800 ms.
// Unknown, transactional and emergency types bypass the delay.
export function campaignDelayMs(
  type: string, campaignId: string | null, urgent: boolean, sample = Math.random,
): number {
  if (urgent || !campaignId || type !== "admin_announcement") return 0;
  return Math.floor(sample() * 800);
}
